import Foundation

/// Core user model. Never decode this directly from wire DTOs — map through a mapper.
nonisolated struct User: Sendable, Hashable, Identifiable {
    let id: String
    let name: String
    let email: String
    let phone: String?
    let role: UserRole
    let profileImageUrl: String?
    /// SRM student registration number.
    let registrationNumber: String?
    let isActive: Bool
    let createdAt: String
}

nonisolated enum UserRole: String, Sendable, Codable, CaseIterable {
    case student = "STUDENT"
    case vendor = "VENDOR"
    case admin = "ADMIN"
    case pendingVendor = "PENDING_VENDOR"

    init(fromString raw: String) {
        switch raw.uppercased() {
        case "STUDENT": self = .student
        case "VENDOR": self = .vendor
        case "ADMIN": self = .admin
        case "PENDING_VENDOR": self = .pendingVendor
        default: self = .student
        }
    }

    /// Role assigned to a profile created on first verified sign-in.
    ///
    /// Mirrors Android's `SupabaseAuthRepository`: the signup metadata only
    /// records role *intent*, and a VENDOR request becomes `PENDING_VENDOR`
    /// until an administrator approves it. Unknown/absent intent becomes a
    /// student, never a vendor or admin.
    static func assignedProfileRole(requestedRole: String?) -> UserRole {
        requestedRole?.uppercased() == "VENDOR" ? .pendingVendor : .student
    }
}

/// Session-level auth state.
nonisolated enum AuthState: Sendable, Equatable {
    case unknown
    case unauthenticated
    case authenticated(user: AuthUser)
}

/// Lightweight authenticated user summary (no PII beyond role + id).
nonisolated struct AuthUser: Sendable, Equatable, Identifiable {
    let id: String
    let email: String
    let role: UserRole
}
