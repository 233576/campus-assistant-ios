import SwiftUI
import UIKit

/// 设置页：账号、支付方式、自动刷新、接口信息、关于。
struct WashingSettingsView: View {
    @EnvironmentObject private var store: WashingMachineStore

    @State private var showingLogin = false
    @State private var showingRecharge = false
    @State private var copiedToken: String?

    var body: some View {
        ZStack {
            AppBackground()

            ScrollView {
                VStack(spacing: 14) {
                    header
                    accountCard
                    payCard
                    refreshCard
                    endpointCard
                    aboutCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .sheet(isPresented: $showingLogin) {
            WashingLoginSheet().environmentObject(store)
        }
        .sheet(isPresented: $showingRecharge) {
            WashingRechargeView().environmentObject(store)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("设置")
                .font(.system(size: 26, weight: .bold))
                .foregroundStyle(AppTheme.textPrimary)
            Text("管理洗衣机账号、支付方式与刷新行为")
                .font(.system(size: 12))
                .foregroundStyle(AppTheme.textTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 12)
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionHeader(title: "账号")

            if store.loggedIn {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.phoneText)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(AppTheme.textPrimary)
                        Text("余额 \(store.user?.balanceText ?? "—")")
                            .font(.system(size: 12))
                            .foregroundStyle(AppTheme.textTertiary)
                    }
                    Spacer()
                    Text(store.user?.hasVip == true ? "会员" : "普通")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(AppTheme.accent)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .appPill(selected: true)
                }

                Button {
                    store.logout()
                } label: {
                    Text("退出登录")
                        .font(.system(size: 14, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AppButtonStyle(tint: AppTheme.red, filled: false, height: 44))
            } else {
                Text("还没有登录。登录一次，之后打开 App 会自动检测状态。")
                    .font(.system(size: 12))
                    .foregroundStyle(AppTheme.textTertiary)
                Button {
                    showingLogin = true
                } label: {
                    Text("手机号登录")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(AppButtonStyle(tint: AppTheme.accent, filled: true, height: 46))
            }
        }
        .padding(16)
        .appCard()
    }

    private var payCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionHeader(title: "默认支付方式")
            VStack(spacing: 8) {
                payOption(title: "微信支付", detail: "下单后出微信付款码 / 唤起微信",
                          tint: AppTheme.green, icon: "message.fill",
                          type: PGProtocol.payTypeWeChat)
                payOption(title: "支付宝", detail: "下单后出支付宝付款码",
                          tint: AppTheme.accent, icon: "a.circle.fill",
                          type: PGProtocol.payTypeAlipay)
                payOption(title: "余额支付", detail: "直接扣余额，余额 ¥\(store.user?.balanceText ?? "—")",
                          tint: AppTheme.orange, icon: "wallet.bifold.fill",
                          type: PGProtocol.payTypeWallet)
            }

            HStack(spacing: 10) {
                Button {
                    showingRecharge = true
                } label: {
                    Text("充值店铺余额")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                }
                .buttonStyle(AppButtonStyle(tint: AppTheme.orange, filled: false, height: 40))
            }

            Text("支付面板里还能随时换渠道，订单号不变。余额不足时用微信/支付宝扫码即可。")
                .font(.system(size: 11))
                .foregroundStyle(AppTheme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .appCard()
    }

    private func payOption(title: String, detail: String, tint: Color,
                           icon: String, type: Int) -> some View {
        Button {
            store.setPayType(type)
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(tint.opacity(0.16)).frame(width: 34, height: 34)
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(AppTheme.textTertiary)
                }
                Spacer()
                Image(systemName: store.settings.payType == type ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(store.settings.payType == type ? tint : AppTheme.textTertiary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                    .fill(store.settings.payType == type ? tint.opacity(0.10) : AppTheme.surfaceHigh)
            )
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.controlRadius, style: .continuous)
                    .strokeBorder(store.settings.payType == type ? tint.opacity(0.45) : AppTheme.stroke,
                                  lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var refreshCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionHeader(title: "启动自动检测")
            Toggle(isOn: Binding(
                get: { store.settings.autoRefresh },
                set: { store.setAutoRefresh($0) }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("打开 App 等 2 秒自动查状态")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(AppTheme.textPrimary)
                    Text("关掉就只在你手动点的时候刷新")
                        .font(.system(size: 11))
                        .foregroundStyle(AppTheme.textTertiary)
                }
            }
            .tint(AppTheme.accent)
        }
        .padding(16)
        .appCard()
    }

    private var endpointCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionHeader(title: "接口信息")
            infoRow("服务地址", PGProtocol.base)
            infoRow("通道", PGProtocol.channel)
            infoRow("客户端版本", "\(PGProtocol.appVersion) (\(PGProtocol.versionCode))")
            infoRow("分类", PGProtocol.categoryCode)
        }
        .padding(16)
        .appCard()
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.system(size: 12))
                .foregroundStyle(AppTheme.textTertiary)
                .frame(width: 78, alignment: .leading)
            Text(value)
                .font(.system(size: 12))
                .foregroundStyle(AppTheme.textSecondary)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            AppSectionHeader(title: "关于")
            infoRow("版本", Self.appVersion)
            Text("协议参考 Cumpus / wash / baotuquan-light 三个开源项目，只复刻了洗衣机（categoryCode=wash）这一条链路：扫码 → 选套餐 → 下单 → 扫码支付 → 查订单。")
                .font(.system(size: 11))
                .foregroundStyle(AppTheme.textTertiary)
            Button {
                let token = store.loginToken()
                guard !token.isEmpty else {
                    copiedToken = "还没登录，没有凭证"
                    return
                }
                UIPasteboard.general.string = token
                copiedToken = "已复制 \(token.count) 个字符"
            } label: {
                Text("复制登录凭证（调试）")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.plain)
            .appField()
            if let copiedToken {
                Text(copiedToken)
                    .font(.system(size: 11))
                    .foregroundStyle(AppTheme.textTertiary)
            }
        }
        .padding(16)
        .appCard(fill: AppTheme.surfaceLow)
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }
}
