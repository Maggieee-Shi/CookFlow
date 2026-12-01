import CookFlowCore
import SwiftData
import SwiftUI

/// The app's tabs. Figma: Tab Bar (Recipes, Plan, Cook, Diary).
struct RootView: View {
    enum Section: Hashable { case recipes, plan, cook, diary }

    @Query private var sessions: [CookSession]
    @State private var selection = Section.recipes
    /// Set once at launch when the app was closed mid-cook, to go straight back to it.
    @State private var resumed: CookSession?
    @State private var hasCheckedResume = false

    var body: some View {
        TabView(selection: $selection) {
            Tab("Recipes", systemImage: "book.closed", value: .recipes) {
                LibraryView()
            }
            Tab("Plan", systemImage: "basket", value: .plan) {
                PlanView()
            }
            Tab("Cook", systemImage: "frying.pan", value: .cook) {
                TonightTimelineView()
            }
            Tab("Diary", systemImage: "photo.on.rectangle", value: .diary) {
                NotBuiltYetView(title: "Diary", task: "5.7")
            }
        }
        .tint(DesignTokens.Color.accentHighlight)
        .accessibilityIdentifier("root")
        .fullScreenCover(item: $resumed) { CookingModeView(session: $0) }
        .task {
            // Opened mid-cook (say, after the app was killed): back to the same step.
            guard !hasCheckedResume else { return }
            hasCheckedResume = true
            if let session = CookingResume.session(in: sessions) {
                selection = .cook
                resumed = session
            }
        }
    }
}

/// Stand-in for tabs whose screens come in later tasks.
private struct NotBuiltYetView: View {
    let title: String
    let task: String

    var body: some View {
        ContentUnavailableView(title, systemImage: "hammer", description: Text("Coming in task \(task)."))
            .background(DesignTokens.Color.bgPrimary.ignoresSafeArea())
    }
}

#Preview {
    RootView()
        .modelContainer(PreviewStore.sample())
}
