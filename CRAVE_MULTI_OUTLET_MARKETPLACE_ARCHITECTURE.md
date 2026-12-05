# Crave Multi-Outlet Marketplace & Unified Checkout Architecture

## 1. Architecture Overview

Crave supports **multi-outlet campus ordering** where students mix dishes across independent campus stalls in one unified cart, select independent pickup windows per outlet, pay **once** via Razorpay against a parent `checkout_groups` record, and receive independent child `orders` tracked concurrently with individual QR pickup tokens.

All monetary totals, tax calculations, reward tier discounts (`cart_reward_rules`), slot reservations, and Razorpay verification remain **strictly server-authoritative**.

---

## 2. Entity-Relationship Diagram

```mermaid
erDiagram
    PROFILES ||--o{ CARTS : "owns 1 cart per outlet"
    OUTLETS ||--o{ CARTS : "partitioned by"
    CARTS ||--o{ CART_ITEMS : "contains"
    OUTLETS ||--o{ PICKUP_SLOTS : "publishes"
    OUTLETS ||--o{ FOOD_ITEMS : "serves"
    PROFILES ||--o{ CHECKOUT_GROUPS : "initiates"
    CART_REWARD_RULES ||--o{ CHECKOUT_GROUPS : "discount applied"
    CHECKOUT_GROUPS ||--o{ ORDERS : "parents"
    ORDERS ||--o{ ORDER_ITEMS : "contains"
    ORDERS ||--o| PICKUP_TOKENS : "verifies pickup"
    ORDERS ||--o{ ORDER_STATUS_HISTORY : "audits transitions"
    ORDERS ||--o| PAYMENTS : "child payment record"
    ORDERS ||--o{ REFUNDS : "partial or full refunds"
    ORDERS ||--o| VENDOR_SETTLEMENT_LEDGER : "allocates vendor payout"
    PICKUP_SLOTS ||--o{ PICKUP_SLOT_RESERVATIONS : "holds capacity"
    PROFILES ||--o{ CART_ANALYTICS_EVENTS : "emits funnel events"

    CHECKOUT_GROUPS {
        uuid id PK
        uuid user_id FK
        text client_session_id
        text group_number
        numeric subtotal
        numeric discount_amount
        numeric tax
        numeric platform_fee
        numeric total
        payment_status payment_status
        payment_method payment_method
        text razorpay_order_id
        text status
    }

    PICKUP_SLOT_RESERVATIONS {
        uuid id PK
        uuid user_id FK
        uuid outlet_id FK
        uuid pickup_slot_id FK
        uuid checkout_group_id FK
        text status
        timestamptz expires_at
    }

    REFUNDS {
        uuid id PK
        uuid checkout_group_id FK
        uuid order_id FK
        text razorpay_payment_id
        text razorpay_refund_id
        text idempotency_key
        numeric amount
        text status
    }

    VENDOR_SETTLEMENT_LEDGER {
        uuid id PK
        uuid checkout_group_id FK
        uuid order_id FK
        uuid vendor_id FK
        uuid outlet_id FK
        numeric gross_subtotal
        numeric allocated_discount
        numeric net_vendor_payable
        text status
        text razorpay_transfer_id
    }

    CART_REWARD_RULES {
        uuid id PK
        text code
        text title
        numeric min_subtotal
        text discount_type
        numeric discount_value
        boolean is_active
    }
```

---

## 3. Unified Checkout, Slot Locking & Verification Sequence

