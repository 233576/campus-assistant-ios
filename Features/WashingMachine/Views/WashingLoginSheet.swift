import SwiftUI
import UIKit

/// 登录。两条路：
/// ① 手机号 + 短信验证码（`/user/reg` 同时完成注册与登录）
/// ② 直接粘贴 token —— 胖乖小程序和 App 共用同一套凭证。
struct WashingLoginSheet: View {
    /// 登录成功后回调（用于接着把已输入的机器码查出来）。
    var onSuccess: (() -> Void)?

    @EnvironmentObject private var store: WashingMachineStore
    @Environment(\.dismiss) private var dismiss

    @State private var mode = 0
    @State private var phone = ""
    @State private var code = ""
    @State private var tokenText = ""
    @State private var sending = false
    @State private var loggingIn = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("登录方式", selection: $mode) {
                        Text("手机号登录").tag(0)
                        Text("粘贴凭证").tag(1)
                    }
                    .pickerStyle(.segmented)
                }

                if mode == 0 {
                    Section("短信验证码") {
                        TextField("手机号", text: $phone)
                            .keyboardType(.numberPad)
                            .textContentType(.telephoneNumber)
                        HStack(spacing: 10) {
                            TextField("验证码", text: $code)
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                            Button {
                                Task {
                                    sending = true
                                    _ = await store.sendCode(phone: phone)
                                    sending = false
                                }
                            } label: {
                                Text(store.codeCountdown > 0 ? "\(store.codeCountdown)s" : "发送")
                            }
                            .buttonStyle(.bordered)
                            .disabled(sending || store.codeCountdown > 0)
                        }
                    }
                } else {
                    Section {
                        SecureField("粘贴 token", text: $tokenText)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button {
                            if let text = UIPasteboard.general.string {
                                tokenText = text
                            }
                        } label: {
                            Label("从剪贴板粘贴", systemImage: "doc.on.clipboard")
                        }
                        Button(role: .destructive) {
                            tokenText = ""
                        } label: {
                            Label("清空", systemImage: "trash")
                        }
                    } header: {
                        Text("登录凭证")
                    } footer: {
                        Text("凭证一般 30 天有效。粘贴 `token=4813f4…` 这种整段也行，会自动截取。")
                    }
                }

                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        HStack(spacing: 8) {
                            if loggingIn { ProgressView() }
                            Text(loggingIn ? "登录中…" : "登录")
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(loggingIn)
                } footer: {
                    Text(mode == 0
                         ? "同校同学用过的机器会自动记在首页「最近」，下次点一下就直接下单。"
                         : "也可在电脑端或手机端抓包中查看小程序请求的 `token=` 表单字段。")
                }
            }
            .appFormBackground()
            .navigationTitle("登录洗衣机账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .presentationDetents([.large])
            .onAppear {
                if phone.isEmpty { phone = store.settings.lastPhone }
            }
        }
    }

    private func submit() async {
        loggingIn = true
        defer { loggingIn = false }
        if mode == 0 {
            let ok = await store.login(phone: phone, code: code)
            if ok {
                dismiss()
                onSuccess?()
            }
        } else {
            await store.login(withToken: tokenText)
            if store.loggedIn, store.user != nil {
                dismiss()
                onSuccess?()
            }
        }
    }
}
