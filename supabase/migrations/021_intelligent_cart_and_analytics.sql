-- =============================================================================
-- 021_intelligent_cart_and_analytics.sql
--
-- Intelligent Cart & Conversion Engine:
--   1. `cart_reward_rules`: Server-authoritative progressive cart incentives
--   2. `cart_recommendation_rules`: Configurable pairing rules fallback
--   3. `cart_analytics_events`: 11-event conversion & recommendation attribution log
--   4. RPCs:
--      - `get_cart_recommendations(p_food_item_ids, p_outlet_ids, p_limit)`
--      - `get_active_cart_rewards(p_subtotal, p_outlet_ids)`
--      - `log_cart_event(...)`
--      - `get_cart_conversion_metrics(p_days)` (admin-only KPIs)
--
-- ROLLBACK:
--   DROP FUNCTION IF EXISTS get_cart_conversion_metrics(INTEGER);
--   DROP FUNCTION IF EXISTS log_cart_event(TEXT, UUID, UUID, UUID, TEXT, BOOLEAN, TEXT, NUMERIC);
--   DROP FUNCTION IF EXISTS get_active_cart_rewards(NUMERIC, UUID[]);
--   DROP FUNCTION IF EXISTS get_cart_recommendations(UUID[], UUID[], INTEGER);
--   DROP TABLE IF EXISTS cart_analytics_events;
--   DROP TABLE IF EXISTS cart_recommendation_rules;
--   DROP TABLE IF EXISTS cart_reward_rules;
-- =============================================================================

-- ---------------------------------------------------------------------------
-- 1. Progressive Reward Rules (server-configurable, non-stackable)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS cart_reward_rules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code TEXT NOT NULL UNIQUE,
    title TEXT NOT NULL,
    subtitle TEXT NOT NULL DEFAULT '',
    min_subtotal NUMERIC(10, 2) NOT NULL CHECK (min_subtotal > 0),
    discount_type TEXT NOT NULL CHECK (discount_type IN ('FIXED_AMOUNT', 'PERCENTAGE')),
    discount_value NUMERIC(10, 2) NOT NULL CHECK (discount_value > 0),
    max_discount NUMERIC(10, 2) NULL,
    outlet_id UUID NULL REFERENCES outlets(id) ON DELETE CASCADE,
    priority INTEGER NOT NULL DEFAULT 1,
    is_active BOOLEAN NOT NULL DEFAULT true,
    valid_from TIMESTAMPTZ NULL,
    valid_until TIMESTAMPTZ NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_cart_reward_rules_active
    ON cart_reward_rules(is_active, min_subtotal ASC);

ALTER TABLE cart_reward_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS cart_reward_rules_public_select ON cart_reward_rules;
CREATE POLICY cart_reward_rules_public_select ON cart_reward_rules
    FOR SELECT USING (is_active = true OR is_admin());

DROP POLICY IF EXISTS cart_reward_rules_admin_all ON cart_reward_rules;
CREATE POLICY cart_reward_rules_admin_all ON cart_reward_rules
    FOR ALL USING (is_admin());

INSERT INTO cart_reward_rules (code, title, subtitle, min_subtotal, discount_type, discount_value, priority, is_active)
VALUES
    ('CAMPUS20', '₹20 off Campus Combo', 'Unlock ₹20 off when your market tray reaches ₹249', 249.00, 'FIXED_AMOUNT', 20.00, 1, true),
    ('SQUAD45', '₹45 off Squad Feast', 'Unlock ₹45 off when your market tray reaches ₹449', 449.00, 'FIXED_AMOUNT', 45.00, 2, true)
ON CONFLICT (code) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 2. Contextual Recommendation Rules
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS cart_recommendation_rules (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    source_category TEXT NOT NULL,
    target_category TEXT NOT NULL,
    reason_label TEXT NOT NULL,
    weight INTEGER NOT NULL DEFAULT 10,
    allow_cross_outlet BOOLEAN NOT NULL DEFAULT true,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (source_category, target_category)
);