```mermaid
sequenceDiagram
    actor Student
    participant iOS as iOS CheckoutViewModel
    participant DB as Supabase PostgreSQL
    participant Edge as Edge Functions
    participant RZP as Razorpay API

    Student->>iOS: Select independent pickup slots & tap Place Order
    iOS->>DB: pushToBackend() syncs 1 carts row per outlet
    iOS->>DB: reserve_pickup_slots(p_selections, p_hold_minutes: 5)
    Note over DB: Locks pickup_slots FOR UPDATE ASC UUID;<br/>verifies open outlets & capacity + active HELD holds
    iOS->>DB: place_orders_batch_v2(p_items, payment_method, client_session_id, reward_rule_id)
    Note over DB: Idempotent by (user_id, client_session_id);<br/>creates 1 checkout_groups + N child orders + settlement ledger rows
    iOS->>Edge: create-razorpay-order({ checkout_group_id })
    Edge->>RZP: POST /v1/orders (consolidated group.total)
    RZP-->>iOS: razorpay_order_id + key_id
    iOS->>RZP: Open single Razorpay Checkout Sheet
    RZP-->>iOS: payment_id, order_id, signature
    iOS->>Edge: verify-razorpay-payment({ checkout_group_id, ... })
    Edge->>DB: mark_group_payment_verified (service_role)
    Note over DB: Marks group + all children PAID, generates per-child pickup tokens,<br/>clears ONLY paid outlet carts
    DB-->>iOS: Success -> Parent receipt + independent child QR tickets
```

### Key Failure & Recovery Invariants
- **Slot contention:** `reserve_pickup_slots` rejects expired, closed-outlet, or over-capacity slots *before* creating `checkout_groups`, keeping cart contents untouched.
- **Cancelled / Failed Sheet:** Child orders remain in `PENDING` payment and the student's multi-outlet local & remote cart is **never cleared** until verified server payment capture.
- **Verify-Stage Network Timeout:** `CheckoutViewModel` retains `pendingGroupVerification` so `retryVerification()` re-verifies the exact same `checkout_group_id` without cancelling a potentially captured payment.
- **Webhook Replay Resilience:** `razorpay-webhook` records `X-Razorpay-Event-ID` in `razorpay_webhook_events` (primary-key deduplicated against HTTP/23505 duplicates) and handles both `payment.captured`/`payment.failed` and `refund.*` reconciliation.

---

## 4. Parent-Child Status Lifecycle & Partial Cancellations

`compute_checkout_group_status(p_group_id)` and Swift's `CheckoutGroupStatus.aggregate(from:)` compute monotonic parent status:
- **Never** transitions to `COMPLETED` while any child order remains uncollected (`PLACED`, `ACCEPTED`, `PREPARING`, `READY`) or terminated.
- Reflects mixed progress accurately: `PARTIALLY_ACCEPTED`, `PARTIALLY_READY`, `READY_FOR_PICKUP`, `PARTIALLY_COLLECTED`, `PARTIALLY_FULFILLED`.
- **Independent Child Cancellation & Refunds:** `cancel_child_order(p_order_id, p_reason)` cancels/rejects a single stall's ticket, flips its `vendor_settlement_ledger.status` to `'REVERSED'`, and for online-paid orders queues an idempotent row in `refunds` (`idempotency_key = 'refund:' || order_id`), executed against Razorpay via the authenticated `initiate-refund` Edge Function (`X-Razorpay-Idempotency-Key`). Other vendors' child tickets continue unaffected.

---

## 5. Vendor Settlement Ledger & Razorpay Route Compliance

Every child order in `place_orders_batch_v2` inserts a row in `vendor_settlement_ledger` recording `gross_subtotal`, proportionally `allocated_discount`, `tax_amount`, `platform_fee`, and `net_vendor_payable`:
- Vendors remain blind to sibling outlets' carts, items, and subtotals (seeing only a subtle `MULTI-STALL` indicator on their own order).
- `razorpay_transfer_id` accommodates future automated **Razorpay Route** linked-account split payouts (`POST /v1/payments/{id}/transfers`) while preserving auditable marketplace GST/platform accounting today.

---

## 6. Row-Level Security (RLS) Policy Matrix

