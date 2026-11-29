import SwiftUI

/// Empty root screen for the project skeleton (TASKS.md 0.2).
/// Replaced by the Figma-designed navigation once the first screen task lands.
struct RootView: View {
    var body: some View {
        Color(.systemBackground)
            .ignoresSafeArea()
            .accessibilityIdentifier("root")
    }
}

#Preview {
    RootView()
}
