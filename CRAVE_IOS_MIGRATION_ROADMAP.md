# CRAVE — 12-MILESTONE iOS MIGRATION ROADMAP

**Audit Date:** 2026-12-02  
**Target Repo:** `/Users/rakshanadithyaa/Documents/Crave_IOS` (`main @ aa2c490` + uncommitted WIP)  
**Reference Repo:** `/Users/rakshanadithyaa/Documents/crave_android/Crave` (`main @ 28a392b`, strictly read-only)

---

## 1. Git Protection & Workspace Hygiene Protocol

1. **Preserve Pre-Existing WIP:** Before starting M1 edits, resolve with the user whether to commit the existing 8 modified files and 5 untracked files (`VendorRules.swift`, `VendorRulesTests.swift`, `ReproTests.swift`, `docs/CRAVE_FOOD_CATALOG.md`, `docs/image_generation_manifest.json`) into a dedicated baseline commit on a migration branch (`git checkout -b feat/android-parity-migration`).
2. **Never Run Destructive Git Commands:** Never use `git reset --hard`, `git clean -fd`, or `git push --force`.
3. **Never Modify Android or Secrets:** Keep `/Users/rakshanadithyaa/Documents/crave_android/Crave` strictly read-only; never expose or commit `Crave_IOS/Core/Config/Secrets.swift`.

---

## 2. Side-by-Side Visual Reverse Engineering Protocol

Every UI milestone (M1–M12) is verified visually against the actual Android screens:
- **Android Reference Runner:** Launch AVD `Pixel_8` via `~/Library/Android/sdk/emulator/emulator -avd Pixel_8` + install prebuilt APK (`/Users/rakshanadithyaa/Documents/crave_android/Crave/app/build/outputs/apk/staging/debug/app-staging-debug.apk` or `production`) via `adb`, capturing screenshots cleanly for comparison.
- **iOS Target Runner:** Boot `iPhone 17 Pro` simulator (`45A8454C-58A1-48B3-A8AB-A74F06E8F787`, iOS 26.5) via `xcrun simctl` and verify light mode, dark mode (`-crave-appearance dark`), Dynamic Type (`AX3`), Reduce Motion, and VoiceOver labels.
- **Note:** Camera QR scanning (`VendorScannerView`) and live Razorpay production settlement require **real-device validation** alongside simulator UI/unit checks and must be explicitly labeled in every milestone sign-off.

---

## 3. Milestone Execution Plan

### Milestone 1: Project Foundation & Neo-Brutalist Design System
- **Dependencies:** User approval of audit deliverables & Theme/WIP decisions.
- **Scope & Files:**
  - Bundle `space_grotesk.ttf`, `dm_mono_regular.ttf`, and `dm_mono_medium.ttf` from Android `res/font/` into `Crave_IOS/Core/DesignSystem/Fonts/` and register in `CraveFonts.swift` (alongside `Orbit-Regular.ttf`).
  - Unify `Core/DesignSystem/AppColors.swift` (`GagColors`) onto Android Paper+Ink tokens (`CravePaper` `#F5F1EA`/`#141312`, `CraveWhite` `#FFFDF9`/`#1E1C1A`, `CraveInk` `#1C1B1A`/`#F5F1EA`, `CraveOrange` `#FF5C35`, `CraveChartreuse` `#D8FF44`, `CraveLavender` `#C5B5FF`, `CraveAqua` `#8FE8DD`, `CraveSun` `#FFD44F`), retiring split `#F4ECEC`/`#8D1B1B` intermediate tokens.
  - Update `Typography.swift`, `AppShapes.swift` (`4/10/14/18/28`, `CravePagePadding = 17`), and `AppTheme.swift`.
  - Create `Core/DesignSystem/Components/CraveStyle.swift` (`CraveBrutalCard`, `CravePanel`, `CraveHeading`, `CraveSticker`, `CraveBlob`, `CraveBrandMark`, `CraveStateBadge`).
  - Fix `OrderStatusBadge.swift` (map `.accepted` → `statusAccepted`, `.expired` → `statusExpired`) and raise `QuantitySelector` buttons & chips from `<44pt` to `≥44pt`.
- **Acceptance Criteria:** App compiles cleanly; font registration unit/smoke check verifies `Space Grotesk` + `DM Mono`; all shared buttons/badges/cards match Paper+Ink contrast in Light & Dark mode.
- **Verification:** `xcodebuild test -project Crave_IOS.xcodeproj -scheme Crave_IOS -destination "platform=iOS Simulator,id=45A8454C-58A1-48B3-A8AB-A74F06E8F787" -only-testing:Crave_IOSTests`.

