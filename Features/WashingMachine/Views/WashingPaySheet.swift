import SwiftUI
import UIKit
import WebKit

/// 支付面板：微信 / 支付宝 / 余额，三个渠道都能在同一笔订单上切换（订单号不变）。
///
/// - 微信：拿 `prepayParam`，可能是 `mweb_url`（走应用内网页，网页里会自己唤起微信）、
///   `code_url`（画二维码）、`weixin://`（直接 open），也可能是 App 支付参数。
///   未签名基线不集成微信 OpenSDK；App 支付参数只做提示、复制和换渠道/扫码回退。
/// - 支付宝：拼 `alipays://platformapi/startapp?appId=20000125&orderSuffix=…`，同时出二维码。
/// - 余额：`/pay/unify/pay` 当场扣款。
struct WashingPaySheet: View {
    let payment: WashingPendingPayment

    @EnvironmentObject private var store: WashingMachineStore
    @Environment(\.dismiss) private var dismiss

    @State private var paying = false
    @State private var switching = false
    @State private var alertMessage: String?
    @State private var showingRecharge = false
    @State private var showingWebPay = false
    @State private var webPayURL: URL?
    @State private var showRaw = false
    @State private var showParam = false

    private var current: WashingPendingPayment { store.pending ?? payment }
    private var payType: Int { current.payType }
    private var handoff: PGProtocol.PayHandoff {
        PGProtocol.handoff(param: current.prepayParam, payType: payType)
    }
    private var openButtonTitle: String {
        if handoff.canOpen {
            return "打开\(PGProtocol.payTitle(payType))付款"
        }
        if handoff.isWechatAppParam {
            return "当前无法直接拉起，请换渠道"
        }
        return "请扫码或更换支付方式"
    }
    private var balanceText: String {
        let text = store.user?.balanceText ?? ""
        return text.isEmpty ? "—" : text
    }
    private var payTypeSelection: Binding<Int> {
        Binding(
            get: { payType },
            set: { type in
                guard type != payType, !switching else { return }
                Task { await switchTo(type) }
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                amountSection
                channelSection
                paySection
                balanceSection
                infoSection
                actionSection
            }
            .navigationTitle(PGProtocol.payTitle(payType))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .sheet(isPresented: $showingRecharge) {
                WashingRechargeView().environmentObject(store)
            }
            .sheet(isPresented: $showingWebPay) {
                if let url = webPayURL {
                    NavigationStack {
                        WashingPayWebView(url: url)
                            .ignoresSafeArea(edges: .bottom)
                            .navigationTitle("付款")
                            .navigationBarTitleDisplayMode(.inline)
                            .toolbar {
                                ToolbarItem(placement: .cancellationAction) {
                                    Button("关闭") { showingWebPay = false }
                                }
                            }
                    }
                }
            }
            .alert("提示", isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("好", role: .cancel) { alertMessage = nil }
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    // MARK: - 区块

    private var amountSection: some View {
        Section("待支付") {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("¥")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Text(current.price.isEmpty ? "0.00" : current.price)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .monospacedDigit()
                Spacer()
            }
            LabeledContent("套餐", value: current.skuName.isEmpty ? current.machineName : current.skuName)
            if !current.machineName.isEmpty {
                LabeledContent("洗衣机", value: current.machineName)
            }
        }
    }

    private var channelSection: some View {
        Section {
            Picker("支付方式", selection: payTypeSelection) {
                Text("微信支付").tag(PGProtocol.payTypeWeChat)
                Text("支付宝").tag(PGProtocol.payTypeAlipay)
                Text("余额").tag(PGProtocol.payTypeWallet)
            }
            .pickerStyle(.segmented)
            .disabled(switching)

            if switching {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在切换支付方式…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("支付方式")
        }
    }

    @ViewBuilder
    private var paySection: some View {
        if payType != PGProtocol.payTypeWallet {
            Section("支付") {
                if current.prepayParam.isEmpty {
                    Label("没有拿到支付串", systemImage: "exclamationmark.triangle")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    Text(store.lastPrepayError ?? "点下面的「重新取支付串」再试一次。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    if let text = handoff.qr, handoff.showQR {
                        AppQRCodeView(text: text, size: 208)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                        Text(payType == PGProtocol.payTypeWeChat
                             ? "用微信「扫一扫」扫这个码付款（也可以截屏后用相册识别）"
                             : "用支付宝「扫一扫」扫这个码付款")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }

                    if !handoff.note.isEmpty {
                        Label {
                            Text(handoff.note)
                                .fixedSize(horizontal: false, vertical: true)
                        } icon: {
                            Image(systemName: "info.circle")
                        }
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    }
                }
            }
        }
    }

    private var balanceSection: some View {
        Section("余额") {
            HStack(spacing: 12) {
                Image(systemName: "wallet.bifold.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text("账号余额")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("¥ \(balanceText)")
                        .font(.headline)
                        .monospacedDigit()
                    Text("店铺余额 \(store.shopBalanceText)")
                        .font(.caption)
                        .foregroundStyle(store.shopBalanceTotal > 0 ? .green : .secondary)
                }
                Spacer()
                Button("去充值") {
                    showingRecharge = true
                }
                .buttonStyle(.bordered)
                .tint(.orange)
            }
        }
    }

    private var infoSection: some View {
        Section("订单信息") {
            LabeledContent("订单号") {
                Text(current.orderId)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
            }
            LabeledContent("网点", value: current.orgName.isEmpty ? "—" : current.orgName)
            LabeledContent("支付方式", value: PGProtocol.payTitle(payType))
            LabeledContent("支付串", value: current.prepayParam.isEmpty
                           ? "空（点重新取支付串）"
                           : "\(current.prepayParam.count) 字符")

            if !current.prepayParam.isEmpty {
                DisclosureGroup("查看支付串全文", isExpanded: $showParam) {
                    Text(current.prepayParam)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !store.lastPrepayRaw.isEmpty {
                DisclosureGroup("查看原始响应", isExpanded: $showRaw) {
                    Text(store.lastPrepayRaw)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private var actionSection: some View {
        Section {
            if payType == PGProtocol.payTypeWallet {
                Button {
                    Task { await payWithWallet() }
                } label: {
                    HStack(spacing: 8) {
                        if paying { ProgressView() }
                        Text(paying ? "支付中…" : "立即用余额支付")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(paying)
            } else {
                if !handoff.canOpen, handoff.isWechatAppParam {
                    Label {
                        Text("服务端返回的是微信 App/JSAPI 支付参数，不包含可跳转链接。未签名构建不集成微信 OpenSDK，可复制参数、更换支付方式或使用二维码。")
                            .fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "info.circle")
                    }
                    .font(.footnote)
                    .foregroundStyle(.orange)
                }

                Button {
                    openPayTarget()
                } label: {
                    Text(openButtonTitle)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(payType == PGProtocol.payTypeWeChat ? .green : Color.accentColor)
                .disabled(switching || !handoff.canOpen)

                Button {
                    UIPasteboard.general.string = current.prepayParam
                    alertMessage = "支付串已复制（\(current.prepayParam.count) 字符）"
                } label: {
                    Label("复制支付串", systemImage: "doc.on.doc")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            Button {
                Task { await refreshStatus() }
            } label: {
                Label("我付好了，查状态", systemImage: "checkmark.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .tint(.green)

            HStack(spacing: 10) {
                Button {
                    Task { await reprepare() }
                } label: {
                    Label("重新取支付串", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button(role: .destructive) {
                    Task { await cancelOrder() }
                } label: {
                    Label("撤销订单", systemImage: "xmark.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: - 动作

    private func switchTo(_ type: Int) async {
        switching = true
        let error = await store.switchPayType(type)
        switching = false
        if let error = error {
            alertMessage = error
        } else if store.pending == nil {
            dismiss()
        }
    }

    private func openPayTarget() {
        let plan = handoff
        if !plan.schemes.isEmpty {
            openSchemes(plan.schemes, index: 0)
            return
        }
        if let web = plan.web {
            webPayURL = web
            showingWebPay = true
            return
        }
        if plan.isWechatAppParam {
            UIPasteboard.general.string = current.prepayParam
            alertMessage = "当前未签名构建不包含微信 OpenSDK，无法直接唤起这类 App 支付参数。"
                + "参数已复制到剪贴板；可以换余额、换支付宝，或用另一台手机扫码。"
            return
        }
        alertMessage = "没有可用的跳转方式，先用另一台手机扫码吧"
    }

    /// 依次尝试服务端原样返回的跳转链接；客户端不再拼接微信 H5 支付地址。
    private func openSchemes(_ urls: [URL], index: Int) {
        guard index < urls.count else {
            UIPasteboard.general.string = current.prepayParam
            alertMessage = "系统没有接受任何一个\(PGProtocol.payTitle(payType))跳转链接。"
                + "支付串已复制到剪贴板；也可以换渠道，或用另一台手机扫码。"
            return
        }
        let url = urls[index]
        UIApplication.shared.open(url, options: [:]) { ok in
            if !ok {
                Task { @MainActor in
                    openSchemes(urls, index: index + 1)
                }
            }
        }
    }

    private func payWithWallet() async {
        guard !paying else { return }
        paying = true
        let error = await store.payWithWallet()
        paying = false
        if let error = error {
            alertMessage = error
        } else {
            dismiss()
        }
    }

    private func reprepare() async {
        switching = true
        await store.reopenPrepay()
        switching = false
        if let error = store.lastPrepayError {
            alertMessage = error
        }
    }

    private func refreshStatus() async {
        switching = true
        let paid = await store.checkPendingPayment()
        switching = false
        if paid {
            dismiss()
        } else {
            alertMessage = "还没查到付款成功。等几秒再点一次，或者去「订单」页看一下。"
        }
    }

    private func cancelOrder() async {
        guard !paying else { return }
        paying = true
        await store.cancelPending()
        paying = false
        dismiss()
    }
}

/// 应用内打开的支付网页（微信 H5 支付 / 支付宝网页版都在这里跑）。
private struct WashingPayWebView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let web = WKWebView(frame: .zero, configuration: config)
        web.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) "
            + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"
        web.load(URLRequest(url: url))
        return web
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
