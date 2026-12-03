import SwiftUI

struct SplashView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var logoScale: CGFloat = 0.6
    @State private var logoOpacity: Double = 0
    
    var body: some View {
        ZStack {
            GagColors.background.ignoresSafeArea()

            VStack(spacing: GagShapes.spacingL) {
                CraveBrandMark(scale: 1.45)
                    .scaleEffect(logoScale)
                    .opacity(logoOpacity)

                Text(AppConfig.appTagline.uppercased())
                    .font(GagTypography.eyebrow)
                    .tracking(1.4)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .opacity(logoOpacity)
            }

            VStack {
                Spacer()
                if !appState.isBackendConfigured {
                    GagNotConfiguredBanner()
                        .padding(.horizontal, GagShapes.spacingL)
                        .padding(.bottom, GagShapes.spacingXL)
                }
            }
        }
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.7, dampingFraction: 0.65)) {
                logoScale = 1.0
                logoOpacity = 1.0
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                await appState.launchWithRepository()
            }
        }
    }
}
