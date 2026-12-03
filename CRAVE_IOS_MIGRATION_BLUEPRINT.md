# CRAVE — ANDROID TO NATIVE iOS MIGRATION BLUEPRINT

**Audit Date:** 2026-12-02  
**Mode:** Read-Only Audit & Planning (No source, database, or backend modifications performed)  
**Authoritative Source of Truth (Android):** `/Users/rakshanadithyaa/Documents/crave_android/Crave` (`https://github.com/1HPdhruv/Crave.git`, `main @ 28a392b`, plus staged `app/build.gradle.kts`, `SupabaseModule.kt`, `supabase_schema.json`)  
**Target Foundation (iOS):** `/Users/rakshanadithyaa/Documents/Crave_IOS` (`https://github.com/PhantomBeast2090/Crave_IOS`, `main @ aa2c490`, plus 8 uncommitted modified files and 5 untracked files preserved untouched)

> **Companion Deliverables:**
> - Screen-by-screen visual & functional diff: `CRAVE_ANDROID_IOS_PARITY_MATRIX.md`
> - Backend, database, RPC, Edge Function & RLS audit: `CRAVE_BACKEND_PARITY_REPORT.md`
> - 12-milestone execution plan: `CRAVE_IOS_MIGRATION_ROADMAP.md`
> - Baseline test & QA verification plan: `CRAVE_IOS_TESTING_REPORT.md`

---

## 1. Executive Summary

Crave is a campus food-ordering platform for **SRMIST (SRM KTR Campus)** supporting Student ordering/tracking, Vendor order/menu/inventory/slot/review operations, and Campus Management/Admin oversight. Both repositories point to the same live Supabase project (`btdmhveaqssuuhyoyanz`) and integrate Razorpay for server-verified online payments.

This migration **is not a rewrite**. `Crave_IOS` already contains a solid production-oriented SwiftUI + MVVM + Clean foundation with `AppState`, protocol-backed Supabase repositories, SwiftData persistence (`CachedOutlet`, `CachedFoodItem`, `CartItemEntity`, `OrderEntity`, `OrderItemEntity`), server-authoritative Razorpay verification (`RazorpayService` + `CheckoutViewModel`), `VendorRules` validation, and **163 passing unit tests**. However, auditing `Crave` (`28a392b`) against `Crave_IOS` (`aa2c490` + WIP) reveals **three structural parity gaps**:

1. **Visual & Design Language Divergence:** Android shipped a cohesive Neo-Brutalist **"Paper + Ink"** editorial design system (`CravePaper` `#F5F1EA`, `CraveInk` `#1C1B1A`, `CraveOrange` `#FF5C35`, `CraveChartreuse`/`CraveLavender`/`CraveAqua`/`CraveSun`, `Space Grotesk` + `DM Mono`, `2dp` ink borders, hard `4dp × 5dp` offset shadows, `CraveBrutalCard`, `CraveHeading`, tilted `CraveBrandMark`, 2-column food cards). iOS currently mixes early `GagColors` (`#E8431A` on `#F9FAFB`) with an intermediate `Crave 2.0` palette (`#F4ECEC`/`#8D1B1B`/`Orbit-Regular`) and standard SwiftUI grouped lists.
2. **Management (Admin) Console Gap:** Android provides a 5-tab `ManagementShell` (`Overview`, `Orders`, `Operations`, `Analytics`, `More`) spanning 21 screens (`~49` files, `~8.8k` lines) with live `get_management_analytics`, review moderation, and PostgREST directory views. iOS `AdminFlow` only implements 2 tabs (`Overview` calling the dead `get_admin_stats` RPC, and `Outlets` open/close toggle).
3. **Student Feature & Flow Deltas:** Missing or incomplete on iOS: `OutletListScreen` ("All Outlets"), Student Support tickets (`ReportProblem`, `MyTickets`, `StudentTicket` — currently backend-blocked on unapplied `023_support_tickets.sql`), custom URL deep links (`gag://orders/{id}`, `gag://tickets/{id}`), push token infrastructure (also incomplete/unapplied on Android), Home `ActiveOrderCard`, Home collapsible 5-pill categories (`Show more`/`Show less`), OutletDetail category filter chips + Popular/Full Menu split + pre-order/closed banners, and several minor bugs/regressions across Vendor and Student screens.

---

## 2. Android Repository Architecture (Source of Truth)

### 2.1 Build, Stack & Configuration
- **Gradle Config (`app/build.gradle.kts`):** `applicationId = "com.srmfood.gag"`, `compileSdk = 35`, `targetSdk = 35`, `minSdk = 24`, `versionCode = 1`, `versionName = "1.0.0"`.
- **Product Flavors:** `mock` (`applicationIdSuffix ".mock"`, mock asset fallback), `staging`, `production`.
- **Key Dependencies:** Jetpack Compose + Material 3, Hilt (`@HiltViewModel`, `@AndroidEntryPoint`), Navigation Compose, Supabase-kt (`Auth`, `Postgrest`, `Realtime`, `Functions`), Razorpay Checkout SDK (`PaymentResultWithDataListener` on `MainActivity`), Room + DataStore, Coil image loading, Firebase Messaging (`GagFirebaseMessagingService`), ZXing/CameraX/MLKit dependencies declared in Gradle (note: CameraX/MLKit are not actually wired in `QRScannerScreen.kt`), Lottie dependency declared (no Lottie runtime usage verified in audited screens).
- **Manifest Permissions (`AndroidManifest.xml`):** `INTERNET`, `ACCESS_NETWORK_STATE`, `CAMERA`, `VIBRATE`, `POST_NOTIFICATIONS`, `RECEIVE_BOOT_COMPLETED`.
- **Notification Channel & Deep Links:** Channel `gag_orders`; deep links `gag://orders/{orderId}` and `gag://tickets/{ticketId}` routed in `NavGraph.kt` (gated on `studentLinksEnabled`).
- **Dark Mode Policy (`MainActivity.kt:41-47`):** Maps `ThemeMode.SYSTEM -> false` (paper-light default; dark mode is opt-in via theme switcher).

