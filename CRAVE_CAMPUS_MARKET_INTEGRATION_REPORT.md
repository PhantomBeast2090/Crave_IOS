# Crave — Campus Street Market Design-to-Backend Integration Report

**Branch:** `feat/campus-street-market` (branched from `main` @ `65a5f14`)  
**Target iOS App:** `Crave_IOS` (`rakshan.Crave-IOS`, SwiftUI + Supabase + Razorpay)  
**Active Verified Backend:** `https://yatbgxfjlnqpvrftjdmu.supabase.co`  
**Design Input:** `stitch_crave_ios_design_system.zip` (18 Stitch HTML screens + `crave_campus_street_market_design_system.md`)

---

## 1. Repository Audit

- **Architecture:** MVVM + Clean Architecture with `@MainActor @Observable` ViewModels, protocol-abstracted repositories (`DefaultAppRepository`), manual DI via `AppState`, SwiftData local caches (`CachedOutlet`, `CachedFoodItem`, `CartItemEntity`, `OrderEntity`), `realtimeV2` `AsyncStream` subscriptions, and server-authoritative Razorpay Edge Functions (`create-razorpay-order`, `verify-razorpay-payment`, `razorpay-webhook`).
- **Existing Typography & Tokens:** Bundled fonts already include `Space Grotesk` (`space_grotesk.ttf`), `DM Mono` (`dm_mono_regular.ttf`, `dm_mono_medium.ttf`), and `Orbit-Regular` (`Orbit-Regular.ttf` + `OFL.txt`).
- **Live Backend Probe (`yatbgxfjlnqpvrftjdmu.supabase.co`):**
  - `GET /auth/v1/settings` → `200 OK`
  - `GET /rest/v1/outlets` → `200 OK`, **9 live SRM KTR outlets** (`Sharjah Centre`, `S.R. Chat & Juice`, `Classic Biryani - Evergreen Food Court`, `Google Food Park`, `New Classic Chettinad Javadu`, `Evergreen - Java Green Food Court`, `Sohana Biryani House`, `The Southern Cafe`, `Butty - The Food Paradise`), currently with `building = null`, `latitude = null`, `longitude = null`, `image_url = null`.
  - `GET /rest/v1/categories` → `200 OK`, **62 categories**.
  - `GET /rest/v1/food_items`, `/rest/v1/pickup_slots` → `200 OK`.
  - `support_tickets`, `reviews` → `401 permission denied for anon` (authenticated RLS enforced).
  - Razorpay Edge Functions (`create-razorpay-order`, `verify-razorpay-payment`, `razorpay-webhook`) → deployed and enforcing auth (`401` to anonymous callers).

---

## 2. Feature-to-Backend Mapping

