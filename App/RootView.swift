import CookFlowCore
import SwiftData
import SwiftUI

/// The app's tabs. Figma: Tab Bar (Cook, Plan, Recipes, Diary).
struct RootView: View {
    enum Section: Hashable { case cook, plan, recipes, diary }

    @Query private var sessions: [CookSession]
    @State private var selection = Section.cook
    /// Set once at launch when the app was closed mid-cook, to go straight back to it.
    @State private var resumed: CookSession?
    @State private var hasCheckedResume = false

    var body: some View {
        TabView(selection: $selection) {
            Tab("Cook", systemImage: "frying.pan", value: .cook) {
                TonightTimelineView { selection = .plan }
            }
            Tab("Plan", systemImage: "basket", value: .plan) {
                PlanView { selection = .cook }
            }
            Tab("Recipes", systemImage: "book.closed", value: .recipes) {
                LibraryView { selection = .cook }
            }
            Tab("Diary", systemImage: "photo.on.rectangle", value: .diary) {
                DiaryView { selection = .plan }
            }
        }
        .tint(DesignTokens.Color.accentHighlight)
        .accessibilityIdentifier("root")
        .modifier(StartReminderSync())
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

#if DEBUG
#Preview {
    RootView()
        .environment(LanguageSetting())
        .modelContainer(PreviewStore.sample())
}
#endif
