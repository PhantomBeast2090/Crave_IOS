# ANDROID AUDIT — Crave (GaG) source of truth

- Android repository: `https://github.com/1HPdhruv/Crave.git`
- Audited commit: `28a392b` (`push everything to github latest`, 2026-11-03)
- Local clone used for inspection: `/Users/rakshanadithyaa/Documents/crave_android/Crave`
- Backend: Supabase project `btdmhveaqssuuhyoyanz` (same project the iOS app uses;
  confirmed in Android `local.properties` and iOS `Core/Config/Secrets.swift`)

This document records what the Android app actually does, with file references.
It is the reference for every parity decision in `FEATURE_PARITY_MATRIX.md`.

---

## 1. Stack and architecture

| Concern | Android implementation |
|---|---|
| Language / UI | Kotlin 2.2.10, Jetpack Compose (Material 3) |
| Architecture | Clean Architecture + MVVM; `feature/`, `domain/`, `data/` packages |
| DI | Dagger Hilt (`core/di/*Module.kt`) |
| Backend | Supabase Kotlin SDK `2.6.1` (PostgREST, GoTrue, Realtime, Storage) |
| Local cache | Room (`core/database/*`), DataStore preferences |
| Images | Coil |
| Payments | Razorpay Checkout `1.6.41` |
| Push | Firebase Messaging + Analytics (service present; backend sender is a draft) |
| SDK | `compileSdk 35`, `minSdk 24`, `applicationId com.srmfood.gag`, version 1.0.0 |
| Navigation | Navigation-Compose, `navigation/NavGraph.kt` + `navigation/Screen.kt` |

245 Kotlin files; 101 files / ~21.5k lines under `feature/`.

### Roles

`UserRole` = `STUDENT`, `VENDOR`, `ADMIN`, `PENDING_VENDOR`
(`domain/model/User.kt:19`). Vendor self-registration creates `PENDING_VENDOR`;
only an admin can promote to `VENDOR`.

Start destination (`navigation/NavGraph.kt:96-104`):
onboarding → login → role route (`VendorDashboard` / `ManagementOverview` /
`VendorPending` / `Home`).

---

## 2. Screen inventory

### Auth
| Screen | File | Notes |
|---|---|---|
| Splash | `feature/auth/splash/` | restores session, onboarding flag, role |
| Onboarding | `feature/auth/onboarding/OnboardingScreen.kt` | one-time |
| Login | `feature/auth/login/LoginScreen.kt` | `?role=` hint (student/vendor), role routing |
| Register | `feature/auth/register/RegisterScreen.kt` | student **or vendor application** (`RegistrationRole`) |
| Pending vendor | `feature/vendor/pending/VendorPendingScreen.kt` | dead end + logout |

### Student
| Screen | File | Backend |
|---|---|---|
| Home | `feature/home/HomeScreen.kt` | outlets, categories, search entry, ordering mode |
| Explore | `feature/explore/ExploreScreen.kt` | full search + filters (veg, price, category, sort) |
| Search | `feature/search/SearchScreen.kt` | debounced `search_food` |
| Outlet list / detail | `feature/outlets/` | `get_catalogue_for_outlet` |
| Food detail | `feature/food/FoodDetailScreen.kt` | variants + `food_variant_options.extra_price` |
| Cart | `feature/cart/CartScreen.kt` | single-outlet cart, customizations |
| Checkout | `feature/checkout/CheckoutScreen.kt` | 4-day pickup dates, slots, Razorpay |
| Orders / detail | `feature/orders/` | history, live status, cancellation |
| Live tracking | `feature/orders/LiveOrderTrackingScreen.kt` | realtime orders channel |
| Pickup QR | `feature/pickup/PickupQRCodeScreen.kt` | `pickup_tokens.token_value` |
| Favorites | `feature/favorites/` | `favorites` table |
| Notifications | `feature/notifications/` | realtime + deep link to order |
| Profile | `feature/profile/ProfileScreen.kt` | edit profile, links |
| Settings | `feature/profile/SettingsHelpScreens.kt` | appearance, preferences |
| Help | `feature/profile/SettingsHelpScreens.kt` | FAQ / contact |
| My tickets / ticket / report problem | `feature/support/` | support RPCs — **backend not deployed**, see §6 |