| Table | Student (`authenticated`) | Vendor (`authenticated`) | Admin (`is_admin()`) | `service_role` |
|---|---|---|---|---|
| `carts` (`UNIQUE(user_id, outlet_id)`) | `ALL` where `auth.uid() = user_id` | No access | Read via RPC/admin | Full |
| `checkout_groups` | `SELECT` own groups | No cross-vendor visibility | Full read | Full |
| `pickup_slot_reservations` | `SELECT` own holds; `reserve_pickup_slots` RPC | Slot capacity enforced server-side | Read all | Full |
| `orders` | `SELECT` own; `cancel_child_order` RPC while `CREATED`/`PLACED` | `SELECT` / transition own outlet (`PAID`/`CAPTURED`/counter) | Full | Full |
| `pickup_tokens` | `SELECT` own order tokens (`pickup_tokens_owner_select`) | Scan/verify own outlet tokens | Full | Full |
| `refunds` & `vendor_settlement_ledger` | `refunds` read own orders only | `vendor_settlement_ledger` read own `vendor_id` | Read/Audit | Full |
| `razorpay_webhook_events` | Blocked | Blocked | Blocked | Full |
| `cart_reward_rules` / `cart_recommendation_rules` | `SELECT` active rules | `SELECT` active rules | `ALL` | Full |
| `cart_analytics_events` | `INSERT` own events via `log_cart_event` | Aggregated metrics blocked | Full KPI read (`get_cart_conversion_metrics`) | Full |

---

## 7. Deployment & Rollback Guide

> **Deployment Status:** Migrations `020` and `021` and updated Edge Functions are authored in this repository and **pending deployment** to the live Supabase project (`001`–`012` currently live per workspace baseline). The iOS app includes graceful pre-`020`/`021` fallback handling for single-outlet checkout, catalog-based recommendations, and table reads, while batch multi-outlet checkout explicitly requires migration `020` live on Supabase.

### Deployment Commands
```bash
# 1. Apply migrations 020 & 021 (with DB backup beforehand)
supabase db push

# 2. Deploy updated & new Edge Functions
supabase functions deploy create-razorpay-order
supabase functions deploy verify-razorpay-payment
supabase functions deploy razorpay-webhook
supabase functions deploy initiate-refund
```

### Non-Destructive Rollback (Migrations 020 & 021)
```sql
DROP TRIGGER IF EXISTS trg_sync_checkout_group_status ON orders;
DROP TRIGGER IF EXISTS trg_record_order_status_history ON orders;
DROP FUNCTION IF EXISTS cancel_child_order(UUID, TEXT);
DROP FUNCTION IF EXISTS mark_group_payment_verified(UUID, TEXT, TEXT, TEXT);
DROP FUNCTION IF EXISTS place_orders_batch_v2(JSONB, TEXT, TEXT, UUID);
DROP FUNCTION IF EXISTS compute_checkout_group_status(UUID);
DROP FUNCTION IF EXISTS release_expired_slot_reservations();
DROP FUNCTION IF EXISTS reserve_pickup_slots(JSONB, INTEGER);
DROP FUNCTION IF EXISTS get_cart_conversion_metrics(INTEGER);
DROP FUNCTION IF EXISTS log_cart_event(TEXT, UUID, UUID, UUID, TEXT, BOOLEAN, TEXT, NUMERIC);
DROP FUNCTION IF EXISTS get_active_cart_rewards(NUMERIC, UUID[]);
DROP FUNCTION IF EXISTS get_cart_recommendations(UUID[], UUID[], INTEGER);
```

---

## 8. Verification Results

- **Simulator Build & Unit Tests (`[SIMULATOR]` — iPhone 17 Pro Max, `id=1424E5A9-D8FC-4217-8029-3818E6049FF5`):**
  - `xcodebuild build-for-testing`: `** TEST BUILD SUCCEEDED **` with **0 errors** and **0 Swift compiler warnings** in `Crave_IOS` and `Crave_IOSTests`.
  - `xcodebuild test-without-building -only-testing:Crave_IOSTests`: `** TEST EXECUTE SUCCEEDED **` — **232 / 232 tests passed** (`0 failures`, `0 skipped`), including:
    - `MultiOutletMarketplaceTests`: **10 / 10 passed**
    - `SingleOutletCartTests`: **8 / 8 passed**
    - `CheckoutViewModelTests`: **15 / 15 passed**
    - `CartSyncDecisionTests`: **7 / 7 passed**
- **Real Device & Live Backend Validation:** **Not run in this session** — requires applying migrations `020` and `021`, deploying the 4 Supabase Edge Functions (`create-razorpay-order`, `verify-razorpay-payment`, `razorpay-webhook`, `initiate-refund`), and exercising the live Razorpay Checkout UI on a device.
