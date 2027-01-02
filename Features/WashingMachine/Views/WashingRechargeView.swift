import SwiftUI
import UIKit
import WebKit

/// 充值页：余额只能在官方 H5 里充，这里把它装进应用内浏览器，令牌沿用当前登录。
/// 真正的充值入口是 H5 的 `buyGold`（通用小票充值），只需要店铺 ID（shopId）。
struct WashingRechargeView: View {
    @EnvironmentObject private var store: WashingMachineStore
    @Environment(\.dismiss) private var dismiss

    private enum Page: String, CaseIterable, Identifiable {
        case recharge
        case wallet

        var id: String { rawValue }
        var title: String {
            switch self {
            case .recharge: return "充值"
            case .wallet: return "我的钱包"
            }
        }
    }

    @State private var page: Page = .recharge
    @State private var copied = false
    @State private var shopIdDraft = ""
    @State private var appliedShopId = ""
    @State private var editingShop = false

    private var shopId: String {
        if !appliedShopId.isEmpty { return appliedShopId }
        return store.device?.shopId ?? ""
    }

    private var url: URL? {
        switch page {
        case .recharge:
            return PGProtocol.rechargeURL(token: store.loginToken(), shopId: shopId)
        case .wallet:
            return PGProtocol.walletURL(token: store.loginToken())
        }
    }

    private var balanceText: String {
        let text = store.user?.balanceText ?? ""
        return text.isEmpty ? "—" : text
    }

    private var orgText: String {
        if let device = store.device, !device.orgName.isEmpty { return device.orgName }
        return store.balances.first?.shopNames ?? "—"
    }

    var body: some View {
        NavigationStack {
            Form {
                balancesSection
                pageSection

                if store.loginToken().isEmpty {
                    Section {
                        Label("登录后才有充值链接", systemImage: "wifi.exclamationmark")
                            .font(.headline)
                        Text("先在「洗衣机」页登录手机号，再回来充值。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    if page == .recharge {
                        shopSection
                    }
                    contentSection
                }
            }
            .appFormBackground()
            .navigationTitle("账户充值")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(copied ? "已复制" : "复制链接") { copyLink() }
                        .disabled(url == nil)
                }
            }
        }
        .onAppear {
            if shopIdDraft.isEmpty { shopIdDraft = store.device?.shopId ?? "" }
            Task { await store.refreshBalances() }
        }
        .onDisappear {
            Task {
                await store.refreshProfile()
                await store.refreshBalances()
            }
        }
    }

    private var balancesSection: some View {
        Section {
            LabeledContent("账号余额") {
                Text("¥ \(balanceText)")
                    .monospacedDigit()
            }
            LabeledContent("店铺余额") {
                Text(store.shopBalanceText)
                    .monospacedDigit()
                    .foregroundStyle(store.shopBalanceTotal > 0 ? .green : .secondary)
            }
            if !store.balances.isEmpty {
                LabeledContent("网点", value: orgText)
            }
            Button {
                Task {
                    await store.refreshProfile()
                    await store.refreshBalances()
                }
            } label: {
                Label("刷新余额", systemImage: "arrow.clockwise")
            }
        } header: {
            Text("余额")
        } footer: {
            Text("洗衣机账户余额分两种：账号余额（通用，官方渠道充）和店铺余额（本页充值，可直接付这台机器）。")
        }
    }

    private var pageSection: some View {
        Section("页面") {
            Picker("页面", selection: $page) {
                ForEach(Page.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private var shopSection: some View {
        Section {
            TextField("店铺 ID（当前机器所在网点）", text: $shopIdDraft)
                .keyboardType(.numberPad)
                .textInputAutocapitalization(.never)
                .font(.body.monospacedDigit())
            if editingShop {
                Button("打开") {
                    appliedShopId = shopIdDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    editingShop = false
                }
            } else {
                Button("修改店铺 ID") {
                    editingShop = true
                }
            }
        } header: {
            Text("店铺")
        } footer: {
            Text(shopId.isEmpty
                 ? "没有店铺 ID：先扫码识别一台洗衣机，或手填网点编号。"
                 : "当前店铺：\(store.device?.orgName ?? "—") · \(shopId)")
        }
    }

    @ViewBuilder
    private var contentSection: some View {
        if let url = url {
            Section(page.title) {
                WashingRechargeWebContainer(url: url)
                    .id(url.absoluteString)
                    .frame(minHeight: 430)
            }
        } else {
            Section {
                Label("还没有店铺 ID", systemImage: "number.square")
                    .font(.headline)
                Text("充值页按店铺开通。先在洗衣机页扫码识别一台洗衣机，或者在手填网点编号后点「打开」。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func copyLink() {
        guard let url = url else { return }
        UIPasteboard.general.string = url.absoluteString
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { copied = false }
    }
}

/// 极简 WKWebView 包装：只负责把充值页装进来，cookie 用默认持久存储。
/// 遇到 `alipays://` / `weixin://` 这类外部 scheme 就交给系统，让支付宝 / 微信能起来。
struct WashingRechargeWebContainer: UIViewRepresentable {
    let url: URL

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.allowsBackForwardNavigationGestures = true
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        guard let current = webView.url else {
            webView.load(URLRequest(url: url))
            return
        }
        if current.absoluteString != url.absoluteString, webView.isLoading == false {
            webView.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let target = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            let scheme = target.scheme?.lowercased() ?? ""
            let external = ["alipays", "alipay", "alipayqr", "weixin", "weixinULAPI", "weixinURLParamsAPI",
                            "tel", "mailto", "itms-apps"]
            if external.contains(scheme) {
                decisionHandler(.cancel)
                UIApplication.shared.open(target, options: [:], completionHandler: nil)
                return
            }
            decisionHandler(.allow)
        }
    }
}
