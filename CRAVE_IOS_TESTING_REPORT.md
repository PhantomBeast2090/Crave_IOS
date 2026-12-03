# CRAVE — iOS TESTING BASELINE & PARITY VERIFICATION REPORT

**Audit Date:** 2026-12-02  
**Execution Scope:** Read-only baseline verification (`Crave_IOSTests` on iOS Simulator). Zero source or test files were modified.

---

## 1. Verified Baseline Execution Record

### 1.1 Simulator Unit Test Run `[SIMULATOR]`
- **Command:**
  ```bash
  xcodebuild test -project Crave_IOS.xcodeproj -scheme Crave_IOS \
    -destination "platform=iOS Simulator,id=45A8454C-58A1-48B3-A8AB-A74F06E8F787" \
    -only-testing:Crave_IOSTests
  ```
- **Target Simulator:** `iPhone 17 Pro` (`id: 45A8454C-58A1-48B3-A8AB-A74F06E8F787`, iOS 26.5)
- **Result:** `** TEST SUCCEEDED **` — **Executed 163 tests, with 0 failures (0 unexpected) in 4.524 (4.687) seconds.**

### 1.2 Compiler Warnings Observed (2)
1. `Crave_IOS/Feature/Admin/AdminFlow.swift:67:37`: `immutable value 'outlets' was never used; consider replacing with '_' or removing it`
2. `Crave_IOSTests/VendorRulesTests.swift:693:37`: `call to main actor-isolated static method 'date' in a synchronous nonisolated context`

### 1.3 What Was NOT Executed in This Audit Pass
- **`Crave_IOUITests` (`AcceptanceTests.swift`, `ReproTests.swift`):** Not executed (credentialed UI tests require `UITEST_EMAIL`/`UITEST_PASSWORD`; `ReproTests.swift` is a stale temporary file referencing `"Home"` instead of `"Discover"`).
- **Real-Device Validation `[REAL DEVICE REQUIRED]`:** Live `AVCaptureSession` camera QR scanning (`VendorScannerView`), live Razorpay SDK sheet completion/capture in sandbox/live mode, and Instruments profiling on physical hardware were **not** executed.
- **Android Emulator Tests (`Pixel_8` AVD):** Not launched in this audit pass (reserved for M1–M12 side-by-side visual diffs).

---

## 2. Current Unit & UI Test File Inventory (`Crave_IOSTests/` & `Crave_IOUITests/`)

### 2.1 Unit Tests (XCTest, Fakes/In-Memory SwiftData)
| Test File | Verified Suite Focus | Notes |
|---|---|---|
| `Fixtures.swift` | Shared fakes (`FakeOrders`, `FakePayments`, `FakeCart`, `FakeSheet`, `StubOutlets`, `StubFood`, `StubNotifications`, `StubAdmin`, `FakeReviews`) | Core deterministic test harness |
| `CartMathTests.swift` (7) | Item total extras×qty, 5% GST, empty totals, order-independent `customizationKey`, prep estimate, `maxQuantity == 10` | Clean |
| `CartSyncDecisionTests.swift` (7) | Bidirectional cart sync (`resolveSync`), 60s skew outlet conflict, dedup merge, remote fallback | Clean |
| `SingleOutletCartTests.swift` (7) | `CartAddFlow.request` conflict check, `confirmReplace`, same-outlet add, `takeLegacyCartNotice` | Clean |
| `SwiftDataCartStoreTests.swift` (4) | In-memory `ModelContainer` CRUD, upsert quantity replace without duplication | Clean |
| `CheckoutViewModelTests.swift` (14) | Online verification gate, verify-stage idempotent retry on same order, pre-verify cancel stale order, 300s timeout abandon, 4 IST date options, 15m lead time, full-slot skip, stale-date discard | Strongest safety suite in repo |
| `DeliveryModeTests.swift` (15) | `HostelAddressTests` (5), `OrderingModeStoreTests` (4, isolated `UserDefaults`), `CheckoutDeliveryTests` (6) | Clean |
| `CategoryResultsTests.swift` (7) | `CategoryResultsViewModelTests` (6) + `DietaryMappingTests` (1) | Needs regression test for `"optionss"` / filter header fix |
| `DecodingTests.swift` (14) | Tolerant DTO decoding (`OutletDto`, `FoodItemDto`, `CategoryDto`, `OrderDto`, `NotificationDto`, `SystemStats`, enums) | Missing Management/Support DTO coverage (not built yet) |
| `ExploreTests.swift` (15) | `ExploreSearchGatingTests` (9) + `ExploreDiscoveryTests` (6) | Clean |
| `FoodDetailViewModelTests.swift` (5) | Required group gating, single/multi-select pricing, unavailable gate | Clean |
| `RegistrationTests.swift` (13) | Student/Vendor role copy, `UserRole.assignedProfileRole`, `PENDING_VENDOR` mapping, password/confirm/email validation | Clean |
| `ReviewTests.swift` (16) | `ReviewRulesTests` (3), `ReviewComposerViewModelTests` (5), `ReviewPageTests` (3), `ReviewLoadingTests` (5) | Clean |
| `VendorRulesTests.swift` (36+) | `VendorRules` (food/stock/IST slots/overlap/CAS/hours/phone) + ViewModel tests via `FakeVendorCatalog` *(untracked WIP)* | 1 actor-isolation warning at line `693` |
| **Total Executed** | **163 tests, 0 failures** | Verified via `xcodebuild test` |