### Milestone 2: Backend Integration, Caching Fixes & Compiler Hygiene
- **Dependencies:** M1 (or parallel non-UI prep).
- **Scope & Files:**
  - Create `Domain/Models/ManagementModels.swift`, `SupportModels.swift`, `Core/Networking/ManagementDTOs.swift`.
  - Create `Core/App/ManagementRepository.swift` + `SupabaseManagementRepository.swift` using live `get_management_analytics` (retiring dead `get_admin_stats`), PostgREST queries on `orders`, `profiles`, `outlets`, `food_items`, `inventory`, `pickup_slots`, `payments`, `reviews`, `outlet_reviews`, `categories`, `notifications`, and `admin_toggle_outlet_status`.
  - Create `Core/App/SupportRepository.swift` + `SupabaseSupportRepository.swift` with graceful 404/unapplied-table detection for `support_tickets` (`023`).
  - Wire `management` & `support` into `AppRepository` / `DefaultAppRepository.makeWithSwiftData`.
  - Fix `Order.toEntity()` in `SupabaseOrderRepository.swift:476-500` to persist `cancellationReason` into `OrderEntity`.
  - Fix `SwiftDataFoodCache` / `SupabaseFoodRepository.getFoodById` so favorites toggled from Search update server & cache consistently.
  - Fix existing 2 compiler warnings (`AdminFlow.swift:67` unused `outlets`, `VendorRulesTests.swift:693` actor isolation) and remove temporary `Crave_IOUITests/ReproTests.swift`.
- **Acceptance Criteria:** Zero compiler warnings; `DecodingTests` + new `ManagementRepository`/`OrderEntity` unit tests pass; `163+` unit tests green.

### Milestone 3: Pre-Auth, Authentication & Pending Vendor Gate
- **Dependencies:** M1, M2.
- **Scope & Files:** `SplashView.swift`, `OnboardingView.swift`, `LoginView.swift`, `RegisterView.swift`, `RegistrationForm.swift`, `PendingVendorView.swift`.
- **Implementation:**
  - Restyle Splash & 3-card Onboarding to Paper+Ink with `CraveBrandMark`, `CraveSticker`, `CraveBlob`.
  - Restyle Login & Register; keep iOS `RegistrationForm` Confirm Password & validation; keep instant `PENDING_VENDOR` routing on `signIn`.
  - **Do NOT port** Android's mock credentials card or no-op Forgot Password link (wire real reset or omit cleanly per user decision).
  - Add `"Check Approval Status"` refresh button to `PendingVendorView` (`appState.fetchProfile()`).
- **Acceptance Criteria:** Light/Dark screenshot parity vs Android Splash/Onboarding/Login/Register/PendingVendor; `RegistrationTests` + `test01_onboardingAndAuthSurfaces` + `test02_registerShowsVerifyDialog` pass.

### Milestone 4: Home & Outlet Discovery
- **Dependencies:** M1, M3.
- **Scope & Files:** `StudentFlow.swift`, `HomeView.swift`, `HomeViewModel.swift`, `OutletListView.swift` *(NEW)*, `ExploreView.swift`, `SearchView.swift`, `SearchViewModel.swift`.
- **Implementation:**
  - Upgrade `StudentFlow` tab bar with `1pt` ink top border & animated `22pt × 3pt` `#FF5C35` active indicator (`reduceMotion`-safe).
  - Rebuild `HomeView` matching `HomeScreen.kt`: greeting + date eyebrow, `SRMIST` pill + Bell + `Bag N ↗` top bar, `ActiveOrderCard` (tracking in-flight order), `DeliveryMode` bar, collapsible 5-pill categories (`Show more`/`Show less`), outlet horizontal rail (`See all ↗` → `OutletListView`), 2-column Popular food grid.
  - Create `OutletListView.swift` ("All Outlets") with open/closed & search filtering.
  - Restyle `ExploreView` (vibe grid + 2-col food cards + filter chips/sheet) & `SearchView` to Paper+Ink; raise `ExploreCategoryChip` ≥44pt.
- **Acceptance Criteria:** Side-by-side Home/OutletList/Explore/Search parity against Android AVD; `ExploreTests` + HomeViewModel unit tests pass.

### Milestone 5: Outlet Detail, Menu, Category Results, Food Detail & Reviews
- **Dependencies:** M1, M4.
- **Scope & Files:** `OutletDetailView.swift`, `CategoryResultsView.swift`, `FoodDetailView.swift`, `ReviewComponents.swift`, `ReviewComposerView.swift`.
- **Implementation:**
  - Upgrade `OutletDetailView`: Neo-Brutalist hero header, closed/suspended & pre-order banners, horizontal category filter chips, `"Popular choices"` + `"Full menu"` sections, inline outlet reviews.
  - Fix `CategoryResultsView.swift:160` `"optionss"` pluralization & filtered header count; apply Paper+Ink styling (or route via `Explore` per user decision).
  - Restyle `FoodDetailView`, customization chips, and `ReviewComposerView`; raise Favorite button to 44×44 with explicit VoiceOver label.
