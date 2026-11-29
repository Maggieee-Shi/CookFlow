import SwiftUI
import WidgetKit

/// Widget extension skeleton (TASKS.md 0.2). The cooking Live Activity is added in task 5.2.
@main
struct CookFlowWidgetsBundle: WidgetBundle {
    var body: some Widget {
        SkeletonWidget()
    }
}

/// A widget bundle needs at least one widget to compile. This one offers no
/// families, so it never appears in the widget gallery. Remove it in task 5.2.
struct SkeletonWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SkeletonWidget", provider: SkeletonProvider()) { _ in
            EmptyView()
        }
        .supportedFamilies([])
    }
}

struct SkeletonEntry: TimelineEntry {
    let date: Date
}

struct SkeletonProvider: TimelineProvider {
    func placeholder(in context: Context) -> SkeletonEntry {
        SkeletonEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (SkeletonEntry) -> Void) {
        completion(SkeletonEntry(date: .now))
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<SkeletonEntry>) -> Void) {
        completion(Timeline(entries: [SkeletonEntry(date: .now)], policy: .never))
    }
}
