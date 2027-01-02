import SwiftUI
import UIKit
import WebKit

/// 支付面板：微信 / 支付宝 / 余额，三个渠道都能在同一笔订单上切换（订单号不变）。
///
/// - 微信：拿 `prepayParam`，可能是 `mweb_url`、`code_url`、`weixin://`，也可能是 App 支付参数。
///   完整的 App 支付参数通过官方 OpenSDK 的 `PayReq` 发起；没有 App 参数时，按胖乖 1.0.22
///   的兼容做法生成 `weixin://wap/pay` 候选（JSAPI 参数缺省 appid 时补小程序 AppID），
///   依次尝试后仍失败再打开 H5。扫码/换渠道始终保留为回退。
/// - 支付宝：拼 `alipays://platformapi/startapp?appId=20000125&orderSuffix=…`，同时出二维码。
/// - 余额：`/pay/unify/pay` 当场扣款。
struct WashingPaySheet: View {
    let payment: WashingPendingPayment

    @EnvironmentObject private var store: WashingMachineStore
    @EnvironmentObject private var weChatPay: WeChatPayManager
    @Environment(\.dismiss) private var dismiss

    @State private var paying = false
    @State private var switching = false
    @State private var alertMessage: String?
    @State private var showingRecharge = false
    @State private var showingWebPay = false
    @State private var webPayURL: URL?
    @State private var generatedWeChatLink: String?
    @State private var showDeveloper = false
    @State private var confirmCancel = false
    /// 原生 `PayReq` 已交给微信但被拒绝时，继续使用服务端的兼容链接 / H5 兜底。
    @State private var pendingNativeFallback: PGProtocol.PayHandoff?

