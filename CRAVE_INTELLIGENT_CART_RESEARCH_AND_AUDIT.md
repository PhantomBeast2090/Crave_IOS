# Crave Intelligent Cart & Conversion Engine — Research & Ecosystem Audit

## 1. Executive Context & Ecosystem Scope

Crave is a native iOS campus food-ordering marketplace (`SwiftUI + SwiftData + Supabase + Razorpay`). During ecosystem auditing of `/Users/rakshanadithyaa/Documents/Crave_IOS`, we confirmed that **no Android repository exists in this workspace**, so implementation deliverables cover the iOS application (`Crave_IOS` & `Crave_IOSTests`), Supabase PostgreSQL schema/RPCs (`supabase/migrations/020_*` and `021_*`), and Razorpay Deno Edge Functions (`supabase/functions/*`). Android parity rules can directly consume the exact same Supabase RPCs (`place_orders_batch_v2`, `get_cart_recommendations`, `get_active_cart_rewards`, `log_cart_event`, and multi-outlet `checkout_group_id` payment Edge Functions).

---

## 2. Independent Product & UX Research

### 2.1 Competitor Observations (Zomato, Swiggy, Uber Eats)
- **Zomato:** Separates bill clarity from discovery by placing a compact horizontal *"Complete your meal"* carousel directly below cart items, anchoring add-ons below ₹150 (beverages, dips, bread, fries) with single-tap `+ Add` pill buttons that convert straight into quantity steppers without modal redirects. Uses warm high-contrast surfaces and subtle elevation instead of heavy borders.
- **Swiggy:** Uses a persistent progress header bar inside checkout (*"Add ₹X more to unlock..."*) to turn passive cart viewing into a goal-directed loop (goal-gradient effect), pairs items with verified combo co-purchases when order volume supports it, and surfaces a restrained post-add bottom strip right after high-intent main-course adds rather than interrupting every drink or side tweak.
- **Food-court / Campus Apps:** Multi-stall marketplaces allow students in shared groups (friends ordering dosa + burger + iced coffee) to mix vendors in one tray, select per-vendor pickup times, pay once, and present per-counter QR pickup tickets independently.

### 2.2 Behavioural Principles Applied
1. **Goal-Gradient & Zeigarnik Effect:** Showing dynamic distance to the next reward tier (`"Add ₹50 more to unlock ₹20 Off"`) accelerates basket completion without requiring coupon hunting, provided eligibility rules are server-validated and non-stackable by default.
2. **Low-Friction Choice Architecture:** One-tap `+ Add` cards eliminate detour navigation into item detail pages for non-variant sides and drinks, lifting attachment rate while keeping basket editing immediate.
3. **Pairing Heuristics & Social Proof Integrity:** Contextual pairing (Burger → Fries/Drink, Pizza → Garlic Bread/Soda, Sandwich/Roll → Coffee/Chai, Main Course → Dessert/Drink) feels helpful only when unavailable items and closed stalls are strictly filtered out and quantitative proof (`"Ordered together N×"`) is displayed **only** when real historical co-orders reach `>= 3`.
4. **Anti-Fatigue Post-Add Confirmation:** Triggering a lightweight `.medium` bottom sheet with a strict session cooldown (`180s`) and cap (`2` prompts/session), never re-triggering on upsell taps, confirms the addition while surfacing timely add-ons without nagging.

### 2.3 Anti-Patterns Explicitly Avoided
- **Zero Dark Patterns:** Never pre-select opt-in upsells, tips, or donation toggles, and never fabricate popularity percentages or inflated crossed-out MRP savings.
- **No Unhelpful Cross-Outlets:** Closed stalls or out-of-stock SKUs never enter recommendation carousels; unavailable lines already in the cart explicitly block checkout with removal controls instead of silent drops or cryptic server errors.
- **No Frontend Price/Discount Authority:** Client-side tax/discount math (`CartMath`, `CartRewardProgress`) is display-only; `place_orders_batch_v2` recomputes subtotals, active `cart_reward_rules`, 5% tax, and Razorpay charges strictly server-side.
- **No Silent Multi-Outlet Destruction:** Replaced the legacy `collapseLegacyLocalCart()` and `CartError.differentOutlet` blocker with outlet-grouped `CartOutletSection` partitions.

