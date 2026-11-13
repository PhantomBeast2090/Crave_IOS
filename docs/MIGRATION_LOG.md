# Crave Android → iOS Migration Log

## 2026-11-04

- Cloned and inspected Android `main` as the functionality source of truth.
- Confirmed the iOS worktree already contains the student cart/checkout,
  search/explore, and student review increments.
- Added vendor registration parity: student/vendor role selection, requested
  role metadata, server-compatible `PENDING_VENDOR` profile mapping, role
  routing, and the approval gate screen.
- Updated the feature parity matrix and created architecture, setup/build, and
  testing reports.
- Unit validation: 97 iOS unit tests passed.
- Added vendor catalog parity for food creation/editing and inventory management,
  including RLS-scoped outlet ownership and compare-and-set stock updates.
- Added vendor outlet settings and vendor profile editing, reusing the shared
  authenticated profile update path. Pickup-slot CRUD remains outstanding.
- Expanded the admin surface into a native tab shell with Overview and Outlets
  sections backed by the existing admin stats and outlet-status contracts.
- Outstanding: complete vendor pickup-slot flows,
  management shell/screens, authenticated live validation, and backend-blocked
  support/push functionality.