| Stitch Surface / Screen | Crave iOS View + ViewModel | Real Backend Source / Operation |
|---|---|---|
| Campus Market Discover + Main Stage (`campus_street_market_discover`, `night_market_dark`) | `HomeView` + `HomeViewModel` | `outlets.refreshOutlets()`, `food.getCategories()`, `food.getPopularFoodItems()`, `orders.observeOrders()`, `cart.observeCart()`, `notifications.observeNotifications()` |
| Day ↔ Night Theme Transition & Explorer (`day_to_night_market`) | `ThemeManager`, `MarketThemeToggleButton`, `MarketThemeTransitionOverlay`, `MarketAtmospherePreviewView` | Client preference persisted via `UserDefaults` (`crave.themeMode`) preserving `SYSTEM`/`LIGHT`/`DARK` |
| Spatial Quad Market Map (`spatial_map_stalls`) | `SpatialMarketMapView`, `SpatialMarketLayout`, `OutletListView` | `outlets` + optional `017` columns (`campus_zone`, `stall_tagline`, `stall_accent`, `map_x`, `map_y`, `estimated_wait_minutes`) with deterministic quad fallback when nullable columns are `nil` |
| Stall Customise & Food Detail (`stall_customise`) | `OutletDetailView` / `OutletDetailViewModel`, `FoodDetailView` / `FoodDetailViewModel` | `outlets.getOutletById`, `food.getMenuByOutlet`, `food.getFoodItemById`, `reviews`, `cart.addItem` (single-outlet enforced) |
| Explore Search & Filters (`03_student_explore_search_filters`) | `ExploreView` + `SearchViewModel` | `food.searchFood(filter:)`, `food.getCategories()`, `food.getPopularFoodItems()`, `cart.addItem` |
| Market Tray Cart & Pickup Checkout (`cart_pickup_slot`, `06_checkout_pickup_razorpay`) | `CartView` + `CartViewModel`, `CheckoutView` + `CheckoutViewModel`, `RazorpayService` | `cart.pushToBackend`, `orders.getPickupSlots`, `orders.placeOrder`, `create-razorpay-order`, `RazorpayCheckout`, `verify-razorpay-payment`, `cart.clearCart` (only after server verification) |
| Live Tracking & Pickup QR (`live_order_pickup_qr`) | `OrderHistoryView`, `OrderTrackingView`, `OrderQRView` | `orders.observeOrders`, `orders.observeOrderStatus`, `orders.getPickupToken` (`pickup_tokens`) |
| Reviews, Notifications & Support (`08_student_reviews_notifications`) | `NotificationsView`, `ReviewsSectionView`, `MyTicketsView` | `notifications`, `reviews`, `support_tickets` |
| Auth & Campus Onboarding (`auth_onboarding`) | `OnboardingView`, `LoginView`, `RegisterView` | Supabase GoTrue (`SupabaseAuthService`) + `profiles` upsert |
| Profile, Favourites & Brand Intro (`profile_favourites_intro`) | `ProfileView`, `FavoritesView`, `SettingsView`, `BrandIntroSplashOverlay` | `auth.fetchProfile`, `auth.updateProfile`, `food.getFavorites` |
| Vendor Console (`vendor_live_orders_menu`, `13`, `14`) | `VendorDashboardView`, `VendorOrdersView`, `VendorMenuView`, `VendorScannerView`, `VendorAnalyticsView`, `VendorSettingsViews` | `vendor_accept_order`, `vendor_reject_order`, `vendor_start_preparing`, `vendor_mark_ready`, `verify_pickup_token`, vendor catalog/slots RPCs |
| Management Console (`admin_campus_operations`, `15`, `18`) | `AdminFlow`, `ManagementOverviewAndAnalyticsViews`, `ManagementOrdersViews`, `ManagementOperationsViews`, `ManagementMoreViews` | `get_management_analytics`, admin tables (`orders`, `payments`, `outlets`, `profiles`, `support_tickets`) |

---

## 3. Database Gap Matrix

Classification legend: **A** Already supported · **B** Supported via existing fields + frontend work · **C** New nullable column · **D** New table · **E** New RPC · **F** New Edge Function · **G** Pure frontend · **H** Investigation needed.

| Feature | UI Screen | Existing Backend Support | Required Change | Classification | Risk |
|---|---|---|---|---|---|
| Festival marquee, string lights, awning, starburst, wok animation | Home, Tracking, Onboarding, Map | Uses live `outlets.is_open` & `orders.status` | SwiftUI `CampusMarketKit` components + Reduce Motion gating | **B / G** | Low |
| Day Market ↔ Night Market switcher + atmospheric transition | Global toolbar + Settings + Profile | `ThemeManager` (`UserDefaults`) | Adaptive Paper Deep `#E9E1D5` / Pitch `#000000` tokens + radial overlay | **G** | Low |
| Persistent floating tray bar + single-stall ticket card | Home, Cart, Checkout | `cart.observeCart()` + `CartMath` + 5% server GST | `FloatingMarketTrayBar` pinned to real `Cart` stream | **A / B** | Low |
| Past order `LIVE \| HISTORY` filter & pickup pass QR | Orders, Tracking, QR | `orders`, `pickup_tokens`, realtime channels | `OrderHistoryView` segmented filter + `WokCookingIllustration` + `OrderQRView` pass card | **A / B** | Low |
| Spatial quad map pin coordinates, campus zone, stall tagline & pastel accent | `SpatialMarketMapView`, `OutletCard`, `OutletDetailView` | `outlets` currently stores `building`, `latitude`, `longitude`, `operating_hours` (null on several live stalls) | Additive nullable columns `campus_zone`, `stall_tagline`, `stall_accent`, `map_x`, `map_y`, `estimated_wait_minutes`, `current_queue_size` + deterministic frontend fallback | **C** | Low |
| Student default campus zone preference (`North Quad`, etc.) | Profile / Future Zone Filter | `profiles` stores `name`, `phone`, `registration_number`, `role` | Additive nullable column `profiles.preferred_campus_zone` (own-row RLS preserved) | **C** | Low |
| Brand intro replay & atmosphere cycle preview | Profile | Client-only experience | `BrandIntroSplashOverlay`, `MarketAtmospherePreviewView` | **G** | Low |