ALTER TABLE cart_recommendation_rules ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS cart_rec_rules_select ON cart_recommendation_rules;
CREATE POLICY cart_rec_rules_select ON cart_recommendation_rules
    FOR SELECT USING (is_active = true OR is_admin());

DROP POLICY IF EXISTS cart_rec_rules_admin_all ON cart_recommendation_rules;
CREATE POLICY cart_rec_rules_admin_all ON cart_recommendation_rules
    FOR ALL USING (is_admin());

INSERT INTO cart_recommendation_rules (source_category, target_category, reason_label, weight, allow_cross_outlet)
VALUES
    ('biryani', 'fresh juice', 'Cooling sip with biryani', 30, true),
    ('biryani', 'beverages', 'Pairs great with spice', 28, true),
    ('biryani', 'cold coffee', 'Cool down your meal', 25, true),
    ('biryani', 'starters', 'Complete your feast', 24, true),
    ('burger', 'fries', 'Classic side crispiness', 35, true),
    ('burger', 'cold coffee', 'Sip alongside your burger', 30, true),
    ('pizza', 'garlic bread', 'Freshly baked side', 35, true),
    ('pizza', 'beverages', 'Wash down every slice', 28, true),
    ('rolls', 'cold coffee', 'Campus combo favourite', 30, true),
    ('chicken roll', 'cold coffee', 'Popular roll pairing', 32, true),
    ('chicken roll', 'momos', 'Add hot steamed bites', 26, true),
    ('sandwich', 'cold coffee', 'Snack & sip pairing', 32, true),
    ('signature dosa', 'beverages', 'Light sip with crispy dosa', 28, true),
    ('beverages', 'rolls', 'Grab a quick bite', 26, true),
    ('cold coffee', 'momos', 'Hot bites with iced brew', 28, true)
