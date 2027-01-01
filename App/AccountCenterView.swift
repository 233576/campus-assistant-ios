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
        case .online: return .green
        case .checking, .connecting: return Color.accentColor
        case .failed: return .red
        case .offline, .idle: return .secondary
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("账号中心")
                                .font(.headline)
                            Text("统一查看和退出两个模块的本机会话；后端凭证仍由各自模块独立保存。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                    }
                }

                Section("洗衣机") {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: washingStore.loggedIn ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(washingStore.loggedIn ? .green : .secondary)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(washingStore.loggedIn ? "已登录" : "未登录")
                                .font(.headline)
                            if washingStore.loggedIn {
                                Text("手机号 \(washingStore.phoneText)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                if let user = washingStore.user {
                                    Text("账号余额 ¥ \(user.balanceText.isEmpty ? "—" : user.balanceText)")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            } else {
                                Text("在洗衣机页使用短信验证码登录后，这里会显示当前会话。")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    Button {
                        selectedTab = .washingMachine
                    } label: {
                        Label("进入洗衣机", systemImage: "arrow.right.circle")
                    }

                    if washingStore.loggedIn {
                        Button(role: .destructive) {
                            confirmWashingLogout = true
                        } label: {
                            Label("退出会话", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                }

                Section("校园网") {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: giWiFiStore.state == .online ? "wifi" : "wifi.slash")
                            .font(.title3)
                            .foregroundStyle(giWiFiStateColor)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(giWiFiStore.currentAccountName)
                                .font(.headline)
                            Text("状态：\(giWiFiStore.state.title)")
                                .font(.subheadline)
                                .foregroundStyle(giWiFiStateColor)
                            if !giWiFiStore.detail.isEmpty {
                                Text(giWiFiStore.detail)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            Text("已保存 \(giWiFiStore.accounts.count) 个账号 · 设备档案 \(giWiFiStore.currentProfile.name)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        selectedTab = .giWiFi
                    } label: {
                        Label("进入校园网", systemImage: "arrow.right.circle")
                    }

                    if giWiFiHasSession {
                        Button(role: .destructive) {
                            confirmGiWiFiLogout = true
                        } label: {
                            Label("退出当前", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    }
                }

                Section {
                    Button(role: .destructive) {
                        confirmAllLogout = true
                    } label: {
                        Label("退出全部账号", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .disabled(!washingStore.loggedIn && !giWiFiHasSession)
                } header: {
                    Text("所有会话")
                } footer: {
                    Text("统一退出只清除两个模块在本机的登录态与密钥，不会删除账号配置、订单、日志，也不会调用校园网网关下线接口。洗衣机会话和校园网账号相互独立，不共享 Token。")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            .navigationBarTitleDisplayMode(.inline)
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
}
