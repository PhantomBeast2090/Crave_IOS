# FEATURE PARITY MATRIX — Android ⇄ iOS

- Android source of truth: commit `28a392b` (2026-11-03), audited in
  `docs/ANDROID_AUDIT.md`.
- iOS baseline: commit `993b0db` + M0 changes.
- **Status legend**
  - ✅ verified here (code inspected **and** a build/test/simulator evidence)
  - 🟡 implemented, compile-verified, not exercised end-to-end
  - ❌ missing
  - ⛔ blocked: backend object not deployed (do not fake it)
  - ➖ not applicable / dormant on Android too

A row is only ✅ when the behaviour was observed, not merely when a screen
exists. Rows marked ⛔ stay open until the referenced migration is applied.

---

## A. Auth & roles

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| A1 | Splash restores session, routes by role | `feature/auth/splash/` | `Core/App/SplashView.swift`, `AppState.swift`, `RootView.swift` | 🟡 |
| A2 | One-time onboarding gate | `OnboardingScreen.kt` | `Core/App/OnboardingView.swift` | 🟡 |
| A3 | Login with role hint, role routing | `LoginScreen.kt` | `Feature/Auth/LoginView.swift` | 🟡 |
| A4 | Student registration + email confirmation | `RegisterScreen.kt` | `Feature/Auth/RegisterView.swift`, `RegistrationForm.swift` | 🟡 live signup reaches backend and shows the verify dialog (simulator); confirmation link sign-in not exercised |
| A5 | **Vendor registration → `PENDING_VENDOR`** | `RegisterScreen.kt` (`RegistrationRole.VENDOR`), `SupabaseAuthRepository.kt:121` | `Feature/Auth/RegisterView.swift`, `RegistrationForm.swift`, `UserRole.assignedProfileRole`, `SupabaseAuthService.swift` | 🟡 role cards/notice/CTA/dialog verified on simulator; VENDOR metadata → `PENDING_VENDOR` unit-tested; live vendor application + approval not exercised |
| A6 | **Pending-vendor gate screen** | `VendorPendingScreen.kt` | `Feature/Vendor/PendingVendorView.swift`, `RootView.swift` | 🟡 implemented to Android copy/layout (breathing hourglass respects Reduce Motion, one-tap logout); live `PENDING_VENDOR` approval transition not exercised |
| A7 | Logout clears session, cache, realtime | `ProfileScreen.kt` | `AppState.signOut`, `StudentFlow` | 🟡 |
| A8 | Profile edit (name, phone, registration no.) | `ProfileScreen.kt` | `ProfileView.swift` | 🟡 |

## B. Discovery

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| B1 | Home feed: outlets, categories, search entry | `HomeScreen.kt` | `Feature/Student/Home/HomeView.swift` | 🟡 |
| B2 | **Orbit bottom nav: Discover · Explore · Orders · Cart · Profile** | `GagBottomNav.kt:71` | `StudentFlow.swift` — Discover · Explore · Orders · Cart · Profile; Favorites/Notifications moved to Profile + Home toolbar (Android: secondary destinations) | 🟡 build + unit-tested; simulator UI run blocked on credentials |
| B3 | Explore tab: search + veg/price/category/sort filters | `ExploreScreen.kt` (519 lines) | `Feature/Student/Search/ExploreView.swift` — pinned header/search/filter chips, discovery hub (categories + campus favourites), results list, 4 filter sheets | 🟡 unit-tested (`ExploreTests`); no signed-in simulator run |
| B4 | Debounced `search_food` | `SearchViewModel.kt` (400 ms, `MIN_QUERY=2`) | `SearchViewModel.swift` — 400 ms debounce, `minQuery = 2`, generation guard; unit-tested | 🟡 |
| B5 | Outlet list + detail catalogue | `OutletListScreen.kt`, `OutletDetailScreen.kt` | `HomeView` sections, `OutletDetailView.swift` | 🟡 |
| B6 | Food detail: variants, options, `extra_price` | `FoodDetailScreen.kt` | `FoodDetailView.swift` | 🟡 |
| B7 | Category → category results (never focuses search) | `ExploreScreen` + `Screen.createRoute(category)` | `CategoryResultsView.swift` | ✅ unit-tested (`CategoryResultsTests`) |
| B8 | Veg / non-veg from `food_items.is_veg` | `FoodDto`/`FoodMappers` | `FoodItem.isVeg`, `DietaryMappingTests` | ✅ unit-tested; live data backfilled |

