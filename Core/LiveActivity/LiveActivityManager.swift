import ActivityKit
import Foundation
import os

/// 管理洗衣机与校园网两条本地 Live Activity。
///
/// 约束：
/// - 仅使用 `pushType: nil` 的本地 Live Activity，不依赖 APNs 或远程推送；
/// - 每个公开入口都先检查系统「实时活动」开关；
/// - 启动请求失败只记录日志，不影响支付、洗涤或校园网主流程；
/// - 进度更新做了节流；洗涤完成与 Wi-Fi 连接状态切换会立即刷新。
@available(iOS 16.1, *)
@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    /// 洗涤进度更新的最小间隔（秒）。终态更新不受限制。
    private let washingUpdateInterval: TimeInterval = 5
    /// Wi-Fi 非连接状态变化的最小刷新间隔（秒）。连接/断开切换不受限制。
    private let wifiUpdateInterval: TimeInterval = 10

    private var washingActivity: Activity<WashingMachineAttributes>?
    private var wifiActivity: Activity<WiFiStatusAttributes>?
    private var lastWashingState: WashingMachineAttributes.ContentState?
    private var lastWiFiState: WiFiStatusAttributes.ContentState?
    private var lastWashingUpdate = Date.distantPast
    private var lastWiFiUpdate = Date.distantPast

    private let logger = Logger(subsystem: "com.lnedu.campusassistant", category: "LiveActivity")

    private init() {}

    // MARK: - 洗衣机

    /// 启动（或接管同一台机器的）洗涤 Live Activity。
    /// - Parameter duration: 洗涤总时长，单位秒。
    func startWashingMachine(machineName: String,
                             location: String,
                             program: String,
                             duration: TimeInterval) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = WashingMachineAttributes(machineName: machineName, location: location)
        let totalSeconds = clampedSeconds(duration)
        let initialState = WashingMachineAttributes.ContentState(
            isRunning: totalSeconds > 0,
            programName: program,
            remainingSeconds: totalSeconds,
            progress: totalSeconds > 0 ? 0 : 1
        )
        let now = Date()

        // 同一台机器的新订单直接复用已有 Activity，避免动态岛出现重复内容。
        if let existing = currentWashingActivity(),
           existing.attributes.machineName == machineName,
           existing.attributes.location == location {
            lastWashingState = initialState
            lastWashingUpdate = now
            await updateWashingActivity(existing, state: initialState)
            return
        }

        // 切到另一台机器前先关掉旧订单的展示。
        let oldActivities = Activity<WashingMachineAttributes>.activities.filter { !isDismissed($0) }
        for old in oldActivities {
            await endWashingActivity(old, policy: .immediate)
        }
        washingActivity = nil

        guard let activity = requestWashingActivity(attributes: attributes, state: initialState) else {
            return
        }
        washingActivity = activity
        lastWashingState = initialState
        lastWashingUpdate = now
    }

    /// 更新洗涤进度。
    /// - Parameters:
    ///   - remaining: 剩余时间，单位秒。
    ///   - progress: 已完成比例，会限制在 0...1。
    func updateWashingProgress(remaining: TimeInterval, progress: Double) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard let activity = currentWashingActivity() else { return }

        let seconds = clampedSeconds(remaining)
        let fraction = clampedProgress(progress)
        let programName = lastWashingState?.programName
            ?? currentWashingContent(of: activity)?.programName
            ?? "洗涤中"
        let state = WashingMachineAttributes.ContentState(
            isRunning: seconds > 0 && fraction < 1,
            programName: programName,
            remainingSeconds: seconds,
            progress: fraction
        )

        // 状态没变就不重复刷新，避免无意义的动态岛唤醒。
        guard state != lastWashingState else { return }

        let now = Date()
        let isTerminal = seconds == 0 || fraction >= 1
        guard isTerminal || now.timeIntervalSince(lastWashingUpdate) >= washingUpdateInterval else {
            return
        }

        lastWashingState = state
        lastWashingUpdate = now
        await updateWashingActivity(activity, state: state)
    }

    /// 结束并移除洗涤 Live Activity。
    func endWashingMachine() async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let finalState = WashingMachineAttributes.ContentState(
            isRunning: false,
            programName: lastWashingState?.programName ?? "洗涤中",
            remainingSeconds: 0,
            progress: 1
        )
        let activities = Activity<WashingMachineAttributes>.activities.filter { !isDismissed($0) }

        washingActivity = nil
        lastWashingState = nil
        lastWashingUpdate = .distantPast

        for activity in activities {
            await endWashingActivity(activity, finalState: finalState, policy: .immediate)
        }
    }

    // MARK: - 校园网

    /// 启动（或接管同一网络的）Wi-Fi 状态 Live Activity。
    /// 初始状态为未连接，随后由 `updateWiFiStatus` 驱动实时状态。
    func startWiFiMonitor(networkName: String) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let attributes = WiFiStatusAttributes(networkName: networkName)
        let initialState = WiFiStatusAttributes.ContentState(
            isConnected: false,
            signalStrength: 0,
            ipAddress: ""
        )
        let now = Date()

        if let existing = currentWiFiActivity(),
           existing.attributes.networkName == networkName {
            lastWiFiState = initialState
            lastWiFiUpdate = now
            await updateWiFiActivity(existing, state: initialState)
            return
        }

        let oldActivities = Activity<WiFiStatusAttributes>.activities.filter { !isDismissed($0) }
        for old in oldActivities {
            await endWiFiActivity(old, policy: .immediate)
        }
        wifiActivity = nil

        guard let activity = requestWiFiActivity(attributes: attributes, state: initialState) else {
            return
        }
        wifiActivity = activity
        lastWiFiState = initialState
        lastWiFiUpdate = now
    }

    /// 更新校园网连接状态。
    /// - Parameter signalStrength: 信号格数，会限制在 0...4。
    func updateWiFiStatus(isConnected: Bool, signalStrength: Int, ipAddress: String) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        guard let activity = currentWiFiActivity() else { return }

        let state = WiFiStatusAttributes.ContentState(
            isConnected: isConnected,
            signalStrength: min(max(signalStrength, 0), 4),
            ipAddress: ipAddress
        )
        guard state != lastWiFiState else { return }

        let now = Date()
        // 连接/断开属于用户可感知的状态切换，立即刷新；信号与 IP 变化才节流。
        let connectionChanged = lastWiFiState == nil || lastWiFiState?.isConnected != isConnected
        guard connectionChanged || now.timeIntervalSince(lastWiFiUpdate) >= wifiUpdateInterval else {
            return
        }

        lastWiFiState = state
        lastWiFiUpdate = now
        await updateWiFiActivity(activity, state: state)
    }

    /// 结束并移除校园网 Live Activity。
    func endWiFiMonitor() async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let activities = Activity<WiFiStatusAttributes>.activities.filter { !isDismissed($0) }
        let finalState = lastWiFiState ?? WiFiStatusAttributes.ContentState(
            isConnected: false,
            signalStrength: 0,
            ipAddress: ""
        )

        wifiActivity = nil
        lastWiFiState = nil
        lastWiFiUpdate = .distantPast

        for activity in activities {
            await endWiFiActivity(activity, finalState: finalState, policy: .immediate)
        }
    }

    // MARK: - 查找正在展示的 Activity

    private func currentWashingActivity() -> Activity<WashingMachineAttributes>? {
        if let washingActivity, isLive(washingActivity) { return washingActivity }
        let found = Activity<WashingMachineAttributes>.activities.first { isLive($0) }
        washingActivity = found
        return found
    }

    private func currentWiFiActivity() -> Activity<WiFiStatusAttributes>? {
        if let wifiActivity, isLive(wifiActivity) { return wifiActivity }
        let found = Activity<WiFiStatusAttributes>.activities.first { isLive($0) }
        wifiActivity = found
        return found
    }

    private func isLive<Attributes: ActivityAttributes>(_ activity: Activity<Attributes>) -> Bool {
        switch activity.activityState {
        case .active:
            return true
        case .ended, .dismissed:
            return false
        default:
            // 未来新增的中间状态（如 stale）仍可更新，不要把它当成已结束。
            return true
        }
    }

    private func isDismissed<Attributes: ActivityAttributes>(_ activity: Activity<Attributes>) -> Bool {
        if case .dismissed = activity.activityState { return true }
        return false
    }

    /// App 被系统回收后重新启动时，管理器内存中的 programName 会丢失；
    /// 从仍在展示的 Activity 读取当前内容，避免进度刷新把套餐名覆盖成占位文案。
    private func currentWashingContent(of activity: Activity<WashingMachineAttributes>) -> WashingMachineAttributes.ContentState? {
        if #available(iOS 16.2, *) {
            return activity.content.state
        } else {
            return activity.contentState
        }
    }

    // MARK: - ActivityKit 请求 / 更新 / 结束

    private func requestWashingActivity(attributes: WashingMachineAttributes,
                                        state: WashingMachineAttributes.ContentState) -> Activity<WashingMachineAttributes>? {
        do {
            if #available(iOS 16.2, *) {
                let content = ActivityContent(state: state, staleDate: nil)
                return try Activity<WashingMachineAttributes>.request(
                    attributes: attributes,
                    content: content,
                    pushType: nil
                )
            } else {
                return try Activity<WashingMachineAttributes>.request(
                    attributes: attributes,
                    contentState: state,
                    pushType: nil
                )
            }
        } catch {
            logger.error("请求洗衣机 Live Activity 失败：\(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func requestWiFiActivity(attributes: WiFiStatusAttributes,
                                     state: WiFiStatusAttributes.ContentState) -> Activity<WiFiStatusAttributes>? {
        do {
            if #available(iOS 16.2, *) {
                let content = ActivityContent(state: state, staleDate: nil)
                return try Activity<WiFiStatusAttributes>.request(
                    attributes: attributes,
                    content: content,
                    pushType: nil
                )
            } else {
                return try Activity<WiFiStatusAttributes>.request(
                    attributes: attributes,
                    contentState: state,
                    pushType: nil
                )
            }
        } catch {
            logger.error("请求校园网 Live Activity 失败：\(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    private func updateWashingActivity(_ activity: Activity<WashingMachineAttributes>,
                                       state: WashingMachineAttributes.ContentState) async {
        if #available(iOS 16.2, *) {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        } else {
            await activity.update(using: state)
        }
    }

    private func updateWiFiActivity(_ activity: Activity<WiFiStatusAttributes>,
                                    state: WiFiStatusAttributes.ContentState) async {
        if #available(iOS 16.2, *) {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        } else {
            await activity.update(using: state)
        }
    }

    private func endWashingActivity(_ activity: Activity<WashingMachineAttributes>,
                                    finalState: WashingMachineAttributes.ContentState? = nil,
                                    policy: ActivityUIDismissalPolicy) async {
        let state = finalState ?? WashingMachineAttributes.ContentState(
            isRunning: false,
            programName: lastWashingState?.programName ?? "洗涤中",
            remainingSeconds: 0,
            progress: 1
        )
        if #available(iOS 16.2, *) {
            await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: policy)
        } else {
            await activity.end(using: state, dismissalPolicy: policy)
        }
    }

    private func endWiFiActivity(_ activity: Activity<WiFiStatusAttributes>,
                                 finalState: WiFiStatusAttributes.ContentState? = nil,
                                 policy: ActivityUIDismissalPolicy) async {
        let state = finalState ?? lastWiFiState ?? WiFiStatusAttributes.ContentState(
            isConnected: false,
            signalStrength: 0,
            ipAddress: ""
        )
        if #available(iOS 16.2, *) {
            await activity.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: policy)
        } else {
            await activity.end(using: state, dismissalPolicy: policy)
        }
    }

    // MARK: - 数值清洗

    private func clampedSeconds(_ value: TimeInterval) -> Int {
        guard value.isFinite, value > 0 else { return 0 }
        // 限制在 Int 可安全转换的范围内；正常洗涤时长远小于该上限。
        return Int(min(value, 9_000_000_000_000_000).rounded())
    }

    private func clampedProgress(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}
