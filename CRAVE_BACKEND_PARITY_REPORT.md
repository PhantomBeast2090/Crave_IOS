# CRAVE — BACKEND REVERSE-ENGINEERING & PARITY REPORT

**Audit Date:** 2026-12-02  
**Supabase Project Ref:** `btdmhveaqssuuhyoyanz` (`[VERIFIED-SOURCE]` via `Crave/supabase/.temp/project-ref` and `docs/ANDROID_AUDIT.md`)  
**Policy:** Read-only inspection. No secrets, JWTs, service-role keys, or Razorpay secrets are included. No database or backend changes were executed.

---

## 1. Evidence & Verification Legend

| Tag | Meaning |
|---|---|
| **`[VERIFIED-SOURCE]`** | Verified directly in Android SQL/TS/Kotlin or iOS SQL/Swift source files during this audit |
| **`[VERIFIED-LIVE]`** | Verified from the recorded read-only live probe log in `docs/ANDROID_AUDIT.md:209-227` (executed 2026-11-03 against `btdmhveaqssuuhyoyanz`) |
| **`[INFERRED]`** | Deduced from comparing migrations/client code across repos without direct live SQL catalog inspection |
| **`[INACCESSIBLE]`** | Live Supabase Dashboard secret values, Postgres `pg_catalog` runtime definitions, and Edge Function deployed secrets are not accessible from local repos |

---

## 2. Project & Environment Configuration

| Component | Android Configuration (`[VERIFIED-SOURCE]`) | iOS Configuration (`[VERIFIED-SOURCE]`) | Notes |
|---|---|---|---|
| **Supabase Project** | `btdmhveaqssuuhyoyanz` via `local.properties` / `BuildConfig` (`SupabaseModule.kt`) | `btdmhveaqssuuhyoyanz` via gitignored `Core/Config/Secrets.swift` (`AppConfig.swift`) | Both apps share the same live Supabase backend |
| **Razorpay Key Handling** | Public `key_id` returned dynamically from `create-razorpay-order` (`SupabasePaymentRepository.kt`) | Public `key_id` returned dynamically from `create-razorpay-order` (`SupabasePaymentRepository.swift`) | No client-hardcoded Razorpay secret; server holds secret in Edge Function env (`[INACCESSIBLE]`) |
| **Auth Session Storage** | Android Supabase-kt session + DataStore | Swift Supabase SDK (`2.55.2`) session + Keychain/UserDefaults (`AppConfig`) | Client-side tokens only |
| **Storage Buckets** | **None used** | **None used** | Zero `.storage` SDK calls in either codebase; `image_url` strings only |

---

## 3. Supabase Migration Divergence (`001`–`023` vs `001`–`016`)

### 3.1 Shared Core (`001`–`011`) `[VERIFIED-SOURCE]`
Both repositories share the core schema lineage (`001_initial_schema.sql` through `011_razorpay_fixes.sql`), covering 21 initial tables, RLS helpers, order state machine triggers, single-outlet cart trigger, inventory/slot restoration on cancel, `place_order`, `verify_pickup_token`, vendor RPCs, and Razorpay `payments` updates.

> **Important SQL Syntax Caveat (`[VERIFIED-SOURCE]` via `013_secure_mark_payment_verified_DRAFT.sql:102-105`):** Migrations `003`, `004`, `005`, `006`, `008`, `009`, `010`, and `011` in `Crave_IOS/supabase/migrations/` contain `.`-terminated statements (`END IF.`, `COMMIT.`, `$$.`) that require manual edit before psql execution; the live DB evolved interactively and via Android migrations.

### 3.2 Divergent Migrations (`012+`) `[VERIFIED-SOURCE]` & `[VERIFIED-LIVE]`

