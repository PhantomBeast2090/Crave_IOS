# Crave — Premium UI/UX Elevation, Motion System & Engineering Report

> **Scope:** Reference Visual Audit (Crave vs. Zomato vs. Swiggy), Independent Consumer App Research, Crave Motion Design System, Flagship Home Transformation, Detail/Cart/Navigation Upgrades, Asset Manifest, and Verified Simulator Build/Test Report.  
> **Repository:** [Crave_IOS](file:///Users/rakshanadithyaa/Documents/Crave_IOS) | **Deployment Target:** iOS 26.5 (`SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`)

---

## 1. Comparative Reference Screenshot Audit

Three live app screenshots were inspected directly: (1) **Crave Home**, (2) **Zomato Home**, and (3) **Swiggy Home**.

### 1.1 Visual Defects Identified in Pre-Elevation Crave Screenshot
1. **Top Navigation Bar Crushing Under iOS 26 Liquid Glass (`ToolbarItem` Capsule):** Placing both `CraveBrandMark` and a full `"SRMIST"` sticker inside `.topBarLeading` compressed the leading bar into clipped `[C]` and `[S]` circles while slicing off the bottom of `CraveBrandMark`.
2. **`FestivalMarqueeBanner` Text Overlap:** Hardcoding `cycle = 520` inside the `Canvas` ticker caused the repeating banner text (~620pt wide) to collide cleanly over itself on phone widths.
3. **Cart UI Redundancy:** Four simultaneous cart triggers appeared on Home (toolbar cart badge, hero `"Bag 1 ↗"` capsule, bottom floating tray bar, and bottom TabBar Cart tab), creating visual competition.
4. **Heavy Above-the-Fold Box Stack Before Hero:** Stacked rectangular boxes (Search field + `Pickup/Delivery` segmented box + `Deliver to hostel` box) pushed discovery below the fold, while the Main Stage hero featured a plain plastic juice cup (`Sweet Lime`) inside a bordered box rather than rich signature campus food photography.
5. **Boxed Rectangular Category Cards & Flat Outlet Placeholders:** Categories on Home wore heavy thick-bordered vertical boxes (whereas Zomato's category rail floats clean circular dishes on dark/neutral ground), and outlets without `imageUrl` fell back to a generic grey storefront SF Symbol box.

### 1.2 Competitor Observations — What Makes Zomato & Swiggy Feel Alive (and What to Skip)

| Dimension | Zomato Reference | Swiggy Reference | Crave Adaptation (Preserving Paper + Ink) |
|---|---|---|---|
| **Header & Location** | Edge-to-edge custom dark-blue/translucent top header (zero cramped UINavigationBar capsule), Search + inline `VEG` switch pill side-by-side. | Vibrant service strip, bright Search bar + compact `VEG` switch badge, clean tab bar. | Custom Paper+Ink atmospheric top header (`toolbar(.hidden, for: .navigationBar)`), full unclipped `CraveBrandMark` + `SRM KTR` sticker, Search bar + hardware-haptic **`VEG` Quick Toggle**, plus collapsing sticky bar on scroll. |
| **Hero Composition** | Immersive full-width horizontal illustrated campaign banner with pagination dots & depth. | Bold split hero promo artwork with crisp contrast & animated focus. | **3-Slide `CraveHomeCampaignCarousel`:** (1) Time-aware IST campus campaign (`Morning Tiffin` / `Lunch Rush` / `Evening Chaat & Chai` / `Night Market`) with layered dish photo, (2) Full-bleed **Signature Meal Spotlight** prioritizing solid meals over plain drinks, (3) **Spatial Quad Map** promo. |
| **Categories** | Frameless circular food photos resting cleanly above crisp short labels (4–5 visible at once). | Icon tabs + clean category switcher. | **Frameless `CravePictorialCategoryTile`** (70pt circular `CraveCategoryPhotoView` floating inside a subtle pastel aura ring, fitting 4.5–5 items across width with zero heavy box borders). |
| **Cards & Micro-UX** | Multi-column photography-first cards, instant inline add transitions, dark bottom scrims. | Food-dominant cover cards with crisp rating pills & inline toggle bars. | **`CraveEditorialOutletCard`** (signature food photography cover fallback + scroll-linked `.craveScrollDepthCard()` 3D depth) & **`CraveSignatureDishGridCard`** + **`CraveAnimatedAddButton`** spring checkmark flash & `.sensoryFeedback`. |
| **Deliberately Rejected** | Ad-heavy "AD" tags, cluttered 10-badge discount overlays, cartoon mascot takeover. | Fabricated `"80% OFF"` promo urgency & fake countdown timers. | Crave shows **zero fabricated discounts, ratings, or countdowns**. Every price, wait time, and open badge reflects verified backend state. |

---

## 2. Independent Product & Technical Research

- **Additional Apps Studied:** **Uber Eats** (scroll-reactive restaurant cover parallax & sticky header morphing), **DoorDash** (horizontal carousel `.scrollTransition` focus scaling + instant inline `Quick Add` checkmark feedback), **Airbnb** (custom top atmospheric header + frameless pictorial category strip), and **Starbucks iOS** (time-of-day contextual greeting + animated cart count transitions).
- **Apple SwiftUI Native Rendering APIs Evaluated (`iOS 26.5` Deployment Target):**
  - `.scrollTransition(.interactive, axis: .horizontal)` + `.rotation3DEffect` for GPU render-thread horizontal stall depth without layout thrashing.
  - `.visualEffect { view, proxy in ... }` for jitter-free vertical hero image parallax (`craveScrollParallax`).
  - `.onScrollGeometryChange(for: Bool.self)` for smooth, zero-jump sticky search reveal on Home.
  - `.contentTransition(.numericText(value:))` + `.monospacedDigit()` for rolling price & quantity counters across Home tray, `FoodDetailView`, `FoodItemCard`, and `CartView`.
  - `.symbolEffect(.bounce, value:)`, `.contentTransition(.symbolEffect(.replace))`, `.sensoryFeedback`, and `@Namespace` `matchedGeometryEffect` for tactile state continuity.
  - **Deliberately Rejected Third-Party Dependencies:** **Lottie / Rive** omitted because native SwiftUI (`Canvas`, `.visualEffect`, `.scrollTransition`, `.symbolEffect`, `TimelineView`) achieves 60/120fps motion with zero binary bloat or external package drift.

---

## 3. Independently Identified Improvements (12+ Concrete Elevations)

1. **Pixel-Measured `FestivalMarqueeBanner` Geometry:** Fixed the text collision bug dynamically using `resolved.measure(...)` so two ticker copies never overlap at any screen width or Dynamic Type scale.
2. **Elimination of System Nav Capsule Squish:** Replaced Home's `.topBarLeading` Liquid Glass squeeze with an unclipped custom Paper+Ink atmospheric top header.
3. **Inline `VEG` One-Tap Toggle Beside Home Search:** Inspired by both Zomato & Swiggy, students can toggle Veg-only dishes directly on Home with instant filtering + haptic feedback.
4. **Sticky Compact Search + Veg + Cart Bar on Scroll:** Uses `.onScrollGeometryChange` so scrolling past the fold reveals a crisp sticky quick-search & cart bar with zero layout jumps.
5. **Time-of-Day IST Campus Campaigns:** Adapts hero messaging and dish visual automatically between `Morning Tiffin`, `Lunch Rush`, `Evening Chaat & Chai`, and `Night Market`.
6. **Smart Signature-Dish Hero Selector (`HomeCampaignBuilder`):** Scores meal dishes above plain beverages so the flagship hero always showcases signature campus food (Biryani/Shawarma/Dosa/Paneer/Momos) when available.
7. **Frameless Pictorial Category Carousel:** Swapped heavy bordered category boxes on Home for circular food photography resting over tonal pastel aura rings.
8. **Photography-First Outlet Covers:** Eliminated empty grey SF Symbol outlet boxes by falling back cleanly to curated canonical food photography matched to each outlet's primary cuisine.
9. **Scroll-Linked 3D Stall Carousel Depth:** Horizontal stall cards apply subtle `.scrollTransition` scale + perspective yaw as they glide into and out of center focus.
10. **Bouncy Checkmark Flash & Haptic Add Button (`CraveAnimatedAddButton`):** Replaces static `+` circles with immediate spring press, brief chartreuse `"Added ✓"` confirmation flash, and medium impact haptic without blocking taps.
11. **Immersive Parallax Dish & Outlet Headers:** `FoodDetailView` (276pt) and `OutletDetailView` (204pt) feature scroll-linked cover parallax + bounced heart symbol effects.
12. **Branded Paper+Ink Shimmer Skeletons & Editorial Empty/Error Cards:** Replaced generic centered `ProgressView` spinners on Home, Outlet Menu, and Food Detail with layout-matching shimmer skeletons (`CraveHomeSkeletonView`, `CraveDishSkeletonList`), plus live Cart tab `.badge(cartBadgeCount)` and tab-switch haptics in `StudentFlow`.

---

## 4. Crave Motion Design System ([CraveMotion.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/DesignSystem/CraveMotion.swift))

| Token / Utility | Specification | Reduce Motion Behavior |
|---|---|---|
| `CraveMotion.press` | `.spring(response: 0.22, dampingFraction: 0.72)` | Disabled (`nil`) |
| `CraveMotion.card` | `.spring(response: 0.30, dampingFraction: 0.78)` | Disabled / `0.15s` opacity crossfade |
| `CraveMotion.category` | `.spring(response: 0.34, dampingFraction: 0.80)` | `0.15s` opacity crossfade |
| `CraveMotion.screen` | `.easeInOut(duration: 0.36)` | `0.15s` opacity crossfade |
| `CraveMotion.heroEntrance` | `.spring(response: 0.58, dampingFraction: 0.82)` | Opacity-only fade (`0pt` Y offset) |
| `CraveMotion.addToCart` | `.spring(response: 0.32, dampingFraction: 0.65)` | Direct state swap |
| `craveScrollDepthCard` | `.scrollTransition` scale `0.94..1.0`, `±4.5°` yaw | Identity (no scale/rotation) |
| `craveScrollParallax` | `.visualEffect` `±24pt` vertical parallax + gentle overscroll scale | Disabled (static framing) |
| `craveShimmer` | Linear diagonal highlight sweep (`1.25s`) | Static `0.65` opacity placeholder |

---

## 5. Image & Asset Manifest

- **Bundled Editorial Food Photography ([FoodPhotos.xcassets](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Assets.xcassets/FoodPhotos) & [DishPhotoCatalog.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/DesignSystem/Components/DishPhotoCatalog.swift)):**
  - **34 locally bundled `640×640` JPEG food assets** mapped deterministically across all 1,397 campus dishes, all Home/Explore/AllCategories tiles, and all outlet cover fallbacks (eliminating network pop-in and duplicate-work overhead while honoring `item.imageUrl` whenever uploaded to Supabase Storage).
  - Strict veg/non-veg classification guard prevents non-veg imagery from appearing on vegetarian items.
- **No external third-party dependencies added. No database migrations added or required.**

---

## 6. File Inventory & Verified Results

### Files Created
- [CraveMotion.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/DesignSystem/CraveMotion.swift)
- [HomeDiscoveryComponents.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Feature/Student/Home/HomeDiscoveryComponents.swift)
- [CRAVE_PREMIUM_UI_ELEVATION_REPORT.md](file:///Users/rakshanadithyaa/Documents/Crave_IOS/CRAVE_PREMIUM_UI_ELEVATION_REPORT.md)

### Files Modified
- [CampusMarketKit.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/DesignSystem/Components/CampusMarketKit.swift) (marquee width measurement fix + `FloatingMarketTrayBar` numeric/haptic polish)
- [GagStateViews.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/DesignSystem/Components/GagStateViews.swift) (editorial loading/empty/error states + `CraveHomeSkeletonView`, `CraveDishSkeletonList`)
- [FoodItemCard.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/DesignSystem/Components/FoodItemCard.swift) (84pt crisp photography + `CraveAnimatedAddButton` + numeric price transition)
- [HomeView.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Feature/Student/Home/HomeView.swift) (custom header, Veg toggle, sticky scroll search bar, campaign carousel, pictorial categories, editorial stall cards, discovery filter grid)
- [FoodDetailView.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Feature/Student/Home/FoodDetailView.swift) (parallax hero image, bounce heart symbol effect, rolling total, skeleton loader)
- [OutletDetailView.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Feature/Student/Home/OutletDetailView.swift) (parallax outlet cover with signature photo fallback, accordion haptics, skeleton loader)
- [CartView.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Feature/Student/Home/CartView.swift) (rolling numeric currency transitions + quantity update haptics)
- [StudentFlow.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Feature/Student/StudentFlow.swift) (live Cart tab badge + tab selection haptics)
- [ExploreTests.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOSTests/ExploreTests.swift) (`CraveMotionAndHomeTests`)

### Validation Status
- `[SIMULATOR]` Verified on **`iPhone 17 Pro Max`** (`1424E5A9-D8FC-4217-8029-3818E6049FF5`, iOS 26.5) and **`iPhone 17 Pro`** (`45A8454C-58A1-48B3-A8AB-A74F06E8F787`, iOS 26.5):
  - `xcodebuild test -only-testing:Crave_IOSTests` (`iPhone 17 Pro Max`): **213 tests executed, 0 failures, 0 Swift compiler warnings** (`TEST SUCCEEDED`, `6.160s`), including `CraveMotionAndHomeTests`, `OutletMenuCategorizerTests`, `SearchQueryParserTests`, `SearchRankingEngineTests`, and `UnifiedSearchViewModelTests`.
  - Full test build compiles `Crave_IOS`, `Crave_IOSTests`, and `Crave_IOUITests` cleanly with **0 Swift compiler warnings**.
- `[REAL DEVICE]` Physical iPhone hardware testing & Instruments profiling were not executed in this environment.
