import SwiftUI

/// 下单确认页：用系统 Sheet 承载订单详情，避免 iPad 上气泡弹窗遮挡机器状态与账号信息。
struct WashingOrderConfirmSheet: View {
    let sku: PGSku
    let onPlaced: () -> Void

    @EnvironmentObject private var store: WashingMachineStore
    @Environment(\.dismiss) private var dismiss

    @State private var payType: Int
    @State private var submitting = false

    private let options: [PayOption] = [
        PayOption(type: PGProtocol.payTypeWeChat,
                  title: "微信支付",
                  detail: "跳转微信完成付款",
                  icon: "message.fill"),
        PayOption(type: PGProtocol.payTypeAlipay,
                  title: "支付宝",
                  detail: "使用支付宝扫码或打开 App",
                  icon: "creditcard.fill"),
        PayOption(type: PGProtocol.payTypeWallet,
                  title: "余额支付",
                  detail: "从洗衣机账号余额中直接扣款",
                  icon: "wallet.pass.fill")
    ]

    init(sku: PGSku, initialPayType: Int, onPlaced: @escaping () -> Void) {
        self.sku = sku
        self.onPlaced = onPlaced
        _payType = State(initialValue: Self.normalized(initialPayType))
    }

    private static func normalized(_ type: Int) -> Int {
        switch type {
        case PGProtocol.payTypeAlipay, 15:
            return PGProtocol.payTypeAlipay
        case PGProtocol.payTypeWallet:
            return PGProtocol.payTypeWallet
        default:
            return PGProtocol.payTypeWeChat
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        amountCard
                        detailsCard
                        methodSection
                        Text("创建订单后，未付款前不会启动洗衣机；待支付订单可在订单页撤销。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
                .scrollIndicators(.hidden)
            }
            .navigationTitle("确认订单")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("返回") { dismiss() }
                        .disabled(submitting)
                }
            }
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(submitting)
    }

    private var amountCard: some View {
        VStack(spacing: 8) {
            Text(sku.name)
                .font(.headline)
                .multilineTextAlignment(.center)
            Text(sku.priceText)
                .font(.system(size: 42, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(.primary)
            if !sku.feature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(sku.feature)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 24, padding: 20)
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("订单详情")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            detailRow("洗衣机", store.device?.name ?? "当前设备")
            if let device = store.device {
                detailRow("设备编号", device.deviceId)
                if !device.orgName.isEmpty {
                    detailRow("服务网点", device.orgName)
                }
            }
            detailRow("预计完成时间", "付款后按所选套餐计时")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(cornerRadius: 22, padding: 16)
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value.isEmpty ? "—" : value)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
        }
    }

    private var methodSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("选择支付方式")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
            VStack(spacing: 0) {
                ForEach(options) { option in
                    Button {
                        payType = option.type
                    } label: {
                        HStack(spacing: 12) {
                            AppIconBadge(systemName: option.icon,
                                         tint: payType == option.type ? AppPalette.accent : Color.secondary.opacity(0.55),
                                         size: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text(option.detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Image(systemName: payType == option.type ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(payType == option.type ? AppPalette.accent : Color.secondary.opacity(0.45))
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(submitting)

                    if option.id != options.last?.id {
                        Divider().opacity(0.45)
                    }
                }
            }
            .glassCard(cornerRadius: 22, padding: 14)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            Button {
                submit()
            } label: {
                HStack(spacing: 8) {
                    if submitting {
                        ProgressView().tint(.white)
                    }
                    Text(primaryTitle)
                }
            }
            .buttonStyle(CapsuleButtonStyle(tint: AppPalette.accent, fillsWidth: true, height: 56))
            .disabled(submitting || !sku.available)
            .opacity(submitting || !sku.available ? 0.55 : 1)

            Text(payType == PGProtocol.payTypeWallet
                 ? "将立即从账号余额扣款"
                 : "下单后进入收银台，付款前不会启动洗衣机")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private var primaryTitle: String {
        switch payType {
        case PGProtocol.payTypeWallet:
            return "用余额支付 \(sku.priceText)"
        case PGProtocol.payTypeAlipay:
            return "创建订单并去支付宝支付"
        default:
            return "创建订单并去微信支付"
        }
    }

    private func submit() {
        guard !submitting, sku.available else { return }
        submitting = true
        let selected = payType
        Task {
            let ok = await store.placeOrder(sku: sku, payType: selected)
            submitting = false
            if ok {
                onPlaced()
            }
            // 失败时关闭下单页，让父视图的提示弹窗显示具体原因；成功时进入收银台或显示余额结果。
            dismiss()
        }
    }
}

private struct PayOption: Identifiable {
    let type: Int
    let title: String
    let detail: String
    let icon: String
    var id: Int { type }
}