| Migration Area | Android Repo (`Crave/supabase/`) | iOS Repo (`Crave_IOS/supabase/migrations/`) | Live DB Status (`[VERIFIED-LIVE]` 2026-11-03 unless noted) |
|---|---|---|---|
| **Pre-order IST hours** | `012_preorder_logic.sql` | Not present | **Active `[INFERRED]`** (Android preorder logic relies on updated IST `is_open`) |
| **Vendor pending registration** | `013_vendor_registration.sql` (`PENDING_VENDOR` enum + self-INSERT RLS) | Missing (`007` only allows `STUDENT`, though Swift code handles `PENDING_VENDOR`) | **Live `[VERIFIED-SOURCE]`** (both Android & iOS sign-in/register use `PENDING_VENDOR`) |
| **Inventory auto-init** | `014_inventory_initialization.sql` (`1,000,000` untracked stock trigger/backfill) | Not present (`VendorRules.untrackedThreshold = 100_000` matches logic) | **Live `[VERIFIED-LIVE]`** (`inventory` table live) |
| **Dietary backfill** | `015_is_veg_backfill.sql` | `015_diet_backfill.sql` (explicit 1,397-row update; authored) | Data backfilled in live DB |
| **pgcrypto schema** | `016_fix_pgcrypto_schema.sql` | Not present | **Live `[INFERRED]`** (`place_order` / token generation relies on it) |
| **Management Analytics** | `017_admin_analytics.sql` + `019_analytics_trend.sql` (`get_management_analytics`) | Missing; `009` + `012_fix_admin_stats_users_to_profiles.sql` (`get_admin_stats`) | **`get_management_analytics` is LIVE; `get_admin_stats` is MISSING (404 / PGRST202)** |
| **Food Reviews v2** | `018_food_reviews.sql` (`reviews`, `review_replies`, RPCs) | Missing migration (Swift client uses new schema!) | **Live `[VERIFIED-LIVE]`** (`reviews`, `review_replies`, `get_food_reviews` live) |
| **Outlet Reviews** | `019_outlet_reviews.sql` (`outlet_reviews`, `outlet_review_replies`, RPCs) | Missing migration (Swift client uses new schema!) | **`outlet_reviews` & `get_outlet_reviews` LIVE; `get_outlet_review_for_order` flagged absent in `FEATURE_PARITY_MATRIX.md`** |
| **Support Tickets** | `023_support_tickets.sql` (`support_tickets`, `ticket_messages`) | Missing | **NOT DEPLOYED — returns 404 `[VERIFIED-LIVE]`** |
| **Category Outlets & Payment Guards** | Not present | `014_category_outlets_qr_payment_guards.sql` (`get_outlets_for_category`, `pickup_tokens_owner_select`) | **`get_outlets_for_category` returns 404 `[VERIFIED-LIVE]`** (iOS falls back cleanly) |
| **Multi-outlet Cart** | Rejected — single-outlet | `016_multi_outlet_checkout.sql` (`checkout_groups`, `place_orders_batch`) | **Retired / NOT used** (iOS reverted to single-outlet cart in `56e2f8c`) |
| **Payment Verification Lockdown** | `drafts_unapproved/DRAFT_payment_verification_lockdown.sql` | `013_secure_mark_payment_verified_DRAFT.sql` | **NOT APPLIED `[VERIFIED-SOURCE]` — Active P0 Security Gap** |
| **Unapproved Drafts (Android)** | `drafts_unapproved/`: `send-push`, `DRAFT_push_tokens.sql`, `DRAFT_outlet_suspension.sql`, `outlet_management_actions` | None | **`push_tokens` returns 404 `[VERIFIED-LIVE]`** |

---

## 4. Database Tables, Relationships & Client Usage