## C. Cart

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| C1 | **One outlet per cart; confirm before clearing on conflict** | `ExploreScreen.kt:66-90`, `enforce_cart_single_outlet` | `Cart` single-outlet; `CartRepository.addItem` throws `.differentOutlet`; `replaceCart(with:)` after confirm; alert on OutletDetail / FoodDetail / Search / Favorites / CategoryResults | 🟡 unit-tested (`SingleOutletCartTests`); no signed-in run yet |
| C2 | Quantity +/−, remove, line totals | `CartScreen.kt` | `CartView.swift` | 🟡 |
| C3 | Per-item customizations with `extra_price` | `CartScreen.kt` | `CartItem.selectedCustomizations` | 🟡 |
| C4 | 5% tax + totals server-authoritative | `place_order` | `CartMath` mirrors server; checkout uses returned order | 🟡 |
| C5 | Cart persistence (Room) | `CartRepository` | SwiftData `CartItemEntity` + `SupabaseCartRepository` (one remote cart row; legacy multi-outlet rows pruned with a one-time notice) | 🟡 |
| C6 | Empty / error / retry states | `GagStateScreens` | `GagStateViews` | 🟡 |

## D. Pickup scheduling

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| D1 | **Four pickup dates (today + 3)** | `CheckoutScreen.kt:76-78` | `CheckoutViewModel.dateOptions` — 4 IST dates, labels Today/Tomorrow/`EEE, MMM d` (same as Android) | 🟡 unit-tested |
| D2 | **Expired slots filtered in IST** | `CheckoutScreen.kt:238-315` | `CheckoutViewModel.validSlots` / `startMinutes` (today only, IST) | 🟡 unit-tested |
| D3 | Auto-select first non-full slot | `CheckoutScreen.kt:97-120` | `CheckoutViewModel.defaultSlot` (15-min lead today, skips FULL) | 🟡 unit-tested |
| D4 | Guard stale responses when date changes | `CheckoutScreen.kt` | `loadSlots` discards responses whose requested date ≠ `selectedDate` | 🟡 unit-tested |
| D5 | `AVAILABLE / LIMITED / FULL` states | `PickupSlot.kt` | `PickupSlot.swift` | 🟡 |
| D6 | No indefinite loading after slot selection | manual guards | slot load 15 s timeout (`slotTimeout`), sheet wait 300 s + "Cancel Payment" escape | 🟡 unit-tested |

## E. Checkout & payments

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| E1 | `place_order` RPC, server prices/tax | `CheckoutViewModel.kt` | `CheckoutViewModel.swift` | 🟡 |
| E2 | Razorpay create-order → sheet → verify (HMAC) | `RazorpayManager.kt` | `RazorpayService.swift`, `SupabasePaymentRepository.swift` | 🟡 needs test keys/account |
| E3 | Cart never cleared before verification | Android state machine | `CheckoutViewModel` (tested) | ✅ unit-tested (`CheckoutViewModelTests`) |
| E4 | Failure / cancel keeps cart + order retry | Android | `paymentCancelled` / `error` states | ✅ unit-tested |
| E5 | Duplicate-payment prevention | stale-order cancel on retry | `pendingOrderId`, re-verify same order | ✅ unit-tested |
| E6 | `PAY_AT_COUNTER` support | backend supports; Android UI is ONLINE | iOS UI is ONLINE only (matches Android); backend path retained | ✅ matches Android (UI) |
| E7 | Special instructions + delivery composition | `CheckoutScreen.kt` section 03; `OrderingModeRepository.kt` | `CheckoutView` "Special Instructions"; `CheckoutViewModel.combinedInstructions` (`DELIVERY: … \| note`) | 🟡 UI + composition unit-tested; live `place_order` has no instruction parameter, so neither client persists it (Android drops it too) |

## F. Orders & pickup

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| F1 | Order history + filters | `OrderHistoryScreen.kt` | `OrderHistoryView.swift` | 🟡 |
| F2 | Order detail + confirmation mode | `OrderDetailScreen.kt` | `OrderDetailView.swift` | 🟡 |
| F3 | Live realtime tracking | `LiveOrderTrackingScreen.kt` | `OrderTrackingView.swift` | 🟡 |
| F4 | Status colours + timeline | `feature/orders/color` | `OrderStatusBadge`, `OrderTimelineView` | 🟡 |
| F5 | QR token rendering | `PickupQRCodeScreen.kt` | `OrderQRView.swift` | 🟡 |
| F6 | Cancellation rules | `OrderDetailScreen.kt` | `OrderDetailViewModel` | 🟡 |
| F7 | **Report problem / support ticket CTA** | `OrderDetailScreen.kt`, `feature/support/` | — | ⛔ backend 023 not applied |

