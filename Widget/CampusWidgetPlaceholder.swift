import SwiftUI
import WidgetKit

/// Temporary widget entry point for the CampusWidget extension.
/// The Live Activity widgets are added in the Live Activity implementation step.
struct CampusWidgetPlaceholder: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: "CampusWidgetPlaceholder",
            provider: CampusWidgetPlaceholderProvider()
        ) { _ in
            Text("校园助手")
        }
        .configurationDisplayName("校园助手")
        .description("洗衣机与校园网状态组件")
        .supportedFamilies([.systemSmall])
    }
}

private struct CampusWidgetPlaceholderEntry: TimelineEntry {
    let date: Date
}

private struct CampusWidgetPlaceholderProvider: TimelineProvider {
    func placeholder(in context: Context) -> CampusWidgetPlaceholderEntry {
        CampusWidgetPlaceholderEntry(date: Date())
    }

    func getSnapshot(
        in context: Context,
        completion: @escaping (CampusWidgetPlaceholderEntry) -> Void
    ) {
        completion(CampusWidgetPlaceholderEntry(date: Date()))
    }

    func getTimeline(
        in context: Context,
        completion: @escaping (Timeline<CampusWidgetPlaceholderEntry>) -> Void
    ) {
        completion(
            Timeline(
                entries: [CampusWidgetPlaceholderEntry(date: Date())],
                policy: .never
            )
        )
    }
}