### 2.2 Bundled Visual & Font Assets (`Crave/app/src/main/res/`)
| Asset Category | Android Source Location | Usage in Android | iOS Reuse Plan |
|---|---|---|---|
| Display / Body Font | `res/font/space_grotesk.ttf` (variable weight: Regular–ExtraBold) | Primary UI font across all headings, cards, body copy | Copy TTF to `Crave_IOS/Core/DesignSystem/Fonts/` and register via `CTFontManagerRegisterFontsForURL` |
| Monospace / Eyebrow Font | `res/font/dm_mono_regular.ttf`, `dm_mono_medium.ttf` | Uppercase eyebrows (`GagEyebrowStyle`), prices, order numbers, metrics (`GagMonoStyle`) | Copy TTFs to `Crave_IOS/Core/DesignSystem/Fonts/` and register alongside `Space Grotesk` |
| Brand Mark | Code-drawn `CraveBrandMark` (tilted `-8°` orange rounded rect `"C"` + `"RAVE"` + `"✦"`) | Splash, Onboarding, Login, Home top chrome | Implement natively in SwiftUI in `CraveStyle.swift` |
| App Icon / Vector Drawables | `res/drawable/`, `res/mipmap-*/` | Launcher icons and inline vector illustrations | Audit vector assets; reuse app icon/illustrations or render crisp SwiftUI shapes |

---

## 3. Authoritative Visual & Design System Specification

To achieve **1:1 visual parity**, iOS must unify its split `GagColors`/`Crave 2.0` palette onto Android's **Paper + Ink** token system while preserving adaptive Dark Mode support (`ThemeManager`).

### 3.1 Color Tokens (`core/ui/theme/Color.kt`)
| Role | Token (Android) | Light Hex | Dark Hex | SwiftUI Integration Target |
|---|---|---|---|---|
| Canvas Background | `CravePaper` / `bg` | `#F5F1EA` | `#141312` | `GagColors.background` |
| Elevated Surface | `CraveWhite` / `surface` | `#FFFDF9` | `#1E1C1A` | `GagColors.surface` |
| Warm Secondary Surface | `CravePaperDeep` / `surfaceVar` | `#E9E1D5` | `#2A2724` | `GagColors.surfaceVariant` |
| High Surface / Pressed | `surfaceHigh` | `#DDD4C6` | `#353230` | `GagColors.surfaceHighest` |
| Primary Ink / Border | `CraveInk` / `onBg` | `#1C1B1A` | `#F5F1EA` (`#EFE9E0` onSurface) | `GagColors.ink` / `onBackground` |
| Muted Text | `CraveMuted` / `onSurfaceVar` | `#77716B` | `#A39C93` | `GagColors.onSurfaceVariant` |
| Dim Text | `onSurfaceDim` | `#A69E95` | `#6B655E` | `GagColors.onSurfaceDim` |
| Outline / Hairline | `CraveLine` / `outlineVar` | `#D8D0C6` / `#E6DFD4` | `#4A4540` / `#33302C` | `GagColors.outline` / `outlineVariant` |
| Brand Primary | `CraveOrange` (`OrbitLime`) | `#FF5C35` | `#FF5C35` | `GagColors.brandOrange` |
| Brand Pressed/Deep | `CraveOrangeDeep` | `#D94120` | `#D94120` | `GagColors.brandOrangeDark` |
| Pastel Rotations (`CraveTones`) | `CraveChartreuse`, `CraveLavender`, `CraveAqua`, `CraveSun` | `#D8FF44`, `#C5B5FF`, `#8FE8DD`, `#FFD44F` | Same tonal fills w/ high-contrast ink | `CraveTokens.tones` |
| Semantic Status | `OrbitSuccess`, `OrbitWarning`, `OrbitError`, `OrbitBlue` | `#4E8A1E`, `#D98A00`, `#C92A2A`, `#6C5CE7` | Adaptive contrast | `GagColors.success`, `warning`, `error`, `info` |
| Dietary Badges | `VegGreen`, `NonVegRed` | `#3F9B2B`, `#C92A2A` | Adaptive | `GagColors.vegGreen`, `nonVegRed` |
| Star Rating | `GagStarYellow` | `#F5A400` | `#F5A400` | `GagColors.amber` |
| Order Statuses | `Created/Expired`, `Placed`, `Accepted`, `Preparing` | `#8A8580`, `#6C5CE7`, `#8E7BE8`, `#E09A00` | Adaptive | `OrderStatusBadge` (fix `.accepted` & `.rejected`/`.expired` mapping) |

### 3.2 Typography, Shapes & Neo-Brutalist Primitives (`Typography.kt`, `Shape.kt`, `Spacing.kt`, `CraveStyle.kt`)
- **Typography Scale:**
  - `displayLarge` (`SpaceGrotesk` ExtraBold, `38pt`, tracking `-2.0`), `displayMedium` (`30pt` Bold, `-1.4`), `displaySmall`/`headlineLarge` (`24pt` Bold, `-1.0`), `headlineMedium` (`22pt` Bold), `headlineSmall` (`20pt` Bold), `titleLarge` (`18pt` SemiBold), `titleMedium` (`16pt` SemiBold), `titleSmall` (`14pt` Medium), `bodyLarge` (`16pt`), `bodyMedium` (`14pt`), `bodySmall` (`12pt`).
  - `GagEyebrowStyle`: `DMMono-Medium` `10pt` (line `14pt`, tracking `1.2`, uppercase).
  - `GagMonoStyle`: `DMMono-Medium` `13pt` (line `18pt`).
  - Must use SwiftUI `@ScaledMetric` / Dynamic Type `.relativeTo:` so accessibility scaling works cleanly.
- **Shapes & Spacing:**
  - Radii: `extraSmall = 4pt`, `small = 10pt`, `medium = 14pt`, `large = 18pt`, `extraLarge = 28pt`.
  - Page horizontal padding: `CravePagePadding = 17pt`; Spacing scale: `XS=4`, `S=8`, `M=12`, `L=16`, `XL/Content=20`, `XXL/Section=24`, `Huge=32`.
