import ActivityKit
import Foundation
import SwiftUI
import WidgetKit

private let wifiStatusAccent = Color(red: 0.27, green: 0.78, blue: 0.92)

private func clampedSignal(_ value: Int) -> Int {
    min(max(value, 0), 4)
}

private func wifiSignalText(_ strength: Int, isConnected: Bool) -> String {
    guard isConnected else { return "无信号" }
    let level = clampedSignal(strength)
    return level > 0 ? "\(level) 格" : "无信号"
}

private func wifiIPText(_ address: String, isConnected: Bool) -> String {
    guard isConnected else { return "—" }
    let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? "—" : trimmed
}

@available(iOS 16.1, *)
struct WiFiStatusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WiFiStatusAttributes.self) { context in
            WiFiStatusLockScreenView(context: context)
        } dynamicIsland: { context in
            let isConnected = context.state.isConnected
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: isConnected ? "wifi" : "wifi.slash")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(isConnected ? wifiStatusAccent : Color.white.opacity(0.55))
                        .frame(width: 30, height: 30)
                        .background(
                            (isConnected ? wifiStatusAccent : Color.white).opacity(0.16),
                            in: Circle()
                        )
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.networkName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    SignalBarsView(
                        signalStrength: clampedSignal(context.state.signalStrength),
                        isConnected: isConnected,
                        tint: wifiStatusAccent
                    )
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        Image(systemName: isConnected ? "checkmark.circle.fill" : "minus.circle")
                            .foregroundStyle(isConnected ? wifiStatusAccent : Color.white.opacity(0.55))
                        Text(isConnected ? "已连接" : "未连接")
                            .fontWeight(.semibold)
                        Spacer(minLength: 8)
                        Text(wifiIPText(context.state.ipAddress, isConnected: isConnected))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.70))
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: isConnected ? "wifi" : "wifi.slash")
                    .font(.title3)
                    .foregroundStyle(isConnected ? wifiStatusAccent : Color.white.opacity(0.55))
            } compactTrailing: {
                Text("\(clampedSignal(context.state.signalStrength))")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(isConnected ? wifiStatusAccent : Color.white.opacity(0.55))
            } minimal: {
                Image(systemName: isConnected ? "wifi" : "wifi.slash")
                    .font(.caption)
                    .foregroundStyle(isConnected ? wifiStatusAccent : Color.white.opacity(0.55))
            }
            .keylineTint(isConnected ? wifiStatusAccent : .gray)
        }
    }
}

@available(iOS 16.1, *)
private struct WiFiStatusLockScreenView: View {
    let context: ActivityViewContext<WiFiStatusAttributes>

    var body: some View {
        let isConnected = context.state.isConnected
        let strength = clampedSignal(context.state.signalStrength)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: isConnected ? "wifi" : "wifi.slash")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isConnected ? wifiStatusAccent : Color.white.opacity(0.55))
                    .frame(width: 36, height: 36)
                    .background(
                        (isConnected ? wifiStatusAccent : Color.white).opacity(0.18),
                        in: Circle()
                    )

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.networkName)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(isConnected ? "已连接" : "未连接")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isConnected ? wifiStatusAccent : Color.white.opacity(0.65))
                }

                Spacer(minLength: 8)

                SignalBarsView(
                    signalStrength: strength,
                    isConnected: isConnected,
                    tint: wifiStatusAccent
                )
            }

            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Image(systemName: "cellularbars")
                    Text(wifiSignalText(strength, isConnected: isConnected))
                        .fontWeight(.semibold)
                        .monospacedDigit()
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Text("IP")
                        .fontWeight(.semibold)
                    Text(wifiIPText(context.state.ipAddress, isConnected: isConnected))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .font(.caption)
            .foregroundStyle(.white.opacity(0.78))
        }
        .padding(16)
        .activityBackgroundTint(Color(red: 0.04, green: 0.11, blue: 0.15))
        .activitySystemActionForegroundColor(.white)
    }
}

private struct SignalBarsView: View {
    let signalStrength: Int
    let isConnected: Bool
    let tint: Color

    var body: some View {
        let level = clampedSignal(signalStrength)

        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<4, id: \.self) { index in
                Capsule()
                    .fill(isConnected && index < level ? tint : Color.white.opacity(0.22))
                    .frame(width: 3, height: CGFloat(5 + index * 3))
            }
        }
        .accessibilityLabel(Text("信号强度 \(level) 格"))
    }
}
