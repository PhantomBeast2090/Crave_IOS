import XCTest
@testable import Crave_IOS

/// A5 — vendor registration intent, validation, and role-dependent submission
/// rules. These mirror Android's `RegisterViewModel`/`RegisterScreen`.
final class RegistrationFormTests: XCTestCase {
    private func validForm(role: RegistrationRole = .student) -> RegistrationForm {
        var form = RegistrationForm()
        form.name = "Rakshan"
        form.email = "rakshan@srmist.edu.in"
        form.password = "password123"
        form.confirmPassword = "password123"
        form.role = role
        return form
    }

    // MARK: - Role copy and submission intent

    func testStudentRoleMatchesAndroidCopy() {
        let role = RegistrationRole.student

        XCTAssertEqual(role.title, "Student")
        XCTAssertEqual(role.description, "Order food and manage your orders")
        XCTAssertEqual(role.accessibilityLabel, "Register as Student")
        XCTAssertEqual(role.requestedRole, .student)

        let form = validForm(role: .student)
        XCTAssertEqual(form.ctaTitle, "Create Account")
        XCTAssertNil(form.roleNotice)
        XCTAssertTrue(form.showsRegistrationNumber)
    }

    func testVendorRoleMatchesAndroidCopy() {
        let role = RegistrationRole.vendor

        XCTAssertEqual(role.title, "Vendor")
        XCTAssertEqual(role.description, "Manage outlets, menus and orders")
        XCTAssertEqual(role.accessibilityLabel, "Register as Vendor")
        XCTAssertEqual(role.requestedRole, .vendor)

        let form = validForm(role: .vendor)
        XCTAssertEqual(form.ctaTitle, "Submit Vendor Application")
        XCTAssertEqual(
            form.roleNotice,
            "Vendor accounts require admin approval after email verification. "
                + "Your account will be reviewed before gaining vendor access."
        )
        XCTAssertFalse(form.showsRegistrationNumber)
    }

    func testVerificationDialogCopyMatchesAndroid() {
        XCTAssertEqual(RegistrationRole.student.verificationAlertTitle, "Verify Your Email")
        XCTAssertEqual(
            RegistrationRole.student.verificationAlertMessage,
            "We've sent a confirmation link to your email address. "
                + "Please verify your email before logging in."
        )

        XCTAssertEqual(RegistrationRole.vendor.verificationAlertTitle, "Vendor Application Submitted")
        XCTAssertEqual(
            RegistrationRole.vendor.verificationAlertMessage,
            "We've sent a confirmation link to your email address.\n\n"
                + "Your vendor account will be available after email verification and admin approval."
        )
    }

    // MARK: - Profile role assignment (first verified sign-in)

    func testVendorIntentBecomesPendingVendorProfileRole() {
        XCTAssertEqual(UserRole.assignedProfileRole(requestedRole: "VENDOR"), .pendingVendor)
        XCTAssertEqual(UserRole.assignedProfileRole(requestedRole: "vendor"), .pendingVendor)
        XCTAssertEqual(UserRole.assignedProfileRole(requestedRole: " Vendor "), .student)
    }

    func testStudentOrMissingIntentBecomesStudentAndNeverEscalates() {
        XCTAssertEqual(UserRole.assignedProfileRole(requestedRole: "STUDENT"), .student)
        XCTAssertEqual(UserRole.assignedProfileRole(requestedRole: nil), .student)
        XCTAssertEqual(UserRole.assignedProfileRole(requestedRole: "ADMIN"), .student)
        XCTAssertEqual(UserRole.assignedProfileRole(requestedRole: ""), .student)
    }

    func testPendingVendorRawValueMatchesBackendEnum() {
        XCTAssertEqual(UserRole.pendingVendor.rawValue, "PENDING_VENDOR")
        XCTAssertEqual(UserRole(fromString: "PENDING_VENDOR"), .pendingVendor)
        XCTAssertEqual(UserRole(fromString: "pending_vendor"), .pendingVendor)
    }

    // MARK: - Validation

    func testBlankFormUsesAndroidValidationMessages() {
        let validation = RegistrationForm().validate()

        XCTAssertEqual(validation.nameError, "Name is required")
        XCTAssertEqual(validation.emailError, "Email is required")
        XCTAssertEqual(validation.passwordError, "Password must be at least 8 characters")
        XCTAssertEqual(validation.confirmPasswordError, "Confirm your password")
        XCTAssertFalse(validation.isValid)
    }

    func testEmailMustContainAtSign() {
        var form = validForm()
        form.email = "not-an-email"

        XCTAssertEqual(form.validate().emailError, "Enter a valid email address")
    }

    func testPasswordMustBeAtLeastEightCharacters() {
        var form = validForm()
        form.password = "1234567"
        form.confirmPassword = "1234567"

        XCTAssertEqual(form.validate().passwordError, "Password must be at least 8 characters")

        form.password = "12345678"
        form.confirmPassword = "12345678"
        XCTAssertNil(form.validate().passwordError)
    }

    func testConfirmPasswordMustMatch() {
        var form = validForm()
        form.confirmPassword = "different123"

        XCTAssertEqual(form.validate().confirmPasswordError, "Passwords do not match")
        XCTAssertFalse(form.validate().isValid)
    }

    func testValidFormPasses() {
        XCTAssertTrue(validForm().validate().isValid)
        XCTAssertTrue(validForm(role: .vendor).validate().isValid)
    }

    // MARK: - Submission values

    func testSubmissionValuesAreTrimmedAndBlanksBecomeNil() {
        var form = validForm()
        form.name = "  Rakshan  "
        form.email = "  rakshan@srmist.edu.in  "
        form.phone = "  +91 90000 00000  "
        form.registrationNumber = "  RA2411003010001  "

        XCTAssertEqual(form.trimmedName, "Rakshan")
        XCTAssertEqual(form.trimmedEmail, "rakshan@srmist.edu.in")
        XCTAssertEqual(form.metadataPhone, "+91 90000 00000")
        XCTAssertEqual(form.metadataRegistrationNumber, "RA2411003010001")

        form.phone = "   "
        form.registrationNumber = "   "
        XCTAssertNil(form.metadataPhone)
        XCTAssertNil(form.metadataRegistrationNumber)
    }

    func testVendorNeverSubmitsRegistrationNumber() {
        var form = validForm(role: .vendor)
        form.registrationNumber = "RA2411003010001"

        XCTAssertFalse(form.showsRegistrationNumber)
        XCTAssertNil(form.metadataRegistrationNumber)
    }

    func testSwitchingBackToStudentRestoresTheRegistrationNumberField() {
        var form = validForm(role: .vendor)
        XCTAssertFalse(form.showsRegistrationNumber)

        form.role = .student
        XCTAssertTrue(form.showsRegistrationNumber)
    }
}