- **Required SwiftUI View Primitives (`CraveStyle.swift`):**
  - `CraveBrutalCard`: `CraveWhite` fill, `2pt` `CraveInk` stroke, `18pt` corner radius, hard solid offset shadow (`4pt × 5pt` `#1C1B1A`).
  - `CravePanel`: flat `1pt` `CraveLine` stroke, `16pt` corner radius.
  - `CraveHeading`: `DM Mono` uppercase eyebrow + bold title + optional `"actionText ↗"` button.
  - `CraveSticker`: `-2°` rotated pill tag with `CraveInk` border.
  - `CraveBlob`: `-10°` rotated circular accent badge with `2pt` ink border & `2pt × 3pt` offset shadow.
  - `CraveBrandMark`: `-8°` tilted rounded square `"C"` + `"RAVE"` + `#FF5C35` `"✦"`.
  - `CraveStateBadge`: `5pt` radius, `1pt` ink border status chip.
  - Custom bottom navigation indicator: `1pt` ink top border + animated `22pt × 3pt` `#FF5C35` pill above active tab icon (respecting `accessibilityReduceMotion`).

---

## 4. Complete Feature Inventory

### 4.1 Pre-Auth & Authentication
- **Splash:** Animated brand mark, backend check, session restore, live `profiles.role` & `is_active` validation (`AppState.launch()`).
- **Onboarding:** 3-page editorial walkthrough (`OnboardingScreen`) advancing to Login (`Complete Onboarding` persisted).
- **Login:** Email + password sign-in, password visibility toggle, Create Account navigation, (Android has hardcoded mock credentials card & no-op Forgot Password — do not replicate stubs; keep clean or wire real password reset if approved).
- **Register:** Student vs Vendor role selector; Vendor hides SRM Reg No and displays admin approval notice; self-profile insert deferred until verified email login (`role = PENDING_VENDOR` for vendor requests, `STUDENT` for others).
- **Pending Vendor Gate (`PendingVendorScreen`):** Dedicated holding screen blocking all vendor actions until admin promotes `PENDING_VENDOR` → `VENDOR`.

### 4.2 Student Experience (16+ Screens & Sheets)
- **Home (`HomeScreen`):** Greeting + date eyebrow, `SRMIST` campus pill, notification bell w/ unread badge, floating `Bag N ↗` pill, `OrderingModeSelector` (Pickup / Hostel Delivery) + `HostelAddressBanner`, live `ActiveOrderCard` for in-flight orders, collapsible 5-pill category grid (`Show more`/`Show less`), curated outlet rail, 2-column popular food grid.
- **Explore (`ExploreScreen`):** `EXPLORE / Find your bite.` header, search input, horizontal filter chips (`Food Type`, `Price`, `Category`, `Sort`) + filter bottom sheet, Category vibe grid (`LazyVGrid`), Campus Favorites grid, filtered search results.
- **Search (`SearchScreen`):** Dedicated search with dietary, max price, available-only, and sort filters backed by `search_food` RPC.
- **Outlet List & Detail (`OutletListScreen`, `OutletDetailScreen`):** All campus outlets directory (`OutletListScreen` missing on iOS); outlet hero header, open/closed/suspended banner, pre-order notice banner, delivery mode bar, horizontal category chips, `"Popular choices"` + `"Full menu"` sections, inline top-5 outlet reviews.
- **Food Detail (`FoodDetailScreen`):** Hero image + favorite heart toggle, veg/non-veg indicator, price/prep/rating/ingredients/calories, single- & multi-select `food_variants`/`food_variant_options`, review list + rating summary, sticky bottom quantity stepper + `Add to Cart`.
- **Single-Outlet Cart (`CartScreen`):** Strictly one outlet per cart (`enforce_cart_single_outlet` trigger + client conflict alert `"Clear & Add"`), item customization summary, qty stepper (1–10), remove/clear, subtotal + 5% GST breakdown, SwiftData offline persistence + bidirectional timestamped sync.
- **Checkout & Razorpay (`CheckoutScreen`):** Fulfillment card (Hostel Delivery address / Pickup Slot across 4 IST days with 15-min today lead time & stale-date guard), special instructions composer, GST summary, **ONLINE-only Razorpay payment**, server-authoritative `verify-razorpay-payment` gate (never clearing cart until verification succeeds), idempotent verify-retry & 300s sheet timeout escape hatch, Order Confirmed screen (`Track` / `Pickup QR` / `Done`).
- **Orders, Tracking & Pickup QR (`OrderHistoryScreen`, `OrderDetailScreen`, `LiveOrderTrackingScreen`, `PickupQRCodeScreen`):** Active (including `.created` unpaid) + Past order tabs/sections, order timeline, cancellation (`.placed`/`.created`), live Supabase Realtime status subscription on `public.orders`, `CoreImage` QR generation from `pickup_tokens`, post-`.pickedUp` food item & outlet review composer sheets.
- **Support, Favorites, Notifications, Profile & Settings:** Favorites list, Realtime notifications inbox + mark read, Profile header + Edit Profile (`name`, `phone`, `registration_number`) + quick links, Theme selector (`System`/`Light`/`Dark`), Help/FAQ + `mailto:` support, Student Support tickets (`ReportProblem`, `MyTickets`, `StudentTicket` — backend blocked on `023_support_tickets.sql`).

### 4.3 Vendor Experience (12 Screens)
- **Role Shell (`VendorFlow`):** Currently 7 tabs on iOS (overflows into "More") vs Android's organized 5-tab bar (`Dashboard`, `Orders`, `Menu`, `Scan` / `Analytics` + nested navigation). Needs consolidation into max 5 iPhone tabs.
- **Dashboard & Orders (`VendorDashboard`, `VendorOrders`, `VendorOrderDetail`):** Status summary tiles (must count `.placed`, `.accepted`, `.preparing`, `.ready`), incoming active orders, illegal-transition-safe RPC buttons (`vendor_accept_order`, `vendor_reject_order`, `vendor_start_preparing`, `vendor_mark_ready`), full order list w/ filters, customer & payment details, special instructions, inline QR scan launch when `.ready`.
- **Menu, Food Editor & Inventory (`VendorMenu`, `VendorFoodEditor`, `VendorInventory`):** Item listing with quick price/diet/availability toggles, tap-to-edit item details (currently disconnected in iOS `VendorMenuView`), `VendorRules`-validated Food Editor (creation + update), compare-and-set inventory editor (`untrackedThreshold = 100_000`, `0–99_999` stock, low threshold alerts).
- **QR Pickup Verification (`QRScannerScreen`):** Real `AVCaptureSession` QR scanner + manual token fallback on iOS calling `verify_pickup_token` RPC.
- **Analytics, Reviews, Outlet Settings & Pickup Slots:** Completed revenue/top items (`VendorAnalytics`), student food & outlet reviews + vendor replies + reply deletion (`VendorReviews`), outlet hours/phone/`daysOpen`/`is_open` editor (`VendorOutletSettings`), IST slot create/capacity-CAS/delete (`VendorPickupSlots`), Vendor Profile (`VendorProfile`).