## G. Reviews (live backend)

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| G1 | Food review list + rating summary | `ReviewViewModel.kt` | `ReviewsSectionView` in `FoodDetailView` (first 20, rating summary, vendor replies); `FoodDetailViewModel.loadReviews` | 🟡 unit-tested; live RPC probe: `get_food_reviews` exists (401 for anon) |
| G2 | Write/edit review from purchased order item | `ReviewComposerBottomSheet.kt` | `ReviewComposerView` + `OrderDetailView` per-item "Rate this food" / "Edit Review" when `status == .pickedUp`; create-vs-update routing unit-tested | 🟡 not exercised with a signed-in pickup order |
| G3 | Outlet review list + composer | `OutletReviewViewModel.kt` | `ReviewsSectionView` in `OutletDetailView` (first 5) + outlet card in `OrderDetailView`; `ReviewComposerView` outlet target | 🟡 **live gap**: `get_outlet_review_for_order` returns PGRST202 (function absent from schema cache) — editing an existing outlet review cannot be prefetched; list/create RPCs exist |
| G4 | Vendor replies (food + outlet) | `feature/vendor/reviews/` | — | ❌ (M2) |
| G5 | Management moderation / visibility | `ManagementReviewsScreen.kt` | — | ❌ (M3) |

## H. Vendor

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| H1 | Dashboard + quick actions | `VendorDashboardScreen.kt` | `VendorDashboardView.swift` | 🟡 |
| H2 | Orders feed + detail | `VendorOrdersScreen.kt` | `VendorOrdersView.swift`, `VendorOrderDetailView.swift` | 🟡 |
| H3 | Accept / reject / preparing / ready RPCs | `VendorDashboardViewModel` | `VendorOrderDetailViewModel` | 🟡 |
| H4 | Menu availability + diet + price | `VendorMenuScreen.kt` | `VendorMenuView.swift` | 🟡 |
| H5 | **Add / edit food item** | `VendorFoodEditScreen.kt` | `VendorCatalogViews.swift`, `SupabaseVendorCatalogRepository.swift` | 🟡 compile-verified; live vendor account not exercised |
| H6 | **Inventory + detail** | `ManagementInventoryScreen` / vendor inventory | `VendorInventoryView` / `SupabaseVendorCatalogRepository.swift` | 🟡 compare-and-set stock writes compile-verified; live vendor account not exercised |
| H7 | **Vendor outlet settings** | `VendorOutletScreen.kt` | `VendorOutletSettingsView`, `SupabaseVendorCatalogRepository.swift` | 🟡 compile-verified; live vendor account not exercised; pickup-slot CRUD remains |
| H8 | **Vendor profile** | `VendorProfileScreen.kt` | `VendorProfileView`, shared `ProfileViewModel` | 🟡 compile-verified; live vendor account not exercised |
| H9 | **Vendor reviews + replies** | `VendorReviewsScreen.kt` | `VendorReviewsView.swift`, `VendorReviewsViewModel.swift` | 🟡 compile-verified; live vendor account not exercised |
| H10 | QR scanner → `verify_pickup_token` | `QRScannerScreen.kt` | `VendorScannerView.swift` | 🟡 |
| H11 | Analytics | `VendorAnalyticsScreen.kt` | `VendorAnalyticsView.swift` | 🟡 |

