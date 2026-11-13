# Crave iOS Architecture

## Current implementation

Crave iOS is a native SwiftUI application using MVVM + Clean layering:

- `Crave_IOS/Core/App/` contains composition-root state, repository protocols,
  Supabase implementations, SwiftData cache adapters, and shared DTO mapping.
- `Crave_IOS/Domain/Models/` contains `Sendable` domain models and business
  value types.
- `Crave_IOS/Feature/` contains screen-level SwiftUI views and `@Observable`
  main-actor view models.
- `AppState` is the manual dependency-injection root. Production uses the
  SwiftData-backed repository graph; tests inject in-memory/fake repositories.
- Supabase and Razorpay remain the backend/payment boundaries. The client does
  not contain privileged secrets and payment verification is server-authoritative.

## Role routing

`RootView` routes authenticated users to student, vendor, admin, or the
`PENDING_VENDOR` approval gate. Vendor applications request the role through
auth metadata, while the profile row is created as `PENDING_VENDOR`; promotion
to `VENDOR` remains an administrator/server concern.

## Data authority

SwiftData is an offline cache only. Supabase tables, RLS policies, RPCs, and
Edge Functions remain authoritative for authentication, catalogue, carts,
orders, slot capacity, inventory, and payment verification.

## Known backend constraints

The deployed `place_order` signature is `place_order(UUID, UUID, TEXT)`. The
Android client also retains delivery/hostel preferences locally; iOS mirrors
that preference with `OrderingModeStore`. Any future change that persists
delivery instructions in orders must first be backed by a verified backend
contract or migration.