- **Acceptance Criteria:** Visual + interaction parity on Outlet Detail, Food Detail, Reviews; `FoodDetailViewModelTests`, `CategoryResultsTests` (+ regression test for pluralization), `ReviewTests` pass.

### Milestone 6: Cart & Hostel/Pickup Ordering Mode
- **Dependencies:** M1, M5.
- **Scope & Files:** `CartView.swift`, `CartViewModel.swift`, `DeliveryModeComponents.swift`.
- **Implementation:**
  - Preserve existing single-outlet SwiftData store, bidirectional timestamped sync (`CartSyncDecisionTests`), and `"Clear & Add"` outlet conflict flow (`SingleOutletCartTests`).
  - Restyle `CartView` rows/totals and `DeliveryModeSelector` / `HostelAddressBanner` / `HostelAddressSheet` from `Crave 2.0` (`#EADDDD`/`#8D1B1B`) to Paper+Ink.
- **Acceptance Criteria:** `CartMathTests`, `CartSyncDecisionTests`, `SingleOutletCartTests`, `SwiftDataCartStoreTests`, `DeliveryModeTests` pass; 44pt targets verified.

### Milestone 7: Pickup Scheduling & Pre-Order Logic
- **Dependencies:** M1, M6.
- **Scope & Files:** `CheckoutView.swift` (fulfillment/slots section), `CheckoutViewModel.swift`.
- **Implementation:**
  - Preserve existing 4-day IST date window, today lead-time (`15 min`) filter, stale-date cancellation guard, and 15s timeout.
  - Restyle date chips and `PickupSlotRow` status cards (`AVAILABLE`/`LIMITED`/`FULL`) to Paper+Ink `CraveBrutalCard` / `CraveStateBadge`.
- **Acceptance Criteria:** All slot unit tests in `CheckoutViewModelTests` & `CheckoutDeliveryTests` pass; IST boundary cases verified.

### Milestone 8: Checkout & Server-Verified Razorpay Flow
- **Dependencies:** M6, M7.
- **Scope & Files:** `CheckoutView.swift`, `CheckoutViewModel.swift`, `RazorpayService.swift`.
- **Implementation:**
  - Preserve all iOS safety invariants: ONLINE-only payment, cart NEVER cleared prior to `verify-razorpay-payment` success, verify-stage idempotent retry on same order, 300s sheet timeout + `"Cancel Payment"` escape hatch, quick `"Add Hostel Address"` sheet CTA, and valid `user.email` prefill.
  - Restyle Checkout form & Order Confirmed card (`Track` / `Pickup QR` / `Done`) to Paper+Ink.
- **Acceptance Criteria:** `CheckoutViewModelTests` (14/14) + `CheckoutDeliveryTests` (6/6) pass; `test03_fullStudentFlow` passes through Checkout pre-payment; manual real-device Razorpay test-mode verification checklist completed & labeled `[REAL DEVICE]`.

