import SwiftUI

struct CourseGrabLoginView: View {
    enum LoginMode: String, CaseIterable, Identifiable {
        case password
        case cookie

        var id: String { rawValue }
        var title: String { self == .password ? "账密登录" : "Cookie 登录" }
        var icon: String { self == .password ? "key.fill" : "hourglass" }
    }

    @EnvironmentObject private var session: AppSession

    @State private var mode: LoginMode = .password
    @State private var selectedEndpoint: Endpoint = .primary
    @State private var customEndpoints: [Endpoint] = []
    @State private var customURL = ""
    @State private var showCustomEndpoint = false

    @State private var username = ""
    @State private var password = ""
    @State private var cookie = ""
    @State private var busy = false
    @State private var errorMessage: String?

    @State private var pendingAccount: String?
    @State private var pendingUsername: String?
    @State private var pendingClient: (any CourseService)?
    @State private var showAccountConfirm = false
    @FocusState private var focusedField: Field?

    private enum Field: Hashable {
        case username, password, cookie
    }

    private var allEndpoints: [Endpoint] {
        Endpoint.presets + customEndpoints
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                hero
                loginCard
                privacyNote
            }
            .frame(maxWidth: 460)
            .padding(.horizontal, 22)
            .padding(.top, 22)
            .padding(.bottom, 28)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .tint(AppPalette.accent)
        .alert("自定义服务器", isPresented: $showCustomEndpoint) {
            TextField("http://jw.lingnan.edu.cn", text: $customURL)
            Button("取消", role: .cancel) {}
            Button("使用此服务器") { applyCustomEndpoint() }
        } message: {
            Text("请输入完整的 HTTP 或 HTTPS 地址，例如 http://jw.lingnan.edu.cn")
        }
        .alert("确认登录账号", isPresented: $showAccountConfirm) {
            Button("取消", role: .cancel) { cancelPendingLogin() }
            Button("确认") { confirmPendingLogin() }
        } message: {
            Text("检测到账号：\n\n\(pendingAccount ?? "")\n\n确认登录此账号吗？")
        }
    }

    // MARK: - Hero

    private var hero: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(CourseGrabTheme.actionGradient)
                    .frame(width: 72, height: 72)
                Image(systemName: "graduationcap.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
            }
            .shadow(color: AppPalette.accent.opacity(0.24), radius: 12, x: 0, y: 6)

            Text("抢课")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.primary)
            Text("岭南教务 · 原生选课助手")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .tracking(0.6)
        }
        .padding(.top, 2)
    }

    // MARK: - Card

    private var loginCard: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text("连接教务系统")
                .font(.title3.weight(.bold))
            serverMenu

            Picker("登录方式", selection: $mode) {
                ForEach(LoginMode.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .disabled(busy)
            .onChange(of: mode) { _ in
                errorMessage = nil
                focusedField = nil
            }

            if mode == .password {
                fieldContainer(icon: "person.fill") {
                    TextField("学号 / 账号", text: $username)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.next)
                        .focused($focusedField, equals: .username)
                        .onSubmit { focusedField = .password }
                        .disabled(busy)
                }
                fieldContainer(icon: "lock.fill") {
                    SecureField("密码", text: $password)
                        .textContentType(.password)
                        .submitLabel(.go)
                        .focused($focusedField, equals: .password)
                        .onSubmit { if !busy { Task { await submit() } } }
                        .disabled(busy)
                }
            } else {
                fieldContainer(icon: "key.horizontal.fill", alignment: .top) {
                    TextField("JSESSIONID=...; X-LB=...", text: $cookie, axis: .vertical)
                        .font(.system(.footnote, design: .monospaced))
                        .lineLimit(2...4)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($focusedField, equals: .cookie)
                        .disabled(busy)
                }
                Text("从已登录教务系统的浏览器开发者工具中复制完整 Cookie。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 2)
            }

            if let errorMessage {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .padding(.top, 1)
                    Text(errorMessage)
                        .font(.footnote)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .foregroundStyle(Color.red)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            Button {
                focusedField = nil
                Task { await submit() }
            } label: {
                HStack(spacing: 9) {
                    if busy {
                        ProgressView().tint(.white).controlSize(.small)
                    } else {
                        Image(systemName: mode == .password ? "arrow.right.circle.fill" : "checkmark.shield.fill")
                    }
                    Text(busy ? "正在登录…" : (mode == .password ? "登录" : "验证 Cookie 并登录"))
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(CourseGrabTheme.actionGradient)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .opacity(busy ? 0.78 : 1)
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .padding(.top, 2)
            .accessibilityIdentifier("login.submit")
        }
        .padding(20)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(CourseGrabTheme.hairline, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.06), radius: 14, x: 0, y: 6)
    }

    private var serverMenu: some View {
        Menu {
            ForEach(allEndpoints) { endpoint in
                Button {
                    selectedEndpoint = endpoint
                } label: {
                    if endpoint == selectedEndpoint {
                        Label("\(endpoint.label) · \(endpoint.url)", systemImage: "checkmark")
                    } else {
                        Text("\(endpoint.label) · \(endpoint.url)")
                    }
                }
            }
            Divider()
            Button {
                customURL = selectedEndpoint.url
                showCustomEndpoint = true
            } label: {
                Label("自定义服务器…", systemImage: "plus.circle")
            }
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(CourseGrabTheme.accent.opacity(0.12))
                        .frame(width: 36, height: 36)
                    Image(systemName: "server.rack")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(CourseGrabTheme.accent)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("服务器")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("\(selectedEndpoint.label) · \(selectedEndpoint.url)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(CourseGrabTheme.fill)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .disabled(busy)
        .accessibilityIdentifier("login.server")
    }

    private func fieldContainer<Content: View>(
        icon: String,
        alignment: VerticalAlignment = .center,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: alignment, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 20)
            content()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 13)
        .background(CourseGrabTheme.fill)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.05), lineWidth: 0.75)
        )
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .font(.footnote)
                .padding(.top, 1)
            Text("账号、密码与会话 Cookie 仅用于直连所选教务服务器，只保存在本次运行的内存中，App 不会写入磁盘。")
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 6)
    }

    // MARK: - Actions

    private func applyCustomEndpoint() {
        do {
            let normalized = try Endpoint.normalizedURLString(customURL)
            if let existing = allEndpoints.first(where: { $0.url == normalized }) {
                selectedEndpoint = existing
            } else {
                let custom = Endpoint(label: "自定义", url: normalized)
                customEndpoints.append(custom)
                selectedEndpoint = custom
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func submit() async {
        guard !busy else { return }
        busy = true
        errorMessage = nil
        let isPassword = mode == .password
        let trimmedUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedCookie = cookie.trimmingCharacters(in: .whitespacesAndNewlines)

        if isPassword && trimmedUsername.isEmpty {
            errorMessage = "请输入账号"
            busy = false
            return
        }
        if isPassword && password.isEmpty {
            errorMessage = "请输入密码"
            busy = false
            return
        }
        if !isPassword && trimmedCookie.isEmpty {
            errorMessage = "请输入 Cookie"
            busy = false
            return
        }

        do {
            let client = try ElytraClient(baseURLString: selectedEndpoint.url)
            if isPassword {
                _ = try await client.login(username: trimmedUsername, password: password)
            } else {
                try await client.insertCookies(trimmedCookie)
            }
            let account = try await client.checkLogin()
            pendingAccount = account
            pendingUsername = isPassword ? trimmedUsername : account
            pendingClient = client
            showAccountConfirm = true
        } catch let error as ElytraError {
            errorMessage = error.inlineDescription
            busy = false
        } catch {
            errorMessage = "登录失败：\(error.localizedDescription)"
            busy = false
        }
    }

    private func cancelPendingLogin() {
        pendingAccount = nil
        pendingUsername = nil
        pendingClient = nil
        errorMessage = "已取消登录"
        busy = false
    }

    private func confirmPendingLogin() {
        guard let client = pendingClient, let accountName = pendingUsername else {
            busy = false
            return
        }
        pendingAccount = nil
        pendingUsername = nil
        pendingClient = nil
        Task { @MainActor in
            // A previous session's requests may still be draining.
            await session.waitForIdle()
            session.attachClient(username: accountName, client: client)
            busy = false
        }
    }
}