| Table (`[VERIFIED-SOURCE]`) | Core Purpose & Key Relationships | Android Access (`[VERIFIED-SOURCE]`) | iOS Access (`[VERIFIED-SOURCE]`) | Live Status |
|---|---|---|---|---|
| `profiles` | `id` (FK `auth.users`), `role` (`STUDENT`/`VENDOR`/`ADMIN`/`PENDING_VENDOR`), `name`, `email`, `phone`, `registration_number`, `is_active` | Student self-profile + `ManagementUsers`/`Vendors` | `SupabaseAuthService` (`SELECT`/`INSERT`/`UPDATE` own row) | Live |
| `outlets` | `id`, `vendor_id` (`profiles.id`), `name`, `description`, `building`, `floor`, `location_description`, `phone`, `operating_hours` JSONB, `is_open`, `is_active`, `deleted_at` | `SupabaseOutletRepository`, `VendorCatalog`, `ManagementOutlets` | `SupabaseOutletRepository`, `SupabaseVendorCatalogRepository` (`UPDATE` open/hours/phone/desc) | Live |
| `categories` | `id`, `name`, `image_url`, `sort_order` | `SupabaseFoodRepository`, `ManagementContent` | `SupabaseFoodRepository`, `SupabaseVendorCatalogRepository` | Live |
| `food_items` | `id`, `outlet_id` (`outlets`), `category`, `name`, `description`, `price`, `is_veg`, `is_available`, `is_popular`, `is_recommended`, `prep_time_minutes`, `image_url`, `ingredients`, `calories`, `tags`, `deleted_at` | `SupabaseFoodRepository`, `VendorCatalog`, `ManagementMenu` | `SupabaseFoodRepository`, `SupabaseVendorCatalogRepository` | Live |
| `food_variants` | `id`, `food_item_id` (`food_items`), `name`, `is_required`, `max_selections` | Nested embeds on food/cart queries | Nested embeds in `SupabaseFoodRepository`, `SupabaseCartRepository` | Live |
| `food_variant_options` | `id`, `variant_id` (`food_variants`), `name`, `extra_price`, `is_available` | Nested embeds | Nested embeds | Live |
| `inventory` | `id`, `food_item_id`, `quantity_available` (`≥100_000` untracked), `low_stock_threshold` | `SupabaseVendorCatalogRepository`, `ManagementInventory` | `SupabaseVendorCatalogRepository` (CAS `eq("quantity_available", expected)`) | **Live `[VERIFIED-LIVE]`** |
| `favorites` | `user_id`, `food_item_id` | `SupabaseFoodRepository` | `SupabaseFoodRepository` (`SELECT`/`UPSERT`/`DELETE`) | Live |
| `carts` | `id`, `user_id` (`UNIQUE(user_id)`), `outlet_id` | `SupabaseCartRepository` | `SupabaseCartRepository` (local SwiftData + bidirectional sync) | Live |
| `cart_items` | `id`, `cart_id`, `food_item_id`, `quantity` (trigger enforces single outlet) | `SupabaseCartRepository` | `SupabaseCartRepository` | Live |
| `cart_item_customizations` | `id`, `cart_item_id`, `variant_id`, `option_id` | `SupabaseCartRepository` | `SupabaseCartRepository` | Live |
| `pickup_slots` | `id`, `outlet_id`, `slot_date`, `start_time`, `end_time`, `capacity`, `booked_count`, `status` | `SupabaseOrderRepository`, `VendorCatalog`, `ManagementPickupSlot` | `SupabaseOrderRepository`, `SupabaseVendorCatalogRepository` (CRUD + CAS) | Live |
| `orders` | `id`, `order_number`, `user_id`, `outlet_id`, `vendor_id`, `pickup_slot_id`, `status` (10 states), `payment_status`, `payment_method`, `subtotal`, `tax`, `total`, `cancellation_reason`, timestamps | `SupabaseOrderRepository`, `ManagementOrders` | `SupabaseOrderRepository` (student + vendor queries, cancel update) | Live |
| `order_items` & `order_item_customizations` | `order_id`, `food_item_id`, `quantity`, unit/line prices, customizations | Nested in order queries; populated by `place_order` RPC | Nested in order queries | Live |
| `payments` | `id`, `order_id`, `razorpay_order_id`, `razorpay_payment_id`, `razorpay_signature`, `amount`, `status`, `gateway_provider` | Edge Functions + `ManagementPayments` | Edge Functions only (never queried directly by iOS) | Live |
| `pickup_tokens` | `id`, `order_id`, `token_value`, `expires_at` (2h), `is_used` | `SupabaseOrderRepository` (`SELECT`) | `SupabaseOrderRepository` (`getPickupToken`) | Live |
| `notifications` | `id`, `user_id`, `title`, `body`, `type` (8 enum values), `order_id`, `deep_link`, `is_read`, `created_at` | `SupabaseNotificationRepository` + Realtime + `ManagementNotifications` | `SupabaseNotificationRepository` + Realtime | Live |
| `reviews` & `review_replies` | New `018_food_reviews` schema (`order_item_id`, `food_item_id`, `user_id`, `rating`, `comment`, `is_visible` + vendor reply) | `SupabaseReviewRepository`, `ManagementReviews` | `SupabaseReviewRepository` | **Live `[VERIFIED-LIVE]`** |
| `outlet_reviews` & `outlet_review_replies` | `019_outlet_reviews` schema (`order_id`, `outlet_id`, `user_id`, `rating`, `comment`, `is_visible` + vendor reply) | `SupabaseReviewRepository`, `ManagementReviews` | `SupabaseReviewRepository` | **Live `[VERIFIED-LIVE]`** |
| `coupons`, `audit_logs` | Schema tables (`001`, `003`) | Unused / internal audit triggers | Never queried directly | `[INFERRED]` |
| `support_tickets`, `ticket_messages` | `023_support_tickets.sql` | `SupabaseSupportTicketRepository` | Not implemented | **404 — NOT DEPLOYED `[VERIFIED-LIVE]`** |
| `push_tokens`, `outlet_management_actions` | `drafts_unapproved/` | `SupabasePushTokenRepository`, `OutletOrderingControls` | Not implemented | **`push_tokens` 404 `[VERIFIED-LIVE]`** |

