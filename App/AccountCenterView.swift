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

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()

                ScrollView {
                    VStack(spacing: 14) {
                        introCard
                        washingCard
                        giWiFiCard
                        allSessionsCard
                        isolationNote
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(AppTheme.background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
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

    // MARK: - 概览

    private var introCard: some View {
        HStack(spacing: 14) {
            AppStatusMark(symbol: "person.crop.circle.fill", tint: AppTheme.accent, size: 56)
            VStack(alignment: .leading, spacing: 5) {
                Text("账号中心")
                    .font(.headline)
                    .foregroundStyle(AppTheme.textPrimary)
                Text("统一查看和退出两个模块的本机会话；后端凭证仍由各自模块独立保存。")
                    .font(.footnote)
                    .foregroundStyle(AppTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(16)
        .appCard()
    }

    // MARK: - 洗衣机

    private var washingCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            AppSectionHeader(title: "洗衣机")

            HStack(alignment: .top, spacing: 12) {
                AppStatusMark(
                    symbol: washingStore.loggedIn ? "checkmark" : "drop",
                    tint: washingStore.loggedIn ? AppTheme.green : AppTheme.textTertiary,
                    size: 44
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(washingStore.loggedIn ? "已登录" : "未登录")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(washingStore.loggedIn ? AppTheme.green : AppTheme.textPrimary)
                    if washingStore.loggedIn {
                        Text("手机号 \(washingStore.phoneText)")
                            .font(.footnote)
                            .foregroundStyle(AppTheme.textSecondary)
                        if let user = washingStore.user {
                            Text("账号余额 ¥ \(user.balanceText.isEmpty ? "—" : user.balanceText)")
                                .font(.footnote)
                                .foregroundStyle(AppTheme.textSecondary)
                        }
                    } else {
                        Text("在洗衣机页使用短信验证码登录后，这里会显示当前会话。")
                            .font(.footnote)
                            .foregroundStyle(AppTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                Button("进入洗衣机") {
                    selectedTab = .washingMachine
                }
                .buttonStyle(AppButtonStyle(tint: AppTheme.accent, filled: true, height: 44))

                if washingStore.loggedIn {
                    Button("退出会话") {
                        confirmWashingLogout = true
                    }
                    .buttonStyle(AppButtonStyle(tint: AppTheme.red, filled: false, height: 44))
                }
            }
        }
        .padding(16)
        .appCard()
    }

    // MARK: - 校园网

    private var giWiFiCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            AppSectionHeader(title: "校园网")

            HStack(alignment: .top, spacing: 12) {
                AppStatusMark(
                    symbol: giWiFiStore.state == .online ? "wifi" : "wifi.slash",
                    tint: giWiFiStateColor,
                    size: 44
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(giWiFiStore.currentAccountName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("状态：\(giWiFiStore.state.title)")
                        .font(.footnote)
                        .foregroundStyle(giWiFiStateColor)
                    Text(giWiFiStore.detail)
                        .font(.footnote)
                        .foregroundStyle(AppTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("已保存 \(giWiFiStore.accounts.count) 个账号 · 设备档案 \(giWiFiStore.currentProfile.name)")
                        .font(.caption)
                        .foregroundStyle(AppTheme.textTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            HStack(spacing: 10) {
                Button("进入校园网") {
                    selectedTab = .giWiFi
                }
                .buttonStyle(AppButtonStyle(tint: AppTheme.accent, filled: true, height: 44))

                if giWiFiHasSession {
                    Button("退出当前") {
                        confirmGiWiFiLogout = true
                    }
                    .buttonStyle(AppButtonStyle(tint: AppTheme.red, filled: false, height: 44))
                }
            }
        }
        .padding(16)
        .appCard()
    }

    private var giWiFiStateColor: Color {
        switch giWiFiStore.state {
        case .online: return AppTheme.green
        case .checking, .connecting: return AppTheme.accent
        case .failed: return AppTheme.red
        case .offline, .idle: return AppTheme.textTertiary
        }
    }

    // MARK: - 全部退出与说明

    private var allSessionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionHeader(title: "所有会话")
            Text("统一退出只清除两个模块在本机的登录态与密钥，不会删除账号配置、订单、日志，也不会调用校园网网关下线接口。")
                .font(.footnote)
                .foregroundStyle(AppTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button("退出全部账号") {
                confirmAllLogout = true
            }
            .buttonStyle(AppButtonStyle(tint: AppTheme.red, filled: false, height: 46))
            .disabled(!washingStore.loggedIn && !giWiFiHasSession)
            .opacity(!washingStore.loggedIn && !giWiFiHasSession ? 0.45 : 1)
        }
        .padding(16)
        .appCard(fill: AppTheme.surfaceLow)
    }

    private var isolationNote: some View {
        Text("洗衣机会话和校园网账号相互独立，不共享 Token。退出后如需恢复，可重新登录或在「校园网 → 设置 → 账号管理」中重新填写密码。")
            .font(.caption)
            .foregroundStyle(AppTheme.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}