### 2.2 UI Tests (`Crave_IOUITests/`)
- `AcceptanceTests.swift` (`CraveAcceptanceTests`): 4 live-backend tests (`test01_onboardingAndAuthSurfaces`, `test02_registerShowsVerifyDialog`, `test03_fullStudentFlow`, `test04_darkModeWalkthrough`). Uses `-crave-appearance` and pixel luminance verification; `XCTSkip`s credentialed flows if env creds absent.
- `ReproTests.swift`: Temporary file referencing stale `"Home"` tab (`Delete after use` comment). Schedule removal in M2.

---

## 3. Critical Coverage Gaps (Modules Without Unit Tests)

1. **Student ViewModels:** `HomeViewModel`, `CartViewModel`, `OrderHistoryViewModel`, `OrderTrackingViewModel`, `OrderQRViewModel`, `NotificationsViewModel`, `ProfileViewModel`, `QuickAddHelper`.
2. **Core Auth / State / Deep Links:** `AppState` (session restore, role fallback/re-validation, `signOut` cleanup, `gag://` routing), `SupabaseAuthService` (GoTrue error code mapping).
3. **SwiftData Caches:** `Order.toEntity()` (`cancellationReason` regression), `SwiftDataFoodCache` / `SwiftDataOutletCache`.
4. **Vendor ViewModels:** `VendorDashboardViewModel` (polling + `.accepted` tile + actions), `VendorOrdersViewModel` (status filter chips), `VendorReviewsViewModel` (reply + delete reply + errors), `VendorScannerViewModel`, `VendorAnalyticsViewModel`.
5. **Management / Admin:** `AdminDashboardViewModel` (and all upcoming M12 `Management*ViewModel`s + `ManagementRepository` + `SupportRepository`).

---

## 4. End-to-End Parity Verification Matrix (14 Critical Workflows)

