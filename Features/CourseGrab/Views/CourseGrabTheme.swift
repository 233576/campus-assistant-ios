import SwiftUI
import UIKit

/// 抢课模块沿用校园助手主题：主色清新绿，内容卡片为纯白/深灰实色。
/// 这里只保留命名空间，避免与主工程的 AppPalette / AppBackground 冲突。
enum CourseGrabTheme {
    static let accent = AppPalette.accent
    static let orange = AppPalette.orange
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let fill = Color(uiColor: .tertiarySystemFill)
    static let hairline = Color.primary.opacity(0.06)
    static let actionGradient = LinearGradient(
        colors: [AppPalette.accent, Color(red: 0.07, green: 0.52, blue: 0.34)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )
}

extension View {
    /// 与主工程 glassCard 同源的实色卡片，保留抢课页面原有卡片边距语义。
    func courseGrabCard(padding: CGFloat = 16, radius: CGFloat = 18) -> some View {
        glassCard(cornerRadius: radius, padding: padding)
    }
}
