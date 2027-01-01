import SwiftUI

struct GiWiFiRootView: View {
    @EnvironmentObject private var store: GiWiFiStore
    @State private var showAccounts = false
    @State private var showingProfileEditor = false
    @State private var showingPortalWeb = false
    @State private var showingLogs = false
    @State private var showingSettings = false

    private var kindSelection: Binding<DeviceKind> {
        Binding(
            get: { store.currentProfile.kind },
            set: { store.selectKind($0) }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                accountSection
                statusSection
                actionSection
                deviceSection
                autoSection
                infoSection
            }
            .navigationTitle("校园网")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await store.refreshState() }
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        showingLogs = true
                    } label: {
                        Label("运行日志", systemImage: "text.alignleft")
                    }
                    .accessibilityLabel("运行日志")

                    Button {
                        showingSettings = true
                    } label: {
                        Label("校园网设置", systemImage: "gearshape")
                    }
                    .accessibilityLabel("校园网设置")
                }
            }
            .sheet(isPresented: $showAccounts) {
                GiWiFiAccountsView(isPicker: true).environmentObject(store)
            }
            .sheet(isPresented: $showingProfileEditor) {
                GiWiFiProfileEditorView(profile: nil).environmentObject(store)
            }
            .sheet(isPresented: $showingLogs) {
                GiWiFiLogView().environmentObject(store)
            }
            .sheet(isPresented: $showingSettings) {
                GiWiFiSettingsView().environmentObject(store)
            }
            .sheet(isPresented: $showingPortalWeb) {
                if let url = portalURL {
                    GiWiFiPortalWebView(
                        url: url,
                        userAgent: GiWifiProtocol.browserUserAgent(for: store.currentProfile)
                    ) {
                        Task { await store.refreshState() }
                    }
                }
            }
            .alert(store.rebindAlertTitle, isPresented: Binding(
                get: { store.errorText != nil || store.needsRebind },
                set: { if !$0 { store.clearError() } }
            )) {
                if store.rebindAvailable {
                    Button("立即换绑到本机") {
                        Task { await store.rebindDevice() }
                    }
                }
                if store.needsProfile || store.needsWebAuth {
                    Button("内置网页登录") { openPortal() }
                }
                Button("取消", role: .cancel) { store.clearError() }
            } message: {
                if let error = store.errorText {
                    Text(error)
                } else if store.needsRebind {
                    Text("这一条要先把账号从原来那台设备换绑过来，才能继续上网。\n\n\(store.detail)")
                } else {
                    Text(store.detail)
                }
            }
        }
    }

    private var accountSection: some View {
        Section {
            Button {
                showAccounts = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.tint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.currentAccountName)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.primary)
                        Text(store.settings.username.isEmpty ? "点此添加或登录账号" : store.settings.username)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Text("\(store.accounts.count) 个账号")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var statusSection: some View {
        Section("连接状态") {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(stateColor)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(store.state.title)
                            .font(.headline)
                        Spacer()
                        Text(store.state == .online ? "在线" : "离线")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(store.state == .online ? .green : .secondary)
                    }
                    Text(store.detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ProgressView(value: min(max(progress, 0), 1))
                .tint(stateColor)
        }
    }

    private var actionSection: some View {
        Section("连接操作") {
            Button {
                Task { await store.login() }
            } label: {
                HStack(spacing: 8) {
                    if store.state == .connecting { ProgressView() }
                    Text(buttonTitle)
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(store.state == .connecting)

            HStack(spacing: 10) {
                Button {
                    Task { await store.refreshState() }
                } label: {
                    Label("检测状态", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)

                Button {
                    openPortal()
                } label: {
                    Label("内置网页", systemImage: "safari")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }

            Button {
                Task { await store.webLoginNow() }
            } label: {
                Label("网页表单登录", systemImage: "text.insert")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(.purple)
            .disabled(store.state == .connecting)

            if store.needsRebind {
                Button {
                    Task { await store.rebindDevice() }
                } label: {
                    rebindLabel
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.orange)
                .disabled(store.state == .connecting)
            } else {
                Button {
                    Task { await store.rebindDevice() }
                } label: {
                    rebindLabel
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .tint(.orange)
                .disabled(store.state == .connecting)
            }
        }
    }

    private var rebindLabel: some View {
        HStack(spacing: 8) {
            if store.state == .connecting && store.rebinding {
                ProgressView()
            } else {
                Image(systemName: "iphone.and.arrow.forward")
            }
            Text(store.needsRebind ? "换绑到本机（需要确认）" : "换绑到本机")
        }
        .frame(maxWidth: .infinity)
    }

    private var deviceSection: some View {
        Section {
            Picker("上报设备", selection: kindSelection) {
                ForEach(DeviceKind.allCases) { kind in
                    Label(kind.title, systemImage: kind.symbol).tag(kind)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()

            Button {
                showingProfileEditor = true
            } label: {
                Label("自定义机型", systemImage: "slider.horizontal.3")
            }
        } header: {
            Text("上报设备")
        } footer: {
            Text("报文字段 btype/staType/staModel 与浏览器 UA 会一起切换。")
        }
    }

    private var autoSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { store.settings.autoReconnect },
                set: { store.setAutoReconnect($0) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("自动守护")
                    Text(store.autoRunning
                         ? "每 \(Int(store.settings.reconnectInterval)) 秒检测，掉线自动认证"
                         : "关闭时只能手动认证")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var infoSection: some View {
        Section("连接信息") {
            LabeledContent("设备档案") {
                Text("\(store.currentProfile.kind.title) · \(store.currentProfile.staModel)")
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("服务端 MAC") {
                Text(store.serverMac.isEmpty ? "未获取" : store.serverMac)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
            }
            LabeledContent("Portal") {
                Text(store.portal.isEmpty ? "未探测" : store.portal)
                    .font(.footnote)
                    .textSelection(.enabled)
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("浏览器 UA") {
                Text(store.currentProfile.kind.userAgent)
                    .font(.footnote)
                    .multilineTextAlignment(.trailing)
            }
        }
    }

    /// Portal 地址（手填优先，否则用默认站点）。
    private var portalURL: URL? {
        let raw = store.settings.portalOverride.isEmpty
            ? GiWifiProtocol.defaultPortal
            : store.settings.portalOverride
        return GiWifiClient.normalizedPortalURL(raw)
    }

    private func openPortal() {
        store.clearError()
        showingPortalWeb = true
    }

    private var buttonTitle: String {
        switch store.state {
        case .online: return "重新认证"
        case .connecting: return "认证中…"
        default: return "立即认证"
        }
    }

    private var symbol: String {
        switch store.state {
        case .online: return "checkmark.circle.fill"
        case .checking, .connecting: return "arrow.triangle.2.circlepath"
        case .failed: return "exclamationmark.triangle.fill"
        case .offline, .idle: return "wifi.slash"
        }
    }

    private var stateColor: Color {
        switch store.state {
        case .online: return .green
        case .checking, .connecting: return Color.accentColor
        case .failed: return .red
        case .offline, .idle: return .secondary
        }
    }

    private var progress: Double {
        switch store.state {
        case .online: return 1
        case .checking: return 0.35
        case .connecting: return 0.65
        case .failed: return 0.28
        case .offline, .idle: return 0.06
        }
    }
}
