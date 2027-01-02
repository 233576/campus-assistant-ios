import SwiftUI
import UIKit

struct GiWiFiLogView: View {
    @EnvironmentObject private var store: GiWiFiStore
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if store.logs.isEmpty {
                        Label("还没有日志记录", systemImage: "doc.text")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.logs) { line in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(line.stamp)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                Text(line.text)
                                    .font(.caption.monospaced())
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                } header: {
                    Text("\(store.logs.count) 条")
                }
            }
            .listStyle(.insetGrouped)
            .appFormBackground()
            .navigationTitle("运行日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        UIPasteboard.general.string = store.logText
                        copied = true
                    } label: {
                        Label(copied ? "已复制" : "复制日志", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                    Button(role: .destructive) {
                        store.clearLogs()
                    } label: {
                        Label("清空日志", systemImage: "trash")
                    }
                }
            }
        }
    }
}
