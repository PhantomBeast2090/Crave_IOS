import SwiftUI

struct VendorReviewsView: View {
    @Environment(AppState.self) private var appState
    @State private var viewModel: VendorReviewsViewModel?
    @State private var replyReview: ReplyTarget?
    @State private var replyText = ""

    private struct ReplyTarget: Identifiable {
        let id: String
        let title: String
        let food: FoodReview?
        let outlet: OutletReview?
    }

    var body: some View {
        Group {
            if let viewModel {
                content(viewModel)
            } else {
                GagLoadingView(message: "Loading reviews…")
            }
        }
        .background(AppTheme.screenBackground)
        .navigationTitle("Reviews")
        .task { await setup() }
        .sheet(item: $replyReview) { target in
            NavigationStack {
                Form {
                    Section("Reply") {
                        TextEditor(text: $replyText)
                            .frame(minHeight: 140)
                        Text("\(replyText.count) / 1000")
                            .font(GagTypography.labelSmall)
                            .foregroundStyle(replyText.count > 1000 ? GagColors.error : GagColors.onSurfaceVariant)
                    }
                    Section {
                        if let actionError = viewModel?.actionError {
                            Text(actionError)
                                .font(GagTypography.labelMedium)
                                .foregroundStyle(GagColors.error)
                        }
                        if viewModel?.busyReviewId == target.id {
                            HStack {
                                ProgressView().tint(GagColors.brandOrange)
                                Text("Saving reply…")
                                    .font(GagTypography.bodySmall)
                                    .foregroundStyle(GagColors.onSurfaceVariant)
                            }
                        } else {
                            Button((target.food?.vendorReply != nil || target.outlet?.vendorReply != nil) ? "Save Reply" : "Post Reply") {
                                Task {
                                    if let food = target.food {
                                        await viewModel?.submitFoodReply(food, text: replyText)
                                    } else if let outlet = target.outlet {
                                        await viewModel?.submitOutletReply(outlet, text: replyText)
                                    }
                                    if viewModel?.actionError == nil { replyReview = nil }
                                }
                            }
                            .disabled(replyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || replyText.count > 1000)

                            if target.food?.vendorReply != nil || target.outlet?.vendorReply != nil {
                                Button("Delete Reply", role: .destructive) {
                                    Task {
                                        if let food = target.food {
                                            await viewModel?.deleteFoodReply(food)
                                        } else if let outlet = target.outlet {
                                            await viewModel?.deleteOutletReply(outlet)
                                        }
                                        if viewModel?.actionError == nil { replyReview = nil }
                                    }
                                }
                            }
                        }
                    }
                }
                .navigationTitle(target.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Cancel") { replyReview = nil } }
                }
            }
        }
    }

    private func setup() async {
        guard viewModel == nil, let vendorId = appState.currentUser?.id else { return }
        let vm = VendorReviewsViewModel(repository: appState.repository.reviews, vendorId: vendorId)
        viewModel = vm
        await vm.load()
    }

    @ViewBuilder
    private func content(_ vm: VendorReviewsViewModel) -> some View {
        switch vm.state {
        case .idle, .loading:
            GagLoadingView(message: "Loading reviews…")
        case .error(let message):
            GagErrorView(message: message) { Task { await vm.refresh() } }
                .padding(.horizontal, GagShapes.spacingL)
        case .loaded(let food, let outlet):
            List {
                if let actionError = vm.actionError {
                    Text(actionError).foregroundStyle(GagColors.error)
                }
                Section("Food reviews") {
                    if food.isEmpty {
                        Text("No food reviews yet.").foregroundStyle(GagColors.onSurfaceVariant)
                    } else {
                        ForEach(food) { review in
                            reviewRow(
                                title: review.studentName.isEmpty ? "Student" : review.studentName,
                                rating: review.rating,
                                text: review.reviewText,
                                reply: review.vendorReply?.replyText,
                                action: {
                                    replyText = review.vendorReply?.replyText ?? ""
                                    replyReview = ReplyTarget(id: review.id, title: "Food reply", food: review, outlet: nil)
                                }
                            )
                        }
                    }
                }
                Section("Outlet reviews") {
                    if outlet.isEmpty {
                        Text("No outlet reviews yet.").foregroundStyle(GagColors.onSurfaceVariant)
                    } else {
                        ForEach(outlet) { review in
                            reviewRow(
                                title: review.studentName.isEmpty ? "Student" : review.studentName,
                                rating: review.rating,
                                text: review.reviewText,
                                reply: review.vendorReply?.replyText,
                                action: {
                                    replyText = review.vendorReply?.replyText ?? ""
                                    replyReview = ReplyTarget(id: review.id, title: "Outlet reply", food: nil, outlet: review)
                                }
                            )
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(AppTheme.screenBackground)
            .refreshable { await vm.refresh() }
        }
    }

    private func reviewRow(
        title: String,
        rating: Int,
        text: String?,
        reply: String?,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: GagShapes.spacingS) {
            HStack {
                Text(title).font(GagTypography.titleSmall)
                Spacer()
                Text(String(repeating: "★", count: max(0, min(5, rating))))
                    .foregroundStyle(GagColors.amber)
            }
            if let text, !text.isEmpty {
                Text(text).font(GagTypography.bodyMedium)
            }
            if let reply, !reply.isEmpty {
                Text("Your reply: \(reply)")
                    .font(GagTypography.bodySmall)
                    .foregroundStyle(GagColors.onSurfaceVariant)
            }
            Button(reply == nil ? "Reply" : "Edit reply", action: action)
                .font(GagTypography.labelLarge)
                .foregroundStyle(GagColors.brandOrange)
        }
        .padding(.vertical, GagShapes.spacingS)
    }
}