---

## 4. Proposed & Version-Controlled Migration

- **File:** `supabase/migrations/017_campus_market_metadata.sql` *(Status: **NOT applied to live Supabase** — pending explicit user approval).*
- **Why required:** Allows campus operations / vendors to optionally assign normalized quad map coordinates (`map_x`, `map_y`), market zones (`campus_zone`), editorial taglines (`stall_tagline`), palette accents (`stall_accent`), and live wait/queue figures without touching existing rows or breaking older clients.
- **Tables changed:**
  - `public.outlets`: `campus_zone TEXT`, `stall_tagline TEXT`, `stall_accent TEXT`, `map_x DOUBLE PRECISION`, `map_y DOUBLE PRECISION`, `estimated_wait_minutes INTEGER`, `current_queue_size INTEGER`, CHECK constraints (`outlets_stall_accent_check`, `outlets_map_coords_check`, `outlets_wait_queue_non_negative_check`), and partial index `idx_outlets_campus_zone`.
  - `public.profiles`: `preferred_campus_zone TEXT`.
- **Security & RLS:** Zero RLS weakening. `outlets` stays public read-only SELECT; `profiles` retains existing user-own-row update rules with `role` untouched.
- **Client backward compatibility:** `OutletDto` decodes all `017` columns via `try? c.decodeIfPresent(...)`, so the app runs seamlessly against `yatbgxfjlnqpvrftjdmu.supabase.co` both **before** and **after** `017` is applied.
- **Rollback SQL:** Included in the header of `supabase/migrations/017_campus_market_metadata.sql` (`DROP INDEX IF EXISTS`, `ALTER TABLE ... DROP COLUMN IF EXISTS`).

---

## 5. RPC and Edge Function Changes

- **RPCs:** No new RPCs were added or modified. Existing authoritative RPCs (`place_order`, `verify_pickup_token`, `vendor_*`, `get_management_analytics`) and draft lockdown `013_secure_mark_payment_verified_DRAFT.sql` remain intact.
- **Edge Functions:** Preserved the hardened Razorpay Edge Functions (`create-razorpay-order`, `verify-razorpay-payment`, `razorpay-webhook`) committed in `65a5f14`. Client prices remain display-only; `place_order` and `verify-razorpay-payment` remain server-authoritative.

---

## 6. SwiftUI Files Created or Modified

**Created:**
- `Crave_IOS/Core/DesignSystem/Components/CampusMarketKit.swift`
- `Crave_IOS/Feature/Student/Home/SpatialMarketMapView.swift`
- `supabase/migrations/017_campus_market_metadata.sql`
- `CRAVE_CAMPUS_MARKET_INTEGRATION_REPORT.md`

**Modified:**
- Design System & Theme: `AppColors.swift`, `Typography.swift`, `ThemeManager.swift`, `CraveApp.swift`, `SettingsView.swift`, `OnboardingView.swift`
- Domain & DTOs: `Outlet.swift`, `SupabaseDTOs.swift`, `SupabaseOutletRepository.swift`
- Student Flows: `HomeView.swift`, `OutletListView.swift`, `ExploreView.swift`, `OutletDetailView.swift`, `FoodDetailView.swift`, `CartView.swift`, `CheckoutView.swift`, `OrderHistoryView.swift`, `OrderTrackingView.swift`, `OrderQRView.swift`, `ProfileView.swift`
- Vendor & Admin Consoles: `VendorDashboardView.swift`, `AdminFlow.swift`
- Tests: `Crave_IOSTests/MigrationFoundationTests.swift` (`CampusMarketTests`)

