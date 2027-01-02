import SwiftUI

enum CourseGrabSection: String, CaseIterable, Identifiable {
    case manual
    case auto
    case logs

    var id: String { rawValue }

    var title: String {
        switch self {
        case .manual: return "手动"
        case .auto: return "自动"
        case .logs: return "日志"
        }
    }

    var icon: String {
        switch self {
        case .manual: return "hand.tap.fill"
        case .auto: return "bolt.fill"
        case .logs: return "list.bullet.rectangle"
        }
    }
}

/// “抢课”登录后的主界面。顶部导航栏标题统一由根视图设置为“抢课”。
struct CourseGrabHomeView: View {
    @EnvironmentObject private var session: AppSession
    @EnvironmentObject private var engine: AutoGrabEngine

    @State private var section: CourseGrabSection = .manual
    @State private var showLogoutConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            sectionPicker

            Group {
                switch section {
                case .manual:
                    CourseGrabManualView()
                case .auto:
                    CourseGrabAutoView()
                case .logs:
                    CourseGrabLogView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background {
            AppBackground()
        }
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                accountMenu
            }
        }
        .confirmationDialog(
            "退出登录？",
            isPresented: $showLogoutConfirm,
            titleVisibility: .visible
        ) {
            Button("退出登录", role: .destructive) {
                engine.cancel()
                session.logout()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text(
                engine.running
                    ? "自动抢课任务仍在运行，退出登录会停止任务并清除内存中的登录状态。"
                    : "将清除内存中的登录状态并返回登录页。"
            )
        }
    }

    private var sectionPicker: some View {
        HStack(spacing: 4) {
            ForEach(CourseGrabSection.allCases) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        section = item
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.icon)
                            .font(.system(size: 12, weight: .semibold))
                        Text(item.title)
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(section == item ? Color.white : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 38)
                    .background {
                        Capsule()
                            .fill(section == item ? AppPalette.accent : Color.clear)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("切换到\(item.title)抢课")
            }
        }
        .padding(4)
        .background(Color(uiColor: .tertiarySystemFill))
        .clipShape(Capsule())
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }

    private var accountMenu: some View {
        Menu {
            Section {
                Text("已登录：\(session.username ?? "")")
            }
            if engine.running {
                Text("自动抢课运行中")
            }
            Button(role: .destructive) {
                showLogoutConfirm = true
            } label: {
                Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 16, weight: .semibold))
                Text(session.username ?? "账号")
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .foregroundStyle(CourseGrabTheme.accent)
            .frame(maxWidth: 132, alignment: .trailing)
            .accessibilityLabel("当前账号 \(session.username ?? "")，打开账号菜单")
        }
    }
}