### Vendor
| Screen | File | Notes |
|---|---|---|
| Dashboard | `feature/vendor/dashboard/` | today's orders, quick actions, sign out |
| Orders / detail | `feature/vendor/orders/` | accept / reject / preparing / ready RPCs |
| Menu | `feature/vendor/menu/` | availability toggle, add item |
| Food edit | `feature/vendor/catalog/VendorFoodEditScreen.kt` | add/edit item |
| Inventory | `feature/vendor/inventory/` | stock quantities, low-stock threshold |
| Outlet | `feature/vendor/outlet/` | outlet settings |
| Profile | `feature/vendor/profile/` | vendor account |
| Reviews | `feature/vendor/reviews/` | review list + replies (715 lines incl. VMs) |
| Analytics | `feature/vendor/analytics/` | sales/orders analytics |
| QR scanner | `feature/vendor/scanner/QRScannerScreen.kt` | CameraX/ML Kit → `verify_pickup_token` |

### Management (role `ADMIN`)
49 files / 8,851 lines under `feature/management/`:

Overview · Orders + detail · Operations · Inventory + detail · Pickup slots + detail ·
Analytics · Content · Live campus · More · Reviews · Notifications · Support + ticket ·
Vendors + detail · Outlets + detail · Menu · Food detail · Payments + detail ·
Users + detail.

Bottom navigation (`core/ui/component/GagBottomNav.kt:79`):
Overview · Orders · Operations · Analytics · More.
Backend: table reads plus `get_management_analytics` (live).

### Student bottom navigation
`core/ui/component/GagBottomNav.kt:71`:
**Discover · Explore · Orders · Cart · Profile**.
Favorites and Alerts live inside Profile, not as tabs.

---

## 3. Business rules that must be preserved

### Cart
- **One outlet per cart.** Adding a dish from a different outlet opens a
  confirmation dialog ("Different outlet — clear cart and add?"), confirmed by
  `SearchViewModel.clearAndAdd`; backend trigger `enforce_cart_single_outlet`
  enforces the same rule (`supabase/migrations/001_initial_schema.sql`,
  `005_ordering_fixes.sql`).
- Quantities, per-item special instructions, and per-item customizations with
  `extra_price` are preserved per line.
- Prices and the 5% tax are computed server-side by `place_order`; the client
  never invents totals.
- Cart rows live in `carts` / `cart_items` / `cart_item_customizations`; the
  Android `CartRepository` caches them in Room.

### Pickup slots
- `pickup_slots` columns: `slot_date`, `start_time`, `end_time`, `capacity`,
  `booked_count`, `status` (`AVAILABLE` / `LIMITED` / `FULL`).