---

## 7. Backend Integrations Connected

- `HomeView` → real `outlets`, `categories`, `popularItems`, live `observeCart()`, live `observeNotifications()`, and `observeOrders()`.
- `SpatialMarketMapView` & `OutletListView` → live `outlets.refreshOutlets()` with optional `017` coordinates + `OutletDetailView` routing.
- `CheckoutView` / `CartView` → real cart sync (`pushToBackend`), slot fetch (`Asia/Kolkata`), `place_order`, Razorpay checkout & server verification, cart preserved until verified.
- `OrderHistoryView` / `OrderTrackingView` / `OrderQRView` → live `AsyncStream` order tracking + real `pickup_tokens` QR rendering.

---

## 8. Tests Executed

All runs executed on **`iPhone 17 Pro` Simulator (`45A8454C-58A1-48B3-A8AB-A74F06E8F787`, iOS 26.5)**:

1. **Unit & Integration Test Suite (`Crave_IOSTests`):**
   - Command: `xcodebuild test -project Crave_IOS.xcodeproj -scheme Crave_IOS -destination 'platform=iOS Simulator,id=45A8454C-58A1-48B3-A8AB-A74F06E8F787' -only-testing:Crave_IOSTests`
   - Result: **`TEST SUCCEEDED`** — **184 tests executed, 0 failures (0 unexpected)**, **0 build warnings**. Covers cart math, checkout/Razorpay state machine & signature validation, delivery mode, registration, vendor rules, admin analytics/ops, DTO decoding (`OutletDto` with/without `017` fields), `SpatialMarketLayout`, `ThemeManager` Day/Night toggling, and stall accents.
2. **UI Acceptance — Onboarding & Auth (`test01_onboardingAndAuthSurfaces`):**
   - Result: **`TEST EXECUTE SUCCEEDED`** — **1 test executed, 0 failures**, verified Light mode luminance and auth role flows.
3. **UI Acceptance — Dark Mode / Night Market (`test04_darkModeWalkthrough`):**
   - Result: **`TEST EXECUTE SUCCEEDED`** — **1 test executed, 0 failures**, verified Night Market dark mode luminance (`04-dark-login`) against the live Supabase project (`UITEST_EMAIL` was not supplied, so post-login tabs in `test04` were not exercised in XCUITest).

---

## 9. Build Results

- Command: `xcodebuild build-for-testing -project Crave_IOS.xcodeproj -scheme Crave_IOS -destination 'platform=iOS Simulator,id=45A8454C-58A1-48B3-A8AB-A74F06E8F787'`
- Result: **`TEST BUILD SUCCEEDED`** across `Crave_IOS`, `Crave_IOSTests`, and `Crave_IOUITests` with **0 compiler/asset warnings**.
- Secret hygiene scan on `git diff`: **0 secrets leaked**; `Secrets.swift` remains gitignored.

---

## 10. Known Limitations

- **Live Database:** `017_campus_market_metadata.sql` has **NOT** been applied to `yatbgxfjlnqpvrftjdmu.supabase.co`; until applied and populated by admins/vendors, `SpatialMarketMapView` uses its deterministic quad anchor fallback for the 9 live outlets.
- **Real-Device Validation:** Live physical-device UPI app handoff (`LSApplicationQueriesSchemes`) and physical-device Instruments profiling were not executed on this simulator run.
- **Credentialed End-to-End XCUITest:** `test03_fullStudentFlow` and the post-login half of `test04_darkModeWalkthrough` require `UITEST_EMAIL` / `UITEST_PASSWORD` env vars to exercise authenticated tabs in XCUITest.

---

## 11. Pending Approvals

1. **Apply `supabase/migrations/017_campus_market_metadata.sql`** in Supabase SQL Editor (`yatbgxfjlnqpvrftjdmu`) if you want server-editable map coordinates, campus zones, stall taglines, and stall pastel accents.
2. **Merge / Push Branch `feat/campus-street-market`:** Ready for your review before merging into `main` or pushing to GitHub.
