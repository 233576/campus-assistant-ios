import SwiftUI

/// 账号管理：一个列表，点谁就登录谁。
struct GiWiFiAccountsView: View {
    @EnvironmentObject private var store: GiWiFiStore
    @Environment(\.dismiss) private var dismiss

    /// 从主页进来时是「选择账号」模式，选完直接认证并关掉。
    var isPicker: Bool = false

    @State private var adding = false
    @State private var editing: Account?
    @State private var pendingDelete: Account?

    var body: some View {
        NavigationStack {
            List {
                if store.accounts.isEmpty {
                    Section {
                        VStack(spacing: 8) {
                            Label("还没有账号", systemImage: "person.crop.circle.badge.plus")
                                .font(.headline)
                            Text("添加校园网账号（手机号 + 密码）后即可认证")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    }
                } else {
                    Section("账号") {
                        ForEach(store.accounts) { account in
                            row(account)
                        }
                    }
                }

                Section {
                    Button {
                        adding = true
                    } label: {
                        Label("添加账号", systemImage: "plus")
                    }
                } footer: {
                    Text("密码只存在本机钥匙串；每个账号有独立的设备标识 appUuid。")
                }
            }
            .listStyle(.insetGrouped)
            .appFormBackground()
            .navigationTitle("账号管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if isPicker {
                        Button("关闭") { dismiss() }
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        adding = true
                    } label: {
                        Label("添加账号", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $adding) {
                GiWiFiAccountEditorView(account: nil).environmentObject(store)
            }
            .sheet(item: $editing) { account in
                GiWiFiAccountEditorView(account: account).environmentObject(store)
            }
            .alert("删除这个校园网账号？", isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            )) {
                Button("保留账号", role: .cancel) { pendingDelete = nil }
                Button("删除账号", role: .destructive) {
                    if let account = pendingDelete {
                        store.deleteAccount(account.id)
                    }
                    pendingDelete = nil
                }
            } message: {
                Text(pendingDelete.map { "「\($0.displayName)」的密码会从钥匙串删除，之后需要重新登录。" } ?? "")
            }
        }
    }

    private func row(_ account: Account) -> some View {
        let isCurrent = account.id == store.settings.currentAccountID
        return Button {
            Task {
                await store.loginAccount(account.id)
                if isPicker { dismiss() }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isCurrent ? "person.crop.circle.fill" : "person.crop.circle")
                    .font(.title2)
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(account.displayName)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        if isCurrent {
                            Text("当前")
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    }
                    Text(account.username)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                Task { await store.loginAccount(account.id) }
            } label: {
                Label("登录该账号", systemImage: "bolt.fill")
            }
            Button {
                store.selectAccount(account.id)
            } label: {
                Label("设为当前", systemImage: "checkmark.circle")
            }
            Button {
                editing = account
            } label: {
                Label("编辑", systemImage: "pencil")
            }
            Button(role: .destructive) {
                pendingDelete = account
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }
}

/// 新增 / 编辑账号。
struct GiWiFiAccountEditorView: View {
    @EnvironmentObject private var store: GiWiFiStore
    @Environment(\.dismiss) private var dismiss

    let account: Account?

    @State private var name = ""
    @State private var username = ""
    @State private var password = ""

    private var isNew: Bool { account == nil }

    private var canSave: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("账号") {
                    TextField("校园网账号（手机号）", text: $username)
                        .keyboardType(.numbersAndPunctuation)
                        .textContentType(.username)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    SecureField(isNew ? "密码" : "密码（留空则不修改）", text: $password)
                        .textContentType(.password)
                }

                Section {
                    TextField("备注名（例如：我的手机 / 室友账号）", text: $name)
                } header: {
                    Text("备注名")
                } footer: {
                    Text("备注名只是给自己看的，认证时用的是上面的账号。")
                }
            }
            .appFormBackground()
            .navigationTitle(isNew ? "添加账号" : "编辑账号")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                name = account?.name ?? ""
                username = account?.username ?? ""
            }
        }
    }

    private func save() {
        if let account {
            store.updateAccount(account.id, name: name, username: username,
                                password: password.isEmpty ? nil : password)
        } else {
            store.addAccount(name: name, username: username, password: password)
        }
        dismiss()
    }
}
