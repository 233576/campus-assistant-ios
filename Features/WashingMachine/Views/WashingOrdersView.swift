import SwiftUI

/// 订单页：查历史、查支付状态、撤销未启动的订单。
struct WashingOrdersView: View {
    @EnvironmentObject private var store: WashingMachineStore

    @State private var cancelling: PGOrder?

    var body: some View {
        List {
            if let pending = store.pending {
                Section("待支付") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Label("待支付", systemImage: "exclamationmark.triangle.fill")
                                .font(.subheadline)
                                .foregroundStyle(.orange)
                            Spacer()
                            Text(pending.price.isEmpty ? "—" : "¥\(pending.price)")
                                .font(.headline)
                                .foregroundStyle(.orange)
                        }
                        Text(pending.machineName.isEmpty ? pending.orderId : pending.machineName)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 10) {
                            Button {
                                Task { await store.checkPendingPayment() }
                            } label: {
                                Text("我付好了")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)

                            Button(role: .destructive) {
                                Task { await store.cancelPending() }
                            } label: {
                                Text("撤销")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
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
                }
            } else {
                Section("订单（\(store.orders.count)）") {
                    ForEach(Array(store.orders.enumerated()), id: \.element.id) { index, order in
                        if index > 0 { Divider() }
                        orderRow(order)
                    }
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
        .confirmationDialog(
            cancelling.map { "撤销订单 \($0.orderNo.isEmpty ? $0.id : $0.orderNo)？" } ?? "",
            isPresented: Binding(get: { cancelling != nil }, set: { if !$0 { cancelling = nil } }),
            titleVisibility: .visible
        ) {
            if let order = cancelling {
                Button("撤销这笔订单", role: .destructive) {
                    let target = order
                    cancelling = nil
                    Task { await store.cancel(order: target) }
                }
                Button("算了", role: .cancel) { cancelling = nil }
            }
        } message: {
            Text("未启动的订单可以撤销，已经出水的撤销不掉。")
        }
    }

    private func orderRow(_ order: PGOrder) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(order.title)
                        .font(.headline)
                    Text(subtitle(order))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(order.displayStatusText)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(statusColor(order.status))
            }

            if order.isRunning(now: store.now) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(order.remainingText(now: store.now))
                            .font(.system(size: 24, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.tint)
                        Text("后洗好")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 0)
                        Text(order.finishText(now: store.now))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    ProgressView(value: min(max(order.progress(now: store.now), 0), 1))
                }
            }

            HStack(spacing: 10) {
                Text(order.amountText)
                    .font(.headline)
                if !order.shopName.isEmpty {
                    Text(order.shopName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
            }

            if order.isUnpaid {
                Button(role: .destructive) {
                    cancelling = order
                } label: {
                    Text("撤销订单")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(.vertical, 4)
    }

    /// 时间 + 订单号 + 原始状态码，方便对着服务端核状态。
    private func subtitle(_ order: PGOrder) -> String {
        var parts: [String] = []
        if !order.createTime.isEmpty { parts.append(order.createTime) }
        if !order.orderNo.isEmpty { parts.append(order.orderNo) }
        parts.append("#\(order.status)")
        return parts.joined(separator: " · ")
    }

    private func statusColor(_ status: Int) -> Color {
        switch status {
        case 0: return .orange
        case 1: return .secondary
        case 2: return Color.accentColor
        case 3: return .green
        case 4: return .secondary
        case 5, 6: return .purple
        default: return .secondary
        }
    }
}
