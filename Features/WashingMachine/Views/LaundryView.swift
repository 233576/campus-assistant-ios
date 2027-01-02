import SwiftUI
import UIKit

/// 洗衣主页：账号 → 待支付 → 洗涤进度 → 机器码 → 当前设备/洗涤模式 → 最近用过。
struct LaundryView: View {
    @EnvironmentObject private var store: WashingMachineStore

    @State private var code = ""
    @State private var showingLogin = false
    @State private var showingScan = false
    @State private var showingPay = false
    @State private var showingRecharge = false
    @State private var confirming: PGSku?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                accountCard

                if let pending = store.pending {
                    PendingPaymentCard(pending: pending) {
                        showingPay = true
                    }
                }

                if let order = progressOrder {
                    progressSection(order)
                }

                machineCodeSection
                deviceSection

                if !store.recentDevices.isEmpty {
                    recentSection
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 120)
        }
        .background {
            AppBackground()
        }
        .scrollIndicators(.hidden)
        .navigationTitle("洗衣机")
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(.hidden, for: .navigationBar)
        .refreshable {
            await store.refreshAll()
        }
        .sheet(isPresented: $showingLogin) {
            WashingLoginSheet {
                let target = code.trimmingCharacters(in: .whitespaces)
                guard !target.isEmpty else { return }
                Task { _ = await store.resolve(code: target) }
            }
            .environmentObject(store)
        }
        .onChange(of: store.needsLogin) { wanted in
            guard wanted else { return }
            store.needsLogin = false
            showingScan = false
            showingLogin = true
        }
        .sheet(isPresented: $showingScan) {
            WashingScanSheet { scanned in
                code = scanned
                Task { _ = await store.resolve(code: scanned) }
            }
        }
        .sheet(isPresented: $showingPay) {
            if let pending = store.pending {
                WashingPaySheet(payment: pending).environmentObject(store)
            }
        }
        .sheet(isPresented: $showingRecharge) {
            WashingRechargeView().environmentObject(store)
        }
        .confirmationDialog(
            confirming.map { "确认下单：\($0.name) \($0.priceText)" } ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            titleVisibility: .visible
        ) {
            if let sku = confirming {
                Button("用\(PGProtocol.payTitle(store.settings.payType))付 \(sku.priceText)") {
                    let target = sku
                    confirming = nil
                    Task {
                        let ok = await store.placeOrder(sku: target)
                        if ok { showingPay = true }
                    }
                }
                Button("取消", role: .cancel) { confirming = nil }
            }
        } message: {
            Text("付款后洗衣机才会启动；未付款的订单可以在订单页撤销。")
        }
        .alert("提示", isPresented: Binding(
            get: { store.errorMessage != nil },
            set: { if !$0 { store.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { store.errorMessage = nil }
        } message: {
            Text(store.errorMessage ?? "")
        }
        .alert("已完成", isPresented: Binding(
            get: { store.noticeMessage != nil },
            set: { if !$0 { store.noticeMessage = nil } }
        )) {
            Button("好", role: .cancel) { store.noticeMessage = nil }
        } message: {
            Text(store.noticeMessage ?? "")
        }
    }

    private var progressOrder: PGOrder? {
        if let running = store.runningOrder { return running }
        if let paid = store.latestPaidOrder,
           let end = paid.endsAt,
           end.timeIntervalSince(store.now) > -300 {
            return paid
        }
        return nil
    }

    // MARK: - 账号卡

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            if store.loggedIn {
                loggedInAccount
            } else {
                loggedOutAccount
            }
        }
        .glassCard(cornerRadius: 28, padding: 18)
    }

    private var loggedInAccount: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                AppIconBadge(systemName: "person.fill", tint: AppPalette.accent, size: 48)
                VStack(alignment: .leading, spacing: 3) {
                    Text("我的洗衣账户")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(store.phoneText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                }
                Spacer(minLength: 8)
                Button(role: .destructive) {
                    store.logout()
                } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(GlassIconButtonStyle(tint: .secondary, size: 38))
                .accessibilityLabel("退出洗衣机账号")
            }

            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("账户余额")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(store.user?.balanceText ?? "—")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text("店铺余额 \(store.shopBalanceText)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if store.user?.hasVip == true {
                            Text("会员")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(AppPalette.amber)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(AppPalette.amber.opacity(0.14), in: Capsule())
                        }
                    }
                }
                Spacer(minLength: 8)
                Button {
                    showingRecharge = true
                } label: {
                    Label("充值", systemImage: "plus.circle.fill")
                }
                .buttonStyle(CapsuleButtonStyle(tint: AppPalette.accent, height: 42, horizontalPadding: 16))
                .accessibilityLabel("充值")
            }
        }
    }

    private var loggedOutAccount: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                AppIconBadge(systemName: "person.fill", tint: AppPalette.accent, size: 50)
                VStack(alignment: .leading, spacing: 4) {
                    Text("登录校园洗衣")
                        .font(.headline)
                    Text("手机号 + 验证码，10 秒开启自助洗衣")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Button {
                showingLogin = true
            } label: {
                HStack(spacing: 8) {
                    Text("手机号登录")
                    Image(systemName: "arrow.right.circle.fill")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(CapsuleButtonStyle(tint: AppPalette.accent, fillsWidth: true, height: 50))
        }
    }

    // MARK: - 洗涤进度

    private func progressSection(_ order: PGOrder) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "洗涤进度")
            WashingProgressCard(order: order, now: store.now, alert: store.activeAlert)
                .glassCard(cornerRadius: 26, padding: 18)
        }
    }

    // MARK: - 机器码

    private var machineCodeSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                AppSectionTitle(title: "机器码")
                if !store.loggedIn {
                    Label("先登录", systemImage: "lock.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AppPalette.orange)
                }
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "keyboard")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.secondary)
                    TextField("扫码得到的码，或直接粘贴", text: $code)
                        .textFieldStyle(.plain)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                    Button {
                        scanTapped()
                    } label: {
                        Image(systemName: "qrcode.viewfinder")
                    }
                    .buttonStyle(GlassIconButtonStyle(tint: AppPalette.accent, size: 38))
                    .accessibilityLabel("扫码识别洗衣机")
                }
                .padding(.leading, 14)
                .padding(.trailing, 7)
                .frame(minHeight: 54)
                .background(
                    Color.white.opacity(0.5),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.75), lineWidth: 1)
                }

                Button {
                    queryTapped()
                } label: {
                    HStack(spacing: 8) {
                        if store.isBusy {
                            ProgressView()
                                .tint(.white)
                        } else {
                            Image(systemName: "magnifyingglass")
                        }
                        Text(store.isBusy ? store.busyText : (store.loggedIn ? "查询这台洗衣机" : "登录后查询"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(CapsuleButtonStyle(tint: AppPalette.accent, fillsWidth: true, height: 50))
                .disabled(store.isBusy || code.trimmingCharacters(in: .whitespaces).isEmpty)
                .opacity(store.isBusy || code.trimmingCharacters(in: .whitespaces).isEmpty ? 0.55 : 1)

                if !store.loggedIn {
                    Label("未登录时扫码接口会返回「版本过低」，请先完成手机号登录。", systemImage: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .glassCard(cornerRadius: 24, padding: 16)
        }
    }

    private func scanTapped() {
        if store.loggedIn {
            showingScan = true
        } else {
            store.errorMessage = nil
            showingLogin = true
        }
    }

    private func queryTapped() {
        if store.loggedIn {
            let target = code
            Task { _ = await store.resolve(code: target) }
        } else {
            store.errorMessage = nil
            showingLogin = true
        }
    }

    // MARK: - 当前设备

    @ViewBuilder
    private var deviceSection: some View {
        if let device = store.device {
            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: "当前设备")

                VStack(alignment: .leading, spacing: 16) {
                    deviceHeader(device)

                    if device.hasDeviceError {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(AppPalette.orange)
                            Text("设备异常：\(device.deviceErrorText)")
                                .font(.footnote.weight(.medium))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(AppPalette.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if !device.announcementContent.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "megaphone.fill")
                                .foregroundStyle(AppPalette.accent)
                            Text(device.announcementContent)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    if store.skus.isEmpty {
                        Text("这台机器暂时没有可选套餐")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 6)
                    } else {
                        VStack(spacing: 10) {
                            ForEach(Array(store.skus.enumerated()), id: \.element.id) { index, sku in
                                modeRow(sku, index: index)
                            }
                        }
                    }
                }
                .glassCard(cornerRadius: 26, padding: 16)
            }
        } else {
            VStack(alignment: .leading, spacing: 12) {
                AppSectionTitle(title: "当前设备")
                HStack(alignment: .top, spacing: 14) {
                    AppIconBadge(systemName: "washer.fill", tint: AppPalette.accentBlue, size: 50)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("还没有选洗衣机")
                            .font(.headline)
                        Text("扫一下洗衣机身上的二维码，或者直接输入机器码；也可以在下面「最近用过」里点一台。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassCard(cornerRadius: 26, padding: 18)
            }
        }
    }

    private func deviceHeader(_ device: PGDeviceDetail) -> some View {
        HStack(alignment: .top, spacing: 12) {
            AppIconBadge(systemName: "washer.fill", tint: AppPalette.accentBlue, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                Text(device.name.isEmpty ? "洗衣机" : device.name)
                    .font(.headline)
                    .lineLimit(2)
                Text(device.subtitle.isEmpty ? "洗衣机" : device.subtitle)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if !device.serviceTelephone.isEmpty {
                Button {
                    if let url = URL(string: "tel://\(device.serviceTelephone)") {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Image(systemName: "phone.fill")
                }
                .buttonStyle(GlassIconButtonStyle(tint: AppPalette.accent, size: 38))
                .accessibilityLabel("联系商家")
            }
        }
    }

    private func modeRow(_ sku: PGSku, index: Int) -> some View {
        let displayName = sku.name.isEmpty ? "标准洗" : sku.name
        let style = washModeStyle(for: displayName, index: index)
        return Button {
            confirming = sku
        } label: {
            HStack(spacing: 12) {
                AppIconBadge(systemName: style.icon, tint: style.color, size: 44)
                VStack(alignment: .leading, spacing: 5) {
                    Text(displayName)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    if !sku.feature.isEmpty {
                        Text(sku.feature)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    Text(sku.priceText)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(style.color)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(style.color.opacity(0.12), in: Capsule())
                        .overlay {
                            Capsule()
                                .strokeBorder(style.color.opacity(0.18), lineWidth: 1)
                        }
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color.secondary.opacity(0.45))
            }
            .padding(12)
            .background(
                Color.white.opacity(0.42),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.7), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 最近用过

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            AppSectionTitle(title: "最近用过")
            VStack(spacing: 0) {
                ForEach(store.recentDevices) { item in
                    Button {
                        Task { await store.selectDevice(goodsId: item.goodsId) }
                    } label: {
                        HStack(spacing: 12) {
                            AppIconBadge(systemName: "washer.fill", tint: AppPalette.accentBlue, size: 36)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name.isEmpty ? "洗衣机" : item.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(item.orgName.isEmpty ? item.statusText : item.orgName)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if store.device?.goodsId == item.goodsId {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(AppPalette.accent)
                                    .accessibilityLabel("当前设备")
                            } else {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Color.secondary.opacity(0.45))
                            }
                        }
                        .padding(.vertical, 9)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .glassCard(cornerRadius: 22, padding: 10, fillOpacity: 0.28)
        }
    }
}

// MARK: - 待支付卡片

private struct PendingPaymentCard: View {
    let pending: WashingPendingPayment
    let onPay: () -> Void

    @State private var pulse = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                AppIconBadge(systemName: "clock.badge.exclamationmark.fill", tint: AppPalette.orange, size: 46)
                VStack(alignment: .leading, spacing: 4) {
                    Text("有 1 笔待支付")
                        .font(.headline)
                    Text(pending.machineName.isEmpty ? pending.orderId : pending.machineName)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        Text(PGProtocol.payTitle(pending.payType))
                        Text("·")
                        Text("¥\(pending.price.isEmpty ? "0.00" : pending.price)")
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AppPalette.orange)
                }
                Spacer(minLength: 8)
            }

            Button(action: onPay) {
                Label("继续支付", systemImage: "creditcard.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(CapsuleButtonStyle(tint: AppPalette.orange, fillsWidth: true, height: 46))
        }
        .padding(16)
        .background {
            let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
            ZStack {
                shape.fill(Material.ultraThinMaterial)
                shape.fill(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.56),
                            Color(red: 1.0, green: 0.90, blue: 0.74).opacity(0.62)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            }
            .compositingGroup()
            .shadow(
                color: AppPalette.orange.opacity(pulse ? 0.24 : 0.10),
                radius: pulse ? 18 : 10,
                x: 0,
                y: 6
            )
        }
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.95),
                            AppPalette.orange.opacity(0.38)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        }
        .scaleEffect(pulse ? 1.01 : 1.0)
        .animation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true), value: pulse)
        .onAppear {
            pulse = true
        }
    }
}

// MARK: - 洗涤模式图标

private struct WashModeStyle {
    let icon: String
    let color: Color
}

private func washModeStyle(for name: String, index: Int) -> WashModeStyle {
    if name.contains("大物") || name.contains("被") || name.contains("床") {
        return WashModeStyle(icon: "tshirt.fill", color: AppPalette.blue)
    }
    if name.contains("快") || name.contains("速") || name.contains("单脱") {
        return WashModeStyle(icon: "bolt.fill", color: AppPalette.amber)
    }
    if name.contains("烘") || name.contains("干") {
        return WashModeStyle(icon: "flame.fill", color: AppPalette.orange)
    }
    if name.contains("柔") || name.contains("羊毛") || name.contains("精") {
        return WashModeStyle(icon: "sparkles", color: AppPalette.violet)
    }
    if name.contains("标准") || name.contains("日常") {
        return WashModeStyle(icon: "washer.fill", color: AppPalette.accent)
    }

    let palette: [(String, Color)] = [
        ("drop.fill", AppPalette.accentBlue),
        ("tshirt.fill", AppPalette.blue),
        ("sparkles", AppPalette.violet),
        ("leaf.fill", AppPalette.green),
        ("washer.fill", AppPalette.accent),
        ("bolt.fill", AppPalette.amber)
    ]
    let item = palette[index % palette.count]
    return WashModeStyle(icon: item.0, color: item.1)
}
