import SwiftUI
import UIKit

/// 日志页：请求与响应原文，方便排查。
struct WashingLogView: View {
    @EnvironmentObject private var store: WashingMachineStore
    @State private var copied = false

    var body: some View {
        List {
            Section {
                if store.logs.isEmpty {
                    Label("还没有日志。点「查询这台洗衣机」之后，这里会记录每一步请求。", systemImage: "doc.text")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(store.logs.indices, id: \.self) { index in
                        Text(store.logs[index])
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } header: {
                Text("\(store.logs.count) 行")
            }
        }
        .listStyle(.insetGrouped)
        .appFormBackground()
        .navigationTitle("洗衣机日志")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .navigationBarTrailing) {
                Button {
                    UIPasteboard.general.string = store.logs.joined(separator: "\n")
                    store.noticeMessage = "日志已复制"
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
                } label: {
                    Label(copied ? "已复制" : "复制日志", systemImage: "doc.on.doc")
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
