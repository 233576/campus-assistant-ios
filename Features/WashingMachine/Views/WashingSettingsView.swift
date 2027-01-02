import SwiftUI
import UIKit

/// 设置页：账号、支付方式、自动刷新、接口信息、关于。
struct WashingSettingsView: View {
    @EnvironmentObject private var store: WashingMachineStore

    @State private var showingLogin = false
    @State private var showingRecharge = false
    @State private var copiedToken: String?

    private var payTypeSelection: Binding<Int> {
        Binding(
            get: { store.settings.payType },
            set: { store.setPayType($0) }
        )
    }

    var body: some View {
        Form {
            accountSection
            paySection
            refreshSection
            endpointSection
            aboutSection
        }
        .listStyle(.insetGrouped)
        .appFormBackground()
        .navigationTitle("洗衣机设置")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingLogin) {
            WashingLoginSheet().environmentObject(store)
        }
        .sheet(isPresented: $showingRecharge) {
            WashingRechargeView().environmentObject(store)
        }
    }

    @ViewBuilder
    private var accountSection: some View {
        Section("账号") {
            if store.loggedIn {
                LabeledContent("手机号", value: store.phoneText)
                    .listRowSeparator(.hidden)
                LabeledContent("余额", value: store.user?.balanceText ?? "—")
                    .listRowSeparator(.hidden)
                LabeledContent("会员", value: store.user?.hasVip == true ? "会员" : "普通")
                    .listRowSeparator(.hidden)
                Button("退出登录", role: .destructive) {
                    store.logout()
                }
                .listRowSeparator(.hidden)
            } else {
                Text("还没有登录。登录一次，之后打开 App 会自动检测状态。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
                Button {
                    showingLogin = true
                } label: {
                    Label("手机号登录", systemImage: "phone")
                }
                .listRowSeparator(.hidden)
            }
        }
    }

    private var paySection: some View {
        Section {
            Picker("默认支付方式", selection: payTypeSelection) {
                Text("微信支付").tag(PGProtocol.payTypeWeChat)
                Text("支付宝").tag(PGProtocol.payTypeAlipay)
                Text("余额支付").tag(PGProtocol.payTypeWallet)
            }
            .pickerStyle(.menu)
            .tint(AppPalette.accent)
            .listRowSeparator(.hidden)

            LabeledContent("微信支付", value: "下单后出付款码 / 唤起应用")
                .listRowSeparator(.hidden)
            LabeledContent("支付宝", value: "下单后出支付宝付款码")
                .listRowSeparator(.hidden)
            LabeledContent("余额支付", value: "当前 ¥\(store.user?.balanceText ?? "—")")
                .listRowSeparator(.hidden)

            Button {
                showingRecharge = true
            } label: {
                Label("充值店铺余额", systemImage: "plus.circle")
            }
            .listRowSeparator(.hidden)
        } header: {
            Text("默认支付方式")
        } footer: {
            Text("支付面板里还能随时换渠道，订单号不变。余额不足时用微信或支付宝扫码即可。")
        }
    }

    private var refreshSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { store.settings.autoRefresh },
                set: { store.setAutoRefresh($0) }
            )) {
                Text("打开 App 等 2 秒自动查状态")
            }
            .tint(AppPalette.accent)
            .listRowSeparator(.hidden)
        } header: {
            Text("启动自动检测")
        } footer: {
            Text("关掉就只在你手动点的时候刷新。")
        }
    }

    private var endpointSection: some View {
        Section("接口信息") {
            LabeledContent("服务地址") {
                Text(PGProtocol.base)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
                    .multilineTextAlignment(.trailing)
            }
            .listRowSeparator(.hidden)
            LabeledContent("通道", value: PGProtocol.channel)
                .listRowSeparator(.hidden)
            LabeledContent("客户端版本", value: "\(PGProtocol.appVersion) (\(PGProtocol.versionCode))")
                .listRowSeparator(.hidden)
            LabeledContent("分类", value: PGProtocol.categoryCode)
                .listRowSeparator(.hidden)
        }
    }

    private var aboutSection: some View {
        Section {
            LabeledContent("版本", value: Self.appVersion)
                .listRowSeparator(.hidden)
            Text("复刻洗衣机（categoryCode=wash）链路：扫码 → 选套餐 → 下单 → 支付 → 查订单。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .listRowSeparator(.hidden)
            Button {
                let token = store.loginToken()
                guard !token.isEmpty else {
                    copiedToken = "还没登录，没有凭证"
                    return
                }
                UIPasteboard.general.string = token
                copiedToken = "已复制 \(token.count) 个字符"
            } label: {
                Label("复制登录凭证（调试）", systemImage: "doc.on.doc")
            }
            .listRowSeparator(.hidden)
            if let copiedToken {
                Text(copiedToken)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            }
        } header: {
            Text("关于")
        } footer: {
            Text("洗衣机模块的功能与协议来自 pangguai-ios 及其上游参考项目，详见仓库 README 与 ATTRIBUTIONS。")
        }
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
