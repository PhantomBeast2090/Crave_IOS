# Crave iOS — Complete Visual Language Evolution Report
**Crisp Paper + Ink Identity Paired with Layered Soft-Depth Elevation**

## 1. Executive Summary
Crave iOS evolved from a flat, hard-offset sticker UI into a **4-Layer Layered Depth Marketplace** that retains Crave's signature **crisp Paper + Ink border identity** (`GagColors.cardBorder`, 1.25pt–1.5pt) while introducing warm contact + ambient shadow pairs (`CraveElevation`), adaptive Night Market dark surfaces (`#141416` / `#1D1D20` with crisp warm-cream rims), semantic corner radii (`12pt` controls up to `30pt` floating chrome), boundary-breaking spatial hero plates, frosted `.ultraThinMaterial` action bars, and Reduce-Motion-aware spring feedback (`CraveMotion`).

All business logic, MVVM + Clean Architecture layering, manual `AppState` DI, server-authoritative Razorpay verification, single-outlet cart constraints, native `TabView` navigation (`app.tabBars.buttons` UI-test compatibility), and accessibility identifiers remain completely intact.

---

## 2. Design System Architecture (`Crave_IOS/Core/DesignSystem/`)

### 2.1 Color & Surface Tokens (`AppColors.swift`)
- **Canvas & Surfaces (Day Market vs. Night Market):**
  - `background`: `#E9E1D5` (Warm Cream Paper) / `#000000` (Midnight Dark)
  - `surfacePrimary` (`surface`): `#FFFDF9` / `#141416`
  - `surfaceElevated`: `#FFFFFF` / `#1D1D20`
  - `surfaceSubtle`: `#DFD5C5` / `#19191C`
- **Adaptive Crisp Borders & Warm Shadows:**
  - `cardBorder`: `#1C1B1A` @ `1.0` in light mode; `#F5F1EA` @ `0.48` in dark mode — preserves unmistakable Crave comic-editorial structure without muddy double-black outlines in Night Market.
  - `hairline`: `#1C1B1A` @ `0.08` light / `#FFFFFF` @ `0.11` dark for subtle internal dividers.
  - `shadowWarm`: `#261B12` espresso-tinted ambient shadow in light mode / `#000000` in dark mode (scaled safely by `1.45x` on dark elevated tiers).

### 2.2 Semantic Radius Scale (`AppShapes.swift`)
Tested monotonically in `CraveElevationTests.testSemanticRadiusHierarchyIncreasesFromControlsToFloatingChrome`:
- `radiusControl = 12`
- `radiusButton = 16`
- `radiusCard = 20`
- `radiusLargeCard = 24`
- `radiusSheet = 28`
- `radiusFloatingNav = 30`

### 2.3 Central 5-Level Elevation Engine (`CraveElevation.swift`)
Replacing hard-offset rectangular drop shadows (`offset(x: 4, y: 4)`) with dual-shadow contact + warm ambient lighting:
- **Level 0 (`level0`):** Grounded canvases and recessed tracks (`contactRadius = 0`, `ambientRadius = 0`).
- **Level 1 (`level1`):** Standard dish cards, outlet cards, and panels (`contactRadius = 2.5, contactY = 1, contactOpacity = 0.055`, `ambientRadius = 12, ambientY = 4, ambientOpacity = 0.095`).
- **Level 2 (`level2`):** Search inputs, hero campaign cards, active CTAs, and focus states (`contactRadius = 4, contactY = 2, contactOpacity = 0.07`, `ambientRadius = 17, ambientY = 7, ambientOpacity = 0.135`).
- **Level 3 (`level3`):** Floating cart tray bar, jump pills, and `.craveFloatingMaterial` toolbars (`contactRadius = 6, contactY = 3, contactOpacity = 0.095`, `ambientRadius = 28, ambientY = 11, ambientOpacity = 0.18`).
- **Level 4 (`level4`):** Compressed pressed/active state (`contactRadius = 2, contactY = 1`, `ambientRadius = 8, ambientY = 2`) paired with `CraveTactileButtonStyle` scale feedback.

Also provides `.craveSurface(level:radius:fill:borderColor:borderWidth:)` (defaulting to `borderWidth: 1.5` and `GagColors.cardBorder`), `.craveFloatingMaterial(radius:)` (`.ultraThinMaterial` + crisp top/bottom bars when `radius == 0`), and `CraveSoftChip`.

### 2.4 Core Primitives Upgraded
- **`AppTheme.swift`:** `gagCard()` routes through `.craveSurface(level: .level1, radius: GagShapes.radiusCard, fill: GagColors.surfacePrimary)`.
- **`CraveStyle.swift`:** `CraveBrutalCard`, `CravePanel`, `CraveSticker`, `CraveBlob`, and `CraveBrandMark` map legacy `GagColors.ink` borders to adaptive `cardBorder` + `CraveElevation` while preserving every call-site signature.
- **`GagButton.swift`:** Crisp `1.5pt` `cardBorder` frame + subtle top specular highlight gradient on primary CTAs + warm tinted `level2` shadow + `CraveTactileButtonStyle`.
- **`GagTextField.swift`:** Focus-reactive `@FocusState` ring transitioning between `1.5pt cardBorder` (`level1`) and `2.0pt brandOrange` (`level2`).
- **`QuantitySelector.swift`:** Recessed `surfaceSubtle` capsule (`1.25pt cardBorder`) housing elevated circular `−` / `+` controls with `.monospacedDigit()` and `.contentTransition(.numericText)`.
- **`DeliveryModeComponents.swift`:** Segmented `Pickup | Delivery` track with `matchedGeometryEffect` elevated thumb (`1.25pt cardBorder`), `.sensoryFeedback(.selection)`, and `.presentationCornerRadius(GagShapes.radiusSheet)` on `HostelAddressSheet`.
- **`FoodItemCard.swift`:** `88x88` framed dish photography (`1.25pt cardBorder`, `radiusButton`) over `level1` card elevation.
- **`CraveMotion.swift`:** Spring physics tokens + `CraveAnimatedAddButton` with crisp `1.5pt` border and tinted `level2` shadow + `.accessibilityReduceMotion` guards.
- **`CampusMarketKit.swift`:** Refined `RotatingStarburstBadge` (`innerRatio: 0.72`, `7.5pt` monospaced typography so `"LIVE QUAD"` / `"NIGHT OPEN"` sits comfortably inside the starburst), crisp `StallAwningStripe`, elevated `MarketThemeToggleButton`, and `FloatingMarketTrayBar` (`level3` dark espresso gradient + crisp `brandOrange` border).
- **`GagStateViews.swift`:** Unified empty/error/skeleton cards under `.craveSurface` / `cardBorder`.

