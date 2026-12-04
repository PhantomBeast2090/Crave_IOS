import SwiftUI

/// Dedicated All Categories screen pushed from Home -> "Show more ↗".
/// Filters out synthetic rows (`ZZ-SYNTH...`), pairs every category with real
/// photography (`CraveCategoryPhotoView`), and navigates directly into
/// `CategoryResultsView(category:)` on tap.
struct AllCategoriesView: View {
    @Environment(\.colorScheme) private var colorScheme
    let categories: [FoodCategory]
    @State private var searchQuery = ""

    private var cleanSortedCategories: [FoodCategory] {
        categories
            .filter { !DishPhotoCatalog.isSyntheticCategory($0.name) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private var filteredCategories: [FoodCategory] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return cleanSortedCategories }
        return cleanSortedCategories.filter { $0.name.lowercased().contains(q) }
    }

    private var hardShadowColor: Color {
        colorScheme == .dark ? Color.black.opacity(0.65) : GagColors.inkFixed
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: GagShapes.spacingL) {
                searchField

                Text("\(filteredCategories.count) CATEGOR\(filteredCategories.count == 1 ? "Y" : "IES") · TAP TO BROWSE DISHES")
                    .font(GagTypography.eyebrow)
                    .tracking(1.2)
                    .foregroundStyle(GagColors.onSurfaceVariant)
                    .padding(.horizontal, GagShapes.pagePadding)

                if filteredCategories.isEmpty {
                    GagEmptyView(
                        icon: "magnifyingglass",
                        title: "No categories match",
                        message: "Try another craving like Biryani, Dosa, Shawarma, or Shakes."
                    )
                    .padding(.top, GagShapes.spacingXL)
                    .padding(.horizontal, GagShapes.pagePadding)
                } else {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: GagShapes.spacingM),
                            GridItem(.flexible(), spacing: GagShapes.spacingM),
                        ],
                        spacing: GagShapes.spacingM
                    ) {
                        ForEach(Array(filteredCategories.enumerated()), id: \.element.id) { index, category in
                            NavigationLink {
                                CategoryResultsView(category: category)
                            } label: {
                                categoryPhotoCard(category, index: index)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("allCategoriesCard")
                        }
                    }
                    .padding(.horizontal, GagShapes.pagePadding)
                    .padding(.bottom, GagShapes.spacingXL)
                }
            }
            .padding(.top, GagShapes.spacingM)
        }
        .background(GagColors.background.ignoresSafeArea())
        .navigationTitle("All Categories")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                MarketThemeToggleButton()
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: GagShapes.spacingS) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(GagColors.onSurfaceVariant)

            TextField("Search categories (biryani, dosa, roll…)", text: $searchQuery)
                .font(GagTypography.bodyMedium)
                .foregroundStyle(GagColors.onSurface)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("allCategoriesSearchField")

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(GagColors.onSurfaceDim)
                        .frame(width: 28, height: 28)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, GagShapes.spacingM)
        .frame(height: 46)
        .background(GagColors.surface)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusLarge))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusLarge)
                .stroke(GagColors.ink, lineWidth: 1.5)
        )
        .padding(.horizontal, GagShapes.pagePadding)
    }

    private func categoryPhotoCard(_ category: FoodCategory, index: Int) -> some View {
        let tag = DishPhotoCatalog.vibeTag(forCategory: category.name)
        let pillTint = GagColors.craveTones[index % GagColors.craveTones.count]

        return ZStack(alignment: .bottomLeading) {
            Color.clear
                .frame(height: 118)
                .frame(maxWidth: .infinity)
                .overlay {
                    CraveCategoryPhotoView(category: category)
                }
                .clipped()

            LinearGradient(
                colors: [.clear, Color.black.opacity(0.32), Color.black.opacity(0.86)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading) {
                HStack {
                    Text(tag)
                        .font(GagTypography.eyebrow)
                        .tracking(1.0)
                        .foregroundStyle(GagColors.inkFixed)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(pillTint)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(GagColors.inkFixed, lineWidth: 1.25))
                    Spacer()
                }

                Spacer()

                HStack(alignment: .bottom, spacing: 6) {
                    Text(category.name)
                        .font(GagTypography.titleSmall)
                        .foregroundStyle(Color(hex: 0xFFFDF9))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Spacer(minLength: 4)

                    Image(systemName: "arrow.up.right")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(GagColors.inkFixed)
                        .frame(width: 24, height: 24)
                        .background(GagColors.paper)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(GagColors.inkFixed, lineWidth: 1.25))
                }
            }
            .padding(10)
        }
        .frame(height: 118)
        .clipShape(GagShapes.cornerRadius(GagShapes.radiusBrutal))
        .overlay(
            GagShapes.cornerRadius(GagShapes.radiusBrutal)
                .stroke(GagColors.ink, lineWidth: 2)
        )
        .background(
            GagShapes.cornerRadius(GagShapes.radiusBrutal)
                .fill(hardShadowColor)
                .offset(x: 3, y: 4)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(category.name) category")
    }
}
