import SwiftUI

struct CourseGrabAutoView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var engine: AutoGrabEngine

    @State private var keywordInput = ""
    @State private var teacherInput = ""
    @State private var timeInput = ""
    @State private var strategy: GrabStrategy = .parallel
    @State private var retryText = "100"
    @State private var strategyExpanded = true
    @State private var validationMessage: String?
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case keyword, teacher, time, retry
    }

    private var canAdd: Bool {
        !engine.running && !keywordInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                inputCard

                if let validationMessage {
                    CourseGrabMessageBanner(
                        text: validationMessage,
                        tint: CourseGrabTheme.orange,
                        icon: "info.circle.fill"
                    )
                }

                strategyCard
                controls
                taskSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 30)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("完成") { focusedField = nil }
                    .fontWeight(.semibold)
            }
        }
        .onChange(of: retryText) { _ in
            if validationMessage?.hasPrefix("重试间隔") == true {
                validationMessage = nil
            }
        }
        .onChange(of: keywordInput) { newValue in
            if validationMessage == "相同关键词与筛选条件已在列表中",
               !newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                validationMessage = nil
            }
        }
    }

    // MARK: - Input

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("添加课程关键词")
                        .font(.headline)
                    Text("可以添加多个关键词；教师、时间筛选留空表示不限制。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                if !engine.tasks.isEmpty {
                    Text("\(engine.tasks.count) 项")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(CourseGrabTheme.accent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(CourseGrabTheme.accent.opacity(0.11))
                        .clipShape(Capsule())
                        .padding(.top, 2)
                }
            }

            HStack(spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(CourseGrabTheme.accent)
                    TextField("课程名称 / 关键字 / 教学班号", text: $keywordInput)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($focusedField, equals: .keyword)
                        .onSubmit { addTask() }
                        .disabled(engine.running)
                }
                .padding(.horizontal, 11)
                .frame(height: 46)
                .background(CourseGrabTheme.fill)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    addTask()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 46, height: 46)
                        .background(CourseGrabTheme.actionGradient)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .opacity(canAdd ? 1 : 0.38)
                }
                .buttonStyle(.plain)
                .disabled(!canAdd)
                .accessibilityLabel("添加关键词")
                .accessibilityIdentifier("auto.add")
            }

            HStack(spacing: 9) {
                filterField(
                    icon: "person.fill",
                    placeholder: "教师筛选（可选）",
                    text: $teacherInput,
                    field: .teacher
                )
                filterField(
                    icon: "clock.fill",
                    placeholder: "时间筛选（可选）",
                    text: $timeInput,
                    field: .time
                )
            }
            .disabled(engine.running)
            .opacity(engine.running ? 0.6 : 1)
        }
        .courseGrabCard(padding: 15)
    }

    private func filterField(
        icon: String,
        placeholder: String,
        text: Binding<String>,
        field: Field
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .font(.footnote)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($focusedField, equals: field)
                .onSubmit { addTask() }
        }
        .padding(.horizontal, 10)
        .frame(height: 38)
        .frame(maxWidth: .infinity)
        .background(CourseGrabTheme.fill)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: - Strategy

    private var strategyCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                focusedField = nil
                withAnimation(.easeInOut(duration: 0.2)) {
                    strategyExpanded.toggle()
                }
            } label: {
                HStack(spacing: 11) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(CourseGrabTheme.accent.opacity(0.11))
                            .frame(width: 36, height: 36)
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(CourseGrabTheme.accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("抢课策略")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text("\(strategy.label) · 基础重试间隔 \(retryText) ms")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(strategyExpanded ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("抢课策略：\(strategy.label)，基础重试间隔 \(retryText) 毫秒")

            if strategyExpanded {
                Divider()
                    .padding(.vertical, 13)

                VStack(alignment: .leading, spacing: 12) {
                    Picker("执行方式", selection: $strategy) {
                        ForEach(GrabStrategy.allCases) { option in
                            Text(option.label).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .disabled(engine.running)

                    Text(strategy.explanation)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("基础重试间隔")
                                .font(.subheadline.weight(.medium))
                            Text("100–30000 ms")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        HStack(spacing: 6) {
                            TextField("100", text: $retryText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(.subheadline, design: .monospaced).weight(.semibold))
                                .frame(width: 76)
                                .focused($focusedField, equals: .retry)
                                .disabled(engine.running)
                            Text("ms")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(CourseGrabTheme.fill)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Text("普通轮询按基础间隔重试；遇到限流或网络异常时自动指数退避（限流最高 5 秒，网络最高 8 秒）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(2)
                }
                .disabled(engine.running)
                .opacity(engine.running ? 0.62 : 1)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .courseGrabCard(padding: 15)
    }

    // MARK: - Controls

    private var controls: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                let startDisabled = engine.running || engine.tasks.isEmpty
                Button {
                    start()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "play.fill")
                            .font(.system(size: 13, weight: .heavy))
                        Text("开始抢课")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(CourseGrabTheme.actionGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .opacity(startDisabled ? 0.42 : 1)
                }
                .buttonStyle(.plain)
                .disabled(startDisabled)
                .accessibilityIdentifier("auto.start")

                let stopDisabled = !engine.running || engine.cancelling
                Button {
                    focusedField = nil
                    engine.cancel()
                } label: {
                    HStack(spacing: 7) {
                        if engine.cancelling {
                            ProgressView()
                                .tint(.red)
                                .controlSize(.small)
                        } else {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 12, weight: .bold))
                        }
                        Text(engine.cancelling ? "停止中…" : "停止")
                            .font(.subheadline.weight(.bold))
                    }
                    .foregroundStyle(stopDisabled && !engine.cancelling ? Color.red.opacity(0.42) : Color.red)
                    .frame(width: 104)
                    .padding(.vertical, 13)
                    .background(Color.red.opacity(engine.running ? 0.10 : 0.05))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .strokeBorder(Color.red.opacity(engine.running ? 0.25 : 0.10), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(stopDisabled)
                .accessibilityIdentifier("auto.stop")
            }

            HStack(spacing: 7) {
                Circle()
                    .fill(statusColor)
                    .frame(width: 7, height: 7)
                Text(statusSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.2), value: engine.running)
        }
    }

    private var statusColor: Color {
        if engine.cancelling { return CourseGrabTheme.orange }
        if engine.running { return Color(red: 0.10, green: 0.62, blue: 0.36) }
        if engine.tasks.contains(where: { $0.status == .success }) { return Color(red: 0.10, green: 0.62, blue: 0.36) }
        return Color.secondary.opacity(0.6)
    }

    private var statusSummary: String {
        if engine.cancelling {
            return "停止中，正在等待已发送的请求结束…"
        }
        if engine.running {
            return "自动抢课运行中 · \(engine.strategy.label) · 基础间隔 \(engine.retryBaseMilliseconds) ms"
        }
        if engine.tasks.isEmpty {
            return "添加至少一个关键词后即可开始"
        }
        let success = engine.tasks.filter { $0.status == .success }.count
        if success > 0 {
            return "本轮已结束，\(success) 个任务选课成功"
        }
        return "就绪，点击「开始抢课」运行全部任务"
    }

    // MARK: - Tasks

    private var taskSection: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("任务列表")
                    .font(.headline)
                if !engine.tasks.isEmpty {
                    Text("\(engine.tasks.count)")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(CourseGrabTheme.fill)
                        .clipShape(Capsule())
                }
                Spacer()
                let attempts = engine.tasks.reduce(0) { $0 + $1.attempts }
                if attempts > 0 {
                    Text("累计 \(attempts) 次尝试")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 2)

            if engine.tasks.isEmpty {
                CourseGrabEmptyStateCard(
                    icon: "bolt.badge.clock.fill",
                    title: "还没有自动任务",
                    message: "在上面输入课程关键字，可选填教师或时间筛选，\n添加到列表后点击「开始抢课」。"
                )
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(engine.tasks) { task in
                        taskRow(task)
                    }
                }
            }
        }
    }

    private func taskRow(_ task: KeywordTaskState) -> some View {
        let appearance = StatusAppearance(task.status)
        return HStack(alignment: .top, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(appearance.color.opacity(0.12))
                    .frame(width: 36, height: 36)
                Image(systemName: appearance.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(appearance.color)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(task.keyword)
                        .font(.subheadline.weight(.bold))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Text(appearance.label)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(appearance.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(appearance.color.opacity(0.11))
                        .clipShape(Capsule())
                        .fixedSize()
                }

                if task.hasFilters {
                    VStack(alignment: .leading, spacing: 4) {
                        if let teacher = task.teacher {
                            filterChip(icon: "person.fill", text: "教师 \(teacher)")
                        }
                        if let time = task.time {
                            filterChip(icon: "clock.fill", text: "时间 \(time)")
                        }
                    }
                }

                Text(task.note.isEmpty ? defaultNote(for: task.status) : task.note)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineSpacing(2)

                if task.attempts > 0 {
                    Text("已尝试 \(task.attempts) 次")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }

            if !engine.running {
                Button(role: .destructive) {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        engine.removeTask(id: task.id)
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 19))
                        .foregroundStyle(.secondary.opacity(0.75))
                        .frame(width: 28, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("移除 \(task.keyword)")
            }
        }
        .courseGrabCard(padding: 13, radius: 16)
    }

    private func filterChip(icon: String, text: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CourseGrabTheme.fill)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func defaultNote(for status: KeywordStatus) -> String {
        switch status {
        case .pending: "等待开始"
        case .running: "正在查询..."
        case .success: "选课成功"
        case .giveUp: "任务已停止"
        case .failed: "网络波动，准备重试"
        }
    }

    // MARK: - Actions

    private func addTask() {
        focusedField = nil
        guard !engine.running else { return }
        let keyword = keywordInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else {
            validationMessage = "请输入课程关键字"
            focusedField = .keyword
            return
        }
        if engine.addTask(keyword: keyword, teacher: teacherInput, time: timeInput) {
            keywordInput = ""
            teacherInput = ""
            timeInput = ""
            validationMessage = nil
        } else {
            validationMessage = "相同关键词与筛选条件已在列表中"
        }
    }

    private func start() {
        focusedField = nil
        validationMessage = nil
        let trimmed = retryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let milliseconds = Int(trimmed),
              (RetrySettings.minimumMilliseconds...RetrySettings.maximumMilliseconds).contains(milliseconds) else {
            validationMessage = "重试间隔需为 100–30000 之间的整数（毫秒）"
            withAnimation(.easeInOut(duration: 0.2)) { strategyExpanded = true }
            return
        }

        if engine.start(strategy: strategy, retryIntervalMs: milliseconds) {
            retryText = String(engine.retryBaseMilliseconds)
            withAnimation(.easeInOut(duration: 0.2)) {
                strategyExpanded = false
            }
        } else if engine.tasks.isEmpty {
            validationMessage = "请先添加至少一个课程关键词"
        } else if !session.isLoggedIn {
            validationMessage = "登录状态已失效，请重新登录"
        } else {
            validationMessage = "自动抢课任务已在运行中"
        }
    }
}

private struct StatusAppearance {
    let label: String
    let icon: String
    let color: Color

    init(_ status: KeywordStatus) {
        switch status {
        case .pending:
            label = "等待"
            icon = "hourglass"
            color = .secondary
        case .running:
            label = "轮询中"
            icon = "arrow.triangle.2.circlepath"
            color = CourseGrabTheme.accent
        case .success:
            label = "已选上"
            icon = "checkmark.circle.fill"
            color = Color(red: 0.08, green: 0.57, blue: 0.32)
        case .giveUp:
            label = "已停止"
            icon = "exclamationmark.octagon.fill"
            color = Color.red.opacity(0.85)
        case .failed:
            label = "重试中"
            icon = "wifi.exclamationmark"
            color = CourseGrabTheme.orange
        }
    }
}