---

## 3. Screen-by-Screen Coverage Across the Application
1. **Home (`HomeView.swift`, `HomeDiscoveryComponents.swift`):**
   - Overlapping boundary-breaking circular dish plate rising cleanly above the `178pt` campaign card with an interior clipped ambient halo (`clipShape` applied before `strokeBorder`).
   - Pictorial category strip with pastel aura rings + `1.5pt cardBorder` circles.
   - Crispy `homeSearchField` (`level2`), clean inline `VEG` toggle pill, sticky `.craveFloatingMaterial` compact bar on scroll, editorial outlet cards (`width: 218`, `6pt` awning), 2-column signature dishes grid, and `FloatingMarketTrayBar` above the native iOS 26 tab bar.
2. **Search & Explore (`ExploreView.swift`, `SearchView.swift`, `SearchComponents.swift`, `SearchResultsBodyView.swift`):**
   - Unified `ALL | DISHES | OUTLETS` `matchedGeometryEffect` segmented tabs, filter pills, Quad Map promo banner, `"What's the vibe?"` pictorial editorial grid, recent/trending discovery chips, and sheet corner radii (`radiusSheet`).
3. **Outlet & Category Flows (`CategoryResultsView.swift`, `OutletDetailView.swift`, `FoodDetailView.swift`, `OutletListView.swift`, `AllCategoriesView.swift`, `SpatialMarketMapView.swift`):**
   - Multi-outlet category accordion headers (`Outlet Name`, option count, lowest price, `Stall ↗` pill) and in-outlet menu categorization with Veg/Egg/Non-Veg filter pills, floating `Menu` / `Outlets (n)` `level3` jump buttons, parallax hero headers, and frosted `.craveFloatingMaterial` Dish Detail CTA bar.
4. **Cart & Checkout (`CartView.swift`, `CheckoutView.swift`):**
   - Consistent `AppTheme.screenBackground` across empty/loading/loaded cart states, single-stall chartreuse banner, itemized cards with `QuantitySelector`, frosted checkout action bar, pickup slot grid (`PickupSlotRow` with `2pt brandOrange` active highlight), and Special Instructions surface.
5. **Auth, Onboarding, Orders, Profile, Support (`OnboardingView.swift`, `LoginView.swift`, `RegisterView.swift`, `OrderDetailView.swift`, `ProfileView.swift`, `StudentSupportViews.swift`):**
   - Clean capsule onboarding indicators, `CraveBrutalCard` login/signup forms, elevated profile avatar medallion, crisp order item thumbnails, and support composer surfaces.
6. **Vendor & Admin (`VendorOrdersView.swift`, `VendorMenuView.swift`, `ManagementOrdersViews.swift`, `ManagementMoreViews.swift`, `ManagementOverviewAndAnalyticsViews.swift`):**
   - Consistent `cardBorder` + `CravePanel` Soft Depth across vendor order filter chips, menu toggles, and management dashboards.

---

## 4. Verification Summary

- **`[SIMULATOR]` Full Build Check (`iPhone 17 Pro Max`, iOS 26.5):**
  `xcodebuild build-for-testing -project Crave_IOS.xcodeproj -scheme Crave_IOS -destination 'platform=iOS Simulator,id=1424E5A9-D8FC-4217-8029-3818E6049FF5' CODE_SIGNING_ALLOWED=NO`
  → **`** TEST BUILD SUCCEEDED **`** (0 Swift compiler warnings, 0 errors across `Crave_IOS`, `Crave_IOSTests`, and `Crave_IOUITests`).
- **`[SIMULATOR]` Unit Tests (`iPhone 17 Pro Max`, iOS 26.5):**
  `xcodebuild test-without-building ... -only-testing:Crave_IOSTests`
  → **`Executed 218 tests, with 0 failures (0 unexpected)`** (`** TEST EXECUTE SUCCEEDED **`), including `CraveElevationTests` (`2 tests, 0 failures`).
- **`[SIMULATOR]` Visual Inspection Across Rendered Screens:**
  Rendered screenshots inspected directly via `read_file` for **Home (Day Market Light)**, **Home (Night Market Dark)**, **Explore**, **Category Results (Chicken Roll across 2 outlets)**, **Outlet Detail**, **Food Detail**, **Cart**, and **Login**, verifying crisp `cardBorder` rendering paired with Soft-Depth elevation, clean hero plate overlap, Day/Night contrast, and zero clipped text.
- **`[REAL DEVICE]` Physical iPhone Check:**
  Not run in this workspace session (Simulator-only verification completed).
