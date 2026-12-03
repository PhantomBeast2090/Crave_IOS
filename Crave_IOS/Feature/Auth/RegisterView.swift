import SwiftUI

/// Student registration or vendor application. Mirrors Android's
/// `RegisterScreen`: role cards, a vendor-approval notice, student-only
/// registration number, per-field validation, role-specific CTA copy, and the
/// vendor-specific "Vendor Application Submitted" dialog.
///
/// Vendor requests are only a request: the auth service maps VENDOR metadata
/// to `PENDING_VENDOR` when the profile is created after email verification,
/// and `RootView` gates that role behind ``PendingVendorView``.
struct RegisterView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    @State private var form = RegistrationForm()
    @State private var isRegistering = false
    @State private var errorMessage: String?
    @State private var showVerifyEmail = false
    @State private var submittedRole: RegistrationRole = .student
    @State private var hasAttemptedSubmit = false

    /// Errors stay hidden until the first submit attempt, then update live as
    /// the user edits (Android clears each field error on change).
    private var visibleValidation: RegistrationValidation {
        hasAttemptedSubmit ? form.validate() : RegistrationValidation()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                    header
                    roleSelector

                    if let notice = form.roleNotice {
                        vendorNotice(notice)
                    }

                    fields

                    if let errorMessage {
                        Text(errorMessage)
                            .font(GagTypography.labelMedium)
                            .foregroundStyle(GagColors.error)
                            .accessibilityIdentifier("registrationError")
                    }

                    GagButton(
                        title: form.ctaTitle,
                        isLoading: isRegistering,
                        isEnabled: !isRegistering,
                        accessibilityIdentifier: "createAccountButton",
                        action: submit
                    )

                    footer
                }
                .padding(.horizontal, GagShapes.pagePadding)
                .padding(.bottom, GagShapes.spacingXL)
            }
            .background(GagColors.background.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Create Account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(GagColors.onSurface)
                    }
                    .accessibilityLabel("Close")
                }
            }
            .alert(alertTitle, isPresented: $showVerifyEmail) {
                Button("Go to Login") { dismiss() }
            } message: {
                Text(alertMessage)
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("CAMPUS ACCOUNT · SRMIST")
                .font(GagTypography.eyebrow)
                .tracking(1.2)
                .foregroundStyle(GagColors.onSurfaceVariant)
            Text("Join Crave at SRM KTR")
                .font(GagTypography.displaySmall)
                .foregroundStyle(GagColors.onBackground)
            Text("Create your account to get started")
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurfaceVariant)
        }
        .padding(.top, GagShapes.spacingL)
    }

    private var roleSelector: some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            Text("Register as")
                .font(GagTypography.labelLarge)
                .fontWeight(.semibold)
                .foregroundStyle(GagColors.onBackground)

            HStack(alignment: .top, spacing: GagShapes.spacingM) {
                ForEach(RegistrationRole.allCases, id: \.rawValue) { role in
                    registrationRoleCard(role)
                }
            }
        }
    }

    private func registrationRoleCard(_ role: RegistrationRole) -> some View {
        let isSelected = form.role == role

        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                form.role = role
            }
        } label: {
            VStack(alignment: .leading, spacing: GagShapes.spacingS) {
                HStack(alignment: .center) {
                    Image(systemName: role.systemImage)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(isSelected ? GagColors.brandOrange : GagColors.onSurfaceVariant)
                        .accessibilityHidden(true)

                    Spacer(minLength: 0)

                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(GagColors.brandOrange)
                            .accessibilityHidden(true)
                    }
                }

                Text(role.title)
                    .font(GagTypography.titleSmall)
                    .foregroundStyle(isSelected ? GagColors.onBrandOrangeContainer : GagColors.onSurface)
                    .multilineTextAlignment(.leading)

                Text(role.description)
                    .font(GagTypography.labelSmall)
                    .foregroundStyle(
                        isSelected
                            ? GagColors.onBrandOrangeContainer.opacity(0.8)
                            : GagColors.onSurfaceVariant
                    )
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(GagShapes.spacingL)
            .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
            .background(isSelected ? GagColors.brandOrangeContainer : GagColors.surface)
            .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
            .overlay(
                GagShapes.cornerRadius(GagShapes.radiusLarge)
                    .stroke(
                        isSelected ? GagColors.ink : GagColors.outline,
                        lineWidth: isSelected ? 2 : 1
                    )
            )
            .background {
                if isSelected {
                    GagShapes.cornerRadius(GagShapes.radiusLarge)
                        .fill(GagColors.inkFixed.opacity(0.9))
                        .offset(x: 3, y: 4)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(role.accessibilityLabel)
        .accessibilityValue(isSelected ? "Selected" : "Not selected")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func vendorNotice(_ notice: String) -> some View {
        HStack(alignment: .top, spacing: GagShapes.spacingS) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(GagColors.onBrandOrangeContainer)
                .padding(.top, 2)
                .accessibilityHidden(true)

            Text(notice)
                .font(GagTypography.bodySmall)
                .foregroundStyle(GagColors.onBrandOrangeContainer)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(GagShapes.spacingM)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GagColors.craveSun.opacity(0.32))
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusMedium))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusMedium)
                .stroke(GagColors.ink, lineWidth: 1.5)
        )
        .accessibilityElement(children: .combine)
    }

    private var fields: some View {
        VStack(spacing: GagShapes.spacingL) {
            GagTextField(
                title: "Full Name",
                text: $form.name,
                placeholder: "Jane Doe",
                autocapitalization: .words,
                errorMessage: visibleValidation.nameError,
                accessibilityIdentifier: "registerName"
            )
            GagTextField(
                title: "Email",
                text: $form.email,
                placeholder: "you@srmist.edu.in",
                textContentType: .emailAddress,
                keyboardType: .emailAddress,
                errorMessage: visibleValidation.emailError,
                accessibilityIdentifier: "registerEmail"
            )
            GagTextField(
                title: "Phone (Optional)",
                text: $form.phone,
                placeholder: "+91",
                textContentType: .telephoneNumber,
                keyboardType: .phonePad,
                accessibilityIdentifier: "registerPhone"
            )

            // Android hides this field for vendor applications.
            if form.showsRegistrationNumber {
                GagTextField(
                    title: "SRM Registration Number (Optional)",
                    text: $form.registrationNumber,
                    placeholder: "RA2411003010001",
                    autocapitalization: .characters,
                    accessibilityIdentifier: "registerRegNo"
                )
            }

            GagTextField(
                title: "Password",
                text: $form.password,
                kind: .secure,
                textContentType: .newPassword,
                errorMessage: visibleValidation.passwordError,
                accessibilityIdentifier: "registerPassword"
            )
            // Deliberate iOS divergence: confirmation is not in Android, but
            // it prevents a mistyped password from locking out a new account.
            // No `.newPassword` content type: iOS would offer a second
            // "Use Strong Password?" panel on the confirm field.
            GagTextField(
                title: "Confirm Password",
                text: $form.confirmPassword,
                kind: .secure,
                errorMessage: visibleValidation.confirmPasswordError,
                accessibilityIdentifier: "registerConfirm"
            )
        }
    }

    private var footer: some View {
        HStack(spacing: GagShapes.spacingXS) {
            Text("Already have an account?")
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurfaceVariant)
            Button("Sign In") { dismiss() }
                .font(GagTypography.bodyMedium)
                .fontWeight(.semibold)
                .foregroundStyle(GagColors.brandOrange)
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .accessibilityIdentifier("registerGoToLogin")
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    /// Android's role-aware verification dialog copy.
    private var alertTitle: String { submittedRole.verificationAlertTitle }

    private var alertMessage: String { submittedRole.verificationAlertMessage }

    private func submit() {
        guard !isRegistering else { return }
        hasAttemptedSubmit = true
        guard form.validate().isValid else { return }

        Task { await register() }
    }

    @MainActor
    private func register() async {
        guard !isRegistering else { return }
        isRegistering = true
        errorMessage = nil
        submittedRole = form.role
        defer { isRegistering = false }

        do {
            try await appState.signUp(
                name: form.trimmedName,
                email: form.trimmedEmail,
                password: form.password,
                phone: form.metadataPhone,
                registrationNumber: form.metadataRegistrationNumber,
                requestedRole: form.role.requestedRole
            )
            dismiss()
        } catch let appError as AppError {
            if appError == .emailConfirmationRequired {
                showVerifyEmail = true
            } else {
                errorMessage = appError.localizedDescription
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    RegisterView()
        .environment(AppState())
}
