import SwiftUI

struct GiWiFiSettingsView: View {
    @EnvironmentObject private var store: GiWiFiStore
    @Environment(\.dismiss) private var dismiss

    @State private var portal: String = GiWifiProtocol.defaultPortal
    @State private var nasName: String = ""
    @State private var editing: TerminalProfile?
    @State private var confirmingReset = false

    private var kindSelection: Binding<DeviceKind> {
        Binding(
            get: { store.currentProfile.kind },
            set: { store.selectKind($0) }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                accountsSection
                deviceSection
                portalSection
                nasSection
                protocolSection
                keepOnlineSection
                customProfileSection
                aboutSection
            }
            .listStyle(.insetGrouped)
            .appFormBackground()
            .navigationTitle("校园网设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                portal = store.settings.portalOverride
                nasName = store.settings.nasName
            }
            .sheet(item: $editing) { profile in
                GiWiFiProfileEditorView(profile: profile).environmentObject(store)
            }
            .alert("重新生成设备标识？", isPresented: $confirmingReset) {
                Button("保持当前标识", role: .cancel) {}
                Button("重新生成", role: .destructive) { store.resetAppUuid() }
            } message: {
                Text("下次认证会以新设备身份登录，可能需要重新换绑；当前设备标识无法恢复。")
            }
        }
    }

    private var accountsSection: some View {
        Section {
            NavigationLink {
                GiWiFiAccountsView().environmentObject(store)
            } label: {
                Label("账号管理", systemImage: "person.2")
            }
            .listRowSeparator(.hidden)
        } footer: {
            Text(store.accounts.isEmpty
                 ? "添加校园网账号，支持多个账号切换登录。"
                 : "\(store.accounts.count) 个账号 · 当前 \(store.currentAccountName)")
        }
    }

    private var deviceSection: some View {
        Section {
            Picker("上报设备", selection: kindSelection) {
                ForEach(DeviceKind.allCases) { kind in
                    Label(kind.title, systemImage: kind.symbol).tag(kind)
                }
            }
            .pickerStyle(.menu)
            .tint(AppPalette.accent)
            .listRowSeparator(.hidden)

            LabeledContent("上报值") {
                Text(store.currentProfile.staModel)
                    .font(.footnote.monospaced())
                    .multilineTextAlignment(.trailing)
            }
            .listRowSeparator(.hidden)
            LabeledContent("btype / staType", value: "\(store.currentProfile.btype) · \(store.currentProfile.staType)")
                .listRowSeparator(.hidden)
        } header: {
            Text("上报设备")
        } footer: {
            Text("只区分手机 / 平板 / 电脑，型号统一用苹果；内置网页登录的 UA 会跟着一起换。")
        }
    }

    private var portalSection: some View {
        Section {
            TextField("http://100.100.9.2/gportal/web/login", text: $portal)
                .textContentType(.URL)
                .keyboardType(.URL)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { applyPortal() }
                .listRowSeparator(.hidden)
            Button("保存 Portal 站点") { applyPortal() }
                .listRowSeparator(.hidden)
            Button("恢复默认站点") {
                portal = GiWifiProtocol.defaultPortal
                applyPortal()
            }
            .listRowSeparator(.hidden)
        } header: {
            Text("Portal 站点")
        } footer: {
            Text("留空则走 APK 原始探测（115.159.209.137 → 302 跳转）。填了就直连该站点。")
        }
    }

    private var nasSection: some View {
        Section {
            TextField("留空自动获取（如 GiWiFi_lnsfHG）", text: $nasName)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit { applyNasName() }
                .listRowSeparator(.hidden)
            Button("保存网关名") { applyNasName() }
                .listRowSeparator(.hidden)
        } header: {
            Text("网关名 nasName")
        } footer: {
            Text("认证被拒 CHALLENGE_ERR_DENY 基本都是这里对不上。留空时先用 queryAuthState 返回的真实网关名，取不到再抓 Portal 页面。")
        }
    }

    private var protocolSection: some View {
        Section {
            Stepper(value: Binding(
                get: { store.settings.serviceType },
                set: { value in store.updateSettings { $0.serviceType = value } }
            ), in: 1...3) {
                LabeledContent("service_type", value: "\(store.settings.serviceType)")
            }
            .listRowSeparator(.hidden)
            LabeledContent("设备标识 appUuid") {
                Text("…\(store.settings.appUuid.suffix(9))")
                    .font(.footnote.monospaced())
                    .foregroundStyle(.secondary)
            }
            .listRowSeparator(.hidden)
            Button(role: .destructive) {
                confirmingReset = true
            } label: {
                Label("重新生成 appUuid", systemImage: "arrow.triangle.2.circlepath")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(AppPalette.red, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .listRowSeparator(.hidden)
        } header: {
            Text("协议参数")
        } footer: {
            Text("每个账号有独立的 appUuid，重新生成后需要重新认证一次。")
        }
    }

    private var keepOnlineSection: some View {
        Section("保持在线") {
            Toggle("掉线自动重连", isOn: Binding(
                get: { store.settings.autoReconnect },
                set: { store.setAutoReconnect($0) }
            ))
            .tint(AppPalette.accent)
            .listRowSeparator(.hidden)
            Toggle("设备冲突时自动换绑", isOn: Binding(
                get: { store.settings.autoRebind },
                set: { value in store.updateSettings { $0.autoRebind = value } }
            ))
            .tint(AppPalette.accent)
            .listRowSeparator(.hidden)
            Stepper(value: Binding(
                get: { Int(store.settings.reconnectInterval) },
                set: { value in store.updateSettings { $0.reconnectInterval = Double(value) } }
            ), in: 10...300, step: 5) {
                LabeledContent("检查间隔", value: "\(Int(store.settings.reconnectInterval)) 秒")
            }
            .listRowSeparator(.hidden)
        }
    }

    private var customProfileSection: some View {
        Section {
            if store.customProfiles.isEmpty {
                Text("没有自定义机型。内置的手机 / 平板 / 电脑已经够用，需要特定型号再来这里加。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(store.customProfiles) { profile in
                    profileRow(profile)
                        .listRowSeparator(.hidden)
                }
            }
            Button {
                editing = TerminalProfile(
                    name: "",
                    btype: DeviceKind.phone.btype,
                    staType: DeviceKind.phone.staType,
                    staModel: DeviceKind.phone.defaultModel,
                    macOverride: ""
                )
            } label: {
                Label("新建自定义机型", systemImage: "plus")
            }
            .listRowSeparator(.hidden)
        } header: {
            Text("自定义机型")
        }
    }

    private func profileRow(_ profile: TerminalProfile) -> some View {
        let selected = profile.id == store.settings.selectedProfileID
        return Button {
            editing = profile
        } label: {
            HStack(spacing: 10) {
                Image(systemName: profile.kind.symbol)
                    .foregroundStyle(.secondary)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(profile.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(profile.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                store.selectProfile(profile.id)
            } label: {
                Label("设为当前", systemImage: "checkmark")
            }
            Button(role: .destructive) {
                store.deleteProfile(profile.id)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private var aboutSection: some View {
        Section("关于") {
            LabeledContent("版本", value: Self.appVersion)
                .listRowSeparator(.hidden)
            Link(destination: URL(string: "https://github.com/Mhenwa/xGiWifi")!) {
                Label("参考实现 xGiWifi（Dart/Flutter）", systemImage: "arrow.up.right.square")
            }
            .listRowSeparator(.hidden)
        }
    }

    private func applyPortal() {
        let value = portal.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateSettings { $0.portalOverride = value }
        store.append("Portal 站点已更新：\(value.isEmpty ? "自动探测" : value)")
    }

    private func applyNasName() {
        let value = nasName.trimmingCharacters(in: .whitespacesAndNewlines)
        store.updateSettings { $0.nasName = value }
        store.append("网关名已更新：\(value.isEmpty ? "自动" : value)")
    }

    static var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }
}
