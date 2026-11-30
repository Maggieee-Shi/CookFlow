import SwiftUI

/// The app's tabs. Figma: Tab Bar (Recipes, Plan, Cook, Diary).
struct RootView: View {
    var body: some View {
        TabView {
            Tab("Recipes", systemImage: "book.closed") {
                LibraryView()
            }
            Tab("Plan", systemImage: "basket") {
                NotBuiltYetView(title: "Plan", task: "2.6")
            }
            Tab("Cook", systemImage: "frying.pan") {
                NotBuiltYetView(title: "Cook", task: "5.1")
            }
            Tab("Diary", systemImage: "photo.on.rectangle") {
                NotBuiltYetView(title: "Diary", task: "5.7")
            }
        }
        .tint(DesignTokens.Color.accentHighlight)
        .accessibilityIdentifier("root")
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