| # | Workflow | Verification Method | Target Environment | Pass Criteria |
|---|---|---|---|---|
| **W1** | Onboarding → Sign Up (Student & Vendor) | Unit (`RegistrationTests`) + UI (`test01`, `test02`) | Simulator | Role toggle hides/shows reg no; confirm password enforced; alert shown without exposing session |
| **W2** | Pending Vendor Gate (`PENDING_VENDOR`) | Unit (`AppState` + `RegistrationTests`) + UI | Simulator | Immediate gate on login (not Home); `"Check Approval Status"` re-fetches `profiles.role`; Sign Out cleans session |
| **W3** | Home Discovery + Outlet List | Unit (`HomeViewModel`) + Screenshot diff vs `Pixel_8` | Simulator vs AVD | Top `SRMIST` + `Bag N ↗`, `ActiveOrderCard`, 5-pill expand/collapse, `OutletListView`, 2-col popular grid |
| **W4** | Explore, Search & Category Filter | Unit (`ExploreTests`, `CategoryResultsTests`) + UI | Simulator vs AVD | `search_food` params accurate; no `"optionss"` typo; chips ≥44pt; dietary + price filters accurate |
| **W5** | Outlet Detail & Category/Popular Split | Unit (`OutletDetailViewModel`) + Screenshot diff | Simulator vs AVD | Category filter chips, `"Popular choices"` vs `"Full menu"`, closed/pre-order banners, reviews load |
| **W6** | Food Detail, Favorites & Single-Outlet Cart Conflict | Unit (`FoodDetail`, `SingleOutletCart`, `SwiftDataCartStore`) + UI | Simulator | Required customization gate; search-opened item favorite updates both server & cache; cross-outlet `"Clear & Add"` conflict alert |
| **W7** | Hostel Delivery vs Pickup Mode & IST Slot Selection | Unit (`DeliveryModeTests`, `CheckoutViewModelTests`) + UI | Simulator | 4 IST dates, 15m lead time, full-slot skip, hostel quick-edit CTA on Checkout |
| **W8** | Server-Authoritative Razorpay Checkout Safety | Unit (`CheckoutViewModelTests`) + Manual Test Mode | Simulator (pre-sheet) + **Real Device** | Cart NEVER cleared prior to `verify-razorpay-payment` success; verify-retry preserves same order; `user.email` prefill |
| **W9** | Live Order Tracking, Cancel & Pickup QR | Unit (`OrderTracking`, `OrderDetail`, `OrderQR`) + Live Realtime | Simulator | `OrderDetailView` & `OrderTrackingView` update live; statusHero reflects status; QR `Done` dismisses + shows real expiry; `cancellationReason` cached |
| **W10** | Food & Outlet Reviews (Student + Vendor) | Unit (`ReviewTests`, `VendorReviewsTests`) | Simulator | Student create/edit after `.pickedUp`; vendor reply, delete reply & inline sheet errors verified |
| **W11** | Deep Links (`gag://orders/{id}`, `gag://tickets/{id}`) & Support Gate | Unit (`DeepLinkParserTests`) + `xcrun simctl openurl` | Simulator | Routes authenticated student to order/ticket; ignores invalid/other-role links; Support handles `023` 404 cleanly |
| **W12** | Vendor Orders, Menu, Inventory, Slots & QR Scan | Unit (`VendorRulesTests` + VM tests) + Manual | Simulator + **Real Device** (Camera) | ≤5 tabs; `.accepted` KPI counted; menu row opens editor; Back button intact; QR scanner runs off main thread |
| **W13** | Management 5-Tab Console & Analytics | Unit (`ManagementRepositoryTests` + VM tests) + Manual | Simulator vs AVD | `get_management_analytics` loads (no `get_admin_stats`); all 21 sub-screens wired w/ truthful read-only or live mutation |
| **W14** | Accessibility, Dark Mode, Reduce Motion & Performance | UI Walkthrough (`test04`) + Accessibility Inspector + Instruments | Simulator + **Real Device** | Light/Dark luminance checks; Dynamic Type `AX3` zero clipping; VoiceOver labels; 44pt targets; zero Instruments leaks/hangs |

---

## 5. Visual & Accessibility Sign-Off Protocol

1. **Screenshot Diffs (M1–M12):** Capture identical screens on Android `Pixel_8` AVD (`adb exec-out screencap -p`) and iOS `iPhone 17 Pro` Simulator (`xcrun simctl io booted screenshot`) in Light and Dark appearance for direct side-by-side layout, color, border, shadow, typography, and spacing review.
2. **Design System Checks:** Verify `Space Grotesk` and `DM Mono` render in screenshots (not system San Francisco fallback), `CraveInk` `#1C1B1A` `2pt` borders and `4pt × 5pt` shadows appear on brutalist cards, and active tab pill aligns above selected tab icons.
3. **Never Claim Pass Without Post-Edit Verification:** Every milestone report must distinguish `[UNIT]`, `[SIMULATOR UI]`, `[VISUAL DIFF vs AVD]`, and `[REAL DEVICE]`, explicitly listing any skipped or gated scenarios (e.g., `023_support_tickets` 404).
