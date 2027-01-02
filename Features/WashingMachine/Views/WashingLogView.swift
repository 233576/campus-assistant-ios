import SwiftUI
import UIKit

/// 日志页：等宽字体 + 级别高亮，方便排查。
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
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(store.logs.indices, id: \.self) { index in
                        logEntry(store.logs[index])
                            .padding(.vertical, 2)
                            .listRowSeparator(.hidden)
                    }
                }
            } header: {
                Text("\(store.logs.count) 行")
                    .font(.caption)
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

    private func logEntry(_ raw: String) -> some View {
        let parsed = parseLogLine(raw)
        let stamp = parsed.stamp.map { "[\($0)] " } ?? ""
        let messageColor = levelColor(group(parsed.message))
        return (
            Text(stamp).foregroundColor(.secondary)
                + Text(parsed.message).foregroundColor(messageColor)
        )
        .font(.system(size: 12, weight: .regular, design: .monospaced))
        .lineSpacing(6)
        .textSelection(.enabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func parseLogLine(_ line: String) -> (stamp: String?, message: String) {
        guard line.hasPrefix("["), let end = line.firstIndex(of: "]") else {
            return (nil, line)
        }
        let start = line.index(after: line.startIndex)
        let stamp = String(line[start..<end])
        var message = String(line[line.index(after: end)...])
        if message.hasPrefix(" ") {
            message.removeFirst()
        }
        return (stamp, message)
    }

    /// 把部分日志前缀单独分组，供着色判断使用。
    private func group(_ message: String) -> String {
        // 很多日志以“用户信息：”“店铺余额失败：”这类短标题开头，
        // 只取标题参与关键词判断，避免明细里的普通文字误着色。
        if let colon = message.firstIndex(of: "：") {
            let prefix = String(message[..<colon])
            if prefix.count <= 24 {
                return prefix
            }
        }
        return message
    }

    private func levelColor(_ text: String) -> Color {
        let lower = text.lowercased()
        let failureWords = ["失败", "错误", "异常", "超时", "error", "failed", "❌"]
        if failureWords.contains(where: { lower.contains($0) }) {
            return AppPalette.red
        }
        let successWords = ["成功", "已载入", "已完成", "正常", "✅"]
        if successWords.contains(where: { lower.contains($0) }) {
            return AppPalette.accent
        }
        return .primary
    }
}