### 2.4 Design Direction for Crave
Retains Crave's warm street-market identity (`GagColors` warm alabaster / night-market charcoal surfaces, brand orange `#FF5C35`, chartreuse `#D8FF44`, tabular numerals, Reduce Motion support, and `craveSurface` / `cardBorder` crisp tactile depth) while reducing nested border noise on recommendation cards in favor of floating elevation and strong dish photography (`CraveDishPhotoView`).

---

## 3. Existing Ecosystem Audit & Gaps Addressed

### 3.1 Architecture Map & Critical Limitations Fixed
| Layer | Previous State / Limitation | Fix Implemented |
|---|---|---|
| **Database (`carts`)** | `carts_user_id_key` forced 1 row per student globally; migration `016_multi_outlet_checkout.sql` was never hardened for multi-outlet carts, partial refunds, slot locking, or reward discounts | `020_multi_outlet_marketplace_unified_checkout.sql`: replaces constraint with `UNIQUE NULLS NOT DISTINCT (user_id, outlet_id)`, adds `pickup_slot_reservations` (`FOR UPDATE` locking), `order_status_history`, `refunds` (`idempotency_key`), `vendor_settlement_ledger`, `razorpay_webhook_events`, `place_orders_batch_v2`, monotonic `compute_checkout_group_status`, and `cancel_child_order` |
| **Database (Intelligence)** | No recommendation, reward tier, or conversion analytics tables | `021_intelligent_cart_and_analytics.sql`: adds `cart_reward_rules`, `cart_recommendation_rules`, `cart_analytics_events` (all 11 event types), `get_cart_recommendations`, `get_active_cart_rewards`, `log_cart_event`, `get_cart_conversion_metrics` |
| **Security & RLS Fixes** | Student JWT in `create-razorpay-order` updated `payments`/`orders` under RLS (blocked for students); `mark_payment_verified` could be called by `authenticated`; `pickup_tokens` lacked student `SELECT` policy; vendor orders missed `'CAPTURED'` status filter | Edge Functions use `SUPABASE_SERVICE_ROLE_KEY` for DB writes after auth ownership check + idempotency; `mark_payment_verified` & `mark_group_payment_verified` locked exclusively to `service_role`; added `pickup_tokens_owner_select` & webhook `X-Razorpay-Event-ID` deduplication |
| **iOS Cart Domain & Sync** | `CartSnapshot` discarded all outlets except the latest; `addItem` threw `CartError.differentOutlet`; `pushToBackend` deleted other outlet rows | `CartOutletSection` groups multi-outlet `CartItemEntity` lines cleanly (no SwiftData migration breaking change); `SupabaseCartRepository` syncs one `carts` row per outlet via `resolveMultiOutletSync` & `pushToBackend` |
| **Cart & Discovery UI** | Static single-outlet list without availability re-check, pairings, rewards, combos, or post-add sheet | Added `CartIntelligenceModels`, `CartIntelligenceRepository`, `PostAddUpsellSheet` (2 prompts / 180s cooldown), `CartViewModel` + `CartView` with reward bar, availability blocker, `"Make your meal complete"`, `"Frequently bought together"`, and consolidated summary |
| **Checkout & Tracking** | Single outlet slot picker; no group tracking or partial child cancellation | Added `CheckoutGroup`, `CheckoutGroupStatus`, per-outlet pickup date & slot pickers, slot reservation pre-check, single Razorpay payment on `checkout_group_id`, `ParentOrderTrackingView`, `OrderHistoryView` grouping, and Vendor `"MULTI-STALL"` badge |

### 3.2 Modified & Created File Inventory

**Backend (Supabase SQL & Deno Edge Functions):**
- `supabase/migrations/020_multi_outlet_marketplace_unified_checkout.sql` *(new)*
- `supabase/migrations/021_intelligent_cart_and_analytics.sql` *(new)*
- `supabase/functions/create-razorpay-order/index.ts` *(updated)*
- `supabase/functions/verify-razorpay-payment/index.ts` *(updated)*
- `supabase/functions/razorpay-webhook/index.ts` *(updated)*
- `supabase/functions/initiate-refund/index.ts` *(new)*