## I. Management (ADMIN)

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| I1 | Management shell + 5 tabs | `ManagementShell.kt`, `GagBottomNav.kt:79` | `AdminFlow.swift` — Overview + Outlets shell; remaining management tabs not yet wired | 🟡 partial compile-verified |
| I2 | Overview | `ManagementOverviewScreen.kt` | `AdminFlow.swift` stats overview | 🟡 compile-verified; live admin account not exercised |
| I3 | Orders + detail | `ManagementOrdersScreen.kt`, `ManagementOrderDetailScreen.kt` | — | ❌ |
| I4 | Operations | `ManagementOperationsScreen.kt` | — | ❌ |
| I5 | Inventory + detail | `ManagementInventoryScreen.kt` | — | ❌ |
| I6 | Pickup slots + detail | `ManagementPickupSlotsScreen.kt` | — | ❌ |
| I7 | Analytics | `ManagementAnalyticsScreen.kt` | — | ❌ |
| I8 | Content | `ManagementContentScreen.kt` | — | ❌ |
| I9 | Live campus | `ManagementLiveCampusScreen.kt` | — | ❌ |
| I10 | Reviews moderation | `ManagementReviewsScreen.kt` | — | ❌ |
| I11 | Notifications | `ManagementNotificationsScreen.kt` | — | ❌ |
| I12 | Support queue + ticket | `ManagementSupportScreen.kt`, `ManagementTicketDetailScreen.kt` | — | ⛔ backend 023 |
| I13 | Vendors + detail | `ManagementVendorsScreen.kt` | — | ❌ |
| I14 | Outlets + detail | `ManagementOutletsScreen.kt` | — | ❌ |
| I15 | Menu + food detail | `ManagementMenuScreen.kt`, `ManagementFoodDetailScreen.kt` | — | ❌ |
| I16 | Payments + detail | `ManagementPaymentsScreen.kt` | — | ❌ |
| I17 | Users + detail | `ManagementUsersScreen.kt` | — | ❌ |
| I18 | Admin stats source | `get_management_analytics` (live) | `get_admin_stats` (not in live schema cache) | ❌ fix in M3 |
| I19 | Outlet open/closed toggle | `admin_toggle_outlet_status` | same RPC | 🟡 |

## J. Secondary & cross-cutting

| # | Behaviour | Android | iOS | Status |
|---|---|---|---|---|
| J1 | Favorites | `FavoritesScreen.kt` | `FavoritesView.swift` | 🟡 |
| J2 | Notifications + deep links | `NotificationsScreen.kt` | `NotificationsView.swift` | 🟡 |
| J3 | Settings / appearance | `SettingsHelpScreens.kt` | `SettingsView.swift` | 🟡 |
| J4 | Help / FAQ | `SettingsHelpScreens.kt` | `HelpView.swift` | 🟡 |
| J5 | **Delivery mode + hostel address** | `DeliveryModeComponents.kt`, `OrderingModeRepository.kt` | `OrderingMode.swift`, `OrderingModeStore.swift` (UserDefaults), `DeliveryModeComponents.swift`; selector + banner on Home/OutletDetail; checkout delivery section, address sheet, gating | 🟡 locally persisted + unit-tested; instruction transmission blocked by the deployed `place_order(UUID, UUID, TEXT)` RPC |
| J6 | Push notifications | FCM service + token RPC | — | ➖ dormant (backend draft) |
| J7 | Design system tokens | Compose theme | `GagColors`, `AppTheme`, `gagCard` | ✅ build + launch |
| J8 | Dark mode | Compose dark scheme | adaptive tokens | 🟡 |
| J9 | Accessibility labels / targets | Compose semantics | partial | 🟡 audit in M4 |
| J10 | App icon | legacy GaG icon | Crave brand icon (M0) | ✅ build |

---

## Blocked items (cannot be completed against the live project)

| Item | Blocker | Required action |
|---|---|---|
| Student support tickets, report problem, ticket detail | `023_support_tickets.sql` not applied (tables/RPCs 404) | apply + verify migration, then implement |
| Management support queue | same | same |
| Push notifications | `push_tokens` 404, `send-push` draft | deploy backend before client work |
| Multi-outlet cart | migration `016` unapplied; live `carts UNIQUE(user_id)` | **not pursued** — iOS matches Android's single-outlet rule |
| Outlet review edit prefetch | live `get_outlet_review_for_order(p_order_id)` missing (PGRST202); `get_outlet_reviews` and `outlet_reviews` exist | apply/reload migration 019's function, then verify; until then the outlet card always offers a new review |
| Anon access to review list RPCs | live `get_food_reviews` / `get_outlet_reviews` return 42501 for `anon` although migration 018/019 grant `anon` | not app-blocking (student session required); re-check grants if anonymous browsing is ever added |
| Delivery address / special instructions persistence | live `place_order(p_cart_id, p_pickup_slot_id, p_payment_method)` accepts no instructions (extra param → PGRST202); `orders.special_instructions` exists but is never populated by the RPC. Android has the same drop | backend function change required; do not invent a client-side column. Until then delivery mode/address remain device preferences and the composed text stays client-side |

## Verification procedure

