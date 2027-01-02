import SwiftUI

struct CourseGrabLogView: View {
    @EnvironmentObject private var logs: LogStore

    @State private var showClearConfirm = false

    private static func formatTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }

    private var entriesNewestFirst: [LogEntry] {
        Array(logs.entries.reversed())
    }

    private var exportText: String {
        logs.entries.map { entry in
            "\(Self.formatTime(entry.timestamp)) [\(entry.level.rawValue)] \(entry.message)"
        }
        .joined(separator: "\n")
    }

    var body: some View {
        Group {
            if logs.entries.isEmpty {
                ScrollView {
                    CourseGrabEmptyStateCard(
                        icon: "doc.text.magnifyingglass",
                        title: "暂无运行日志",
                        message: "自动轮询、手动操作与选课响应会记录在这里，方便排查登录失效、限流或网络异常。\n日志仅保存在内存中，最多保留 \(logs.capacity) 条。"
                    )
                    .padding(16)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        header
                        ForEach(entriesNewestFirst) { entry in
                            logRow(entry)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .padding(.bottom, 30)
                }
            }
        }
        .confirmationDialog(
            "清空运行日志？",
            isPresented: $showClearConfirm,
            titleVisibility: .visible
        ) {
            Button("清空", role: .destructive) { logs.clear() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("清空后无法恢复。")
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            Text("最新 \(logs.entries.count) 条 · 最新在前")
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 4)
            ShareLink(item: exportText) {
                Label("导出", systemImage: "square.and.arrow.up")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(CourseGrabTheme.accent)
            }
            .accessibilityLabel("导出运行日志")
            Button {
                showClearConfirm = true
            } label: {
                Label("清空", systemImage: "trash")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.red)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("清空运行日志")
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 2)
    }

    private func logRow(_ entry: LogEntry) -> some View {
        let isError = entry.level == .error
        let tint = isError ? Color.red : CourseGrabTheme.accent

        return HStack(alignment: .top, spacing: 9) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(entry.level.rawValue)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(tint.opacity(0.11))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    Spacer(minLength: 4)
                    Text(Self.formatTime(entry.timestamp))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Text(entry.message)
                    .font(.system(.footnote, design: .monospaced))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(12)
        .background(isError ? Color.red.opacity(0.055) : CourseGrabTheme.card)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(isError ? Color.red.opacity(0.17) : CourseGrabTheme.hairline, lineWidth: 0.75)
        )
    }
}
