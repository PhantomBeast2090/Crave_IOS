-- =============================================================================
-- 020_multi_outlet_marketplace_unified_checkout.sql
--
-- Multi-Outlet Campus Marketplace:
--   1. Multi-outlet carts: UNIQUE NULLS NOT DISTINCT (user_id, outlet_id)
--   2. Parent order model on `checkout_groups` + financial totals + Razorpay link
--   3. Temporary pickup slot reservations (`pickup_slot_reservations`) with
--      atomic multi-outlet slot locking & `FOR UPDATE SKIP LOCKED` reaper RPC
--   4. Immutable status history (`order_status_history`), partial/full refunds
--      (`refunds`), internal vendor allocation ledger (`vendor_settlement_ledger`),
--      and webhook idempotency (`razorpay_webhook_events`)
--   5. Parent status aggregation (`compute_checkout_group_status`) & trigger
--   6. Atomic unified checkout (`place_orders_batch_v2`), locked-down payment
--      verification (`mark_payment_verified` & `mark_group_payment_verified`),
--      and independent child cancellation (`cancel_child_order`)
--   7. RLS & security fixes (student QR select policy, admin customization RLS,
--      vendor CAPTURED payment visibility)
--
-- ROLLBACK (backup before applying; non-destructive additive rollout):
--   DROP TRIGGER IF EXISTS trg_sync_checkout_group_status ON orders;
--   DROP TRIGGER IF EXISTS trg_record_order_status_history ON orders;
--   DROP FUNCTION IF EXISTS cancel_child_order(UUID, TEXT);
--   DROP FUNCTION IF EXISTS mark_group_payment_verified(UUID, TEXT, TEXT, TEXT);
--   DROP FUNCTION IF EXISTS place_orders_batch_v2(JSONB, TEXT, TEXT, UUID);
--   DROP FUNCTION IF EXISTS compute_checkout_group_status(UUID);
--   DROP FUNCTION IF EXISTS release_expired_slot_reservations();
--   DROP FUNCTION IF EXISTS reserve_pickup_slots(JSONB, INTEGER);
--   DROP TABLE IF EXISTS razorpay_webhook_events;
--   DROP TABLE IF EXISTS vendor_settlement_ledger;
--   DROP TABLE IF EXISTS refunds;
--   DROP TABLE IF EXISTS order_status_history;
--   DROP TABLE IF EXISTS pickup_slot_reservations;
-- =============================================================================

-- ---------------------------------------------------------------------------
-- 1. Multi-Outlet Cart Support (one cart row per outlet per user)
-- ---------------------------------------------------------------------------
ALTER TABLE carts DROP CONSTRAINT IF EXISTS carts_user_id_key;
ALTER TABLE carts DROP CONSTRAINT IF EXISTS carts_user_outlet_key;
ALTER TABLE carts
    ADD CONSTRAINT carts_user_outlet_key UNIQUE NULLS NOT DISTINCT (user_id, outlet_id);

-- ---------------------------------------------------------------------------
-- 2. Parent Order Table (`checkout_groups`) & Child Order Extensions
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS checkout_groups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    client_session_id TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'PLACED',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (user_id, client_session_id)
);

ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS group_number TEXT;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS subtotal NUMERIC(10, 2) NOT NULL DEFAULT 0;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS discount_amount NUMERIC(10, 2) NOT NULL DEFAULT 0;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS tax NUMERIC(10, 2) NOT NULL DEFAULT 0;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS platform_fee NUMERIC(10, 2) NOT NULL DEFAULT 0;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS total NUMERIC(10, 2) NOT NULL DEFAULT 0;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS payment_status payment_status NOT NULL DEFAULT 'PENDING';
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS payment_method payment_method NOT NULL DEFAULT 'ONLINE';
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS razorpay_order_id TEXT;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS razorpay_payment_id TEXT;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS razorpay_signature TEXT;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS reward_rule_id UUID NULL;
ALTER TABLE checkout_groups ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE UNIQUE INDEX IF NOT EXISTS idx_checkout_groups_group_number
    ON checkout_groups(group_number) WHERE group_number IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_checkout_groups_razorpay_order
    ON checkout_groups(razorpay_order_id) WHERE razorpay_order_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS idx_checkout_groups_user_created
    ON checkout_groups(user_id, created_at DESC);

ALTER TABLE orders ADD COLUMN IF NOT EXISTS checkout_group_id UUID NULL REFERENCES checkout_groups(id) ON DELETE SET NULL;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS discount_amount NUMERIC(10, 2) NOT NULL DEFAULT 0;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS vendor_payable_amount NUMERIC(10, 2) NOT NULL DEFAULT 0;

