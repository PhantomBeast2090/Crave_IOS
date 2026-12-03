import SwiftUI

/// Settings (mirrors Android SettingsScreen): push-notification preference,
/// System/Light/Dark theme, help, about, sign out. Every row is functional —
/// no placeholder screens.
struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var themeManager = ThemeManager.shared
    @AppStorage("notificationsEnabled") private var notificationsEnabled = true
    @State private var showThemePicker = false
    @State private var showSignOutConfirmation = false

    var body: some View {
        List {
            Section("Preferences") {
                HStack(spacing: GagShapes.spacingM) {
                    Image(systemName: "bell")
                        .frame(width: 22)
                        .foregroundStyle(GagColors.brandOrange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Push Notifications")
                            .foregroundStyle(GagColors.onSurface)
                        Text("Receive updates about your orders")
                            .font(GagTypography.bodySmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }
                    Spacer()
                    Toggle("", isOn: $notificationsEnabled)
                        .labelsHidden()
                }

                Button {
                    showThemePicker = true
                } label: {
                    HStack(spacing: GagShapes.spacingM) {
                        Image(systemName: "circle.lefthalf.filled")
                            .frame(width: 22)
                            .foregroundStyle(GagColors.brandOrange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Market Appearance")
                                .foregroundStyle(GagColors.onSurface)
                            Text(themeManager.mode.marketDisplayName)
                                .font(GagTypography.bodySmall)
                                .foregroundStyle(GagColors.onSurfaceVariant)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(GagColors.onSurfaceDim)
                    }
                }
                .buttonStyle(.plain)

                NavigationLink {
                    MarketAtmospherePreviewView()
                } label: {
                    Label("Day ↔ Night Market Explorer", systemImage: "sun.horizon.fill")
                        .foregroundStyle(GagColors.onSurface)
                }
            }

            Section("Support") {
                NavigationLink { HelpView() } label: {
                    Label("Help & Support", systemImage: "questionmark.circle")
                        .foregroundStyle(GagColors.onSurface)
                }
                NavigationLink { AboutView() } label: {
                    Label("About", systemImage: "info.circle")
                        .foregroundStyle(GagColors.onSurface)
                }
            }

            Section {
                Button(role: .destructive) {
                    showSignOutConfirmation = true
                } label: {
                    HStack {
                        Spacer()
                        Text("Sign Out")
                            .foregroundStyle(GagColors.error)
                        Spacer()
                    }
                }
            }
        }
        .navigationTitle("Settings")
        .background(GagColors.background.ignoresSafeArea())
        .scrollContentBackground(.hidden)
        .confirmationDialog("Sign out of Crave?", isPresented: $showSignOutConfirmation, titleVisibility: .visible) {
            Button("Sign Out", role: .destructive) {
                Task { await appState.signOut() }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Select Theme", isPresented: $showThemePicker, titleVisibility: .visible) {
            ForEach(AppThemeMode.allCases, id: \.self) { mode in
                Button(mode.marketDisplayName) {
                    themeManager.mode = mode
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct AboutView: View {
    /// Bundled SIL OFL 1.1 text for the Orbit brand typeface (copyright +
    /// license notice must ship with the font binary).
    private var fontLicenseText: String {
        if let url = Bundle.main.url(forResource: "OFL", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8),
           !text.isEmpty {
            return text
        }
        return "Orbit © 2022 The Orbit Project Authors (https://github.com/JAMO-TYPEFACE/Orbit). Licensed under the SIL Open Font License, Version 1.1."
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Spacer()
                    VStack(spacing: 8) {
                        CraveBrandMark(scale: 1.2)
                        Text("Version 1.0.0")
                            .font(GagTypography.bodySmall)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                    }
                    Spacer()
                }
            }

            Section("Legal") {
                NavigationLink {
                    ScrollView {
                        Text("Crave connects SRMIST students with campus outlets for scheduled pickup and hostel delivery. Orders are final once accepted by the outlet; refunds for failed or cancelled online payments follow Razorpay settlement timelines (5–7 business days).")
                            .font(GagTypography.bodyMedium)
                            .padding()
                    }
                    .background(GagColors.background.ignoresSafeArea())
                    .navigationTitle("Terms of Service")
                } label: {
                    Label("Terms of Service", systemImage: "doc.text")
                }
                NavigationLink {
                    ScrollView {
                        Text("Crave stores your campus profile, order history, and local delivery preferences solely to fulfill campus food orders and show order notifications. Credentials and payments are handled via Supabase Auth and Razorpay.")
                            .font(GagTypography.bodyMedium)
                            .padding()
                    }
                    .background(GagColors.background.ignoresSafeArea())
                    .navigationTitle("Privacy Policy")
                } label: {
                    Label("Privacy Policy", systemImage: "hand.raised")
                }
                NavigationLink {
                    ScrollView {
                        Text(fontLicenseText)
                            .font(.system(.body, design: .monospaced))
                            .padding()
                    }
                    .navigationTitle("Font License")
                } label: {
                    Label("Font License (Orbit, OFL 1.1)", systemImage: "textformat")
                }
            }
        }
        .navigationTitle("About")
    }
}
