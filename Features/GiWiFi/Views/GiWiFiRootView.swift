import SwiftUI
import Foundation

struct GiWiFiRootView: View {
    @EnvironmentObject private var store: GiWiFiStore
    @State private var showAccounts = false
    @State private var showingProfileEditor = false
    @State private var showingPortalWeb = false
    @State private var showingLogs = false
    @State private var showingSettings = false
    @State private var showDeviceDetails = false
    @State private var pulse = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    accountSection
                    statusSection
                    actionSection
                    deviceSection
                    profileSection
                    autoSection
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 120)
            }
            .background {
                AppBackground()
            }
            .scrollIndicators(.hidden)
            .navigationTitle("校园网")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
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
        .onAppear {
            startPulseIfNeeded()
        }
        .onChange(of: store.state == .online) { online in
            if online {
                pulse = false
                withAnimation(.easeOut(duration: 1.9).repeatForever(autoreverses: false)) {
                    pulse = true
                }
            } else {
                pulse = false
            }
        }
    }

    // MARK: - 账号卡

    private var accountSection: some View {
        Button {
            showAccounts = true
        } label: {
            HStack(spacing: 12) {
                AppIconBadge(systemName: "person.fill", tint: AppPalette.accent, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.currentAccountName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(store.settings.username.isEmpty ? "点此添加或登录账号" : store.settings.username)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text("\(store.accounts.count) 个账号")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.45), in: Capsule())
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.secondary.opacity(0.45))
            }
            .glassCard(cornerRadius: 22, padding: 14, fillOpacity: 0.32)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("账号管理，当前 \(store.currentAccountName)")
    }

    // MARK: - 连接状态仪表盘

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "连接状态")
            VStack(spacing: 16) {
                statusRing

                Text(store.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)

                HStack(spacing: 10) {
                    infoChip(
                        icon: "shield.lefthalf.filled",
                        title: "自动守护",
                        value: store.settings.autoReconnect ? "已开启" : "已关闭",
                        tint: store.settings.autoReconnect ? AppPalette.green : Color.secondary
                    )
                    infoChip(
                        icon: store.currentProfile.kind.symbol,
                        title: "上报设备",
                        value: store.currentProfile.kind.title,
                        tint: AppPalette.violet
                    )
                }
            }
            .glassCard(cornerRadius: 28, padding: 18)
        }
    }

    private var statusRing: some View {
        ZStack {
            Circle()
                .stroke(ringTrackColor, style: ringStrokeStyle)
                .frame(width: 152, height: 152)

            if store.state == .online {
                Circle()
                    .stroke(AppPalette.green.opacity(0.4), lineWidth: 10)
                    .frame(width: 146, height: 146)
                    .scaleEffect(pulse ? 1.2 : 1.0)
                    .opacity(pulse ? 0.0 : 0.7)
            }

            if !isRingIdle {
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(
                        LinearGradient(
                            colors: ringGradientColors,
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        style: StrokeStyle(lineWidth: 14, lineCap: .round)
                    )
                    .frame(width: 152, height: 152)
                    .rotationEffect(.degrees(-90))
                    .animation(.easeInOut(duration: 0.55), value: progress)
            }

            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 27, weight: .semibold))
                    .foregroundStyle(stateColor)
                Text(store.state.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(statusCaption)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusCaptionColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(statusCaptionColor.opacity(0.10), in: Capsule())
            }
        }
        .frame(width: 178, height: 178)
        .accessibilityElement(children: .combine)
    }

    private func infoChip(icon: String, title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.38), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.white.opacity(0.6), lineWidth: 1)
        }
    }

    private func startPulseIfNeeded() {
        guard store.state == .online else { return }
        pulse = false
        withAnimation(.easeOut(duration: 1.9).repeatForever(autoreverses: false)) {
            pulse = true
        }
    }

    // MARK: - 1 + N 连接操作

    private var actionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "连接操作")
            VStack(alignment: .leading, spacing: 16) {
                Button {
                    Task { await store.login() }
                } label: {
                    HStack(spacing: 10) {
                        if store.state == .connecting {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: store.state == .online ? "checkmark.shield.fill" : "bolt.fill")
                                .font(.system(size: 18, weight: .semibold))
                        }
                        Text(buttonTitle)
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(CapsuleButtonStyle(tint: AppPalette.accent, fillsWidth: true, height: 56))
                .disabled(store.state == .connecting)
                .opacity(store.state == .connecting ? 0.7 : 1)

                if store.needsRebind {
                    Label("需要先换绑到本机，才能继续认证。", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppPalette.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                VStack(spacing: 8) {
                    HStack(spacing: 14) {
                        Button {
                            Task { await store.refreshState() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: AppPalette.accent, size: 46))
                        .accessibilityLabel("检测状态")

                        Button {
                            openPortal()
                        } label: {
                            Image(systemName: "safari")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: AppPalette.accentBlue, size: 46))
                        .accessibilityLabel("内置网页")

                        Button {
                            Task { await store.webLoginNow() }
                        } label: {
                            Image(systemName: "text.insert")
                        }
                        .buttonStyle(GlassIconButtonStyle(tint: AppPalette.violet, size: 46))
                        .disabled(store.state == .connecting)
                        .opacity(store.state == .connecting ? 0.45 : 1)
                        .accessibilityLabel("网页表单登录")

                        Button {
                            Task { await store.rebindDevice() }
                        } label: {
                            Image(systemName: "iphone.and.arrow.forward")
                        }
                        .buttonStyle(GlassIconButtonStyle(
                            tint: store.needsRebind ? AppPalette.orange : AppPalette.accent,
                            size: 46,
                            emphasized: store.needsRebind
                        ))
                        .disabled(store.state == .connecting)
                        .opacity(store.state == .connecting ? 0.45 : 1)
                        .accessibilityLabel(store.needsRebind ? "换绑到本机（需要确认）" : "换绑到本机")
                    }

                    Text("检测状态 · 内置网页 · 网页表单 · 换绑设备")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
            .glassCard(cornerRadius: 26, padding: 18)
        }
    }

    // MARK: - 上报设备

    private var deviceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "上报设备")
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    ForEach(DeviceKind.allCases) { kind in
                        kindChip(kind)
                    }
                }

                Button {
                    showingProfileEditor = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 14, weight: .semibold))
                        Text("自定义机型")
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.secondary.opacity(0.45))
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 11)
                    .background(Color.white.opacity(0.38), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.65), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)

                Text("报文字段 btype/staType/staModel 与浏览器 UA 会一起切换。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .glassCard(cornerRadius: 24, padding: 16)
        }
    }

    private func kindChip(_ kind: DeviceKind) -> some View {
        let selected = store.currentProfile.kind == kind
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                store.selectKind(kind)
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: kind.symbol)
                    .font(.system(size: 19, weight: .medium))
                Text(kind.title)
                    .font(.caption.weight(.semibold))
            }
            .foregroundStyle(selected ? AppPalette.accent : Color.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(
                selected ? AppPalette.accent.opacity(0.13) : Color.white.opacity(0.36),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        selected ? AppPalette.accent.opacity(0.55) : Color.white.opacity(0.65),
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("上报设备 \(kind.title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - 可折叠设备档案

    private var profileSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "设备档案")
            VStack(alignment: .leading, spacing: 0) {
                Button {
                    withAnimation(.easeInOut(duration: 0.22)) {
                        showDeviceDetails.toggle()
                    }
                } label: {
                    HStack(spacing: 12) {
                        AppIconBadge(
                            systemName: store.currentProfile.kind.symbol,
                            tint: AppPalette.violet,
                            size: 40
                        )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(deviceSummary)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Text(store.currentProfile.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(showDeviceDetails ? 180 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("设备档案 \(deviceSummary)，\(showDeviceDetails ? "收起" : "展开")详情")

                if showDeviceDetails {
                    Divider()
                        .opacity(0.35)
                        .padding(.vertical, 12)

                    VStack(spacing: 10) {
                        detailRow(
                            "设备档案",
                            value: "\(store.currentProfile.kind.title) · \(store.currentProfile.staModel)"
                        )
                        detailRow(
                            "服务端 MAC",
                            value: store.serverMac.isEmpty ? "未获取" : store.serverMac,
                            monospaced: true
                        )
                        detailRow(
                            "Portal",
                            value: store.portal.isEmpty ? "未探测" : store.portal
                        )
                        VStack(alignment: .leading, spacing: 6) {
                            Text("浏览器 UA")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(store.currentProfile.kind.userAgent)
                                .font(.system(size: 11, weight: .regular, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .glassCard(cornerRadius: 24, padding: 16)
        }
    }

    private func detailRow(_ title: String, value: String, monospaced: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(width: 76, alignment: .leading)
            Text(value)
                .font(monospaced ? .system(.footnote, design: .monospaced) : .footnote)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    // MARK: - 自动守护

    private var autoSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "自动守护")
            HStack(spacing: 12) {
                AppIconBadge(
                    systemName: "shield.lefthalf.filled",
                    tint: store.settings.autoReconnect ? AppPalette.green : Color.secondary,
                    size: 42
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text("掉线自动认证")
                        .font(.subheadline.weight(.semibold))
                    Text(store.autoRunning
                         ? "每 \(Int(store.settings.reconnectInterval)) 秒检测，掉线自动认证"
                         : "关闭时只能手动认证")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Toggle("自动守护", isOn: Binding(
                    get: { store.settings.autoReconnect },
                    set: { store.setAutoReconnect($0) }
                ))
                .labelsHidden()
                .tint(AppPalette.accent)
            }
            .glassCard(cornerRadius: 22, padding: 16)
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

    // MARK: - 仪表盘状态映射

    private var symbol: String {
        switch store.state {
        case .online: return "wifi"
        case .checking, .connecting: return "arrow.triangle.2.circlepath"
        case .failed: return "exclamationmark.triangle.fill"
        case .offline, .idle: return "wifi.slash"
        }
    }

    private var stateColor: Color {
        switch store.state {
        case .online: return AppPalette.green
        case .checking, .connecting: return AppPalette.accentBlue
        case .failed: return AppPalette.red
        case .offline, .idle: return Color.secondary
        }
    }

    private var progress: CGFloat {
        switch store.state {
        case .online: return 1
        case .checking: return 0.35
        case .connecting: return 0.65
        case .failed: return 0.28
        case .offline, .idle: return 0.06
        }
    }

    private var isRingIdle: Bool {
        store.state == .offline || store.state == .idle
    }

    private var ringStrokeStyle: StrokeStyle {
        StrokeStyle(
            lineWidth: isRingIdle ? 10 : 14,
            lineCap: .round,
            dash: isRingIdle ? [4, 9] : []
        )
    }

    private var ringTrackColor: Color {
        isRingIdle ? Color.secondary.opacity(0.24) : Color.white.opacity(0.55)
    }

    private var ringGradientColors: [Color] {
        switch store.state {
        case .online:
            return [AppPalette.green, AppPalette.accent]
        case .failed:
            return [AppPalette.red.opacity(0.8), AppPalette.orange]
        default:
            return [AppPalette.accentBlue, AppPalette.accent]
        }
    }

    private var statusCaption: String {
        switch store.state {
        case .online: return "在线"
        case .checking, .connecting: return "连接中"
        case .failed: return "认证失败"
        case .offline, .idle: return "离线"
        }
    }

    private var statusCaptionColor: Color {
        switch store.state {
        case .online: return AppPalette.green
        case .checking, .connecting: return AppPalette.accentBlue
        case .failed: return AppPalette.red
        case .offline, .idle: return Color.secondary
        }
    }

    // MARK: - 设备摘要

    /// 默认只展示「机型 · 系统」，UA 等原始字段折叠在详情里。
    private var deviceSummary: String {
        let model = profileModelName
        return "\(model) · \(osLabel)"
    }

    private var profileModelName: String {
        let parts = store.currentProfile.staModel
            .split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count >= 2, !parts[1].isEmpty {
            return parts[1]
        }
        if !store.currentProfile.name.isEmpty {
            return store.currentProfile.name
        }
        return store.currentProfile.kind.title
    }

    private var osLabel: String {
        let ua = store.currentProfile.kind.userAgent
        if let range = ua.range(of: #"(iPhone OS|CPU OS) \d+(_\d+)*"#, options: .regularExpression) {
            var version = String(ua[range])
            version = version.replacingOccurrences(of: "iPhone OS ", with: "")
            version = version.replacingOccurrences(of: "CPU OS ", with: "")
            version = version.replacingOccurrences(of: "_", with: ".")
            return "iOS \(version)"
        }
        if let range = ua.range(of: #"Mac OS X \d+(_\d+)*"#, options: .regularExpression) {
            var version = String(ua[range])
            version = version.replacingOccurrences(of: "Mac OS X ", with: "")
            version = version.replacingOccurrences(of: "_", with: ".")
            return "macOS \(version)"
        }
        let parts = store.currentProfile.staModel
            .split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count >= 4, !parts[3].isEmpty {
            return "\(store.currentProfile.kind == .pc ? "macOS" : "iOS") \(parts[3])"
        }
        return store.currentProfile.kind == .pc ? "macOS" : "iOS"
    }
}