1. Build + unit tests must be green before a row moves to ✅.
2. Live rows are exercised on the simulator with a real account against
   `btdmhveaqssuuhyoyanz`; mocked tests alone never justify ✅.
3. Record the observable (screen state, backend row, order status) in the row's
   note or in `TESTING_REPORT.md`.
4. Re-probe the backend after every migration.

---

## Progress log

### M0 — hygiene, branding, audit (2026-11-03)

- Xcode synchronized group now excludes `.gitignore` / `.DS_Store`
  (`PBXFileSystemSynchronizedBuildFileExceptionSet`); junk files deleted and
  `.gitignore` extended (`build/`, `DerivedData/`, `.DS_Store`, `._*`).
- Crave brand icon (dark ink + orange C + lime dot) generated at 1024×1024,
  no alpha; `AppIcon.appiconset/Contents.json` updated; icon confirmed present
  in the built `.app`.
- Verified with `xcodebuild build` + install/launch on iPhone 17 (iOS 26.5)
  simulator: login screen renders.
- Audits written: `docs/ANDROID_AUDIT.md`, this matrix.

### M1 (in progress) — student cart & checkout parity

- Cart refactored from multi-outlet sections to Android's **single-outlet**
  model: `Cart`, `CartItem`, `CartAddRequest`, `CartRepository.addItem /
  replaceCart`; `SlotMatcher` / `CartSlots.swift` removed; `CartSnapshot`
  collapses legacy local rows to the newest outlet and surfaces a one-time
  notice.
- "Different Outlet" confirmation (Android copy: *"Your cart contains items
  from a different outlet. Clear cart and add this instead?"*, **Keep Cart** /
  **Clear & Add**) wired into OutletDetail, FoodDetail, Search, Favorites and
  CategoryResults.
- Checkout reduced to one cart / one slot / one order: 4 IST dates, expired-slot
  filtering, 15-min lead auto-select, stale-date response guard, 15 s slot-load
  timeout; unpaid order kept on Razorpay-create failure and cancelled on retry;
  cart cleared only after verified payment. Payment UI now ONLINE-only, matching
  Android.
- Evidence: `xcodebuild test -only-testing:Crave_IOSTests` →
  **65 tests, 0 failures** (includes `SingleOutletCartTests`,
  `CheckoutViewModelTests`, `CartSyncDecisionTests`). App builds and launches on
  the simulator.
- **Not yet verified**: cart conflict and full checkout against the live
  backend — requires `UITEST_EMAIL` / `UITEST_PASSWORD` (confirmed student
  account). No live order was placed from iOS in this session.

### M1 (continued) — student reviews (G1–G3)

- Data layer: `Review.swift` (`FoodReview`, `OutletReview`, `ReviewReply`,
  `ReviewPage`, `ReviewDisplay`, `ReviewsState`), `ReviewRepository` +
  `ReviewRules`, `SupabaseReviewRepository` (tolerant DTOs, JSONB `null`
  handling, RPCs from migrations 018/019) wired through `AppRepository` and
  both repository factories.
- UI: `StarRatingView` / `StarRatingPicker`, `ReviewsSectionView` /
  `ReviewCardView`, `ReviewComposerView` (create + edit, 2000-char cap,
  rating required, generic failure copy).
- Screens: FoodDetail (inline first 20 + rating summary), OutletDetail (inline
  first 5), OrderDetail (per-item "Rate this food"/"Edit Review" and outlet
  card, only when `status == .pickedUp`; reviews prefetched after load and
  refreshed after the composer saves).
- Evidence: `xcodebuild test -only-testing:Crave_IOSTests` →
  **82 tests, 0 failures** (17 new: `ReviewRulesTests`,
  `ReviewComposerViewModelTests`, `ReviewPageTests`, `ReviewLoadingTests`).
  Build succeeds; reviews failure never hides a loaded dish/menu.
- Live probe (read-only, anon key): `get_food_reviews` and
  `get_outlet_reviews` exist but return 42501 for `anon`;
  `get_review_for_order_item` exists (401); **`get_outlet_review_for_order`
  is absent (PGRST202)**. `outlet_reviews` rejects anon table reads. No review
  was created, edited, or deleted against live data.
- **Not yet verified**: review list/composer with a signed-in student and a
  real picked-up order (`UITEST_EMAIL`/`UITEST_PASSWORD` still absent).

### M1 (continued) — Orbit navigation + Explore (B2–B4)

