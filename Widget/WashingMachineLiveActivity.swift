import ActivityKit
import Foundation
import SwiftUI
import WidgetKit

private let washingMachineAccent = Color(red: 0.29, green: 0.78, blue: 0.58)

private func clampedProgress(_ value: Double) -> Double {
    if value.isNaN { return 0 }
    return min(max(value, 0), 1)
}

private func progressText(_ value: Double) -> String {
    "\(Int((clampedProgress(value) * 100).rounded()))%"
}

private func remainingTimeText(_ seconds: Int) -> String {
    let total = max(0, seconds)
    if total >= 3600 {
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        return minutes > 0 ? "\(hours)小时\(minutes)分钟" : "\(hours)小时"
    }
    return String(format: "%d:%02d", total / 60, total % 60)
}

private func compactMinutesText(_ seconds: Int) -> String {
    let total = max(0, seconds)
    if total > 0 && total < 60 {
        return "<1分"
    }
    return "\(total / 60)分"
}

@available(iOS 16.1, *)
struct WashingMachineLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WashingMachineAttributes.self) { context in
            WashingMachineLockScreenView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "washer")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(washingMachineAccent)
                        .frame(width: 30, height: 30)
                        .background(washingMachineAccent.opacity(0.18), in: Circle())
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.programName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(remainingTimeText(context.state.remainingSeconds))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(washingMachineAccent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 6) {
                        ProgressView(value: clampedProgress(context.state.progress))
                            .progressViewStyle(.linear)
                            .tint(washingMachineAccent)
                        HStack(spacing: 8) {
                            Text(context.attributes.machineName)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text(progressText(context.state.progress))
                                .monospacedDigit()
                        }
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.65))
                    }
                    .padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "washer")
                    .font(.title3)
                    .foregroundStyle(washingMachineAccent)
            } compactTrailing: {
                Text(compactMinutesText(context.state.remainingSeconds))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(washingMachineAccent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } minimal: {
                Image(systemName: "washer")
                    .font(.caption)
                    .foregroundStyle(washingMachineAccent)
            }
            .keylineTint(washingMachineAccent)
        }
    }
}

@available(iOS 16.1, *)
private struct WashingMachineLockScreenView: View {
    let context: ActivityViewContext<WashingMachineAttributes>

    var body: some View {
        let state = context.state
        let progress = clampedProgress(state.progress)

        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "washer")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(washingMachineAccent)
                    .frame(width: 36, height: 36)
                    .background(washingMachineAccent.opacity(0.20), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.machineName)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(context.attributes.location)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }

                Spacer(minLength: 8)

                Text(state.isRunning ? "运行中" : "已暂停")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(state.isRunning ? washingMachineAccent : Color.white.opacity(0.65))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        (state.isRunning ? washingMachineAccent : Color.white).opacity(0.16),
                        in: Capsule()
                    )
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(state.programName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.90))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(remainingTimeText(state.remainingSeconds))
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            ProgressView(value: progress)
                .progressViewStyle(.linear)
                .tint(washingMachineAccent)

            HStack {
                Text("洗涤进度")
                Spacer()
                Text(progressText(state.progress))
                    .monospacedDigit()
            }
            .font(.caption2)
            .foregroundStyle(.white.opacity(0.65))
        }
        .padding(16)
        .activityBackgroundTint(Color(red: 0.05, green: 0.09, blue: 0.14))
        .activitySystemActionForegroundColor(.white)
    }
}