### 4.4 Management / Admin Experience (21 Screens on Android vs 2 Tabs on iOS)
- **Android `ManagementShell` (5 tabs):**
  1. **Overview (`ManagementOverview`):** Executive KPI snapshot (`get_management_analytics`), pending vendor queue shortcut, open support/review flags, quick links to campus modules.
  2. **Orders (`ManagementOrders` → `ManagementOrderDetail`):** Campus-wide live orders feed, status/outlet/search filters, order breakdown & payment state.
  3. **Operations (`ManagementOperations`):** Hub linking to `InventoryDetail` (read-only stock monitor), `PickupSlotDetail` (read-only slot utilization), `LiveCampus` (active queue snapshot), `Support` / `TicketDetail` (blocked on `023`), `Reviews` moderation (`is_visible` toggles), `Content` (categories viewer), `Notifications` monitor.
  4. **Analytics (`ManagementAnalytics`):** Campus revenue, order volume, completion rate, outlet breakdown, daily trend (`get_management_analytics` from migrations `017` + `019`).
  5. **More (`ManagementMore`):** Hub linking to `Vendors` / `VendorDetail` (`PENDING_VENDOR` approval & outlet assignment), `Outlets` / `OutletDetail` (`is_open` + ordering controls), `Menu` / `FoodDetail`, `Payments` / `PaymentDetail`, `Users` / `UserDetail` (account lookup & `is_active` moderation).

---

## 5. Backend Architecture Summary & Migration Divergence