- `StudentFlow` rebuilt to Android's Orbit tabs: **Discover · Explore ·
  Orders · Cart · Profile**. Favorites and Notifications are now secondary
  destinations (Profile rows; Home keeps its bell/cart toolbar buttons), so
  the five tabs never collapse into a "More" menu.
- `SearchViewModel` extended into the single search pipeline used by both the
  pushed Search screen and Explore:
  - `MIN_QUERY = 2`, 400 ms debounce, trim before the RPC.
  - Android's gate: typing searches only at 2+ chars; a category searches
    immediately (blank query allowed); 1-char queries with a category keep
    prior results; clearing the category browses the whole catalogue.
  - Filter setters re-search only when a search is already active, so chips
    touched on the discovery hub stay inert.
  - Discovery state: categories + campus favourites (popular → all-food
    fallback, available only, ranked popular/reviews/rating/name, max 8),
    loaded once and independently.
- `ExploreView` (new): pinned eyebrow/`Find your bite.` header, bordered
  search field, horizontal filter chips (Clear · Food Type · Price · Category ·
  Sort), four filter sheets, discovery hub (`What's the vibe?` category grid +
  `Popular right now` cards), results list with Android's header copy, empty
  (`No bites found`) and error (`Couldn't load the menu. Try again.`) states,
  quick-add + different-outlet alert, 44 pt chip/row targets, dynamic type and
  dark-mode tokens.
- Deliberate divergence: Home category chips still open `CategoryResultsView`
  (existing, richer outlet-grouped screen) instead of switching the Explore
  tab; both browse the same catalogue, so no capability gap. Food cards keep
  the iOS list layout (Android uses a 2-column grid).
- Evidence: build succeeds; `xcodebuild test -only-testing:Crave_IOSTests` →
  **97 tests, 0 failures** (15 new `ExploreTests`: query gating, category
  searches, filter re-search rules, clear filters, error copy, chip labels,
  campus-favourite ranking/fallback/cap/unavailable filtering, discovery
  states).
- **Not yet verified**: actual tab/Explore rendering and push/pull flows in a
  signed-in simulator session (`UITEST_EMAIL`/`UITEST_PASSWORD` still absent).
  No live search was issued from the new screen.

### M1 (continued) — delivery mode + hostel address (J5)

- Domain: `OrderingMode` (PICKUP default / DELIVERY) and `HostelAddress`
  (`hostel`, `block`, `room`, optional `notes`) with Android's exact
  semantics: first three required, `displaySummary` =
  `"hostel • block • Room room"`, delivery instructions =
  `"DELIVERY: hostel, block, Room room[. Note: notes]"`, and checkout
  composition `"<address> | <free text>"`.
- Persistence: `OrderingModeStore` (`@Observable`, owned by `AppState`) uses
  `UserDefaults` (`crave.orderingMode`, `crave.hostelAddress.*`), default
  PICKUP, trims on save, survives relaunch, and is intentionally not cleared
  on sign-out (Android DataStore parity). No backend sync.
- UI (`DeliveryModeComponents.swift`): segmented Delivery/Pickup selector
  (ink fill in light, inverse in dark, 44 pt tabs), hostel banner with
  Add/Change, and a hostel address sheet (hostel, block, room, optional
  notes; Save disabled until required fields are non-empty). The selector +
  banner appear on Home and Outlet detail, mirroring Android's placement.
- Checkout: delivery snapshot at presentation (`CheckoutViewModel` init),
  "Delivery Details" section with address summary/Add/Change, free-text
  "Special Instructions" field (Android section 03), and
  `combinedInstructions` passed through `OrderRepository.placeOrder`.
  Placement is gated on a complete address with Android's copy
  ("Please add your hostel delivery address before placing the order.").
  Deliberate divergence: when delivery is selected without an address, the
  primary CTA reads "Add Hostel Address" **and opens the sheet**; Android's
  identical CTA is a disabled dead-end (`showAddressDialog` is declared but
  never used).
- Backend constraint (verified live, read-only): `place_order` accepts only
  `p_cart_id`, `p_pickup_slot_id`, `p_payment_method`; supplying
  `p_special_instructions` returns PGRST202. Android's Supabase repository
  accepts `specialInstructions` and silently drops it. iOS keeps the same
  contract and does **not** invent a column or RPC parameter; the delivery
  address/instructions therefore remain on-device. `orders.special_instructions`
  exists live but is never populated by the RPC.
