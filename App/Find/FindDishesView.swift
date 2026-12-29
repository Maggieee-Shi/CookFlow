import CookFlowCore
import SwiftData
import SwiftUI

/// Shows how each dish's recipe is being found. There is nothing to choose: it goes on to
/// the check by itself. Figma: Screen/FindDishes.
struct FindDishesView: View {
    @State private var request: DishRequest
    @State private var hunt: DishHunt
    @State private var attempt = 0
    /// Recipes that already moved on to the check, so coming back doesn't repeat it.
    @State private var isHandedOver = false
    let onReady: ([RecipeToCheck]) -> Void
    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @Environment(\.dismiss) private var dismiss

    init(_ request: DishRequest, hunt: DishHunt, onReady: @escaping ([RecipeToCheck]) -> Void) {
        _request = State(initialValue: request)
        _hunt = State(initialValue: hunt)
        self.onReady = onReady
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignTokens.Spacing.lg) {
                Text(request.dishes.count == 1 ? String(localized: "Finding your recipe") : String(localized: "Finding your \(request.dishes.count) dishes"))
                    .tokenFont(.largeTitle)
                    .foregroundStyle(DesignTokens.Color.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(hunt.rows) { row($0) }
                }
                .sticker(cornerRadius: DesignTokens.Radius.lg, fill: DesignTokens.Color.bgSurface)
                if hunt.isDone, hunt.hasFailures {
                    Button { attempt += 1 } label: { Text("Try again").frame(maxWidth: .infinity) }.buttonStyle(StickerButtonStyle())
                    if !hunt.results.isEmpty {
                        Button { handOver() } label: { Text("Go on without it").frame(maxWidth: .infinity) }.buttonStyle(StickerButtonStyle(kind: .secondary))
                    }
                }
                if request.dishes.count > 1, !isHandedOver {
                    Button("It's one dish") {
                        request.dishes = [request.words]
                        attempt += 1
                    }
                    .tokenFont(.headline)
                    .foregroundStyle(DesignTokens.Color.accentPrimary)
                    .frame(minHeight: 44)
                    .accessibilityHint("Looks for \(request.words) as a single dish")
                }
            }
            .padding(DesignTokens.Spacing.lg)
        }
        .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
        .navigationBarBackButtonHidden()
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        .toolbar(.visible, for: .navigationBar)
        .tint(DesignTokens.Color.accentPrimary)
        .task(id: attempt) {
            await hunt.run(request, recipes: recipes)
            if !Task.isCancelled, hunt.isDone, !hunt.hasFailures { handOver() }
        }
    }

    private func handOver() {
        guard !isHandedOver else { return }
        isHandedOver = true
        onReady(hunt.results + request.waiting)
    }

    private func row(_ row: DishHunt.Row) -> some View {
        HStack(spacing: DesignTokens.Spacing.md) {
            Text(row.emoji)
                .font(.system(size: 20))
                .frame(width: 38, height: 38)
                .background(DishTint.forEmoji(row.emoji).softColor, in: RoundedRectangle(cornerRadius: DesignTokens.Radius.sm, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(row.dish).tokenFont(.headline).foregroundStyle(DesignTokens.Color.textPrimary)
                Text(text(row.state)).tokenFont(.footnote).foregroundStyle(DesignTokens.Color.textSecondary)
            }
            Spacer(minLength: DesignTokens.Spacing.sm)
            switch row.state {
            case .found: Image(systemName: "checkmark.circle.fill").foregroundStyle(DesignTokens.Color.statusSuccess).accessibilityHidden(true)
            case .failed: Image(systemName: "exclamationmark.circle").foregroundStyle(DesignTokens.Color.accentPrimary).accessibilityHidden(true)
            default: ProgressView()
            }
        }
        .padding(.horizontal, DesignTokens.Spacing.lg)
        .padding(.vertical, DesignTokens.Spacing.md)
        .accessibilityElement(children: .combine)
    }

    private func text(_ state: DishHunt.State) -> String {
        switch state {
        case .searching: String(localized: "Searching the web")
        case .reading(let site): String(localized: "Reading \(site)")
        case .writing: String(localized: "Preparing the recipe")
        case .found: String(localized: "Recipe found")
        case .failed(let message): message
        }
    }
}
