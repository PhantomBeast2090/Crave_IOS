import Foundation

/// The two self-service registration roles. Administrators and
/// `PENDING_VENDOR` are never selectable here — they are server-assigned.
/// Mirrors Android's `RegistrationRole` (`RegisterViewModel.kt`).
nonisolated enum RegistrationRole: String, CaseIterable, Sendable {
    case student = "STUDENT"
    case vendor = "VENDOR"

    var title: String {
        switch self {
        case .student: return "Student"
        case .vendor: return "Vendor"
        }
    }

    var description: String {
        switch self {
        case .student: return "Order food and manage your orders"
        case .vendor: return "Manage outlets, menus and orders"
        }
    }

    var systemImage: String {
        switch self {
        case .student: return "graduationcap.fill"
        case .vendor: return "storefront.fill"
        }
    }

    /// VoiceOver label; Android uses the same content description.
    var accessibilityLabel: String {
        switch self {
        case .student: return "Register as Student"
        case .vendor: return "Register as Vendor"
        }
    }

    /// Verification dialog copy; Android uses a vendor-specific title/body.
    var verificationAlertTitle: String {
        switch self {
        case .student: return "Verify Your Email"
        case .vendor: return "Vendor Application Submitted"
        }
    }

    var verificationAlertMessage: String {
        switch self {
        case .student:
            return "We've sent a confirmation link to your email address. "
                + "Please verify your email before logging in."
        case .vendor:
            return "We've sent a confirmation link to your email address.\n\n"
                + "Your vendor account will be available after email verification and admin approval."
        }
    }

    /// Role intent sent to Supabase metadata. The auth service maps VENDOR to
    /// `PENDING_VENDOR` when it creates the profile after email verification.
    var requestedRole: UserRole {
        switch self {
        case .student: return .student
        case .vendor: return .vendor
        }
    }
}

/// Per-field validation, mirroring Android's `RegisterFormState` errors plus
/// iOS's password-confirmation check.
nonisolated struct RegistrationValidation: Equatable, Sendable {
    var nameError: String?
    var emailError: String?
    var passwordError: String?
    var confirmPasswordError: String?

    var isValid: Bool {
        nameError == nil && emailError == nil
            && passwordError == nil && confirmPasswordError == nil
    }
}

/// Registration form state, extracted from `RegisterView` so validation and
/// role-dependent submission rules are unit-testable.
///
/// Android parity notes:
/// - The SRM registration number field is student-only.
/// - The primary CTA is "Submit Vendor Application" for vendors.
/// - Vendors see the admin-approval notice before submitting.
///
/// Deliberate iOS divergence: a confirm-password field is required. Android
/// has a single password field, but confirmation prevents a mistyped password
/// from locking a user out of a freshly created account.
nonisolated struct RegistrationForm: Equatable, Sendable {
    var name = ""
    var email = ""
    var phone = ""
    var registrationNumber = ""
    var password = ""
    var confirmPassword = ""
    var role: RegistrationRole = .student

    var isVendorApplication: Bool { role == .vendor }

    /// Android hides the registration-number field for vendor applications.
    var showsRegistrationNumber: Bool { role == .student }

    var ctaTitle: String {
        isVendorApplication ? "Submit Vendor Application" : "Create Account"
    }

    /// Android's vendor notice shown under the role selector.
    var roleNotice: String? {
        guard isVendorApplication else { return nil }
        return "Vendor accounts require admin approval after email verification. "
            + "Your account will be reviewed before gaining vendor access."
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Optional metadata values: trimmed and nil when blank.
    var metadataPhone: String? {
        phone.trimmingCharacters(in: .whitespacesAndNewlines).nilIfBlank
    }

    /// Never submitted for vendor applications, even if stale text remains in
    /// the hidden field.
    var metadataRegistrationNumber: String? {
        guard showsRegistrationNumber else { return nil }
        return registrationNumber.trimmingCharacters(in: .whitespacesAndNewlines).nilIfBlank
    }

    func validate() -> RegistrationValidation {
        var result = RegistrationValidation()

        if trimmedName.isEmpty {
            result.nameError = "Name is required"
        }

        if trimmedEmail.isEmpty {
            result.emailError = "Email is required"
        } else if !trimmedEmail.contains("@") {
            result.emailError = "Enter a valid email address"
        }

        if password.count < 8 {
            result.passwordError = "Password must be at least 8 characters"
        }

        if confirmPassword.isEmpty {
            result.confirmPasswordError = "Confirm your password"
        } else if confirmPassword != password {
            result.confirmPasswordError = "Passwords do not match"
        }

        return result
    }
}

private extension String {
    nonisolated var nilIfBlank: String? {
        isEmpty ? nil : self
    }
}
