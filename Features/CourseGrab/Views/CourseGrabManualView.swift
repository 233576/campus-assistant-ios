import SwiftUI

struct CourseGrabManualView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var logs: LogStore

    @State private var query = ""
    @State private var searching = false
    @State private var errorMessage: String?
    @State private var course: Course?
    @State private var lastQuery = ""
    @State private var grabbingDoId: String?
    @State private var resultAlert: GrabResultAlert?
    @FocusState private var searchFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                searchCard

                if let errorMessage {
                    CourseGrabMessageBanner(text: errorMessage)
                }

                resultContent
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .alert(item: $resultAlert) { item in
            Alert(
                title: Text(item.title),
                message: Text(item.message),
                dismissButton: .default(Text("好"))
            )
        }
        .onChange(of: query) { newValue in
            if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                course = nil
                lastQuery = ""
                errorMessage = nil
            }
        }
    }

    // MARK: - Search

    private var searchCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("查找教学班")
                    .font(.headline)
                Text("输入课程名称、关键字或教学班号，再选择要抢的教学班。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.secondary)
                    TextField("例如：高等数学 / 大学英语", text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                        .focused($searchFocused)
                        .disabled(searching)
                        .onSubmit {
                            searchFocused = false
                            if !searching { Task { await search() } }
                        }
                }
                .padding(.horizontal, 12)
                .frame(height: 47)
                .background(CourseGrabTheme.fill)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                Button {
                    searchFocused = false
                    Task { await search() }
                } label: {
                    Group {
                        if searching {
                            ProgressView()
                                .tint(.white)
                                .controlSize(.small)
                        } else {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 17, weight: .bold))
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(width: 50, height: 47)
                    .background(CourseGrabTheme.actionGradient)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .opacity(searching ? 0.78 : 1)
                }
                .buttonStyle(.plain)
                .disabled(searching)
                .accessibilityLabel("搜索")
                .accessibilityIdentifier("manual.search")
            }
        }
        .courseGrabCard(padding: 15)
    }

    // MARK: - Results

    @ViewBuilder
    private var resultContent: some View {
        if let course {
            if course.jxb.isEmpty {
                CourseGrabEmptyStateCard(
                    icon: "tray",
                    title: "没有可选教学班",
                    message: "「\(lastQuery)」当前没有可选教学班。\n可以换一个关键字，或稍后重新搜索。"
                )
            } else {
                VStack(alignment: .leading, spacing: 11) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("查询结果")
                            .font(.headline)
                        Text("\(course.jxb.count) 个教学班")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(CourseGrabTheme.accent)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(CourseGrabTheme.accent.opacity(0.11))
                            .clipShape(Capsule())
                        Spacer()
                        Text("课程 \(course.kchId)")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .padding(.horizontal, 2)

                    LazyVStack(spacing: 12) {
                        ForEach(course.jxb) { section in
                            sectionCard(section, courseId: course.kchId)
                        }
                    }
                }
            }
        } else if errorMessage == nil {
            CourseGrabEmptyStateCard(
                icon: "text.magnifyingglass",
                title: "输入关键字后点击搜索",
                message: "支持课程名称、关键字或教学班号。\n搜索到结果后，点「立即抢课」提交选课。"
            )
        }
    }

    private func sectionCard(_ section: Jxb, courseId: String) -> some View {
        let isGrabbing = grabbingDoId == section.doId
        let anyGrabbing = grabbingDoId != nil

        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Text("教学班 \(section.jxbId)")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 8)
                if section.doId != section.jxbId {
                    Text("doId \(section.doId)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                infoRow(
                    icon: "person.fill",
                    label: "教师",
                    value: section.jsxx.isEmpty ? "暂未公布" : section.jsxx
                )
                infoRow(
                    icon: "clock.fill",
                    label: "时间",
                    value: section.sksj.isEmpty ? "暂未公布" : section.sksj
                )
            }

            Button {
                Task { await grab(section, courseId: courseId) }
            } label: {
                HStack(spacing: 7) {
                    if isGrabbing {
                        ProgressView()
                            .tint(.white)
                            .controlSize(.small)
                    } else {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 13, weight: .bold))
                    }
                    Text(isGrabbing ? "抢课中…" : "立即抢课")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(CourseGrabTheme.actionGradient)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .opacity(anyGrabbing && !isGrabbing ? 0.5 : 1)
            }
            .buttonStyle(.plain)
            .disabled(anyGrabbing)
            .accessibilityLabel("立即抢课，教学班 \(section.jxbId)")
        }
        .courseGrabCard(padding: 14, radius: 16)
    }

    private func infoRow(icon: String, label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(CourseGrabTheme.accent)
                .frame(width: 20, height: 20)
                .background(CourseGrabTheme.accent.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - Actions

    private func search() async {
        guard !searching else { return }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        errorMessage = nil
        guard !trimmed.isEmpty else {
            errorMessage = "请输入课程关键字或教学班号"
            course = nil
            lastQuery = ""
            return
        }

        searching = true
        defer { searching = false }
        do {
            let found = try await session.fetchCourses(trimmed)
            course = found
            lastQuery = trimmed
        } catch let error as ElytraError {
            course = nil
            lastQuery = ""
            switch error.kind {
            case .loginFailed:
                logs.error("检测到登录失效，正在退出登录...")
                session.logout()
            case .notyetStarted:
                errorMessage = "选课尚未开放，请稍后重试"
            case .jxbNotFound:
                errorMessage = "未找到教学班：\(trimmed)"
            default:
                errorMessage = "搜索失败：\(error.message)"
            }
        } catch let error as SessionError {
            course = nil
            lastQuery = ""
            if error == .notLoggedIn {
                session.logout()
            } else {
                errorMessage = "搜索失败：\(error.localizedDescription)"
            }
        } catch {
            course = nil
            lastQuery = ""
            errorMessage = "搜索失败：\(error.localizedDescription)"
        }
    }

    private func grab(_ section: Jxb, courseId: String) async {
        guard grabbingDoId == nil else { return }
        grabbingDoId = section.doId
        defer { grabbingDoId = nil }

        do {
            let response = try await session.selectCourse(
                courseId: courseId,
                courseDoId: section.doId
            )
            let outcome = GrabPolicy.classify(response)
            let fallback = "选课失败（未知原因）"
            let message = response.msg ?? fallback
            switch outcome {
            case .success:
                resultAlert = GrabResultAlert(title: "选课成功", message: response.msg ?? "选课成功")
            case .alreadySelected:
                resultAlert = GrabResultAlert(title: "已有教学班", message: message)
            default:
                resultAlert = GrabResultAlert(title: "选课失败", message: message)
            }
        } catch let error as ElytraError {
            if error.kind == .loginFailed {
                logs.error("检测到登录失效，正在退出登录...")
                session.logout()
                return
            }
            if error.kind == .notyetStarted {
                resultAlert = GrabResultAlert(
                    title: "选课尚未开放",
                    message: "选课尚未开放（init 未就绪），请稍后重试"
                )
            } else {
                resultAlert = GrabResultAlert(title: "抢课失败", message: error.message)
            }
        } catch let error as SessionError {
            if error == .notLoggedIn {
                session.logout()
            } else {
                resultAlert = GrabResultAlert(title: "抢课失败", message: error.localizedDescription)
            }
        } catch {
            resultAlert = GrabResultAlert(
                title: "抢课失败",
                message: error.localizedDescription
            )
        }
    }
}

private struct GrabResultAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}