ALTER TABLE payments ADD COLUMN IF NOT EXISTS checkout_group_id UUID NULL REFERENCES checkout_groups(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_orders_checkout_group ON orders(checkout_group_id);
CREATE INDEX IF NOT EXISTS idx_payments_checkout_group ON payments(checkout_group_id);

ALTER TABLE checkout_groups ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS checkout_groups_owner_select ON checkout_groups;
CREATE POLICY checkout_groups_owner_select ON checkout_groups
    FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS checkout_groups_admin_all ON checkout_groups;
CREATE POLICY checkout_groups_admin_all ON checkout_groups
    FOR ALL USING (is_admin());

-- ---------------------------------------------------------------------------
-- 3. Temporary Pickup Slot Reservations
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS pickup_slot_reservations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
    outlet_id UUID NOT NULL REFERENCES outlets(id) ON DELETE CASCADE,
    pickup_slot_id UUID NOT NULL REFERENCES pickup_slots(id) ON DELETE CASCADE,
    checkout_group_id UUID NULL REFERENCES checkout_groups(id) ON DELETE SET NULL,
    status TEXT NOT NULL DEFAULT 'HELD'
        CHECK (status IN ('HELD', 'CONFIRMED', 'RELEASED', 'EXPIRED')),
    expires_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_slot_reservations_slot_active
    ON pickup_slot_reservations(pickup_slot_id, status, expires_at);
CREATE INDEX IF NOT EXISTS idx_slot_reservations_user
    ON pickup_slot_reservations(user_id, status);

ALTER TABLE pickup_slot_reservations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS slot_reservations_owner_select ON pickup_slot_reservations;
CREATE POLICY slot_reservations_owner_select ON pickup_slot_reservations
    FOR SELECT USING (auth.uid() = user_id OR is_admin());

CREATE OR REPLACE FUNCTION release_expired_slot_reservations()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_count INTEGER := 0;
BEGIN
    WITH expired AS (
        SELECT id
        FROM pickup_slot_reservations
        WHERE status = 'HELD'
          AND expires_at < NOW()
        FOR UPDATE SKIP LOCKED
        LIMIT 200
    )
    UPDATE pickup_slot_reservations psr
    SET status = 'EXPIRED'
    FROM expired
    WHERE psr.id = expired.id;

    GET DIAGNOSTICS v_count = ROW_COUNT;
    RETURN v_count;
END;
$$;

-- Atomically holds slots for every selected outlet in a multi-outlet checkout.
-- Aborts the entire transaction if any outlet is closed or any slot lacks capacity.
CREATE OR REPLACE FUNCTION reserve_pickup_slots(
    p_selections JSONB,
    p_hold_minutes INTEGER DEFAULT 5
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_hold_until TIMESTAMPTZ := NOW() + make_interval(mins => GREATEST(1, LEAST(COALESCE(p_hold_minutes, 5), 15)));
    v_slot_row RECORD;
    v_outlet RECORD;
    v_active_holds INTEGER;
    v_result JSONB := '[]'::jsonb;
    v_res_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;
    IF jsonb_typeof(p_selections) <> 'array' OR jsonb_array_length(p_selections) = 0 THEN
        RAISE EXCEPTION 'At least one outlet slot selection is required.';
    END IF;

    -- Clean up expired holds and release any prior HELD rows owned by this user.
    PERFORM release_expired_slot_reservations();
    UPDATE pickup_slot_reservations
    SET status = 'RELEASED'
    WHERE user_id = v_user_id AND status = 'HELD';

    -- Lock selected slots in ascending UUID order to avoid deadlocks across multi-outlet checkouts.
    FOR v_slot_row IN
        SELECT
            ps.id,
            ps.outlet_id,
            ps.slot_date,
            ps.start_time,
            ps.end_time,
            ps.capacity,
            ps.booked_count
        FROM jsonb_array_elements(p_selections) elem
        JOIN pickup_slots ps ON ps.id = (elem ->> 'pickup_slot_id')::uuid
        ORDER BY ps.id ASC
        FOR UPDATE OF ps
    LOOP
        SELECT * INTO v_outlet FROM outlets WHERE id = v_slot_row.outlet_id AND deleted_at IS NULL;
        IF NOT FOUND OR NOT v_outlet.is_active OR NOT v_outlet.is_open THEN
            RAISE EXCEPTION 'Outlet "%" is currently closed for orders.', COALESCE(v_outlet.name, v_slot_row.outlet_id::text);
        END IF;

        IF v_slot_row.slot_date < (NOW() AT TIME ZONE 'Asia/Kolkata')::date THEN
            RAISE EXCEPTION 'Pickup slot at % is in the past.', v_outlet.name;
        END IF;

        SELECT COUNT(*) INTO v_active_holds
        FROM pickup_slot_reservations
        WHERE pickup_slot_id = v_slot_row.id
          AND status = 'HELD'
          AND expires_at >= NOW();

        IF (v_slot_row.booked_count + v_active_holds) >= v_slot_row.capacity THEN
            RAISE EXCEPTION 'Pickup slot is full for "%". Please choose another window.', v_outlet.name;
        END IF;

        INSERT INTO pickup_slot_reservations (
            user_id, outlet_id, pickup_slot_id, status, expires_at
        ) VALUES (
            v_user_id, v_slot_row.outlet_id, v_slot_row.id, 'HELD', v_hold_until
        )
        RETURNING id INTO v_res_id;

        v_result := v_result || jsonb_build_object(
            'reservation_id', v_res_id,
            'outlet_id', v_slot_row.outlet_id,
            'pickup_slot_id', v_slot_row.id,
            'expires_at', v_hold_until
        );
    END LOOP;

    RETURN jsonb_build_object('reservations', v_result, 'expires_at', v_hold_until);
END;
$$;

REVOKE ALL ON FUNCTION reserve_pickup_slots(JSONB, INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION reserve_pickup_slots(JSONB, INTEGER) TO authenticated;

-- ---------------------------------------------------------------------------
-- 4. Order Status History, Refunds, Settlement Ledger & Webhook Idempotency
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS order_status_history (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
    from_status order_status NULL,
    to_status order_status NOT NULL,
    actor_id UUID NULL REFERENCES profiles(id) ON DELETE SET NULL,
    actor_role TEXT NULL,
    reason TEXT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_order_status_history_order
    ON order_status_history(order_id, created_at ASC);

ALTER TABLE order_status_history ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS order_status_history_select ON order_status_history;
CREATE POLICY order_status_history_select ON order_status_history
    FOR SELECT USING (
        is_admin() OR EXISTS (
            SELECT 1 FROM orders o
            WHERE o.id = order_status_history.order_id
              AND (o.user_id = auth.uid() OR o.vendor_id = auth.uid())
        )
    );

CREATE OR REPLACE FUNCTION record_order_status_history()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF TG_OP = 'INSERT' OR (OLD.status IS DISTINCT FROM NEW.status) THEN
        INSERT INTO order_status_history (
            order_id, from_status, to_status, actor_id, actor_role, reason
        ) VALUES (
            NEW.id,
            CASE WHEN TG_OP = 'UPDATE' THEN OLD.status ELSE NULL END,
            NEW.status,
            auth.uid(),
            COALESCE(get_user_role()::text, 'SYSTEM'),
            NEW.cancellation_reason
        );
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_record_order_status_history ON orders;
CREATE TRIGGER trg_record_order_status_history
    AFTER INSERT OR UPDATE OF status ON orders
    FOR EACH ROW EXECUTE FUNCTION record_order_status_history();

CREATE TABLE IF NOT EXISTS refunds (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    checkout_group_id UUID NULL REFERENCES checkout_groups(id) ON DELETE SET NULL,
    order_id UUID NOT NULL REFERENCES orders(id) ON DELETE RESTRICT,
    payment_id UUID NULL REFERENCES payments(id) ON DELETE RESTRICT,
    razorpay_payment_id TEXT NULL,
    razorpay_refund_id TEXT UNIQUE NULL,
    idempotency_key TEXT NOT NULL UNIQUE,
    amount NUMERIC(10, 2) NOT NULL CHECK (amount > 0),
    currency TEXT NOT NULL DEFAULT 'INR',
    status TEXT NOT NULL DEFAULT 'PENDING'
        CHECK (status IN ('PENDING', 'PROCESSING', 'PROCESSED', 'FAILED')),
    reason TEXT NULL,
    initiated_by UUID NULL REFERENCES profiles(id) ON DELETE SET NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    processed_at TIMESTAMPTZ NULL
);

CREATE INDEX IF NOT EXISTS idx_refunds_order ON refunds(order_id);
CREATE INDEX IF NOT EXISTS idx_refunds_group ON refunds(checkout_group_id);

ALTER TABLE refunds ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS refunds_owner_vendor_admin_select ON refunds;
CREATE POLICY refunds_owner_vendor_admin_select ON refunds
    FOR SELECT USING (
        is_admin() OR EXISTS (
            SELECT 1 FROM orders o
            WHERE o.id = refunds.order_id
              AND (o.user_id = auth.uid() OR o.vendor_id = auth.uid())
        )
    );

CREATE TABLE IF NOT EXISTS vendor_settlement_ledger (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    checkout_group_id UUID NULL REFERENCES checkout_groups(id) ON DELETE SET NULL,
    order_id UUID NOT NULL UNIQUE REFERENCES orders(id) ON DELETE RESTRICT,
    vendor_id UUID NOT NULL REFERENCES profiles(id) ON DELETE RESTRICT,
    outlet_id UUID NOT NULL REFERENCES outlets(id) ON DELETE RESTRICT,
    gross_subtotal NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (gross_subtotal >= 0),
    allocated_discount NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (allocated_discount >= 0),
    tax_amount NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (tax_amount >= 0),
    platform_fee NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (platform_fee >= 0),
    net_vendor_payable NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (net_vendor_payable >= 0),
    status TEXT NOT NULL DEFAULT 'PENDING'
        CHECK (status IN ('PENDING', 'ALLOCATED', 'REVERSED', 'SETTLED')),
    razorpay_transfer_id TEXT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_vendor_ledger_vendor_status
    ON vendor_settlement_ledger(vendor_id, status, created_at DESC);

ALTER TABLE vendor_settlement_ledger ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS vendor_ledger_vendor_select ON vendor_settlement_ledger;
CREATE POLICY vendor_ledger_vendor_select ON vendor_settlement_ledger
    FOR SELECT USING (auth.uid() = vendor_id OR is_admin());

CREATE TABLE IF NOT EXISTS razorpay_webhook_events (
    event_id TEXT PRIMARY KEY,
    event_type TEXT NOT NULL,
    payload JSONB NOT NULL,
    processed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE razorpay_webhook_events ENABLE ROW LEVEL SECURITY;
-- Service role only; no client policies.

-- ---------------------------------------------------------------------------
-- 5. Parent Order Status Aggregation Trigger
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION compute_checkout_group_status(p_group_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_total INTEGER := 0;
    v_pending_pay INTEGER := 0;
    v_placed INTEGER := 0;
    v_accepted INTEGER := 0;
    v_preparing INTEGER := 0;
    v_ready INTEGER := 0;
    v_picked_up INTEGER := 0;
    v_cancelled_or_rejected INTEGER := 0;
    v_terminated INTEGER := 0;
    v_refund_pending INTEGER := 0;
    v_refunded INTEGER := 0;
BEGIN
    SELECT
        COUNT(*),
        COUNT(*) FILTER (WHERE status = 'CREATED' OR (payment_method = 'ONLINE' AND payment_status = 'PENDING')),
        COUNT(*) FILTER (WHERE status = 'PLACED'),
        COUNT(*) FILTER (WHERE status = 'ACCEPTED'),
        COUNT(*) FILTER (WHERE status = 'PREPARING'),
        COUNT(*) FILTER (WHERE status = 'READY'),
        COUNT(*) FILTER (WHERE status = 'PICKED_UP'),
        COUNT(*) FILTER (WHERE status IN ('CANCELLED', 'REJECTED', 'EXPIRED')),
        COUNT(*) FILTER (WHERE status IN ('CANCELLED', 'REJECTED', 'EXPIRED', 'REFUNDED') OR payment_status = 'REFUNDED'),
        COUNT(*) FILTER (WHERE status IN ('CANCELLED', 'REJECTED') AND payment_status IN ('PAID', 'CAPTURED')),
        COUNT(*) FILTER (WHERE payment_status = 'REFUNDED' OR status = 'REFUNDED')
    INTO
        v_total, v_pending_pay, v_placed, v_accepted, v_preparing,
        v_ready, v_picked_up, v_cancelled_or_rejected, v_terminated, v_refund_pending, v_refunded
    FROM orders
    WHERE checkout_group_id = p_group_id;

    IF v_total = 0 THEN
        RETURN 'PLACED';
    END IF;

    -- All child orders terminated
    IF v_terminated = v_total THEN
        IF v_refund_pending > 0 THEN RETURN 'REFUND_PENDING'; END IF;
        IF v_refunded > 0 THEN RETURN 'REFUNDED'; END IF;
        RETURN 'CANCELLED';
    END IF;

    -- All remaining active orders picked up cleanly (or partial cancel/refund alongside all remaining picked up)
    IF v_picked_up = v_total THEN
        RETURN 'COMPLETED';
    END IF;

    IF v_picked_up > 0 AND (v_picked_up + v_terminated) = v_total THEN
        IF v_refund_pending > 0 THEN RETURN 'REFUND_PENDING'; END IF;
        RETURN 'PARTIALLY_FULFILLED';
    END IF;

    IF v_pending_pay = v_total THEN RETURN 'PENDING_PAYMENT'; END IF;
    IF v_refund_pending > 0 AND v_placed + v_accepted + v_preparing + v_ready = 0 THEN
        RETURN 'REFUND_PENDING';
    END IF;

    IF v_picked_up > 0 THEN RETURN 'PARTIALLY_COLLECTED'; END IF;
    IF v_ready = v_total THEN RETURN 'READY_FOR_PICKUP'; END IF;
    IF v_ready > 0 THEN RETURN 'PARTIALLY_READY'; END IF;
    IF v_preparing > 0 THEN RETURN 'PREPARING'; END IF;
    IF v_accepted = v_total THEN RETURN 'ACCEPTED'; END IF;
    IF v_accepted > 0 THEN RETURN 'PARTIALLY_ACCEPTED'; END IF;

    IF v_cancelled_or_rejected > 0 THEN
        RETURN 'PARTIALLY_FULFILLED';
    END IF;

    RETURN 'PLACED';
END;
$$;

CREATE OR REPLACE FUNCTION sync_checkout_group_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF NEW.checkout_group_id IS NOT NULL THEN
        UPDATE checkout_groups
        SET status = compute_checkout_group_status(NEW.checkout_group_id),
            updated_at = NOW()
        WHERE id = NEW.checkout_group_id;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_checkout_group_status ON orders;
CREATE TRIGGER trg_sync_checkout_group_status
    AFTER UPDATE OF status, payment_status ON orders
    FOR EACH ROW EXECUTE FUNCTION sync_checkout_group_status();

-- ---------------------------------------------------------------------------
-- 6. Unified Multi-Outlet Batch Checkout RPC (`place_orders_batch_v2`)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION place_orders_batch_v2(
    p_items JSONB,
    p_payment_method TEXT DEFAULT 'ONLINE',
    p_client_session_id TEXT DEFAULT NULL,
    p_reward_rule_id UUID DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_group RECORD;
    v_group_id UUID;
    v_group_number TEXT;
    v_entry RECORD;
    v_cart RECORD;
    v_outlet RECORD;
    v_slot RECORD;
    v_line RECORD;
    v_cust RECORD;
    v_inv_qty INTEGER;
    v_item_subtotal NUMERIC(10, 2);
    v_order_subtotal NUMERIC(10, 2);
    v_order_prep INTEGER;
    v_order_id UUID;
    v_order_item_id UUID;
    v_group_subtotal NUMERIC(10, 2) := 0;
    v_group_discount NUMERIC(10, 2) := 0;
    v_group_tax NUMERIC(10, 2) := 0;
    v_group_total NUMERIC(10, 2) := 0;
    v_reward RECORD;
    v_order_discount NUMERIC(10, 2);
    v_remaining_discount NUMERIC(10, 2);
    v_order_tax NUMERIC(10, 2);
    v_order_total NUMERIC(10, 2);
    v_order_rec RECORD;
    v_order_count INTEGER := 0;
    v_idx INTEGER := 0;
    v_token_expires TIMESTAMPTZ;
    v_orders_json JSONB := '[]'::jsonb;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;
    IF p_payment_method NOT IN ('ONLINE', 'PAY_AT_COUNTER') THEN
        RAISE EXCEPTION 'Invalid payment method.';
    END IF;
    IF jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 THEN
        RAISE EXCEPTION 'Empty checkout.';
    END IF;

    -- Idempotent replay on (user_id, client_session_id)
    IF p_client_session_id IS NOT NULL AND length(trim(p_client_session_id)) > 0 THEN
        SELECT * INTO v_group
        FROM checkout_groups
        WHERE user_id = v_user_id AND client_session_id = p_client_session_id;
        IF FOUND THEN
            SELECT COALESCE(jsonb_agg(jsonb_build_object(
                'order_id', o.id,
                'order_number', o.order_number,
                'outlet_id', o.outlet_id,
                'outlet_name', COALESCE(outl.name, ''),
                'total', o.total
            ) ORDER BY o.created_at), '[]'::jsonb)
            INTO v_orders_json
            FROM orders o
            LEFT JOIN outlets outl ON outl.id = o.outlet_id
            WHERE o.checkout_group_id = v_group.id;

            RETURN jsonb_build_object(
                'checkout_group_id', v_group.id,
                'group_number', COALESCE(v_group.group_number, v_group.id::text),
                'subtotal', v_group.subtotal,
                'discount_amount', v_group.discount_amount,
                'tax', v_group.tax,
                'total', v_group.total,
                'orders', v_orders_json
            );
        END IF;
    END IF;

    v_group_number := 'CRAVE-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Kolkata', 'YYYYMMDD')
                      || '-' || UPPER(SUBSTRING(gen_random_uuid()::text, 1, 6));

    INSERT INTO checkout_groups (
        user_id, client_session_id, group_number, status, payment_method, reward_rule_id
    ) VALUES (
        v_user_id,
        COALESCE(NULLIF(trim(p_client_session_id), ''), 'grp-' || gen_random_uuid()::text),
        v_group_number,
        CASE WHEN p_payment_method = 'ONLINE' THEN 'PENDING_PAYMENT' ELSE 'PLACED' END,
        p_payment_method::payment_method,
        p_reward_rule_id
    )
    RETURNING id INTO v_group_id;

    -- Iterate entries ordered deterministically by cart_id to prevent multi-outlet lock deadlocks.
    FOR v_entry IN
        SELECT
            (e ->> 'cart_id')::uuid AS cart_id,
            (e ->> 'pickup_slot_id')::uuid AS pickup_slot_id,
            NULLIF(trim(COALESCE(e ->> 'special_instructions', '')), '') AS special_instructions
        FROM jsonb_array_elements(p_items) e
        ORDER BY (e ->> 'cart_id')::uuid ASC
    LOOP
        v_order_count := v_order_count + 1;

        SELECT * INTO v_cart FROM carts
        WHERE id = v_entry.cart_id AND user_id = v_user_id
        FOR UPDATE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Cart not found or not owned by user.';
        END IF;
        IF NOT EXISTS (SELECT 1 FROM cart_items WHERE cart_id = v_cart.id) THEN
            RAISE EXCEPTION 'Cart for outlet % is empty.', COALESCE(v_cart.outlet_id::text, '?');
        END IF;

        SELECT * INTO v_outlet FROM outlets WHERE id = v_cart.outlet_id AND deleted_at IS NULL;
        IF NOT FOUND OR NOT v_outlet.is_active THEN
            RAISE EXCEPTION 'Outlet is no longer active.';
        END IF;
        IF NOT v_outlet.is_open THEN
            RAISE EXCEPTION 'Outlet "%" is closed right now.', v_outlet.name;
        END IF;

        SELECT * INTO v_slot FROM pickup_slots
        WHERE id = v_entry.pickup_slot_id AND outlet_id = v_cart.outlet_id
        FOR UPDATE;
        IF NOT FOUND THEN
            RAISE EXCEPTION 'Pickup slot not found for "%".', v_outlet.name;
        END IF;
        IF v_slot.slot_date < (NOW() AT TIME ZONE 'Asia/Kolkata')::date THEN
            RAISE EXCEPTION 'Selected pickup slot at "%" has expired.', v_outlet.name;
        END IF;
        IF v_slot.booked_count >= v_slot.capacity THEN
            RAISE EXCEPTION 'Selected pickup slot is full at "%".', v_outlet.name;
        END IF;

        INSERT INTO orders (
            order_number, user_id, vendor_id, outlet_id, pickup_slot_id,
            checkout_group_id, subtotal, discount_amount, tax, total, vendor_payable_amount,
            status, payment_status, payment_method, estimated_prep_minutes,
            special_instructions, placed_at
        ) VALUES (
            'GAG-' || TO_CHAR(NOW() AT TIME ZONE 'Asia/Kolkata', 'YYYYMMDD') || '-' || UPPER(SUBSTRING(gen_random_uuid()::text, 1, 6)),
            v_user_id, v_outlet.vendor_id, v_outlet.id, v_slot.id,
            v_group_id, 0, 0, 0, 0, 0,
            'PLACED', 'PENDING', p_payment_method::payment_method,
            0, v_entry.special_instructions, NOW()
        )
        RETURNING id INTO v_order_id;

        v_order_subtotal := 0;
        v_order_prep := 0;

        FOR v_line IN
            SELECT ci.id AS cart_item_id, ci.food_item_id, ci.quantity,
                   fi.name AS food_name, fi.image_url, fi.price AS base_price,
                   fi.is_veg, fi.is_available, fi.prep_time_minutes, fi.outlet_id AS item_outlet,
                   fi.deleted_at
            FROM cart_items ci
            JOIN food_items fi ON ci.food_item_id = fi.id
            WHERE ci.cart_id = v_cart.id
            ORDER BY ci.food_item_id ASC
        LOOP
            IF v_line.item_outlet <> v_cart.outlet_id THEN
                RAISE EXCEPTION 'Cart integrity error for "%".', v_line.food_name;
            END IF;
            IF v_line.deleted_at IS NOT NULL OR NOT v_line.is_available THEN
                RAISE EXCEPTION '"%" at % is unavailable right now.', v_line.food_name, v_outlet.name;
            END IF;
            IF v_line.quantity <= 0 THEN
                RAISE EXCEPTION 'Invalid quantity for "%".', v_line.food_name;
            END IF;

            SELECT quantity_available INTO v_inv_qty FROM inventory
            WHERE food_item_id = v_line.food_item_id FOR UPDATE;
            IF FOUND THEN
                IF v_inv_qty < v_line.quantity THEN
                    RAISE EXCEPTION 'Only % left of "%" at %.', v_inv_qty, v_line.food_name, v_outlet.name;
                END IF;
                UPDATE inventory
                SET quantity_available = quantity_available - v_line.quantity, updated_at = NOW()
                WHERE food_item_id = v_line.food_item_id;
            END IF;

            v_item_subtotal := v_line.base_price;
            INSERT INTO order_items (
                order_id, food_item_id, food_name, food_image_url,
                quantity, unit_price, total_price, is_veg
            ) VALUES (
                v_order_id, v_line.food_item_id, v_line.food_name, v_line.image_url,
                v_line.quantity, v_line.base_price, v_line.base_price * v_line.quantity, v_line.is_veg
            )
            RETURNING id INTO v_order_item_id;

            FOR v_cust IN
                SELECT fv.name AS variant_name, fvo.name AS option_name, fvo.extra_price AS db_extra_price
                FROM cart_item_customizations cic
                JOIN food_variants fv ON fv.id = cic.variant_id
                JOIN food_variant_options fvo ON fvo.id = cic.option_id
                WHERE cic.cart_item_id = v_line.cart_item_id
                  AND fv.food_item_id = v_line.food_item_id
                  AND fvo.variant_id = fv.id
            LOOP
                v_item_subtotal := v_item_subtotal + v_cust.db_extra_price;
                INSERT INTO order_item_customizations (order_item_id, variant_name, option_name, extra_price)
                VALUES (v_order_item_id, v_cust.variant_name, v_cust.option_name, v_cust.db_extra_price);
            END LOOP;

            UPDATE order_items
            SET unit_price = v_item_subtotal, total_price = v_item_subtotal * v_line.quantity
            WHERE id = v_order_item_id;

            v_order_subtotal := v_order_subtotal + (v_item_subtotal * v_line.quantity);
            v_order_prep := GREATEST(v_order_prep, COALESCE(v_line.prep_time_minutes, 5));
        END LOOP;

        UPDATE orders
        SET subtotal = v_order_subtotal, estimated_prep_minutes = v_order_prep
        WHERE id = v_order_id;

        UPDATE pickup_slots
        SET booked_count = booked_count + 1,
            status = CASE
                WHEN booked_count + 1 >= capacity THEN 'FULL'::pickup_slot_status
                WHEN booked_count + 1 >= capacity * 0.8 THEN 'LIMITED'::pickup_slot_status
                ELSE 'AVAILABLE'::pickup_slot_status
            END
        WHERE id = v_slot.id;

        UPDATE pickup_slot_reservations
        SET status = 'CONFIRMED', checkout_group_id = v_group_id
        WHERE user_id = v_user_id AND pickup_slot_id = v_slot.id AND status = 'HELD';

        v_token_expires := GREATEST(
            NOW() + INTERVAL '2 hours',
            ((v_slot.slot_date + v_slot.end_time) AT TIME ZONE 'Asia/Kolkata') + INTERVAL '1 hour'
        );
        INSERT INTO pickup_tokens (order_id, token_value, expires_at)
        VALUES (v_order_id, encode(gen_random_bytes(32), 'hex'), v_token_expires);

        v_group_subtotal := v_group_subtotal + v_order_subtotal;

        IF p_payment_method = 'PAY_AT_COUNTER' THEN
            DELETE FROM cart_items WHERE cart_id = v_cart.id;
            DELETE FROM carts WHERE id = v_cart.id;
        END IF;
    END LOOP;

    -- Server-authoritative reward validation (non-stackable: validate rule exists, active, and subtotal qualifies)
    IF p_reward_rule_id IS NOT NULL AND EXISTS (
        SELECT 1 FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'cart_reward_rules'
    ) THEN
        SELECT * INTO v_reward
        FROM cart_reward_rules
        WHERE id = p_reward_rule_id
          AND is_active = true
          AND min_subtotal <= v_group_subtotal
          AND (valid_from IS NULL OR valid_from <= NOW())
          AND (valid_until IS NULL OR valid_until >= NOW())
          AND (outlet_id IS NULL OR EXISTS (
              SELECT 1 FROM orders WHERE checkout_group_id = v_group_id AND orders.outlet_id = cart_reward_rules.outlet_id
          ));

        IF FOUND THEN
            IF v_reward.discount_type = 'PERCENTAGE' THEN
                v_group_discount := ROUND(v_group_subtotal * (v_reward.discount_value / 100.0), 2);
                IF v_reward.max_discount IS NOT NULL THEN
                    v_group_discount := LEAST(v_group_discount, v_reward.max_discount);
                END IF;
            ELSE
                v_group_discount := LEAST(v_reward.discount_value, v_group_subtotal);
            END IF;
        END IF;
    END IF;

    -- Proportionally allocate discount across child orders, compute 5% GST, create per-order ledger + payment rows
    v_remaining_discount := v_group_discount;
    FOR v_order_rec IN
        SELECT o.id, o.order_number, o.vendor_id, o.outlet_id, COALESCE(outl.name, '') AS outlet_name, o.subtotal
        FROM orders o
        LEFT JOIN outlets outl ON outl.id = o.outlet_id
        WHERE o.checkout_group_id = v_group_id
        ORDER BY o.created_at ASC, o.id ASC
    LOOP
        v_idx := v_idx + 1;
        IF v_group_discount > 0 AND v_group_subtotal > 0 THEN
            IF v_idx = v_order_count THEN
                v_order_discount := LEAST(v_remaining_discount, v_order_rec.subtotal);
            ELSE
                v_order_discount := LEAST(ROUND(v_group_discount * (v_order_rec.subtotal / v_group_subtotal), 2), v_order_rec.subtotal);
                v_remaining_discount := GREATEST(0, v_remaining_discount - v_order_discount);
            END IF;
        ELSE
            v_order_discount := 0;
        END IF;

        v_order_tax := ROUND(GREATEST(0, v_order_rec.subtotal - v_order_discount) * 0.05, 2);
        v_order_total := GREATEST(0, v_order_rec.subtotal - v_order_discount) + v_order_tax;

        UPDATE orders
        SET discount_amount = v_order_discount,
            tax = v_order_tax,
            total = v_order_total,
            vendor_payable_amount = v_order_total
        WHERE id = v_order_rec.id;

        INSERT INTO payments (order_id, checkout_group_id, amount, currency, status)
        VALUES (v_order_rec.id, v_group_id, v_order_total, 'INR', 'PENDING');

        INSERT INTO vendor_settlement_ledger (
            checkout_group_id, order_id, vendor_id, outlet_id,
            gross_subtotal, allocated_discount, tax_amount, platform_fee, net_vendor_payable, status
        ) VALUES (
            v_group_id, v_order_rec.id, v_order_rec.vendor_id, v_order_rec.outlet_id,
            v_order_rec.subtotal, v_order_discount, v_order_tax, 0, v_order_total, 'PENDING'
        );

        v_group_tax := v_group_tax + v_order_tax;
        v_group_total := v_group_total + v_order_total;

        v_orders_json := v_orders_json || jsonb_build_object(
            'order_id', v_order_rec.id,
            'order_number', v_order_rec.order_number,
            'outlet_id', v_order_rec.outlet_id,
            'outlet_name', v_order_rec.outlet_name,
            'total', v_order_total
        );
    END LOOP;

    UPDATE checkout_groups
    SET subtotal = v_group_subtotal,
        discount_amount = v_group_discount,
        tax = v_group_tax,
        total = v_group_total,
        status = compute_checkout_group_status(v_group_id),
        updated_at = NOW()
    WHERE id = v_group_id;

    RETURN jsonb_build_object(
        'checkout_group_id', v_group_id,
        'group_number', v_group_number,
        'subtotal', v_group_subtotal,
        'discount_amount', v_group_discount,
        'tax', v_group_tax,
        'total', v_group_total,
        'orders', v_orders_json
    );
END;
$$;

REVOKE ALL ON FUNCTION place_orders_batch_v2(JSONB, TEXT, TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION place_orders_batch_v2(JSONB, TEXT, TEXT, UUID) TO authenticated;

-- ---------------------------------------------------------------------------
-- 7. Locked-Down Group & Single Payment Verification + Child Cancellation
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION mark_payment_verified(
    p_order_id UUID,
    p_razorpay_payment_id TEXT,
    p_razorpay_signature TEXT,
    p_status TEXT
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID;
    v_outlet_id UUID;
    v_current payment_status;
BEGIN
    SELECT user_id, outlet_id, payment_status
    INTO v_user_id, v_outlet_id, v_current
    FROM orders
    WHERE id = p_order_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order not found.';
    END IF;
    IF p_status NOT IN ('PAID', 'CAPTURED', 'FAILED') THEN
        RAISE EXCEPTION 'Invalid target payment status.';
    END IF;
    IF v_current IN ('PAID', 'CAPTURED') AND p_status IN ('PAID', 'CAPTURED') THEN
        RETURN; -- Idempotent replay
    END IF;

    UPDATE payments
    SET razorpay_payment_id = COALESCE(p_razorpay_payment_id, razorpay_payment_id),
        razorpay_signature = COALESCE(p_razorpay_signature, razorpay_signature),
        status = p_status::payment_status,
        updated_at = NOW()
    WHERE order_id = p_order_id;

    UPDATE orders
    SET payment_status = p_status::payment_status,
        updated_at = NOW()
    WHERE id = p_order_id;

    IF p_status IN ('PAID', 'CAPTURED') THEN
        UPDATE vendor_settlement_ledger
        SET status = 'ALLOCATED', updated_at = NOW()
        WHERE order_id = p_order_id AND status = 'PENDING';

        -- Clear ONLY this order's outlet cart, never sibling outlet carts!
        DELETE FROM carts WHERE user_id = v_user_id AND outlet_id = v_outlet_id;
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION mark_payment_verified(UUID, TEXT, TEXT, TEXT) FROM PUBLIC, authenticated, anon;
GRANT EXECUTE ON FUNCTION mark_payment_verified(UUID, TEXT, TEXT, TEXT) TO service_role;

CREATE OR REPLACE FUNCTION mark_group_payment_verified(
    p_checkout_group_id UUID,
    p_razorpay_payment_id TEXT,
    p_razorpay_signature TEXT,
    p_status TEXT
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_group RECORD;
BEGIN
    SELECT * INTO v_group
    FROM checkout_groups
    WHERE id = p_checkout_group_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Checkout group not found.';
    END IF;
    IF p_status NOT IN ('PAID', 'CAPTURED', 'FAILED') THEN
        RAISE EXCEPTION 'Invalid payment status.';
    END IF;
    IF v_group.payment_status IN ('PAID', 'CAPTURED') AND p_status IN ('PAID', 'CAPTURED') THEN
        RETURN; -- Idempotent replay
    END IF;

    UPDATE checkout_groups
    SET razorpay_payment_id = COALESCE(p_razorpay_payment_id, razorpay_payment_id),
        razorpay_signature = COALESCE(p_razorpay_signature, razorpay_signature),
        payment_status = p_status::payment_status,
        updated_at = NOW()
    WHERE id = p_checkout_group_id;

    UPDATE payments
    SET razorpay_payment_id = COALESCE(p_razorpay_payment_id, razorpay_payment_id),
        razorpay_signature = COALESCE(p_razorpay_signature, razorpay_signature),
        status = p_status::payment_status,
        updated_at = NOW()
    WHERE checkout_group_id = p_checkout_group_id;

    UPDATE orders
    SET payment_status = p_status::payment_status,
        updated_at = NOW()
    WHERE checkout_group_id = p_checkout_group_id;

    IF p_status IN ('PAID', 'CAPTURED') THEN
        UPDATE vendor_settlement_ledger
        SET status = 'ALLOCATED', updated_at = NOW()
        WHERE checkout_group_id = p_checkout_group_id AND status = 'PENDING';

        UPDATE checkout_groups
        SET status = compute_checkout_group_status(p_checkout_group_id),
            updated_at = NOW()
        WHERE id = p_checkout_group_id;

        -- Delete only the outlet carts belonging to this checkout group.
        DELETE FROM carts c
        USING orders o
        WHERE o.checkout_group_id = p_checkout_group_id
          AND c.user_id = v_group.user_id
          AND c.outlet_id = o.outlet_id;
    END IF;
END;
$$;

REVOKE ALL ON FUNCTION mark_group_payment_verified(UUID, TEXT, TEXT, TEXT) FROM PUBLIC, authenticated, anon;
GRANT EXECUTE ON FUNCTION mark_group_payment_verified(UUID, TEXT, TEXT, TEXT) TO service_role;

-- Independent child order cancellation (works for both single and multi-outlet orders)
CREATE OR REPLACE FUNCTION cancel_child_order(
    p_order_id UUID,
    p_reason TEXT DEFAULT 'Cancelled by user'
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_uid UUID := auth.uid();
    v_role TEXT := COALESCE(get_user_role()::text, '');
    v_order RECORD;
    v_payment RECORD;
    v_refund_id UUID;
BEGIN
    IF v_uid IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    SELECT * INTO v_order FROM orders WHERE id = p_order_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Order not found.';
    END IF;

    IF v_role <> 'ADMIN' THEN
        IF v_order.user_id = v_uid THEN
            IF v_order.status NOT IN ('CREATED', 'PLACED') THEN
                RAISE EXCEPTION 'Order cannot be cancelled after kitchen acceptance.';
            END IF;
        ELSIF v_order.vendor_id = v_uid THEN
            IF v_order.status NOT IN ('PLACED', 'ACCEPTED', 'PREPARING', 'READY') THEN
                RAISE EXCEPTION 'Order cannot be cancelled in status %.', v_order.status;
            END IF;
        ELSE
            RAISE EXCEPTION 'Unauthorized.';
        END IF;
    ELSE
        IF v_order.status IN ('PICKED_UP', 'CANCELLED', 'REJECTED', 'REFUNDED') THEN
            RAISE EXCEPTION 'Order already finalized (%).', v_order.status;
        END IF;
    END IF;

    UPDATE orders
    SET status = CASE WHEN v_order.vendor_id = v_uid AND v_order.status = 'PLACED' THEN 'REJECTED'::order_status ELSE 'CANCELLED'::order_status END,
        cancellation_reason = NULLIF(trim(COALESCE(p_reason, '')), ''),
        cancelled_at = NOW(),
        updated_at = NOW()
    WHERE id = p_order_id;

    UPDATE vendor_settlement_ledger
    SET status = 'REVERSED', updated_at = NOW()
    WHERE order_id = p_order_id;

    IF v_order.payment_method = 'ONLINE' AND v_order.payment_status IN ('PAID', 'CAPTURED') THEN
        SELECT * INTO v_payment FROM payments WHERE order_id = p_order_id;
        INSERT INTO refunds (
            checkout_group_id, order_id, payment_id, razorpay_payment_id,
            idempotency_key, amount, currency, status, reason, initiated_by
        ) VALUES (
            v_order.checkout_group_id,
            v_order.id,
            v_payment.id,
            v_payment.razorpay_payment_id,
            'refund:' || v_order.id::text,
            v_order.total,
            'INR',
            'PENDING',
            NULLIF(trim(COALESCE(p_reason, '')), ''),
            v_uid
        )
        ON CONFLICT (idempotency_key) DO UPDATE SET order_id = EXCLUDED.order_id
        RETURNING id INTO v_refund_id;
    END IF;

    RETURN jsonb_build_object(
        'order_id', p_order_id,
        'refund_id', v_refund_id,
        'refund_required', (v_refund_id IS NOT NULL)
    );
END;
$$;

REVOKE ALL ON FUNCTION cancel_child_order(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION cancel_child_order(UUID, TEXT) TO authenticated;

-- ---------------------------------------------------------------------------
-- 8. RLS Completeness Fixes
-- ---------------------------------------------------------------------------
DROP POLICY IF EXISTS pickup_tokens_owner_select ON pickup_tokens;
CREATE POLICY pickup_tokens_owner_select ON pickup_tokens
    FOR SELECT USING (
        EXISTS (
            SELECT 1 FROM orders
            WHERE orders.id = pickup_tokens.order_id
              AND orders.user_id = auth.uid()
        )
    );

DROP POLICY IF EXISTS order_item_customizations_admin_all ON order_item_customizations;
CREATE POLICY order_item_customizations_admin_all ON order_item_customizations
    FOR ALL USING (is_admin());

DROP POLICY IF EXISTS "Vendors manage their outlet's orders" ON orders;
CREATE POLICY "Vendors manage their outlet's orders" ON orders
    FOR ALL USING (
        (auth.uid() = vendor_id)
        AND (
            payment_method = 'PAY_AT_COUNTER'
            OR payment_status IN ('PAID', 'CAPTURED', 'REFUNDED')
            OR status IN ('REJECTED', 'CANCELLED')
        )
    );
