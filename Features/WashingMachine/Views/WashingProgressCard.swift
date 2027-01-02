import SwiftUI

/// 正在洗涤的倒计时。
///
/// 数据只来自 `/order/list` 的 `createTime` + `markMinutes`（官方没有「剩余时间」接口），
/// 每秒由 `WashingMachineStore.now` 驱动重算，进程被杀、App 退到后台再回来都能接上。
struct WashingProgressCard: View {
    var order: PGOrder
    var now: Date
    var alert: WashingDeviceAlert? = nil

    private var remaining: TimeInterval { order.remaining(now: now) }
    private var isDone: Bool { remaining <= 0 }
    private var tint: Color { isDone ? AppPalette.green : AppPalette.accentBlue }
    private var fraction: Double { min(max(order.progress(now: now), 0), 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let alert {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: alert.isWarning ? "exclamationmark.triangle.fill" : "info.circle.fill")
                        .foregroundStyle(alert.isWarning ? Color.orange : Color.accentColor)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(alert.title)
                            .font(.subheadline.weight(.semibold))
                        Text(alert.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        if alert.isWarning {
                            Text("检查洗衣机门是否关紧；仍然异常就联系商家点「故障上报」。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            HStack(spacing: 12) {
                AppIconBadge(systemName: isDone ? "checkmark" : "drop.fill", tint: tint, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(isDone ? "洗好了" : "正在洗涤")
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                Text("\(order.minutes) 分钟")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.52), in: Capsule())
            }

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(order.remainingText(now: now))
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isDone ? AppPalette.green : Color.primary)
                Text(isDone ? "已完成" : "后洗好")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                Text(order.finishText(now: now))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.58))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.72), tint],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, geometry.size.width * fraction))
                }
            }
            .frame(height: 8)
            .animation(.easeInOut(duration: 0.45), value: fraction)

            HStack(spacing: 6) {
                Label(order.createTime.isEmpty ? "—" : "开始于 \(order.createTime)", systemImage: "clock")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                if !order.orderNo.isEmpty {
                    Text(order.orderNo)
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var subtitle: String {
        var parts: [String] = []
        if !order.functionName.isEmpty { parts.append(order.functionName) }
        if !order.title.isEmpty { parts.append(order.title) }
        if !order.shopName.isEmpty { parts.append(order.shopName) }
        return parts.isEmpty ? "洗衣机" : parts.joined(separator: " · ")
    }
}