*(Full table/RPC/Edge Function/RLS matrices are in [`CRAVE_BACKEND_PARITY_REPORT.md`](file:///Users/rakshanadithyaa/Documents/Crave_IOS/CRAVE_BACKEND_PARITY_REPORT.md).)*

- **Project:** Supabase project ref `btdmhveaqssuuhyoyanz` (URL & anon key live in gitignored `Core/Config/Secrets.swift` on iOS and `local.properties` / `BuildConfig` on Android).
- **Auth & Roles:** Supabase GoTrue JWT (`auth.uid()`), `profiles` table (`STUDENT`, `VENDOR`, `ADMIN`, `PENDING_VENDOR`), trigger `prevent_role_escalation`.
- **Critical Migration Divergence (`012+`):**
  - Migrations `001`–`011` share the core schema (`profiles`, `outlets`, `categories`, `food_items`, `food_variants`, `food_variant_options`, `inventory`, `carts`, `cart_items`, `cart_item_customizations`, `pickup_slots`, `orders`, `order_items`, `order_item_customizations`, `payments`, `pickup_tokens`, `favorites`, `notifications`, `coupons`, `audit_logs`).
  - Live DB has Android migrations **`012_preorder_logic`**, **`013_vendor_registration`**, **`014_inventory_initialization`**, **`017_admin_analytics` + `019_analytics_trend` (`get_management_analytics`)**, **`018_food_reviews` (`reviews` + `review_replies`)**, and **`019_outlet_reviews` (`outlet_reviews` + `outlet_review_replies`)** deployed (verified against live probe record in `docs/ANDROID_AUDIT.md`, dated 2026-11-03).
  - Unapplied/Missing on live DB (404 / PGRST202): `023_support_tickets.sql` (`support_tickets`), `DRAFT_push_tokens.sql` (`push_tokens`), `014_category_outlets_qr_payment_guards.sql` (`get_outlets_for_category`), `get_admin_stats` (legacy iOS admin RPC), and `get_outlet_review_for_order` per `FEATURE_PARITY_MATRIX.md` (iOS calls it; live deployment status requires re-check).
  - Retired on iOS: `016_multi_outlet_checkout.sql` (`checkout_groups` / `place_orders_batch`) — iOS reverted to single-outlet cart parity in commit `56e2f8c`.
- **Razorpay Flow:** Edge Functions `create-razorpay-order` (reads order amount server-side, returns public `key_id` + `razorpay_order_id`) and `verify-razorpay-payment` (verifies HMAC signature, calls `mark_payment_verified`), plus `razorpay-webhook`.
- **Storage Buckets:** **None used** on either platform; images load via `image_url` strings.
- **Realtime:** `supabase_realtime` publication streams `public.orders` (live order tracking) and `public.notifications` (bell badge & inbox).

---

## 6. Feature Parity Matrix (Task 4 High-Level Summary)

*(Full 60-row screen-by-screen diff table is in [`CRAVE_ANDROID_IOS_PARITY_MATRIX.md`](file:///Users/rakshanadithyaa/Documents/Crave_IOS/CRAVE_ANDROID_IOS_PARITY_MATRIX.md).)*

| Feature | Android Implementation | Backend Dependency | Required iOS Implementation | Complexity |
|---|---|---|---|---|
| **Neo-Brutalist Visual System** | `CravePaper`/`CraveInk`/`CraveOrange` tokens, `Space Grotesk` + `DM Mono`, `CraveStyle.kt` shadows/borders/badges, `GagBottomNav` indicator | None (client UI) | Port `Space Grotesk` + `DM Mono` fonts, migrate `GagColors`/`AppTheme`/`CraveStyle.swift`, restyle shared components & tab indicator | **High** |
| **Splash, Onboarding & Auth** | `SplashScreen`, 3-card `OnboardingScreen`, `LoginScreen`, `RegisterScreen` (Student/Vendor), `PendingVendorScreen` | GoTrue Auth, `profiles` (`PENDING_VENDOR` RLS) | Restyle Auth screens to Neo-Brutalist Paper+Ink; keep iOS Confirm Password & immediate `PENDING_VENDOR` login route; add Refresh button on `PendingVendorView` | **Medium** |
| **Home Discovery Feed** | `HomeScreen`: top `SRMIST` + bell + `Bag N ↗`, `ActiveOrderCard`, `DeliveryMode` bar, collapsible 5-pill categories, outlet rail, 2-col popular food grid | `outlets`, `categories`, `food_items`, `orders`, `notifications`, `carts` | Add `ActiveOrderCard`, `Explore`/2-col food grid & collapsible 5-pill categories to `HomeView` + top `Discover` bar matching Android | **High** |
| **Explore, Search & Category View** | `ExploreScreen` (vibe grid, chips, filter sheet), `SearchScreen` | `search_food` RPC, `categories`, `food_items`, `favorites` | Restyle `ExploreView` & `SearchView` to 2-col Paper+Ink cards; fix `CategoryResultsView` `"optionss"` pluralization & filter count header; keep `CategoryResultsView` | **Medium** |
| **Outlet List & Outlet Detail** | `OutletListScreen` (all outlets), `OutletDetailScreen` (hero, closed/preorder banners, category chips, Popular vs Full menu, reviews) | `outlets`, `food_items`, `outlet_reviews`, `get_outlet_reviews` | Create `OutletListView` (missing); upgrade `OutletDetailView` with category filter chips, Popular/Full Menu split, closed/preorder banners & Neo-Brutalist header | **Medium** |
| **Food Detail & Customizations** | `FoodDetailScreen`: hero + heart, dietary, metadata, single/multi customizations, reviews, bottom bar qty+CTA | `food_items`, `food_variants`, `food_variant_options`, `favorites`, `get_food_reviews` | Fix `SwiftDataFoodCache` miss on search-opened favorites, 44pt favorite button target/accessibility, Paper+Ink styling | **Low** |
| **Single-Outlet Cart & Mode** | Single-outlet Cart + replace dialog, 5% GST, `OrderingMode` (`Pickup`/`Delivery`) + `HostelAddress` (`DataStore`) | `carts`, `cart_items`, `cart_item_customizations`, `enforce_cart_single_outlet` | Keep single-outlet SwiftData + bidirectional sync (`CartViewModel`); restyle `CartView` & `DeliveryModeComponents` to Paper+Ink; fix 44pt `QuantitySelector` targets | **Low** |
| **Pickup Scheduling & Pre-Order** | 4 IST dates, lead-time filter, slot utilization status badges, auto-select next open slot | `pickup_slots` (`slot_date`, `start_time`, `end_time`, `booked_count`, `status`) | Preserve `CheckoutViewModel` IST slot engine & timeout; restyle date/slot chips to Neo-Brutalist cards | **Low** |
| **Checkout & Razorpay Payment** | `CheckoutScreen` + `RazorpayManager`: server `create-razorpay-order` & `verify-razorpay-payment`, ONLINE-only UI | `place_order`, `create-razorpay-order`, `verify-razorpay-payment`, `cancelOrder` | Preserve superior iOS verification retry/300s timeout/hostel sheet CTA; fix Android email prefill bug (use `user.email`); surface shared `special_instructions` backend gap | **Low** |
| **Orders, Tracking & Pickup QR** | `OrderHistoryScreen`, `OrderDetailScreen`, `LiveOrderTrackingScreen`, `PickupQRCodeScreen` (ZXing) | `orders`, `pickup_tokens`, `supabase_realtime` (`public.orders`) | Wire `OrderDetailViewModel.applyStatus` to Realtime; fix `OrderTrackingView` statusHero copy for non-preparing states; preserve `OrderEntity.cancellationReason`; add `Done` button on `OrderQRView`; restyle Paper+Ink | **Medium** |
| **Reviews (Food & Outlet)** | Inline Food/Outlet review lists, `ReviewComposerBottomSheet`, `OutletReviewComposerBottomSheet`, vendor replies | `reviews`, `outlet_reviews`, `review_replies`, `outlet_review_replies`, 4 review RPCs | Restyle `ReviewsSectionView` & `ReviewComposerView` to Neo-Brutalist sheets; verify `get_outlet_review_for_order` availability on live DB | **Low** |
| **Favorites, Notifications, Profile & Help** | `FavoritesScreen`, `NotificationsScreen`, `ProfileScreen`, `SettingsScreen`, `HelpScreen`, `AboutScreen` | `favorites`, `notifications` Realtime, `profiles` | Fix `FavoritesView` live observation, `EditProfileSheet` error surfacing, `HelpView` Pay-at-Counter FAQ copy, `AboutView` interactive Privacy/Terms links; restyle Profile QuickActionCards & Settings | **Medium** |
| **Student Support & Deep Links** | `ReportProblemScreen`, `MyTicketsScreen`, `StudentTicketScreen`; `gag://orders/{id}`, `gag://tickets/{id}` | `023_support_tickets.sql` (**NOT deployed — 404**); push (`DRAFT_push_tokens.sql` unapplied) | Implement `.onOpenURL` + `Info.plist` URL scheme `gag://`; scaffold `StudentSupport` behind live capability detection (or gate cleanly until `023` is deployed) | **Medium** (Backend-Blocked) |
| **Vendor Portal (12 Screens)** | `VendorDashboard`, `Orders`, `OrderDetail`, `Menu`, `FoodEdit`, `Inventory`, `Outlet`, `Profile`, `Analytics`, `Reviews`, `QRScanner`, `Pending` | `vendor_*_order`, `verify_pickup_token`, `food_items`, `inventory` CAS, `pickup_slots` CAS, `review_replies`, `get_vendor_*reviews` | Consolidate 7 iOS tabs → ≤5 tabs; add Realtime/polling indicator & `.accepted` stat tile; wire `VendorMenuView` row tap → `VendorFoodEditorView(foodId:)`; fix `VendorReviewsView` sheet error & delete-reply UI; fix `VendorInventory`/slot Back buttons & whitespace parsing; move `AVCaptureSession.startRunning()` off main thread | **High** |
| **Management / Admin Console (21 Screens)** | `ManagementShell` (5 tabs): `Overview`, `Orders`, `Operations`, `Analytics`, `More` → Vendors/Outlets/Menu/Users/Payments/Reviews/Support/Content/LiveCampus/Inventory/Slots | `get_management_analytics` (`017`+`019`), `admin_toggle_outlet_status`, PostgREST reads/updates on `profiles`, `outlets`, `orders`, `payments`, `food_items`, `reviews`, `outlet_reviews`, `categories`; draft/unapplied `023` & `outlet_management_actions` | Replace dead `get_admin_stats` call with `get_management_analytics`; build `ManagementShell` (5 tabs) + `ManagementRepository` covering Overview, Orders + Detail, Operations Hub (Inventory/Slots/LiveCampus/Reviews/Content/Notifications/Support), Analytics, and More Hub (Vendors approval, Outlets CRUD/toggle + `actionError`, Menu/Food, Payments, Users) | **Very High** |

---

## 7. Proposed SwiftUI Architecture & Folder Structure

The proposed architecture **preserves and extends** `Crave_IOS`'s existing MVVM + Clean Architecture + `AppState` manual DI + SwiftData stores — **zero unnecessary rewrites**:

```text
Crave_IOS/
├── App/
│   ├── CraveApp.swift                  # Registers Space Grotesk + DM Mono + Orbit fonts; handles .onOpenURL(gag://)
│   ├── AppState.swift                  # Session, live profile/role validation, OrderingModeStore, deepLinkRoute
│   └── RootView.swift                  # Phase switching (.splash, .onboarding, .login, .main(role))
├── Core/
│   ├── Config/
│   │   ├── AppConfig.swift
│   │   ├── Secrets.swift               # Gitignored (never committed/logged)
│   │   ├── CachedModels.swift          # SwiftData @Model classes (+ cancellationReason persistence fix)
│   │   └── SwiftDataCaches.swift       # Multi-subscriber cart store + fixed Food/Outlet favorite sync
│   ├── DesignSystem/
│   │   ├── AppColors.swift             # Unified Paper+Ink + CraveTones + Adaptive Dark Mode tokens
│   │   ├── Typography.swift            # SpaceGrotesk + DMMono GagTypography + GagEyebrowStyle / GagMonoStyle
│   │   ├── AppShapes.swift             # Radii (4/10/14/18/28) & CravePagePadding (17pt)
│   │   ├── AppTheme.swift              # Shadows, strokes, dark-mode policy hooks
│   │   ├── Fonts/                      # SpaceGrotesk.ttf, DMMono-Regular.ttf, DMMono-Medium.ttf, Orbit-Regular.ttf
│   │   └── Components/
│   │       ├── CraveStyle.swift        # [NEW] CraveBrutalCard, CravePanel, CraveHeading, CraveSticker, CraveBlob, CraveBrandMark, CraveStateBadge, ActiveTabIndicator
│   │       ├── FoodItemCard.swift      # 2-col grid variant + horizontal/row variant
│   │       ├── DeliveryModeComponents.swift
│   │       ├── GagButton.swift / GagTextField.swift / GagTopBar.swift / GagStateViews.swift
│   │       ├── OrderStatusBadge.swift / OrderTimelineView.swift / QuantitySelector.swift (44pt targets)
│   │       ├── QRCodeView.swift / StarRatingView.swift / CategoryArtwork.swift / GagToast.swift
│   ├── Networking/
│   │   ├── SupabaseClientProvider.swift
│   │   ├── AuthService.swift / SupabaseAuthService.swift
│   │   └── OrderDTOs.swift / SupabaseDTOs.swift / ManagementDTOs.swift [NEW]
│   ├── Payment/
│   │   └── RazorpayService.swift       # Server-authoritative Checkout delegate
│   └── App/                            # Repository protocols + Supabase implementations
│       ├── AppRepositoryImpl.swift     # + management: ManagementRepository & support: SupportRepository
│       ├── ManagementRepository.swift  # [NEW] Protocol for ManagementShell screens
│       ├── SupabaseManagementRepository.swift [NEW]
│       ├── SupportRepository.swift     # [NEW] Protocol (graceful fallback when 023 not deployed)
│       ├── SupabaseSupportRepository.swift [NEW]
│       └── ... (existing Outlet, Food, Cart, Order, Notification, Payment, Admin, Review, VendorCatalog repos)
├── Domain/
│   └── Models/                         # Sendable structs (+ ManagementModels.swift [NEW], SupportModels.swift [NEW])
└── Feature/
    ├── Auth/                           # SplashView, OnboardingView, LoginView, RegisterView, RegistrationForm
    ├── Student/
    │   ├── StudentFlow.swift           # 5-tab Paper+Ink shell + pill indicator + deep link routing
    │   ├── HomeView.swift / ExploreView.swift / SearchView.swift / CategoryResultsView.swift
    │   ├── OutletListView.swift [NEW] / OutletDetailView.swift / FoodDetailView.swift
    │   ├── CartView.swift / CheckoutView.swift
    │   ├── OrderHistoryView.swift / OrderDetailView.swift / OrderTrackingView.swift / OrderQRView.swift
    │   ├── FavoritesView.swift / NotificationsView.swift / ProfileView.swift / HelpView.swift / SettingsView.swift
    │   ├── Support/ [NEW]              # ReportProblemView, MyTicketsView, StudentTicketView
    │   └── Reviews/                    # ReviewComponents, ReviewComposerView
    ├── Vendor/
    │   ├── VendorFlow.swift            # Consolidated ≤5 tabs + More/Profile hierarchy
    │   ├── PendingVendorView.swift / VendorDashboardView.swift / VendorOrdersView.swift / VendorOrderDetailView.swift
    │   ├── VendorMenuView.swift / VendorCatalogViews.swift / VendorScannerView.swift
    │   └── VendorAnalyticsView.swift / VendorReviewsView.swift / VendorSettingsViews.swift
    └── Admin/ (Management Console)
        ├── AdminFlow.swift             # Upgraded to 5-tab ManagementShell
        ├── ManagementOverviewView.swift [NEW] / ManagementAnalyticsView.swift [NEW]
        ├── ManagementOrdersView.swift [NEW] / ManagementOrderDetailView.swift [NEW]
        ├── ManagementOperationsHubView.swift [NEW] (Inventory, PickupSlots, LiveCampus, Reviews, Content, Notifications, Support)
        └── ManagementMoreHubView.swift [NEW] (Vendors/VendorDetail, Outlets/OutletDetail, Menu/FoodDetail, Payments/PaymentDetail, Users/UserDetail)
```

---

## 8. Migration Roadmap (12-Milestone Overview)

*(Full dependencies, screen checklists, acceptance criteria & verification commands are in [`CRAVE_IOS_MIGRATION_ROADMAP.md`](file:///Users/rakshanadithyaa/Documents/Crave_IOS/CRAVE_IOS_MIGRATION_ROADMAP.md).)*

1. **M1 — Project Foundation & Neo-Brutalist Design System:** Import `Space Grotesk` & `DM Mono`, unify `GagColors`/`AppTheme` on Paper+Ink tokens, build `CraveStyle.swift`, fix 44pt targets & `OrderStatusBadge` status colors.
2. **M2 — Backend Contract Alignment & Missing Repositories:** Replace `get_admin_stats` dependency with `get_management_analytics`, add `ManagementRepository` + `SupportRepository` (graceful 404 handling for unapplied `023`), fix `SwiftDataFoodCache` favorite miss & `Order.toEntity().cancellationReason`, fix the 2 existing compiler warnings (`AdminFlow.swift:67`, `VendorRulesTests.swift:693`), clean up `ReproTests.swift`.
3. **M3 — Pre-Auth, Auth & Pending Vendor Parity:** Restyle Splash/Onboarding/Login/Register/PendingVendor to Paper+Ink, preserve iOS Confirm Password & immediate `PENDING_VENDOR` routing, add Refresh status check on `PendingVendorView`.
4. **M4 — Home & Outlet Discovery:** Upgrade `HomeView` (`SRMIST` + `Bag N ↗` top bar, `ActiveOrderCard`, collapsible 5-pill categories, 2-col popular grid), build `OutletListView`, upgrade `ExploreView` & `SearchView`.
5. **M5 — Outlet Detail, Menu, Food Detail & Reviews:** Add category filter chips & Popular/Full Menu split + pre-order/closed banners to `OutletDetailView`, fix `CategoryResultsView` `"optionss"` bug, restyle `FoodDetailView` & `ReviewComposerView`, audit `get_outlet_review_for_order` live behavior.
6. **M6 — Cart & Hostel/Pickup Ordering Mode:** Preserve single-outlet SwiftData sync engine, restyle `CartView` & `DeliveryModeComponents` to Paper+Ink, ensure 44pt `QuantitySelector` buttons.
7. **M7 — Pickup Scheduling & Pre-Order Logic:** Preserve 4-day IST slot logic & timeout safety, restyle IST date chips & slot cards to Neo-Brutalist borders/badges.
8. **M8 — Checkout & Razorpay Server Verification:** Preserve ONLINE-only verification gate, retry logic, 300s timeout escape hatch, and hostel CTA; ensure `user.email` prefill; surface backend `special_instructions` RPC gap cleanly.
9. **M9 — Orders, Live Tracking, Pickup QR & Support:** Wire `OrderDetailViewModel.applyStatus` to Realtime, fix `OrderTrackingView` hero status copy, add `OrderQRView` dismiss button, add `gag://orders/{id}` & `gag://tickets/{id}` deep link routing, build `StudentSupport` views (live-activated when `023` deploys).
10. **M10 — Profile, Favorites, Notifications, Settings & Help:** Fix `FavoritesView` live updates, `EditProfileSheet` error surfacing, `HelpView` Pay-at-Counter FAQ text, `AboutView` interactive Privacy/Terms links, restyle Profile/Settings/Notifications.
11. **M11 — Vendor Portal Full Parity (12 Screens):** Consolidate `VendorFlow` to ≤5 tabs, fix `VendorDashboard` `.accepted` counter & Realtime/polling badge, wire `VendorMenuView` row tap → `VendorFoodEditorView(foodId:)`, fix `VendorReviewsView` sheet error + reply deletion + names, fix `VendorInventory`/slot Back buttons & whitespace trim, move `AVCaptureSession.startRunning()` to background queue.
12. **M12 — Management Console (21 Screens), Accessibility, Visual Diff & Release Prep:** Build 5-tab `ManagementShell` (Overview, Orders, Operations, Analytics, More + detail screens), run side-by-side Android `Pixel_8` AVD vs iOS `iPhone 17 Pro` Simulator screenshot diffs, complete VoiceOver/Dynamic Type/Dark Mode/Reduce Motion/Unit + E2E UI test passes.

---

## 9. Technical Risks & Verified Defects Inventory

### 9.1 Verified Android Defects (DO NOT Reproduce on iOS)
1. `LoginScreen.kt:183`: "Forgot Password?" button is a non-functional stub (`onClick = {}`).
2. `LoginScreen.kt:219`: Hardcoded "Mock Credentials" box renders inside `LoginScreen` UI.
3. `NavGraph.kt:150`: Post-login navigation skips `PENDING_VENDOR` routing (drops into `Home` until relaunch); iOS already handles `PENDING_VENDOR` immediately upon `signIn` — **keep iOS behavior**.
4. `CheckoutScreen.kt:515`: Razorpay `prefill.email` passes `cart.outletName` instead of user email — **keep user email on iOS**.
5. `OutletDetailScreen.kt:193` & `FavoritesScreen.kt:65`: `onRetry` error callbacks are empty no-ops.
6. `PickupQRCodeScreen.kt:113`: UI copy claims QR is *"valid for 10 minutes"*, contradicting 2-hour DB `expires_at` — display true `expiresAt`.
7. `SettingsHelpScreens.kt:361`: Terms of Service & Privacy Policy rows have empty click handlers.
8. `QRScannerScreen.kt:88`: Declares CameraX/MLKit in Gradle but implements manual paste-only input — **keep iOS `AVCaptureSession` + manual fallback**.
9. `ManagementMore` & several read-only Management detail screens (`ManagementInventoryDetail`, `ManagementPickupSlotDetail`, `ManagementOutletDetail`, `ManagementFoodDetail`, `ManagementUserDetail`, `ManagementLiveCampus`, `ManagementContent`, `ManagementNotifications`) explicitly mark mutations as Phase-1 read-only or have inline placeholder controls — implement real mutations where live RPC/RLS permits, and clearly gate unbacked ones rather than shipping fake buttons.

### 9.2 Verified Current iOS Defects (Must Fix During Migration)
1. **Dead Admin RPC:** `AdminDashboardViewModel` calls `get_admin_stats()`, which is missing from the live schema cache (`ANDROID_AUDIT.md:223`).
2. **Hidden Admin Error:** `AdminFlow.swift:92` omits `viewModel.actionError` on the `Outlets` tab.
3. **Broken Food Edit Path:** `VendorMenuView` never links to `VendorFoodEditorView(foodId: item.id)` and hides `Inventory` link when `items.isEmpty`.
4. **Vendor Reviews Bugs (`VendorReviewsView.swift:45`):** `actionError` renders behind the active reply sheet; `deleteVendorReply`/`deleteVendorOutletReply` have no UI button; item/outlet names omitted.
5. **Vendor Navigation & Parsing:** `VendorInventoryView`, `VendorOutletSettingsView`, `VendorPickupSlotsView` replace Back with leading `Done`; untrimmed `Int(...)` after trimmed validation; no slot delete confirmation dialog.
6. **Vendor Dashboard Stat Gap & Scanner Threading:** `.accepted` orders excluded from stat tiles; `AVCaptureSession.startRunning()` executes on the main thread.
7. **Vendor Tab Overflow:** 7 tabs on `VendorFlow` exceed iPhone's 5-tab bar.
8. **Student Bugs:** `CategoryResultsView.swift:160` `"optionss"` pluralization + unfiltered count header; `OrderDetailViewModel.applyStatus` unwired to Realtime; `OrderTrackingView` `statusHero` hardcodes `"Preparing your order…"` for non-ready states; `OrderQRView` lacks dismiss button; `Order.toEntity()` drops `cancellationReason`; `SwiftDataFoodCache` misses search-opened favorites; `EditProfileSheet` hides `viewModel.saveError`; `HelpView` FAQ #1 cites removed Pay-at-Counter; `QuantitySelector` (`32×32`) & `ExploreCategoryChip` (`38pt`) below 44pt target; `OrderStatusBadge` maps `.accepted` to blue instead of purple.

### 9.3 Shared Backend Security & Schema Risks (Out of Client Scope — Report to Owner)
1. **P0 — `mark_payment_verified` Security Hole:** In migrations `010`/`011`, `mark_payment_verified` is executable by `PUBLIC`/`authenticated` without ownership/state preconditions (`013_secure_mark_payment_verified_DRAFT.sql` and `DRAFT_payment_verification_lockdown.sql` are not deployed). `verify-razorpay-payment` Edge Function uses service role, so revoking public execute + enforcing state transitions server-side should be prioritized before production launch.
2. **Dropped Delivery / Special Instructions:** `place_order(p_cart_id, p_pickup_slot_id, p_payment_method)` has no `p_special_instructions` parameter; both Android and iOS build `"DELIVERY: ..."` strings and drop them on RPC invocation.
3. **Unapplied Backend Migrations (`023`, `014`, drafts):** Student Support (`023_support_tickets`), Push Tokens (`DRAFT_push_tokens`), Outlet Suspension (`DRAFT_outlet_suspension`), and `get_outlets_for_category` (`014`) return 404/absent on live probes (`ANDROID_AUDIT.md:209-227`).

---

## 10. Testing Strategy Summary

*(Full matrix, baseline counts, and E2E scripts are in [`CRAVE_IOS_TESTING_REPORT.md`](file:///Users/rakshanadithyaa/Documents/Crave_IOS/CRAVE_IOS_TESTING_REPORT.md).)*

- **Current Verified Baseline:** `xcodebuild test ... -only-testing:Crave_IOSTests` passed **163 / 163** unit tests in `4.524s` (0 failures, 2 compiler warnings). UI suite (`Crave_IOUITests`) was not executed in this read-only audit pass and awaits live-credentialed simulator/device verification during M3–M12.
- **Test Rules During Migration:** Keep every passing unit test green at every milestone; add regression tests for every fixed iOS bug (`CategoryResults` pluralization, `OrderEntity.cancellationReason`, `SwiftDataFoodCache` miss, `ManagementRepository` DTO decoding, `VendorRules` price-sheet enforcement); never run destructive live payments in automated tests (stop before Razorpay sheet or test against sandbox/fakes).

---

## 11. Unresolved Questions Requiring User Decision Before M1 Implementation

1. **Pre-Existing Uncommitted WIP (`Crave_IOS`):** Should we commit the 8 modified + 5 untracked WIP vendor/docs files onto a dedicated baseline commit before M1, or leave them on the working branch alongside migration commits?
2. **Dark Mode Default (`SYSTEM` Behavior):** Android forces `ThemeMode.SYSTEM -> false` (paper-light default even when OS is in Dark Mode, opt-in dark). Should iOS preserve native `.system` OS dark-mode following (matching `ThemeManager` & `AGENTS.md` Dark Mode requirement) or match Android's light-default `SYSTEM` behavior?
3. **Unapplied Backend Migrations (`023_support_tickets`, `013_secure_mark_payment_verified_DRAFT`, `014_category_outlets`, `DRAFT_push_tokens`, `place_order` `p_special_instructions`):** Will you deploy these SQL migrations to Supabase (`btdmhveaqssuuhyoyanz`) separately, or should iOS ship Student Support / Push / Delivery instructions with capability-aware feature gates until backend deployment?
4. **Management Scope Boundaries:** Android's `ManagementShell` includes several explicitly "Phase-1 Read-Only" sub-views (`LiveCampus`, `InventoryDetail`, `PickupSlotDetail`, `Content`, `Notifications`, `VendorDetail` notes). Should iOS match Android's exact read-only + live-mutation boundary cleanly without placeholders, or omit/hide unimplemented sub-actions?
5. **Dual-Screen Discovery (`CategoryResultsView` vs `ExploreView`):** Android navigates Home category taps into pre-filtered `ExploreScreen`, whereas iOS also has the custom `CategoryResultsView` (`Orbit` hero grouped by outlet). Should iOS keep `CategoryResultsView` alongside restyled `ExploreView`, or route category taps straight to `ExploreView` for strict 1:1 navigation parity?
6. **Student Account Deletion / Forgot Password:** Android has a no-op Forgot Password link and no in-app Account Deletion flow (required by Apple App Store Guideline 5.1.1(v) if shipping externally). Do you want real Supabase `resetPasswordForEmail` + Delete Account included in M3/M10, or deferred to a post-parity App Store hardening pass?