**iOS Core, Domain & DI:**
- `Crave_IOS/Domain/Models/Cart.swift` *(updated: `CartOutletSection`, multi-outlet `Cart`, `CartItem.isAvailable`)*
- `Crave_IOS/Domain/Models/Order.swift` *(updated: `CheckoutGroup`, `CheckoutGroupStatus`, `BatchCheckoutSlotSelection`, child/group fields)*
- `Crave_IOS/Domain/Models/Payment.swift` *(updated: group order/verify DTOs, `RefundResult`)*
- `Crave_IOS/Core/App/CartRepository.swift` *(updated: section grouping snapshot & `CartMath`)*
- `Crave_IOS/Core/App/SupabaseCartRepository.swift` *(updated: multi-outlet add/sync/push)*
- `Crave_IOS/Core/App/OrderDTOs.swift`, `OrderRepository.swift`, `SupabaseOrderRepository.swift` *(updated: batch checkout, slot hold, group fetch, child cancel)*
- `Crave_IOS/Core/App/PaymentRepository.swift`, `SupabasePaymentRepository.swift` *(updated: group Razorpay create/verify + refund invocation)*
- `Crave_IOS/Core/App/RepositoryProtocols.swift`, `AppRepositoryImpl.swift`, `AppState.swift` *(updated: `cartIntelligence` & `postAddUpsell` DI)*
- `Crave_IOS/Core/Cart/CartIntelligenceModels.swift` *(new)*
- `Crave_IOS/Core/Cart/CartIntelligenceRepository.swift` *(new)*

**iOS Feature UI & ViewModels:**
- `Crave_IOS/Core/DesignSystem/Components/CampusMarketKit.swift` *(updated: `FloatingMarketTrayBar` multi-stall copy)*
- `Crave_IOS/Feature/Student/Home/QuickAddHelper.swift` *(updated: analytics + upsell hook)*
- `Crave_IOS/Feature/Student/Home/PostAddUpsellSheet.swift` *(new)*
- `Crave_IOS/Feature/Student/Home/CartViewModel.swift` & `CartView.swift` *(updated)*
- `Crave_IOS/Feature/Student/Home/CheckoutViewModel.swift` & `CheckoutView.swift` *(updated)*
- `Crave_IOS/Feature/Student/Home/HomeView.swift`, `OutletDetailView.swift`, `CategoryResultsView.swift`, `ExploreView.swift` *(updated: upsell sheet wiring)*
- `Crave_IOS/Feature/Student/Orders/ParentOrderTrackingView.swift` *(new)*
- `Crave_IOS/Feature/Student/Orders/OrderHistoryView.swift` *(updated)*
- `Crave_IOS/Feature/Vendor/VendorOrderDetailView.swift` & `VendorOrdersView.swift` *(updated: multi-stall indicator)*

**Tests:**
- `Crave_IOSTests/Fixtures.swift`, `SingleOutletCartTests.swift`, `ExploreTests.swift` *(updated)*
- `Crave_IOSTests/MultiOutletMarketplaceTests.swift` *(new)*

---

## 4. Analytics & Attribution Schema

All **11 required funnel & upsell events** are defined in `CartAnalyticsEventType` (iOS) and constrained in `cart_analytics_events` + logged via `log_cart_event` (PostgreSQL `021`):
1. `product_added_to_cart`
2. `product_removed_from_cart`
3. `recommendation_impression`
4. `recommendation_clicked`
5. `recommendation_added`
6. `bundle_viewed`
7. `bundle_purchased`
8. `reward_progress_viewed`
9. `checkout_started`
10. `checkout_completed`
11. `checkout_abandoned`

**Attribution & Server KPIs (`get_cart_conversion_metrics(p_days)`):**
- **Average Order Value (AOV):** `SUM(total) / COUNT(completed checkouts)` across `checkout_groups` + standalone `orders`.
- **Recommendation Conversion Rate:** `recommendation_added / NULLIF(recommendation_impression, 0)`.
- **Add-On Attachment Rate:** Share of completed orders containing at least one attributed `is_recommended = true` line.
- **Cart Abandonment Rate:** `(checkout_started - checkout_completed) / NULLIF(checkout_started, 0)`.
- **Revenue per Cart:** Total completed checkout revenue divided by active checkout sessions.
- **Cross-Outlet Attachment Rate:** Completed multi-outlet `checkout_groups` (`>= 2` outlets) divided by total completed checkouts.
- **Bundle Conversion Rate:** `bundle_purchased / NULLIF(bundle_viewed, 0)`.