    private var current: WashingPendingPayment { store.pending ?? payment }
    private var payType: Int { current.payType }
    private var handoff: PGProtocol.PayHandoff {
        PGProtocol.handoff(param: current.prepayParam, payType: payType)
    }
    private var isWeChatPayType: Bool {
        payType == PGProtocol.payTypeWeChat || payType == PGProtocol.payTypeWeChatLegacy
    }
    private var weChatRequest: WeChatPayRequest? {
        // 官方胖乖 iOS 1.0.19 仅在 payType == 32 时使用 WXApi 原生 PayReq；
        // 31 返回的是 JSAPI/兼容参数，只能走 wap、H5 或扫码，不能伪装成 App 支付参数。
        guard payType == PGProtocol.payTypeWeChat else { return nil }
        return WeChatPayRequest(fields: PGProtocol.payFields(current.prepayParam))
    }
    private var canUseWeChatAppPay: Bool {
        guard let request = weChatRequest else { return false }
        return weChatPay.unavailabilityReason(for: request) == nil
    }
    private var openButtonTitle: String {
        if canUseWeChatAppPay {
            return "打开微信 App 支付"
        }
        if handoff.canOpen {
            return isWeChatPayType ? "打开微信 App 付款" : "打开支付宝付款"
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
    private var channelName: String {
        isWeChatPayType ? "微信" : "支付宝"
    }
    private var canUseDirectPrimary: Bool {
        canUseWeChatAppPay || handoff.canOpen
    }
    private var debugNotes: [String] {
        var notes: [String] = []
        if !handoff.note.isEmpty {
            notes.append(handoff.note)
        }
        if let request = weChatRequest,
           let reason = weChatPay.unavailabilityReason(for: request) {
            notes.append(reason)
        }
        if let request = weChatRequest,
           let note = weChatRegistrationNote(for: request) {
            notes.append(note)
        }
        if let error = store.lastPrepayError, !error.isEmpty {
            notes.append("最近一次支付信息错误：\(error)")
        }
        return notes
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
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    amountSection
                    channelSection
                    paySection
                    balanceSection
                    infoSection
                    actionSection
                }
                .padding(.horizontal, 18)
                .padding(.top, 10)
                .padding(.bottom, 32)
            }
            .background {
                AppBackground()
            }
            .scrollIndicators(.hidden)
            .navigationTitle("确认支付")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("撤销订单", role: .destructive) {
                        confirmCancel = true
                    }
                    .foregroundStyle(AppPalette.red)
                    .disabled(paying || switching)
                }
            }
            .confirmationDialog("撤销这笔订单？", isPresented: $confirmCancel, titleVisibility: .visible) {
                Button("撤销订单", role: .destructive) {
                    Task { await cancelOrder() }
                }
                Button("再等等", role: .cancel) {}
            } message: {
                Text("撤销后这笔待支付订单会失效，需要重新下单。")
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
            .sheet(isPresented: Binding(
                get: { generatedWeChatLink != nil },
                set: { if !$0 { generatedWeChatLink = nil } }
            )) {
                if let link = generatedWeChatLink {
                    WashingWeChatLinkView(link: link)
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
            .onChange(of: weChatPay.callback) { callback in
                guard let callback = callback else { return }
                weChatPay.consumeCallback()
                switch callback {
                case .success:
                    pendingNativeFallback = nil
                    Task { await confirmWeChatPayment() }
                case .cancelled:
                    pendingNativeFallback = nil
                    alertMessage = callback.message
                case .failed(let message):
                    if let fallback = pendingNativeFallback {
                        pendingNativeFallback = nil
                        openFallback(fallback, originalError: message)
                    } else {
                        alertMessage = message
                    }
                }
            }
            .onDisappear {
                pendingNativeFallback = nil
            }
        }
    }

    // MARK: - 区块

    private var amountSection: some View {
        VStack(spacing: 0) {
            Text("待支付")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("¥")
                    .font(.title2.weight(.semibold))
                Text(current.price.isEmpty ? "0.00" : current.price)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .monospacedDigit()
            }
            .foregroundStyle(.primary)
            .padding(.top, 8)
            .padding(.bottom, 24)

            VStack(spacing: 10) {
                infoLine("套餐", current.skuName.isEmpty ? current.machineName : current.skuName)
                if !current.machineName.isEmpty {
                    infoLine("洗衣机", current.machineName)
                }
            }
            .padding(14)
            .background(
                Color(uiColor: .tertiarySystemFill),
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
        }
        .frame(maxWidth: .infinity)
        .glassCard(cornerRadius: 24, padding: 20)
    }

    private var channelSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("支付方式")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            HStack(spacing: 0) {
                channelTab("微信支付", type: PGProtocol.payTypeWeChat)
                channelTab("支付宝", type: PGProtocol.payTypeAlipay)
                channelTab("余额", type: PGProtocol.payTypeWallet)
            }
            .animation(.easeInOut(duration: 0.2), value: payType)
            .padding(.horizontal, 12)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .glassCard(cornerRadius: 18, padding: 0)

            if switching {
                HStack(spacing: 8) {
                    ProgressView()
                        .tint(AppPalette.accent)
                    Text("正在切换支付方式…")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)
            }
        }
    }

    private func channelTab(_ title: String, type: Int) -> some View {
        let selected = payType == type
        return Button {
            payTypeSelection.wrappedValue = type
        } label: {
            VStack(spacing: 8) {
                Text(title)
                    .font(.subheadline.weight(selected ? .semibold : .regular))
                    .foregroundStyle(selected ? AppPalette.accent : Color.secondary)
                Capsule()
                    .fill(selected ? AppPalette.accent : Color.clear)
                    .frame(height: 3)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(switching)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder
    private var paySection: some View {
        if payType != PGProtocol.payTypeWallet {
            VStack(alignment: .leading, spacing: 14) {
                if current.prepayParam.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(AppPalette.orange)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("暂未获取到支付信息")
                                .font(.subheadline.weight(.semibold))
                            Text("请稍后重试，或在“更多”中重新获取支付信息。")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    if let text = handoff.qr, handoff.showQR {
                        VStack(spacing: 14) {
                            AppQRCodeView(text: text, size: 208)
                                .padding(16)
                                .background(
                                    Color.white,
                                    in: RoundedRectangle(cornerRadius: 20, style: .continuous)
                                )
                                .overlay {
                                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                                        .strokeBorder(Color.black.opacity(0.04), lineWidth: 1)
                                }

                            HStack(spacing: 6) {
                                Text(isWeChatPayType ? "微" : "支")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 20, height: 20)
                                    .background(
                                        isWeChatPayType
                                            ? Color(red: 0.05, green: 0.72, blue: 0.36)
                                            : Color(red: 0.0, green: 0.62, blue: 0.94),
                                        in: RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    )
                                Text(isWeChatPayType
                                     ? "用微信「扫一扫」扫这个码付款（也可以截屏后用相册识别）"
                                     : "用支付宝「扫一扫」扫这个码付款")
                            }
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        VStack(spacing: 10) {
                            AppIconBadge(
                                systemName: isWeChatPayType ? "message.fill" : "creditcard.fill",
                                tint: AppPalette.accent,
                                size: 52
                            )
                            Text("点击下方按钮打开\(channelName)完成支付")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }

                    Label("请确保已安装\(channelName) App，付款后返回本页查看状态。", systemImage: "info.circle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !canUseDirectPrimary {
                        Label("当前暂时无法直接打开\(channelName)，可以扫码付款或更换支付方式。", systemImage: "info.circle")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: 22, padding: 16)
        }
    }

    private var balanceSection: some View {
        HStack(spacing: 12) {
            Image(systemName: "wallet.bifold.fill")
                .font(.title2)
                .foregroundStyle(AppPalette.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("账号余额")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(balanceText)
                    .font(.headline)
                    .monospacedDigit()
                Text("店铺余额 \(store.shopBalanceText)")
                    .font(.caption)
                    .foregroundStyle(store.shopBalanceTotal > 0 ? AppPalette.accent : .secondary)
            }
            Spacer(minLength: 8)
            Button {
                showingRecharge = true
            } label: {
                Text("去充值")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(AppPalette.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(AppPalette.accent.opacity(0.10), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("充值")
        }
        .glassCard(cornerRadius: 22, padding: 16)
    }

    private var infoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("订单信息")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 12) {
                infoLine("订单号", current.orderId, monospaced: true)
                infoLine("网点", current.orgName.isEmpty ? "—" : current.orgName)
                infoLine("支付方式", PGProtocol.payTitle(payType))

                DisclosureGroup(isExpanded: $showDeveloper) {
                    VStack(alignment: .leading, spacing: 10) {
                        infoLine(
                            "支付串",
                            current.prepayParam.isEmpty ? "空" : "\(current.prepayParam.count) 字符"
                        )

                        if !debugNotes.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("诊断说明")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                ForEach(debugNotes, id: \.self) { note in
                                    Text(note)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }

                        if !current.prepayParam.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("支付串全文")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(current.prepayParam)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }

                        if !store.lastPrepayRaw.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("原始响应")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(store.lastPrepayRaw)
                                    .font(.caption2.monospaced())
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    Text("开发者信息")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(cornerRadius: 22, padding: 16)
        }
    }

    private var actionSection: some View {
        VStack(spacing: 12) {
            if payType == PGProtocol.payTypeWallet {
                Button {
                    Task { await payWithWallet() }
                } label: {
                    HStack(spacing: 8) {
                        if paying {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(paying ? "支付中…" : "立即用余额支付")
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(CapsuleButtonStyle(
                    tint: AppPalette.accent,
                    fillsWidth: true,
                    height: 56,
                    font: .headline
                ))
                .disabled(paying || switching)
                .opacity(paying || switching ? 0.5 : 1)
            } else {
                Button {
                    openPayTarget()
                } label: {
                    HStack(spacing: 8) {
                        if paying || switching {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: isWeChatPayType ? "message.fill" : "creditcard.fill")
                                .font(.system(size: 16, weight: .semibold))
                        }
                        Text(openButtonTitle)
                            .frame(maxWidth: .infinity)
                    }
                }
                .buttonStyle(CapsuleButtonStyle(
                    tint: AppPalette.accent,
                    fillsWidth: true,
                    height: 56,
                    font: .headline
                ))
                .disabled(paying || switching || !canUseDirectPrimary)
                .opacity(paying || switching || !canUseDirectPrimary ? 0.5 : 1)
            }

            Button {
                Task { await refreshStatus() }
            } label: {
                HStack(spacing: 8) {
                    if switching {
                        ProgressView()
                            .tint(AppPalette.accent)
                    } else {
                        Image(systemName: "checkmark.circle")
                    }
                    Text("我付好了，查状态")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundStyle(AppPalette.accent)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 48)
                    .background(AppPalette.accent.opacity(0.10), in: Capsule())
            }
            .buttonStyle(.plain)
            .disabled(paying || switching)
            .opacity(paying || switching ? 0.5 : 1)

            Menu {
                Button {
                    UIPasteboard.general.string = current.prepayParam
                    alertMessage = "支付信息已复制（\(current.prepayParam.count) 字符）"
                } label: {
                    Label("复制支付串", systemImage: "doc.on.doc")
                }
                .disabled(current.prepayParam.isEmpty)

                if isWeChatPayType {
                    Button {
                        generateWeChatLink()
                    } label: {
                        Label("生成微信支付链接", systemImage: "link")
                    }
                    .disabled(current.prepayParam.isEmpty)
                }

                Button {
                    Task { await reprepare() }
                } label: {
                    Label("重新获取支付信息", systemImage: "arrow.clockwise")
                }
            } label: {
                Label("更多", systemImage: "ellipsis.circle")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 16)
                    .contentShape(Rectangle())
            }
            .disabled(paying || switching)
            .opacity(paying || switching ? 0.45 : 1)
        }
        .padding(.top, 4)
    }

    private func infoLine(_ title: String, _ value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value.isEmpty ? "—" : value)
                .font(monospaced ? .system(.footnote, design: .monospaced) : .footnote.weight(.medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
                .lineLimit(2)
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
        if let request = weChatRequest,
           weChatPay.unavailabilityReason(for: request) == nil {
            pendingNativeFallback = plan
            if let error = weChatPay.send(request) {
                pendingNativeFallback = nil
                if plan.web == nil && plan.schemes.isEmpty {
                    alertMessage = error
                    return
                }
                // 原生注册/拉起立即失败时，继续走下面已有的 H5 或兼容链接回退。
            } else {
                return
            }
        }
        openFallback(plan)
    }

    /// 与胖乖官方客户端的回退顺序一致：先逐个尝试 weixin://wap/pay 等兼容链接，
    /// 全部失败后再用 H5 网页兜底。
    private func openFallback(_ plan: PGProtocol.PayHandoff, originalError: String? = nil) {
        if !plan.schemes.isEmpty {
            openSchemes(plan.schemes, index: 0,
                        fallbackWeb: isWeChatPayType ? plan.web : nil)
            return
        }
        if let web = plan.web {
            webPayURL = web
            showingWebPay = true
            return
        }
        if let originalError = originalError, !originalError.isEmpty {
            alertMessage = originalError
            return
        }
        if plan.isWechatAppParam {
            let reason: String
            if let request = weChatRequest {
                reason = weChatPay.unavailabilityReason(for: request)
                    ?? "当前无法通过微信 OpenSDK 发起支付。"
            } else {
                reason = "服务端返回的是微信 App/JSAPI 支付参数，但缺少生成 App 支付或兼容链接所需的字段，无法直接发起。"
            }
            UIPasteboard.general.string = current.prepayParam
            alertMessage = reason + " 参数已复制到剪贴板；可先点「重新取支付串」，或换余额 / 支付宝，或用另一台手机扫码。"
            return
        }
        alertMessage = "没有可用的跳转方式，先用另一台手机扫码吧"
    }

    private func weChatRegistrationNote(for request: WeChatPayRequest) -> String? {
        let config = WeChatConfiguration.current
        if let serverAppId = request.serverAppId {
            if let config = config, config.appId == serverAppId {
                if config.usesOfficialCompatibilityAppId,
                   Bundle.main.bundleIdentifier != "com.pangguai.ios" {
                    return "将尝试通过官方 OpenSDK 拉起微信；当前使用胖乖官方移动应用 AppID。若微信提示 AppID/Bundle ID/签名不匹配，需要在微信开放平台为该 AppID 登记本应用的 Bundle ID 与 Universal Link。"
                }
                return "将通过微信官方 OpenSDK 发起支付；支付结果以服务端确认和“查状态”为准。"
            }
            return "本次订单的 AppID 与当前构建配置不一致或当前未配置；微信回跳可能无法直达本应用。付款后请手动返回并点“我付好了，查状态”。"
        }
        if config != nil {
            if let config = config, config.usesOfficialCompatibilityAppId,
               Bundle.main.bundleIdentifier != "com.pangguai.ios" {
                return "将尝试通过官方 OpenSDK 拉起微信；当前使用胖乖官方移动应用 AppID。若微信提示 AppID/Bundle ID/签名不匹配，需要在微信开放平台为该 AppID 登记本应用的 Bundle ID 与 Universal Link。"
            }
            return "将通过微信官方 OpenSDK 发起支付；支付结果以服务端确认和“查状态”为准。"
        }
        return nil
    }

    /// 依次尝试服务端原样返回的跳转链接，以及按胖乖兼容方案生成的微信链接。
    /// 微信全部 scheme 都无法打开时，若服务端给了 H5，则打开应用内网页作为最后兜底。
    private func openSchemes(_ urls: [URL], index: Int, fallbackWeb: URL? = nil) {
        guard index < urls.count else {
            if let web = fallbackWeb {
                webPayURL = web
                showingWebPay = true
                return
            }
            UIPasteboard.general.string = current.prepayParam
            if isWeChatPayType {
                alertMessage = "系统没有接受任何微信支付跳转链接。可以点「生成微信支付链接」复制备用链接，"
                    + "或换渠道，或用另一台手机扫码。"
            } else {
                alertMessage = "系统没有接受任何一个\(PGProtocol.payTitle(payType))跳转链接。"
                    + "支付串已复制到剪贴板；也可以换渠道，或用另一台手机扫码。"
            }
            return
        }
        let url = urls[index]
        UIApplication.shared.open(url, options: [:]) { ok in
            if !ok {
                Task { @MainActor in
                    openSchemes(urls, index: index + 1, fallbackWeb: fallbackWeb)
                }
            }
        }
    }

    private func generateWeChatLink() {
        let link = PGProtocol.wechatPaymentLink(param: current.prepayParam)
        if link.isEmpty {
            alertMessage = "当前支付串里没有可生成的微信支付链接。请先点「重新取支付串」，或换余额 / 支付宝再试。"
        } else {
            generatedWeChatLink = link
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

    private func confirmWeChatPayment() async {
        switching = true
        for attempt in 0..<3 {
            let paid = await store.checkPendingPayment()
            if paid {
                switching = false
                dismiss()
                return
            }
            if attempt < 2 {
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
        }
        switching = false
        alertMessage = "微信已返回支付界面，但服务端暂未确认到账。请等几秒再点“我付好了，查状态”，不要重复付款。"
    }

    private func cancelOrder() async {
        guard !paying else { return }
        paying = true
        await store.cancelPending()
        paying = false
        dismiss()
    }
}

/// 微信支付兼容链接：显示、复制、打开。原生 App 支付仍优先走 OpenSDK `PayReq`。
private struct WashingWeChatLinkView: View {
    let link: String

    @Environment(\.dismiss) private var dismiss
    @State private var alertMessage: String?

    private var lowerLink: String { link.lowercased() }
    private var isHTTP: Bool {
        lowerLink.hasPrefix("http://") || lowerLink.hasPrefix("https://")
    }
    private var isScheme: Bool {
        lowerLink.hasPrefix("weixin://") || lowerLink.hasPrefix("wxp://")
            || lowerLink.hasPrefix("alipays://")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("兼容支付链接") {
                    Text("这是按当前支付串生成的备用链接，只对应当前待支付订单，不要转发给他人。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(link)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                }
                Section {
                    Button {
                        UIPasteboard.general.string = link
                        alertMessage = "链接已复制"
                    } label: {
                        Label("复制链接", systemImage: "doc.on.doc")
                    }
                    if isHTTP || isScheme, let url = URL(string: link) {
                        Button {
                            UIApplication.shared.open(url)
                        } label: {
                            Label("打开链接", systemImage: "arrow.up.right.square")
                        }
                    }
                }
                Section("提示") {
                    Text(isHTTP
                         ? "这是服务端给出的 H5 支付链接。付款后回到本应用，点「我付好了，查状态」确认结果。"
                         : "该链接是兼容回退，并不等同于完整 App 支付参数；如果微信提示 AppID、签名或商户参数不正确，请换余额 / 支付宝，或用另一台手机扫码。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .appFormBackground()
            .navigationTitle("微信支付链接")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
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
