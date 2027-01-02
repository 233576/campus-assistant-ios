import SwiftUI
import UIKit

struct GiWiFiProfileEditorView: View {
    @EnvironmentObject private var store: GiWiFiStore
    @Environment(\.dismiss) private var dismiss

    /// 传入 nil 表示新建。
    let profile: TerminalProfile?

    @State private var name = ""
    @State private var kind: DeviceKind = .phone
    @State private var manufacturer = ""
    @State private var model = ""
    @State private var sdk = ""
    @State private var release = ""
    @State private var macOverride = ""

    private var isNew: Bool { profile == nil }

    private var kindSelection: Binding<DeviceKind> {
        Binding(
            get: { kind },
            set: { select($0) }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("档案名称（例如：我的 iPad）", text: $name)
                    Picker("设备类型", selection: kindSelection) {
                        ForEach(DeviceKind.allCases) { option in
                            Label(option.title, systemImage: option.symbol).tag(option)
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("身份")
                } footer: {
                    Text("btype=\(kind.btype) · staType=\(kind.staType)：GiWiFi 只认手机 / 平板 / 电脑三类。")
                }

                Section("机型描述 staModel") {
                    TextField("厂商（如 Xiaomi）", text: $manufacturer)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("型号（如 M2011K2C）", text: $model)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    TextField("SDK（如 30）", text: $sdk)
                        .keyboardType(.numberPad)
                    TextField("Android 版本（如 11）", text: $release)
                        .keyboardType(.decimalPad)
                    LabeledContent("上传值") {
                        Text(staModelValue)
                            .font(.footnote.monospaced())
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section {
                    TextField("留空则用本机 / 服务端返回的 MAC", text: $macOverride)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                        .font(.body.monospaced())
                } header: {
                    Text("伪装 MAC")
                } footer: {
                    Text("iOS 读不到真实 MAC，这里填的地址会直接写进认证报文；留空则按 IP 识别。")
                }

                Section("快速填充") {
                    ForEach(TerminalProfile.builtins) { preset in
                        Button {
                            apply(preset)
                        } label: {
                            Label(preset.name, systemImage: preset.kind.symbol)
                        }
                    }
                }
            }
            .appFormBackground()
            .navigationTitle(isNew ? "新建设备档案" : "编辑设备档案")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        save()
                    }
                    .disabled(!canSave)
                }
            }
            .onAppear(perform: fill)
        }
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && staModelValue.count >= 3
    }

    private var staModelValue: String {
        [manufacturer, model, sdk, release]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: ",")
    }

    private func apply(_ preset: TerminalProfile) {
        let parts = preset.staModel.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 4 {
            manufacturer = parts[0]
            model = parts[1]
            sdk = parts[2]
            release = parts[3]
        }
        kind = preset.kind
        if name.isEmpty { name = preset.name }
    }

    /// 切换类别时把机型描述换成该类别的默认值（苹果机型）。
    private func select(_ option: DeviceKind) {
        kind = option
        let parts = option.defaultModel.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 4 {
            manufacturer = parts[0]
            model = parts[1]
            sdk = parts[2]
            release = parts[3]
        }
        if name.isEmpty { name = option.title }
    }

    private func fill() {
        guard let profile else {
            if name.isEmpty { apply(TerminalProfile.phone) }
            return
        }
        name = profile.name
        kind = profile.kind
        macOverride = profile.macOverride
        let parts = profile.staModel.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        if parts.count == 4 {
            manufacturer = parts[0]
            model = parts[1]
            sdk = parts[2]
            release = parts[3]
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        if let profile, !profile.isBuiltin {
            var updated = profile
            updated.name = trimmedName
            updated.btype = kind.btype
            updated.staType = kind.staType
            updated.staModel = staModelValue
            updated.macOverride = macOverride.trimmingCharacters(in: .whitespaces)
            store.updateProfile(updated)
        } else {
            let created = TerminalProfile(name: trimmedName,
                                          btype: kind.btype,
                                          staType: kind.staType,
                                          staModel: staModelValue,
                                          macOverride: macOverride.trimmingCharacters(in: .whitespaces))
            store.addProfile(created)
            store.selectProfile(created.id)
        }
        dismiss()
    }
}
