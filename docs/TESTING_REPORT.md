# Crave iOS Testing Report

## 2026-11-04

### Unit tests

Command:

```text
xcodebuild test -project Crave_IOS.xcodeproj -scheme Crave_IOS \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  -only-testing:Crave_IOSTests CODE_SIGNING_ALLOWED=NO
```

Result: **97 tests passed, 0 failures**.

Coverage includes cart math and single-outlet conflicts, checkout/payment state
transitions, pickup-slot date filtering, search gating, category browsing,
reviews, SwiftData cart persistence, and food-detail customization rules.

The vendor catalog/inventory/outlet/profile increment also passed the same test
command and the application target compiled successfully. The new vendor writes are not
marked live-verified because no authenticated vendor account was available.

The admin Overview/Outlets shell also compiled and passed the unit suite. It
has not been exercised with an authenticated admin account.

### Integration and UI limits

No live authenticated order, Razorpay payment, vendor approval, or admin action
was performed in this validation run. Those flows require a valid test account
and payment/test-backend configuration. Anonymous review RPC probes are not
equivalent to authenticated student testing.

### Current blockers

- Support tickets and push notifications are not deployed in the shared
  Supabase project, matching the Android audit.
- Vendor/admin parity beyond the currently implemented dashboard, orders, menu,
  scanner, analytics, and outlet toggle remains in progress.
