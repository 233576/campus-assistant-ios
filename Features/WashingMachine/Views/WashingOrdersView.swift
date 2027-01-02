import SwiftUI

/// 订单页：查历史、查支付状态、撤销未启动的订单。
struct WashingOrdersView: View {
    @EnvironmentObject private var store: WashingMachineStore

    @State private var cancelling: PGOrder?
    @State private var confirmPendingCancel = false

    var body: some View {
        List {
            if let pending = store.pending {
                Section {
                    pendingCard(pending)
                } header: {
                    Text("待支付")
                }
            }

            if store.orders.isEmpty {
                Section {
                    VStack(spacing: 8) {
                        Image(systemName: "list.bullet.rectangle")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text(store.loggedIn ? "还没有订单记录" : "登录后才能看订单")
                            .font(.headline)
                        Text("在洗衣页扫码下单后，这里会出现记录。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .listRowSeparator(.hidden)
                }
            } else {
                Section {
                    ForEach(Array(store.orders.enumerated()), id: \.element.id) { _, order in
                        orderRow(order)
                    }
                } header: {
                    Text("订单（\(store.orders.count)）")
                }
            }
        }
        .listStyle(.insetGrouped)
        .appFormBackground()
        .navigationTitle("订单")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await store.refreshOrders() }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .disabled(store.isBusy)
            }
        }
        .refreshable {
            await store.refreshOrders()
        }
        .alert("确定要撤销这笔订单？", isPresented: Binding(
            get: { cancelling != nil },
            set: { if !$0 { cancelling = nil } }
        )) {
            if let order = cancelling {
                Button("撤销订单", role: .destructive) {
                    let target = order
                    cancelling = nil
                    Task { await store.cancel(order: target) }
                }
                Button("保留订单", role: .cancel) { cancelling = nil }
            }
        } message: {
            Text(cancelling.map { "订单 \($0.orderNo.isEmpty ? $0.id : $0.orderNo) 只有未启动时才能撤销，撤销后无法恢复。" }
                 ?? "只有未启动的订单才能撤销，撤销后无法恢复。")
        }
        .alert("确定要撤销待支付订单？", isPresented: $confirmPendingCancel) {
            Button("撤销订单", role: .destructive) {
                Task { await store.cancelPending() }
            }
            Button("保留订单", role: .cancel) {}
        } message: {
            Text("撤销后这笔待支付订单会失效，需要重新下单。")
        }
    }

    private func pendingCard(_ pending: WashingPendingPayment) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(pending.machineName.isEmpty ? pending.orderId : pending.machineName)
                        .font(.headline)
                        .lineLimit(2)
                    Label(PGProtocol.payTitle(pending.payType), systemImage: "creditcard")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Text(pending.price.isEmpty ? "—" : "¥\(pending.price)")
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(AppPalette.orange)
            }

            HStack(spacing: 10) {
                Button {
                    Task { await store.checkPendingPayment() }
                } label: {
                    Text("我付好了，查状态")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(CapsuleButtonStyle(tint: AppPalette.accent, fillsWidth: true, height: 42))

                Button(role: .destructive) {
                    confirmPendingCancel = true
                } label: {
                    Text("撤销")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppPalette.red)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 42)
                        .background(AppPalette.red.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
        .listRowSeparator(.hidden)
    }

    private func orderRow(_ order: PGOrder) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(order.title)
                        .font(.headline)
                        .lineLimit(2)
                    if !order.createTime.isEmpty {
                        Text(order.createTime)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 6) {
                    statusTag(order)
                    Text(order.amountText)
                        .font(.headline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
            }

            if order.isRunning(now: store.now) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(order.remainingText(now: store.now))
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(AppPalette.accent)
                        Text("后洗好")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Text(order.finishText(now: store.now))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: min(max(order.progress(now: store.now), 0), 1))
                        .tint(AppPalette.accent)
                }
            }

            HStack(spacing: 6) {
                Text(shortOrderNo(order))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if !order.shopName.isEmpty {
                    Text("·")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    Text(order.shopName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("#\(order.status)")
                    .font(.caption2.monospaced())
                    .foregroundStyle(.tertiary)
            }

            if order.isUnpaid {
                Button(role: .destructive) {
                    cancelling = order
                } label: {
                    Text("撤销订单")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AppPalette.red)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 42)
                        .background(AppPalette.red.opacity(0.08), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 6)
        .listRowSeparator(.hidden)
    }

    private func statusTag(_ order: PGOrder) -> some View {
        let style = statusStyle(order)
        return Text(order.displayStatusText)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(style.foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(style.background, in: Capsule())
    }

    private func statusStyle(_ order: PGOrder) -> (foreground: Color, background: Color) {
        if order.displayStatusText.contains("超时") {
            return (AppPalette.red, AppPalette.red.opacity(0.10))
        }
        switch order.status {
        case 0:
            return (AppPalette.orange, AppPalette.orange.opacity(0.12))
        case 2, 3:
            return (AppPalette.accent, AppPalette.accent.opacity(0.12))
        default:
            return (.secondary, Color.secondary.opacity(0.10))
        }
    }

    private func shortOrderNo(_ order: PGOrder) -> String {
        let raw = order.orderNo.isEmpty ? order.id : order.orderNo
        guard raw.count > 10 else { return raw }
        return "\(raw.prefix(4))...\(raw.suffix(3))"
    }
}