---

## 5. RPC Inventory & Exact Parameter Parity

| RPC Name | Wire Parameters (`[VERIFIED-SOURCE]`) | Android Usage | iOS Usage | Live Parity & Status |
|---|---|---|---|---|
| `search_food` | `p_query`, `p_outlet_id`, `p_category`, `p_is_veg`, `p_max_price`, `p_available_only` | Yes | `SupabaseFoodRepository.searchFood` | **Exact Parity (Live)** |
| `get_outlets_for_category` | `p_category_id` | No | `SupabaseFoodRepository.getOutletsForCategory` (fallback on error) | **404 on live DB `[VERIFIED-LIVE]`** |
| `place_order` | `p_cart_id`, `p_pickup_slot_id`, `p_payment_method` | Yes *(drops `special_instructions` at `:162`)* | `SupabaseOrderRepository.placeOrder` *(drops `specialInstructions`)* | **Shared Bug/Gap:** no `p_special_instructions` parameter on live RPC |
| `vendor_accept_order` | `p_order_id` | Yes | `SupabaseOrderRepository.acceptOrder` | **Exact Parity (Live)** |
| `vendor_reject_order` | `p_order_id`, `p_reason` | Yes | `SupabaseOrderRepository.rejectOrder` | **Exact Parity (Live)** |
| `vendor_start_preparing` | `p_order_id` | Yes | `SupabaseOrderRepository.startPreparing` | **Exact Parity (Live)** |
| `vendor_mark_ready` | `p_order_id` | Yes | `SupabaseOrderRepository.markReady` | **Exact Parity (Live)** |
| `verify_pickup_token` | `p_token` → `{ success, order_id, order_number, picked_up_at }` | Yes | `SupabaseOrderRepository.confirmPickup` | **Exact Parity (Live)** |
| `get_management_analytics` | Analytics params (from `017` + `019`) | **`ManagementAnalytics` & `Overview`** | **NOT CALLED** | **LIVE (Admin-only `[VERIFIED-LIVE]`) — Required for M2/M12** |
| `get_admin_stats` | *(none)* | Replaced by `get_management_analytics` | `SupabaseAdminRepository.getSystemStats` | **BROKEN — Missing from live schema cache `[VERIFIED-LIVE]`** |
| `admin_toggle_outlet_status` | `p_outlet_id`, `p_is_open` | Yes | `SupabaseAdminRepository.toggleOutletStatus` | **Exact Parity (Live)** |
| `get_food_reviews` | `p_food_item_id`, `p_limit`, `p_offset` | Yes | `SupabaseReviewRepository.getFoodReviews` | **Live `[VERIFIED-LIVE]`** |
| `get_outlet_reviews` | `p_outlet_id`, `p_limit`, `p_offset` | Yes | `SupabaseReviewRepository.getOutletReviews` | **Live `[VERIFIED-LIVE]`** |
| `get_review_for_order_item` | `p_order_item_id` | Yes | `SupabaseReviewRepository.getFoodReview` | **Exact Parity `[VERIFIED-SOURCE]`** |
| `get_outlet_review_for_order` | `p_order_id` | Yes | `SupabaseReviewRepository.getOutletReview` | Flagged absent (`PGRST202`) in `FEATURE_PARITY_MATRIX.md` — verify against `019_outlet_reviews.sql` |
| `get_vendor_reviews` | `p_limit`, `p_offset` | Yes | `SupabaseReviewRepository.getVendorReviews` | **Exact Parity `[VERIFIED-SOURCE]`** |
| `get_vendor_outlet_reviews` | `p_limit`, `p_offset` | Yes | `SupabaseReviewRepository.getVendorOutletReviews` | **Exact Parity `[VERIFIED-SOURCE]`** |
| `mark_payment_verified` | `p_order_id`, `p_razorpay_payment_id`, `p_razorpay_signature`, `p_status` | Edge Function only | Edge Function only | **P0 Risk:** public execute grant unrevoked (`010`/`011` vs `013` DRAFT) |