- Checkout offers **four dates** starting today (`CheckoutScreen.kt:76-78`).
- Expired slots are filtered in IST before display (start time must be after
  "now" on today's date) and a response is discarded if the selected date
  changed while the request was in flight (`CheckoutScreen.kt:238-315`).
- The first non-full slot is auto-selected for the chosen date.
- A slot from a different date must never be submitted with an order.
- For future dates, a closed outlet may still accept pre-orders (migration
  `012_preorder_logic.sql`).

### Orders
Statuses: `CREATED, PLACED, ACCEPTED, PREPARING, READY, PICKED_UP, REJECTED,
CANCELLED, EXPIRED, REFUNDED` (`domain/model/Order.kt`).
Server is authoritative; vendor transitions go through
`vendor_accept_order`, `vendor_reject_order`, `vendor_start_preparing`,
`vendor_mark_ready`; illegal transitions are rejected server-side
(`008_secure_vendor_status_transitions.sql`).

### Payments
- `ONLINE` (Razorpay) is the checkout default; `PAY_AT_COUNTER` exists in the
  backend and the Android UI exposes online payment.
- Flow: `place_order` → Edge Function `create-razorpay-order` → Razorpay sheet →
  Edge Function `verify-razorpay-payment` (HMAC) → `mark_payment_verified`.
- The cart clears only after payment is verified (or immediately for
  pay-at-counter); a failed/cancelled payment leaves the order and cart intact
  so it can be retried. Client-side success callbacks are never trusted.
- Secrets stay in Edge Functions; the app only receives a public key id.

### QR pickup
- Order creation writes `pickup_tokens.token_value`; the student renders it.
- Vendor scanning calls `verify_pickup_token`, which validates role, token
  state, expiry (2 h) and transitions `READY → PICKED_UP`.

### Reviews (live)
- Food reviews: one per purchased `order_item`, purchase validated server-side;
  vendor replies; management visibility toggling
  (`018_food_reviews.sql`; RPCs such as `get_food_reviews`,
  `get_review_for_order_item`, `get_vendor_reviews`, `get_management_reviews`).
- Outlet reviews: post-order outlet rating with vendor replies
  (`019_outlet_reviews.sql`; `get_outlet_reviews`, `submit_outlet_review`,
  `get_vendor_outlet_reviews`, `get_management_outlet_reviews`).

### Delivery mode
`OrderingModeRepository` stores `PICKUP` / `DELIVERY` plus a `HostelAddress`
(hostel, block, room, notes) in DataStore. Delivery orders are **not** a
separate backend field: the address is encoded into `specialInstructions` as
`DELIVERY: <hostel>, <block>, Room <room>. Note: <notes>`.

### Support tickets
Tickets, messages, internal notes, assignment, priority, status, audit trail,
one active ticket per student + order + category (`023_support_tickets.sql`).
All writes go through `SECURITY DEFINER` RPCs. **Not deployed to the live
project** — see §6.

### Push
`GagFirebaseMessagingService` + `SupabasePushTokenRepository`
(`register_push_token` / `unregister_push_token`). The backend table and the
`send-push` function exist only as drafts (`supabase/drafts_unapproved/`), so
push is dormant on Android too.

---

## 4. Backend objects referenced by Android

### Tables
`profiles, outlets, categories, food_items, food_variants,
food_variant_options, inventory, carts, cart_items,
cart_item_customizations, pickup_slots, orders, order_items,
order_item_customizations, payments, pickup_tokens, favorites, reviews,
review_replies, outlet_reviews, outlet_review_replies, notifications,
coupons, audit_logs` + support tables (not deployed).

### Key RPCs
`place_order, search_food, get_catalogue_for_outlet, verify_pickup_token,
vendor_accept_order, vendor_reject_order, vendor_start_preparing,
vendor_mark_ready, mark_payment_verified, get_admin_stats,
admin_toggle_outlet_status, get_management_analytics, get_food_reviews,
get_outlet_reviews, get_vendor_reviews, get_vendor_outlet_reviews,
get_management_reviews, get_management_outlet_reviews, register_push_token`.

### Edge Functions
`create-razorpay-order`, `verify-razorpay-payment`, `razorpay-webhook`.

---

## 5. Live backend readiness (probed 2026-11-03, read-only)

Probes used the public anon key from the iOS `Secrets.swift` against
`https://btdmhveaqssuuhyoyanz.supabase.co`.

| Object | Result | Meaning |
|---|---|---|
| `reviews` | HTTP 200 + rows with `student_id, food_item_id, order_id, order_item_id, review_text` | new review schema deployed |
| `get_food_reviews`, `get_outlet_reviews` | `42501 permission denied` for anon | exist, authenticated-only |
| `outlet_reviews`, `review_replies`, `inventory` | 200 / 401 | deployed |
| `get_management_analytics` | `42501` | deployed, admin-only |
| `support_tickets`, support RPCs | **404** | migration `023` not applied |
| `push_tokens` | **404** | push backend not deployed |
| `get_outlets_for_category` | 404 | iOS falls back to grouping `search_food` |
| `get_admin_stats` (no-arg) | not in schema cache | iOS admin dashboard call site is stale; Android now uses `get_management_analytics` |

`pickup_slots` really uses `slot_date` (not `date`); both clients query the
correct column.

---

## 6. Known Android-side issues / blockers

1. **Support tickets cannot function against the current project.** The table
   and all RPCs return 404. The Android screens and repository are written and
   compile, but live use fails. iOS mirrors the same scope only after the
   migration is applied.
2. **Push is dormant.** No deployed token table or sender.
3. **The launcher icon is legacy "GaG"** (`mipmap-*/ic_launcher.webp`,
   teal + black GaG), inconsistent with the current Crave brand. iOS uses the
   current Crave mark instead.
4. **`get_admin_stats` drift.** The Android admin path now reads tables +
   `get_management_analytics`; the older RPC is absent from the live schema
   cache.

---

## 7. Maintenance

- Update this file whenever an Android feature is inspected in more depth than
  the inventory above.
- Every claim here is tied to a file path or a dated probe. If a probe result
  changes after a migration is applied, re-run the probe and update §5.
- Do not port behavior from the README; the code and live schema win.