- Evidence: build succeeds; `xcodebuild test -only-testing:Crave_IOSTests` →
  **112 tests, 0 failures** (15 new `DeliveryModeTests`: address
  completeness/summary/instruction formatting/trimming; store defaults,
  persistence, unknown-value fallback; delivery gating + Android error copy;
  composed instructions for delivery/pickup; address save unblocks placement;
  slot still required for delivery; mode switch removes the gate).
- Simulator: app installs and launches on iPhone 17 (iOS 26.5), login screen
  renders (dark mode). Home/Outlet/Checkout delivery UI could not be exercised
  end-to-end because no confirmed student credentials
  (`UITEST_EMAIL`/`UITEST_PASSWORD`) are available.
- Build unblock (pre-existing untracked M2 vendor WIP, not part of J5): moved
  `VendorPickupSlot` out of `VendorInventoryRow`, moved
  `VendorPickupSlotsViewModel`/`VendorPickupSlotsView` out of
  `VendorProfileView`'s `Form`, moved `SlotRow`/`SlotWrite` out of
  `OutletWrite`, and replaced a heterogeneous `update([String: Any])`
  dictionary with a typed `SlotCapacityWrite`. No vendor behavior was changed.

### M1 (continued) — vendor registration + pending gate (A5–A6)

- Registration model (`RegistrationForm.swift`): `RegistrationRole` carries
  Android's card copy/labels/role intent; `RegistrationForm` owns validation,
  trimmed submission metadata, CTA titles, the vendor approval notice, and the
  role-aware verification dialog. The SRM registration-number field is
  student-only and is never submitted for a vendor application — even when
  stale text remains in the hidden field.
- Validation messages match Android: "Name is required", "Email is required",
  "Enter a valid email address", "Password must be at least 8 characters".
  Errors stay hidden until the first submit, then update live.
- UI (`RegisterView`): student/vendor role cards with selected/checkmark
  states, vendor "requires admin approval after email verification" notice,
  role-specific CTA ("Create Account" / "Submit Vendor Application"), and the
  Android vendor dialog ("Vendor Application Submitted"). Includes a
  deliberate iOS-only confirm-password field (Android has one password field);
  it prevents a mistyped password from locking a new account and has no
  `.newPassword` content type so AutoFill does not show a second
  strong-password panel.
- Profile-role rule (`UserRole.assignedProfileRole`): first verified sign-in
  creates the profile from signup metadata; `requested_role == VENDOR` becomes
  `PENDING_VENDOR`, anything else (including absent/unknown/admin intent)
  becomes `STUDENT`. Unit-tested; the inline check in `SupabaseAuthService` now
  uses this rule.
- Sign-up contract: `SupabaseAuthService.signUp` always ends in
  `AppError.emailConfirmationRequired` and returns to login with the verify
  dialog, matching Android. If the backend returns a session (email
  confirmation disabled on the live project), it is signed out first so the
  app cannot enter the main flow without a profile. Profile creation remains
  deferred to the first verified sign-in because migration `007` dropped the
  `on_auth_user_created` trigger.
- Pending gate (`PendingVendorView`): Android's "Application Under Review"
  copy, orange hourglass in a tinted circle that breathes (disabled under
  Reduce Motion), review explainer card, and a one-tap Log Out. `RootView`
  still routes `PENDING_VENDOR` only here; no vendor data or actions load.
- Test seams: `-crave-reset-session` clears the persisted Supabase session at
  launch so auth surfaces are deterministic. UI tests also dismiss iOS's
  system "Use Strong Password?" panel via its close glyph before typing and
  scroll the form to reveal the confirm field.
- Evidence: build succeeds;
  `xcodebuild test -only-testing:Crave_IOSTests` → **126 tests, 0 failures**
  (14 `RegistrationTests`: role copy, validation, trimmed metadata,
  vendor→`PENDING_VENDOR` rule, verify-dialog copy, registration-number
  hiding). Simulator (iPhone 17, iOS 26.5):
  `test01_onboardingAndAuthSurfaces` and `test02_registerShowsVerifyDialog`
  both pass against the live project — vendor card shows the approval notice,
  hides the SRM field, renames the CTA, and a real sign-up produces the
  "Verify Your Email" dialog.
- **Not yet verified**: a live vendor application followed by a management
  approval (`PENDING_VENDOR` → `VENDOR`) and the pending gate on a real
  pending account; the confirmation email link itself was not followed.