### Milestone 9: Orders, Live Tracking, Pickup QR, Deep Links & Support
- **Dependencies:** M1, M2, M8.
- **Scope & Files:** `OrderHistoryView.swift`, `OrderDetailView.swift`, `OrderDetailViewModel.swift`, `OrderTrackingView.swift`, `OrderQRView.swift`, `CraveApp.swift`, `Feature/Student/Support/*` *(NEW)*.
- **Implementation:**
  - Wire `OrderDetailViewModel.applyStatus(_:)` to Supabase Realtime `orders` stream.
  - Fix `OrderTrackingView` `statusHero` copy so non-`.ready` states display accurate labels (e.g., `"Order placed"`, `"Accepted"`, `"Preparing…"`, `"Cancelled"`, `"Picked up"`).
  - Add explicit toolbar `"Done"` dismiss button on `OrderQRView` (`OrderQRView.swift:7`); preserve true `expiresAt` copy (not Android's buggy "10 minutes" text).
  - Add `CFBundleURLTypes` (`gag://`) + `.onOpenURL` routing in `CraveApp` → `AppState` for `gag://orders/{id}` and `gag://tickets/{id}`.
  - Build `ReportProblemView`, `MyTicketsView`, `StudentTicketView` and `"Report a Problem"` link on `OrderDetailView` cleanly gated if backend `023_support_tickets` returns 404.
- **Acceptance Criteria:** Live Realtime order update verified; deep link URL unit tests + OrderViewModel unit tests pass.

### Milestone 10: Profile, Favorites, Notifications, Settings & Help
- **Dependencies:** M1, M4, M9.
- **Scope & Files:** `ProfileView.swift`, `ProfileViewModel.swift`, `FavoritesView.swift`, `NotificationsView.swift`, `SettingsView.swift`, `HelpView.swift`.
- **Implementation:**
  - Restyle `ProfileView` with Android QuickActionCards (Orders, Favorites, My Tickets, Settings, Help) and Neo-Brutalist avatar header.
  - Surface `viewModel.saveError` inside `EditProfileSheet`.
  - Ensure `FavoritesView` refreshes reliably after favorite mutations elsewhere.
  - Wire `NotificationsView` ticket deep links (`gag://tickets/{id}`) alongside `orderId`.
  - Update `HelpView` FAQ #1 to reflect ONLINE-only checkout; add confirmation dialog to `SettingsView` Sign Out; wire interactive Privacy/Terms destination or sheet in `AboutView`.
- **Acceptance Criteria:** Visual parity + zero non-functional buttons across Profile/Settings/Help/About/Favorites/Notifications.

### Milestone 11: Vendor Portal Complete Parity, Animations & Accessibility
- **Dependencies:** M1, M2.
- **Scope & Files:** All files in `Feature/Vendor/`.
- **Implementation:**
  - Consolidate `VendorFlow.swift` 7 tabs into ≤5 iPhone tabs (`Dashboard`, `Orders`, `Menu`, `Scan`, `More`/Profile+Analytics+Reviews+Settings) with Paper+Ink indicator.
  - `VendorDashboard`: count `.accepted` orders in KPI tiles, add quick outlet status card + optional custom rejection reason sheet + Scan CTA; Paper+Ink style.
  - `VendorOrders` & `VendorOrderDetail`: add status filter chips, slot/payment badges, refresh error display, full subtotal/tax/customer breakdown, inline QR scan CTA when `.ready`.
  - `VendorMenu` & `VendorFoodEditor`: wire row tap → `VendorFoodEditorView(foodId: item.id)`, always show `Inventory` access even when menu empty, enforce `VendorRules` in quick price-edit sheet, add search/filter.
  - `VendorInventory` & `VendorSettings`/`VendorPickupSlots`: restore navigation Back buttons (remove leading `Done` override on pushed screens), trim parsed `Int`s cleanly, add slot delete confirmation, align IST `DatePicker` lower bound, add `.refreshable` on Inventory.
  - `VendorScannerView`: move `session.startRunning()` off main thread, add Settings link on denied permission + torch toggle + verified order summary.
  - `VendorAnalytics`: add timeframe filter (Today / 7d / 30d / All) + AOV/cancelled metrics.
  - `VendorReviews`: render `actionError` & loading spinner inside the reply sheet, wire `deleteVendorReply` / `deleteVendorOutletReply` UI, display food item & outlet names.
  - Accessibility & Motion audit across all Student + Vendor screens (`accessibilityReduceMotion`, VoiceOver, Dynamic Type `AX3`, 44pt targets, Dark Mode).
- **Acceptance Criteria:** `VendorRulesTests` + new Vendor ViewModel tests pass; all 12 Vendor screens visually verified against Android.

### Milestone 12: Management Console, Integration Testing & Release Readiness
- **Dependencies:** M1, M2, M11.
- **Scope & Files:** `Feature/Admin/` (`AdminFlow.swift` → `ManagementShell` + 21 screens).
- **Implementation:**
  - Replace 2-tab `AdminFlow` with 5-tab `ManagementShell` (`Overview`, `Orders`, `Operations`, `Analytics`, `More`).
  - Build `ManagementOverviewView` + `ManagementAnalyticsView` powered by live `get_management_analytics` (`017`+`019`).
  - Build `ManagementOrdersView` + `ManagementOrderDetailView`.
  - Build `ManagementOperationsHubView` linking to `ManagementInventoryView`, `ManagementPickupSlotsView`, `ManagementLiveCampusView`, `ManagementReviewsView` (Food/Outlet + `is_visible` moderation), `ManagementContentView`, `ManagementNotificationsView`, `ManagementSupportView`/`Detail` (gated on `023` status).
  - Build `ManagementMoreHubView` linking to `ManagementVendorsView`/`Detail` (`PENDING_VENDOR` promotion/rejection), `ManagementOutletsView`/`Detail` (fixing omitted `actionError`, wiring `admin_toggle_outlet_status` & capability-checked suspension controls), `ManagementMenuView`/`FoodDetail`, `ManagementPaymentsView`/`Detail`, `ManagementUsersView`/`Detail`.
  - Execute full regression suite (`Crave_IOSTests` + `Crave_IOUITests`), side-by-side AVD vs Simulator screenshot verification, Instruments Time Profiler & Allocations check, and Real-Device Razorpay/Camera verification.
- **Acceptance Criteria:** Zero `get_admin_stats` references; all Management screens load live data cleanly without mock placeholders; all unit & UI tests pass; Instruments & real-device sign-off documented.