ON CONFLICT (source_category, target_category) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 3. Cart Conversion & Recommendation Attribution Analytics
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS cart_analytics_events (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NULL REFERENCES auth.users(id) ON DELETE SET NULL,
    event_type TEXT NOT NULL CHECK (event_type IN (
        'product_added_to_cart',
        'product_removed_from_cart',
        'recommendation_impression',
        'recommendation_clicked',
        'recommendation_added',
        'bundle_viewed',
        'bundle_purchased',
        'reward_progress_viewed',
        'checkout_started',
        'checkout_completed',
        'checkout_abandoned'
    )),
    food_item_id UUID NULL REFERENCES food_items(id) ON DELETE SET NULL,
    outlet_id UUID NULL REFERENCES outlets(id) ON DELETE SET NULL,
    checkout_group_id UUID NULL REFERENCES checkout_groups(id) ON DELETE SET NULL,
    recommendation_strategy TEXT NULL CHECK (recommendation_strategy IS NULL OR char_length(recommendation_strategy) <= 40),
    is_cross_outlet BOOLEAN NOT NULL DEFAULT false,
    source_surface TEXT NULL CHECK (source_surface IS NULL OR char_length(source_surface) <= 40),
    cart_value NUMERIC(10, 2) NULL CHECK (cart_value IS NULL OR cart_value >= 0),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_cart_analytics_type_created
    ON cart_analytics_events(event_type, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_cart_analytics_user
    ON cart_analytics_events(user_id, created_at DESC);

ALTER TABLE cart_analytics_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS cart_analytics_user_insert ON cart_analytics_events;
CREATE POLICY cart_analytics_user_insert ON cart_analytics_events
    FOR INSERT WITH CHECK (auth.uid() IS NOT NULL AND (user_id IS NULL OR user_id = auth.uid()));

DROP POLICY IF EXISTS cart_analytics_admin_select ON cart_analytics_events;
CREATE POLICY cart_analytics_admin_select ON cart_analytics_events
    FOR SELECT USING (is_admin());

-- ---------------------------------------------------------------------------
-- 4. RPCs: Co-occurrence + Rule Recommendations, Active Rewards, Metrics
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION get_cart_recommendations(
    p_food_item_ids UUID[],
    p_outlet_ids UUID[],
    p_limit INTEGER DEFAULT 10
) RETURNS TABLE (
    food_item_id UUID,
    outlet_id UUID,
    outlet_name TEXT,
    name TEXT,
    category TEXT,
    price NUMERIC,
    image_url TEXT,
    is_veg BOOLEAN,
    prep_time_minutes INTEGER,
    rating NUMERIC,
    reason_label TEXT,
    strategy TEXT,
    is_cross_outlet BOOLEAN,
    score NUMERIC
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_cap INTEGER := LEAST(GREATEST(COALESCE(p_limit, 10), 1), 20);
BEGIN
    RETURN QUERY
    WITH cart_cats AS (
        SELECT DISTINCT lower(trim(COALESCE(c.name, ''))) AS cat_name
        FROM food_items fi
        JOIN categories c ON c.id = fi.category_id
        WHERE fi.id = ANY(COALESCE(p_food_item_ids, ARRAY[]::uuid[]))
    ),
    -- 1. Real historical order co-occurrence (minimum 3 co-orders; never fabricated)
    history_pairs AS (
        SELECT
            oi2.food_item_id,
            COUNT(*) AS pair_count
        FROM order_items oi1
        JOIN order_items oi2
          ON oi1.order_id = oi2.order_id
         AND oi1.food_item_id <> oi2.food_item_id
        WHERE oi1.food_item_id = ANY(COALESCE(p_food_item_ids, ARRAY[]::uuid[]))
          AND NOT (oi2.food_item_id = ANY(COALESCE(p_food_item_ids, ARRAY[]::uuid[])))
        GROUP BY oi2.food_item_id
        HAVING COUNT(*) >= 3
    ),
    -- 2. Rule-based pairing fallback & boost
    rule_matches AS (
        SELECT
            fi.id AS food_item_id,
            MAX(crr.reason_label) AS reason_label,
            MAX(crr.weight) AS rule_weight
        FROM food_items fi
        JOIN categories c ON c.id = fi.category_id
        JOIN cart_recommendation_rules crr
          ON crr.is_active = true
         AND (crr.allow_cross_outlet OR fi.outlet_id = ANY(COALESCE(p_outlet_ids, ARRAY[]::uuid[])))
         AND lower(trim(c.name)) LIKE '%' || lower(trim(crr.target_category)) || '%'
        JOIN cart_cats cc
          ON cc.cat_name LIKE '%' || lower(trim(crr.source_category)) || '%'
        WHERE NOT (fi.id = ANY(COALESCE(p_food_item_ids, ARRAY[]::uuid[])))
        GROUP BY fi.id
    ),
    candidates AS (
        SELECT
            fi.id AS food_item_id,
            o.id AS outlet_id,
            o.name AS outlet_name,
            fi.name,
            COALESCE(c.name, 'Snacks') AS category,
            fi.price::numeric AS price,
            fi.image_url,
            COALESCE(fi.is_veg, true) AS is_veg,
            fi.prep_time_minutes,
            COALESCE(fi.rating, 0)::numeric AS rating,
            COALESCE(
                rm.reason_label,
                CASE
                    WHEN hp.pair_count IS NOT NULL THEN 'Ordered together on campus'
                    WHEN fi.outlet_id = ANY(COALESCE(p_outlet_ids, ARRAY[]::uuid[])) THEN 'From this kitchen'
                    ELSE 'Popular campus add-on'
                END
            ) AS reason_label,
            CASE
                WHEN hp.pair_count IS NOT NULL THEN 'co_occurrence'
                WHEN rm.rule_weight IS NOT NULL THEN 'pairing_rule'
                ELSE 'popular_addon'
            END AS strategy,
            NOT (fi.outlet_id = ANY(COALESCE(p_outlet_ids, ARRAY[]::uuid[]))) AS is_cross_outlet,
            (
                COALESCE(hp.pair_count, 0) * 15
                + COALESCE(rm.rule_weight, 0)
                + CASE WHEN fi.outlet_id = ANY(COALESCE(p_outlet_ids, ARRAY[]::uuid[])) THEN 18 ELSE 4 END
                + CASE WHEN fi.is_popular THEN 8 ELSE 0 END
                + CASE WHEN fi.is_recommended THEN 5 ELSE 0 END
            )::numeric AS score
        FROM food_items fi
        JOIN outlets o ON o.id = fi.outlet_id
        LEFT JOIN categories c ON c.id = fi.category_id
        LEFT JOIN history_pairs hp ON hp.food_item_id = fi.id
        LEFT JOIN rule_matches rm ON rm.food_item_id = fi.id
        WHERE fi.is_available = true
          AND fi.deleted_at IS NULL
          AND o.is_active = true
          AND o.is_open = true
          AND o.deleted_at IS NULL
          AND NOT (fi.id = ANY(COALESCE(p_food_item_ids, ARRAY[]::uuid[])))
          AND (hp.pair_count IS NOT NULL OR rm.rule_weight IS NOT NULL OR fi.is_popular = true)
    )
    SELECT *
    FROM candidates
    ORDER BY score DESC, price ASC, name ASC
    LIMIT v_cap;
END;
$$;

REVOKE ALL ON FUNCTION get_cart_recommendations(UUID[], UUID[], INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION get_cart_recommendations(UUID[], UUID[], INTEGER) TO authenticated;

CREATE OR REPLACE FUNCTION get_active_cart_rewards(
    p_subtotal NUMERIC,
    p_outlet_ids UUID[] DEFAULT ARRAY[]::uuid[]
) RETURNS TABLE (
    id UUID,
    code TEXT,
    title TEXT,
    subtitle TEXT,
    min_subtotal NUMERIC,
    discount_type TEXT,
    discount_value NUMERIC,
    max_discount NUMERIC,
    outlet_id UUID,
    priority INTEGER,
    is_unlocked BOOLEAN,
    estimated_discount NUMERIC,
    amount_remaining NUMERIC
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT
        r.id,
        r.code,
        r.title,
        r.subtitle,
        r.min_subtotal,
        r.discount_type,
        r.discount_value,
        r.max_discount,
        r.outlet_id,
        r.priority,
        (COALESCE(p_subtotal, 0) >= r.min_subtotal) AS is_unlocked,
        CASE
            WHEN COALESCE(p_subtotal, 0) < r.min_subtotal THEN 0::numeric
            WHEN r.discount_type = 'PERCENTAGE' THEN LEAST(
                ROUND(p_subtotal * (r.discount_value / 100.0), 2),
                COALESCE(r.max_discount, ROUND(p_subtotal * (r.discount_value / 100.0), 2))
            )
            ELSE LEAST(r.discount_value, p_subtotal)
        END AS estimated_discount,
        GREATEST(0::numeric, r.min_subtotal - COALESCE(p_subtotal, 0)) AS amount_remaining
    FROM cart_reward_rules r
    WHERE r.is_active = true
      AND (r.valid_from IS NULL OR r.valid_from <= NOW())
      AND (r.valid_until IS NULL OR r.valid_until >= NOW())
      AND (r.outlet_id IS NULL OR r.outlet_id = ANY(COALESCE(p_outlet_ids, ARRAY[]::uuid[])))
    ORDER BY r.min_subtotal ASC, r.priority DESC;
$$;

REVOKE ALL ON FUNCTION get_active_cart_rewards(NUMERIC, UUID[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION get_active_cart_rewards(NUMERIC, UUID[]) TO authenticated;

CREATE OR REPLACE FUNCTION log_cart_event(
    p_event_type TEXT,
    p_food_item_id UUID DEFAULT NULL,
    p_outlet_id UUID DEFAULT NULL,
    p_checkout_group_id UUID DEFAULT NULL,
    p_recommendation_strategy TEXT DEFAULT NULL,
    p_is_cross_outlet BOOLEAN DEFAULT false,
    p_source_surface TEXT DEFAULT NULL,
    p_cart_value NUMERIC DEFAULT NULL
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF auth.uid() IS NULL THEN RETURN; END IF;
    INSERT INTO cart_analytics_events (
        user_id, event_type, food_item_id, outlet_id, checkout_group_id,
        recommendation_strategy, is_cross_outlet, source_surface, cart_value
    ) VALUES (
        auth.uid(), p_event_type, p_food_item_id, p_outlet_id, p_checkout_group_id,
        p_recommendation_strategy, COALESCE(p_is_cross_outlet, false), p_source_surface, p_cart_value
    );
END;
$$;

REVOKE ALL ON FUNCTION log_cart_event(TEXT, UUID, UUID, UUID, TEXT, BOOLEAN, TEXT, NUMERIC) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION log_cart_event(TEXT, UUID, UUID, UUID, TEXT, BOOLEAN, TEXT, NUMERIC) TO authenticated;

CREATE OR REPLACE FUNCTION get_cart_conversion_metrics(p_days INTEGER DEFAULT 30)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_since TIMESTAMPTZ := NOW() - make_interval(days => GREATEST(1, COALESCE(p_days, 30)));
    v_aov NUMERIC(10, 2);
    v_impressions BIGINT;
    v_rec_adds BIGINT;
    v_cross_adds BIGINT;
    v_bundle_views BIGINT;
    v_bundle_buys BIGINT;
    v_checkouts_started BIGINT;
    v_checkouts_completed BIGINT;
    v_orders_total BIGINT;
    v_orders_with_addon BIGINT;
BEGIN
    IF NOT is_admin() THEN
        RAISE EXCEPTION 'Admin access required.';
    END IF;

    SELECT COALESCE(AVG(total), 0)::numeric(10,2), COUNT(*)
    INTO v_aov, v_orders_total
    FROM orders
    WHERE created_at >= v_since AND status NOT IN ('CANCELLED', 'EXPIRED');

    SELECT
        COUNT(*) FILTER (WHERE event_type = 'recommendation_impression'),
        COUNT(*) FILTER (WHERE event_type = 'recommendation_added'),
        COUNT(*) FILTER (WHERE event_type = 'recommendation_added' AND is_cross_outlet = true),
        COUNT(*) FILTER (WHERE event_type = 'bundle_viewed'),
        COUNT(*) FILTER (WHERE event_type = 'bundle_purchased'),
        COUNT(*) FILTER (WHERE event_type = 'checkout_started'),
        COUNT(*) FILTER (WHERE event_type = 'checkout_completed')
    INTO v_impressions, v_rec_adds, v_cross_adds, v_bundle_views, v_bundle_buys, v_checkouts_started, v_checkouts_completed
    FROM cart_analytics_events
    WHERE created_at >= v_since;

    SELECT COUNT(DISTINCT order_id)
    INTO v_orders_with_addon
    FROM order_items oi
    JOIN orders o ON o.id = oi.order_id
    WHERE o.created_at >= v_since
      AND EXISTS (SELECT 1 FROM cart_analytics_events cae WHERE cae.user_id = o.user_id AND cae.event_type = 'recommendation_added' AND cae.food_item_id = oi.food_item_id);

    RETURN jsonb_build_object(
        'average_order_value', v_aov,
        'recommendation_conversion_rate', CASE WHEN v_impressions > 0 THEN ROUND(v_rec_adds::numeric / v_impressions, 4) ELSE 0 END,
        'addon_attachment_rate', CASE WHEN v_orders_total > 0 THEN ROUND(v_orders_with_addon::numeric / v_orders_total, 4) ELSE 0 END,
        'cart_abandonment_rate', CASE WHEN v_checkouts_started > 0 THEN ROUND(GREATEST(0, v_checkouts_started - v_checkouts_completed)::numeric / v_checkouts_started, 4) ELSE 0 END,
        'cross_outlet_attachment_rate', CASE WHEN v_rec_adds > 0 THEN ROUND(v_cross_adds::numeric / v_rec_adds, 4) ELSE 0 END,
        'bundle_conversion_rate', CASE WHEN v_bundle_views > 0 THEN ROUND(v_bundle_buys::numeric / v_bundle_views, 4) ELSE 0 END
    );
END;
$$;

REVOKE ALL ON FUNCTION get_cart_conversion_metrics(INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION get_cart_conversion_metrics(INTEGER) TO authenticated;