---

## 6. Edge Functions & Razorpay Payment Verification Flow

### 6.1 Deployed Edge Functions (`Crave/supabase/functions/`, `[VERIFIED-SOURCE]`)
1. **`create-razorpay-order/index.ts`**
   - Auth checks user JWT (`Authorization`), loads order `total` from `orders` server-side, creates Razorpay order via Razorpay Orders API (`INR`, amount in paise), inserts/updates `payments` (`razorpay_order_id`, `CREATED`), and returns `{ razorpay_order_id, amount, currency, key_id }`.
2. **`verify-razorpay-payment/index.ts`**
   - Accepts `{ order_id, razorpay_order_id, razorpay_payment_id, razorpay_signature }`.
   - Computes HMAC-SHA256 using server Razorpay secret (`[INACCESSIBLE]`).
   - Uses `SUPABASE_SERVICE_ROLE_KEY` to invoke `mark_payment_verified` (`PAID`), updating `payments`, setting `orders.payment_status = 'PAID'`, and clearing the student's `carts` row.
   - Returns `{ success: true/false, message }`.
3. **`razorpay-webhook/index.ts`**
   - Asynchronous server webhook handler for Razorpay capture/failure events (`[VERIFIED-SOURCE]`).
4. **Draft Edge Function (`supabase/drafts_unapproved/send-push/index.ts`)**
   - Unapproved push sender referencing unapplied `push_tokens` table.

### 6.2 Payment Flow Parity Check
```text
Client (CheckoutViewModel)           Supabase Edge Functions              Postgres + Razorpay
──────────────────────────           ───────────────────────              ───────────────────
1. cart.pushToBackend() ────────────────────────────────────────────────▶ carts / cart_items
2. place_order(...) ────────────────────────────────────────────────────▶ orders(CREATED/PENDING)
   (Cart NOT cleared for ONLINE)
3. POST create-razorpay-order ─────▶ Verify JWT + read server total ────▶ Razorpay Orders API
   ◀── { order_id, amount, key_id }                                       + payments(CREATED)
4. RazorpayCheckout Sheet
   (User completes UPI/Card)
5. POST verify-razorpay-payment ───▶ Verify HMAC-SHA256 signature ──────▶ mark_payment_verified()
   ◀── { success: true }                                                  (PAID + clears cart)
6. cart.clearCart() locally
```
- **iOS Resilience Advantage (`[VERIFIED-SOURCE]` in `CheckoutViewModel.swift`):** Retries at `.verifying` call `verify-razorpay-payment` idempotently on the **same `order_id`** rather than cancelling a possibly captured payment; includes a 300s sheet timeout + `"Cancel Payment"` escape hatch. **Preserve 100%.**

