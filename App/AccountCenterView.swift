import SwiftUI

struct AccountCenterView: View {
    @EnvironmentObject private var washingStore: WashingMachineStore
    @EnvironmentObject private var giWiFiStore: GiWiFiStore
    @Binding var selectedTab: AppTab

    @State private var confirmWashingLogout = false
    @State private var confirmGiWiFiLogout = false
    @State private var confirmAllLogout = false

    private var giWiFiHasSession: Bool {
        giWiFiStore.state == .online
            || giWiFiStore.state == .connecting
            || !giWiFiStore.settings.password.isEmpty
    }

    private var giWiFiStateColor: Color {
        switch giWiFiStore.state {
        case .online, .checking, .connecting: return AppPalette.accent
        case .failed: return AppPalette.red
        case .offline, .idle: return Color.secondary
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    headerSection
                    washingSection
                    giWiFiSection
                    allSessionsSection
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 120)
            }
            .background {
                AppBackground()
            }
            .scrollIndicators(.hidden)
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .confirmationDialog("退出洗衣机会话？", isPresented: $confirmWashingLogout, titleVisibility: .visible) {
                Button("退出洗衣机会话", role: .destructive) {
                    washingStore.logout()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将清除本机保存的洗衣机登录令牌和待支付记录，不会影响校园网模块。")
            }
            .confirmationDialog("退出校园网当前账号？", isPresented: $confirmGiWiFiLogout, titleVisibility: .visible) {
                Button("退出当前账号", role: .destructive) {
                    giWiFiStore.signOutCurrentAccount()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("仅清除本机保存的密码和登录状态，不会调用网关下线接口，已认证的网络可能仍在线。")
            }
            .confirmationDialog("退出全部账号？", isPresented: $confirmAllLogout, titleVisibility: .visible) {
                Button("退出全部账号", role: .destructive) {
                    if washingStore.loggedIn {
                        washingStore.logout()
                    }
                    giWiFiStore.signOutAllAccounts()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("会清除两个模块在本机保存的登录态和密码；账号列表、设置、订单与日志仍会保留。")
            }
        }
    }

    private var headerSection: some View {
        HStack(spacing: 14) {
            AppIconBadge(systemName: "person.fill", tint: AppPalette.accent, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text("账号中心")
                    .font(.headline)
                Text("管理洗衣机与校园网账号")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 26, padding: 18)
    }

    private var washingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "洗衣机")
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    AppIconBadge(
                        systemName: washingStore.loggedIn ? "washer.fill" : "washer",
                        tint: washingStore.loggedIn ? AppPalette.accent : Color.secondary,
                        size: 44
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            AppStatusDot(isActive: washingStore.loggedIn)
                            Text(washingStore.loggedIn ? "已登录" : "未登录")
                                .font(.headline)
                        }
                        if washingStore.loggedIn {
                            Text("手机号 \(washingStore.phoneText)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            if let user = washingStore.user {
                                Text("账号余额 \(user.balanceText)")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                            }
                        } else {
                            Text("在洗衣机页使用短信验证码登录后，这里会显示当前会话。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 8)
                    if washingStore.loggedIn {
                        logoutTextButton(action: { confirmWashingLogout = true }, accessibility: "退出洗衣机会话")
                    }
                }

                Button {
                    selectedTab = .washingMachine
                } label: {
                    Label("进入洗衣机", systemImage: "arrow.right.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(CapsuleButtonStyle(tint: AppPalette.accent, fillsWidth: true, height: 46))
            }
            .glassCard(cornerRadius: 26, padding: 18)
        }
    }

    private var giWiFiSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "校园网")
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    AppIconBadge(
                        systemName: giWiFiStore.state == .online ? "wifi" : "wifi.slash",
                        tint: giWiFiStateColor,
                        size: 44
                    )
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            AppStatusDot(isActive: giWiFiStore.state == .online)
                            Text(giWiFiStore.accounts.isEmpty ? "未添加账号" : giWiFiStore.currentAccountName)
                                .font(.headline)
                        }
                        Text("状态：\(giWiFiStore.state.title)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(giWiFiStore.state == .online ? AppPalette.accent : .secondary)
                        if !giWiFiStore.detail.isEmpty {
                            Text(giWiFiStore.detail)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text("已保存 \(giWiFiStore.accounts.count) 个账号 · 设备档案 \(giWiFiStore.currentProfile.name)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    if giWiFiHasSession {
                        logoutTextButton(action: { confirmGiWiFiLogout = true }, accessibility: "退出校园网当前账号")
                    }
                }

                Button {
                    selectedTab = .giWiFi
                } label: {
                    Label("进入校园网", systemImage: "arrow.right.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(CapsuleButtonStyle(tint: AppPalette.accent, fillsWidth: true, height: 46))
            }
            .glassCard(cornerRadius: 26, padding: 18)
        }
    }

    private var allSessionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "所有会话")
            VStack(alignment: .leading, spacing: 12) {
                let canLogout = washingStore.loggedIn || giWiFiHasSession
                Button {
                    confirmAllLogout = true
                } label: {
                    Label("退出全部账号", systemImage: "rectangle.portrait.and.arrow.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppPalette.red)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(Color(uiColor: .tertiarySystemFill), in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(AppPalette.red.opacity(0.18), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(!canLogout)
                .opacity(canLogout ? 1 : 0.45)

                Text("统一退出只清除两个模块在本机的登录态与密钥，不会删除账号配置、订单、日志，也不会调用校园网网关下线接口。洗衣机会话和校园网账号相互独立，不共享 Token。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(cornerRadius: 24, padding: 16)
        }
    }

    private func logoutTextButton(action: @escaping () -> Void, accessibility: String) -> some View {
        Button(action: action) {
            Text("退出")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibility)
    }
}
