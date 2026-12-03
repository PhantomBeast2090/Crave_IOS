import SwiftUI

struct OnboardingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var currentPage = 0
    
    private let pages = [
        OnboardingPage(
            stepTag: "01 / DISCOVER",
            blobTint: GagColors.craveChartreuse,
            image: "fork.knife",
            title: "Discover Campus Food",
            description: "Browse menus from all your favorite SRM KTR outlets in one place."
        ),
        OnboardingPage(
            stepTag: "02 / ORDER AHEAD",
            blobTint: GagColors.craveSun,
            image: "clock.fill",
            title: "Order Ahead",
            description: "Pick a slot, pay cleanly, and skip the lunchtime queue entirely."
        ),
        OnboardingPage(
            stepTag: "03 / FAVORITES",
            blobTint: GagColors.craveLavender,
            image: "heart.fill",
            title: "Save Favorites",
            description: "Mark your go-to campus dishes for instant reordering anytime."
        )
    ]

    var body: some View {
        VStack(spacing: GagShapes.spacingL) {
            FestivalMarqueeBanner(openStallCount: 9, subtitle: "ZERO QUEUES • PICKUP IN 10 MIN")

            HStack {
                CraveBrandMark(scale: 0.9)
                Spacer()
                MarketThemeToggleButton()
                Button("Skip") {
                    appState.completeOnboarding()
                }
                .font(GagTypography.labelLarge)
                .foregroundStyle(GagColors.onSurfaceVariant)
                .frame(minWidth: 44, minHeight: 44)
                .buttonStyle(.plain)
            }
            .padding(.horizontal, GagShapes.pagePadding)

            TabView(selection: $currentPage) {
                ForEach(pages.indices, id: \.self) { index in
                    OnboardingPageView(page: pages[index])
                        .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))

            // Custom Paper + Ink page indicator pills
            HStack(spacing: GagShapes.spacingS) {
                ForEach(pages.indices, id: \.self) { index in
                    Capsule()
                        .fill(currentPage == index ? GagColors.brandOrange : GagColors.outline)
                        .frame(width: currentPage == index ? 24 : 8, height: 8)
                        .overlay(
                            Capsule()
                                .stroke(GagColors.ink, lineWidth: currentPage == index ? 1 : 0)
                        )
                        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: currentPage)
                }
            }

            GagButton(
                title: currentPage == pages.count - 1 ? "Get Started" : "Next",
                action: {
                    if currentPage < pages.count - 1 {
                        withAnimation(reduceMotion ? nil : .default) { currentPage += 1 }
                    } else {
                        appState.completeOnboarding()
                    }
                }
            )
            .padding(.horizontal, GagShapes.pagePadding)
            .padding(.bottom, GagShapes.spacingXL)
        }
        .background(GagColors.background.ignoresSafeArea())
    }
}

struct OnboardingPage {
    let stepTag: String
    let blobTint: Color
    let image: String
    let title: String
    let description: String
}

struct OnboardingPageView: View {
    let page: OnboardingPage

    var body: some View {
        VStack {
            Spacer(minLength: GagShapes.spacingM)

            CraveBrutalCard(padding: GagShapes.spacingXL) {
                VStack(spacing: GagShapes.spacingL) {
                    HStack {
                        CraveSticker(text: page.stepTag, tint: page.blobTint)
                        Spacer()
                    }

                    CraveBlob(systemImage: page.image, tint: page.blobTint, size: 96)
                        .padding(.vertical, GagShapes.spacingM)

                    VStack(spacing: GagShapes.spacingS) {
                        Text(page.title)
                            .font(GagTypography.displaySmall)
                            .foregroundStyle(GagColors.onSurface)
                            .multilineTextAlignment(.center)

                        Text(page.description)
                            .font(GagTypography.bodyLarge)
                            .foregroundStyle(GagColors.onSurfaceVariant)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, GagShapes.pagePadding)

            Spacer(minLength: GagShapes.spacingM)
        }
    }
}