---

## 7. Realtime Subscriptions & RLS Summary

### 7.1 Realtime Publication (`supabase_realtime`) `[VERIFIED-SOURCE]`
1. **`public.orders`** (`UpdateAction`, filtered `id=eq.<orderId>`):
   - iOS `OrderTrackingViewModel` subscribes via ref-counted channel `"order-<orderId>"` and updates `OrderEntity.status`.
   - **Gap:** iOS `OrderDetailViewModel.applyStatus(_:)` exists but is not subscribed in `OrderDetailView`; `VendorDashboardViewModel` polls every 15s rather than subscribing to `orders`.
2. **`public.notifications`** (`AnyAction`, filtered `user_id=eq.<uid>`):
   - iOS `NotificationsViewModel` & `HomeViewModel` subscribe via ref-counted channel `"notifications-<uid>"` when `@AppStorage("notificationsEnabled") == true`.

### 7.2 Row Level Security (RLS) Summary (`[VERIFIED-SOURCE]`)
- `profiles`: self `SELECT` & `UPDATE` (trigger `prevent_role_escalation` blocks client role changes); self `INSERT` enforces `STUDENT` or `PENDING_VENDOR`; `ADMIN` manages all profiles (`is_admin()`).
- `outlets`: public/student `SELECT` (`is_active = true AND deleted_at IS NULL`); `VENDOR` updates own outlet; `ADMIN` reads/toggles all outlets.
- `food_items` & `inventory`: student reads non-deleted items in active outlets; `enforce_vendor_food_ownership` enforces `VENDOR` ownership.
- `orders`: `place_order` RPC creates orders (direct student `INSERT` revoked in `003`); `VENDOR` sees only `PAY_AT_COUNTER`, `PAID`/`REFUNDED`, or `CANCELLED`/`REJECTED` orders (`010`).
- `pickup_tokens`: student owner `SELECT` (check `014_category_outlets_qr_payment_guards.sql` parity on live DB — QR works today so owner select policy is live `[INFERRED]`).

---

## 8. Actionable Non-Client Backend Findings (Do Not Modify From Client Audit)

1. **Apply `013_secure_mark_payment_verified_DRAFT.sql` / `DRAFT_payment_verification_lockdown.sql` (`P0`):** Revoke `EXECUTE` on `mark_payment_verified` from `PUBLIC`/`authenticated`/`anon` (retain `service_role` only, matching `verify-razorpay-payment`) and add strict state preconditions (`PENDING` → `PAID`/`CAPTURED`/`FAILED`).
2. **Deploy `023_support_tickets.sql`:** Required before Student Support (`ReportProblem`, `MyTickets`, `StudentTicket`) and `ManagementSupport` can operate without 404.
3. **Add `p_special_instructions` to `place_order`:** Needed if Hostel Delivery addresses (`"DELIVERY: Hostel, Block, Room..."`) or checkout special instructions are to persist to `orders.special_instructions` on either Android or iOS.
4. **Verify `get_outlet_review_for_order` & `014` (`get_outlets_for_category`) on Live DB:** Confirm whether `019_outlet_reviews.sql` RPC `get_outlet_review_for_order` is exposed to `authenticated` on `btdmhveaqssuuhyoyanz`.
5. **Deploy `DRAFT_push_tokens.sql` + `send-push` (plus APNs integration):** Required for real remote push notifications on both Android and iOS.
