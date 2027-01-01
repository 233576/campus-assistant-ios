import SwiftUI
import UIKit

/// 洗衣主页：账号 → 待支付/进度 → 机器码 → 设备与套餐 → 最近用过。
struct LaundryView: View {
    @EnvironmentObject private var store: WashingMachineStore

    @State private var code = ""
    @State private var showingLogin = false
    @State private var showingScan = false
    @State private var showingPay = false
    @State private var showingRecharge = false
    @State private var confirming: PGSku?

    var body: some View {
        List {
            accountSection

            if let running = store.runningOrder {
                Section("洗涤进度") {
                    WashingProgressCard(order: running, now: store.now, alert: store.activeAlert)
                }
            } else if let paid = store.latestPaidOrder,
                      let end = paid.endsAt,
                      end.timeIntervalSince(store.now) > -300 {
                Section("洗涤进度") {
                    WashingProgressCard(order: paid, now: store.now, alert: store.activeAlert)
                }
            }

            machineCodeSection
            deviceSection

            if let pending = store.pending {
                pendingSection(pending)
            }

            if !store.recentDevices.isEmpty {
                recentSection
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("洗衣机")
        .navigationBarTitleDisplayMode(.large)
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

    // MARK: - 账号

    private var accountSection: some View {
        Section("账号") {
            HStack(spacing: 12) {
                Image(systemName: store.loggedIn ? "person.crop.circle.fill" : "person.crop.circle.badge.questionmark")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.loggedIn ? store.phoneText : "未登录")
                        .font(.headline)
                    Text(store.loggedIn
                         ? "余额 \(store.user?.balanceText ?? "—") · 店铺 \(store.shopBalanceText)\(store.user?.hasVip == true ? " · 会员" : "")"
                         : "手机号 + 验证码，10 秒登录")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if store.loggedIn {
                HStack(spacing: 12) {
                    Button {
                        showingRecharge = true
                    } label: {
                        Label("充值", systemImage: "yensign.circle")
                    }
                    .buttonStyle(.bordered)

                    Button(role: .destructive) {
                        store.logout()
                    } label: {
                        Label("退出", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .buttonStyle(.bordered)
                }
            } else {
                Button {
                    showingLogin = true
                } label: {
                    Label("登录", systemImage: "person.crop.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }

    // MARK: - 机器码

    private var machineCodeSection: some View {
        Section {
            HStack(spacing: 10) {
                TextField("扫码得到的码，或直接粘贴", text: $code)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.roundedBorder)

                Button {
                    if store.loggedIn {
                        showingScan = true
                    } else {
                        store.errorMessage = nil
                        showingLogin = true
                    }
                } label: {
                    Label("扫码", systemImage: "qrcode.viewfinder")
                }
                .buttonStyle(.bordered)
            }

            Button {
                if store.loggedIn {
                    let target = code
                    Task { _ = await store.resolve(code: target) }
                } else {
                    store.errorMessage = nil
                    showingLogin = true
                }
            } label: {
                HStack(spacing: 8) {
                    if store.isBusy {
                        ProgressView()
                    }
                    Text(store.isBusy ? store.busyText : (store.loggedIn ? "查询这台洗衣机" : "登录后查询"))
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(store.isBusy || code.trimmingCharacters(in: .whitespaces).isEmpty)
        } header: {
            HStack {
                Text("机器码")
                if !store.loggedIn {
                    Spacer()
                    Label("先登录", systemImage: "lock")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        } footer: {
            if !store.loggedIn {
                Text("扫码接口必须带登录凭证，未登录时服务端会回「版本过低」，其实是没登录。")
            }
        }
    }

    // MARK: - 当前设备

    @ViewBuilder
    private var deviceSection: some View {
        if let device = store.device {
            Section("当前设备") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "washer.fill")
                            .font(.title2)
                            .foregroundStyle(.tint)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(device.name)
                                .font(.headline)
                            Text(device.subtitle.isEmpty ? "洗衣机" : device.subtitle)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !device.serviceTelephone.isEmpty {
                            Button {
                                if let url = URL(string: "tel://\(device.serviceTelephone)") {
                                    UIApplication.shared.open(url)
                                }
                            } label: {
                                Label("联系商家", systemImage: "phone")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    Divider()

                    if device.hasDeviceError {
                        Label {
                            Text("设备异常：\(device.deviceErrorText)")
                        } icon: {
                            Image(systemName: "exclamationmark.triangle.fill")
                        }
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                    }

                    if !device.announcementContent.isEmpty {
                        Label {
                            Text(device.announcementContent)
                        } icon: {
                            Image(systemName: "megaphone")
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }

                    if store.skus.isEmpty {
                        Text("这台机器暂时没有可选套餐")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(Array(store.skus.enumerated()), id: \.element.id) { index, sku in
                            if index > 0 { Divider() }
                            Button {
                                confirming = sku
                            } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(sku.name.isEmpty ? "标准洗" : sku.name)
                                            .font(.headline)
                                        if !sku.feature.isEmpty {
                                            Text(sku.feature)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                    Text(sku.priceText)
                                        .font(.headline)
                                        .foregroundStyle(.tint)
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        } else {
            Section("当前设备") {
                Label {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("还没有选洗衣机")
                            .font(.headline)
                        Text("扫一下洗衣机身上的二维码，或者直接输入机器码；也可以在下面「最近用过」里点一台。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "washer")
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: - 待支付

    private func pendingSection(_ pending: WashingPendingPayment) -> some View {
        Section("待支付") {
            HStack(spacing: 12) {
                Image(systemName: "clock.badge.exclamationmark.fill")
                    .font(.title2)
                    .foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 3) {
                    Text("有 1 笔待支付")
                        .font(.headline)
                    Text(pending.machineName.isEmpty ? pending.orderId : pending.machineName)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("\(PGProtocol.payTitle(pending.payType)) · ¥\(pending.price.isEmpty ? "0.00" : pending.price)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("去支付") {
                    showingPay = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
            }
        }
    }

    // MARK: - 最近用过

    private var recentSection: some View {
        Section("最近用过") {
            ForEach(store.recentDevices) { item in
                Button {
                    Task { await store.selectDevice(goodsId: item.goodsId) }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "washer")
                            .foregroundStyle(.secondary)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.name.isEmpty ? "洗衣机" : item.name)
                                .font(.subheadline)
                                .lineLimit(1)
                            Text(item.orgName.isEmpty ? item.statusText : item.orgName)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if store.device?.goodsId == item.goodsId {
                            Image(systemName: "checkmark")
                                .foregroundStyle(.tint)
                                .accessibilityLabel("当前设备")
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
