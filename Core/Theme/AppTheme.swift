import SwiftUI
import UIKit

/// 全局色彩。主色是清新的绿色，与 Assets 里的 AccentColor 保持一致。
/// 橙色只用于待支付/提醒，红色只用于错误和破坏性操作。
enum AppPalette {
    static let accent = Color(red: 0.12, green: 0.65, blue: 0.42)
    static let accentBlue = Color(red: 0.20, green: 0.56, blue: 0.94)
    static let blue = Color(red: 0.26, green: 0.52, blue: 0.95)
    static let violet = Color(red: 0.54, green: 0.44, blue: 0.92)
    static let amber = Color(red: 0.96, green: 0.67, blue: 0.17)
    static let orange = Color(red: 0.96, green: 0.52, blue: 0.22)
    static let green = accent
    static let red = Color(red: 0.91, green: 0.32, blue: 0.32)
}

/// 全 App 统一的浅蓝灰 → 浅紫灰渐变背景，带两团极淡的光晕与细微颗粒。
/// 最低支持 iOS 16，不依赖 iOS 26 的 Liquid Glass API。
struct AppBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                if colorScheme == .dark {
                    Color(red: 0.055, green: 0.065, blue: 0.08)
                } else {
                    LinearGradient(
                        colors: [
                            Color(red: 0.93, green: 0.96, blue: 1.0),
                            Color(red: 0.95, green: 0.95, blue: 0.99),
                            Color(red: 0.92, green: 0.94, blue: 0.98)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    Circle()
                        .fill(Color(red: 0.44, green: 0.72, blue: 1.0).opacity(0.16))
                        .frame(width: proxy.size.width * 1.15)
                        .blur(radius: 80)
                        .offset(x: -proxy.size.width * 0.36, y: -proxy.size.height * 0.32)

                    Circle()
                        .fill(Color(red: 0.72, green: 0.63, blue: 1.0).opacity(0.14))
                        .frame(width: proxy.size.width * 0.95)
                        .blur(radius: 90)
                        .offset(x: proxy.size.width * 0.42, y: proxy.size.height * 0.28)

                    AppNoiseOverlay()
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

private struct AppNoiseOverlay: View {
    var body: some View {
        Canvas { context, size in
            var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
            for _ in 0..<1600 {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let x = CGFloat((seed >> 33) % 10_000) / 10_000 * size.width
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let y = CGFloat((seed >> 33) % 10_000) / 10_000 * size.height
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                let diameter = CGFloat(0.6 + Double((seed >> 40) % 10) / 10)
                let highlight = (seed & 1) == 0
                let rect = CGRect(x: x, y: y, width: diameter, height: diameter)
                context.fill(
                    Path(ellipseIn: rect),
                    with: .color(highlight ? Color.white.opacity(0.5) : Color.black.opacity(0.035))
                )
            }
        }
        .blendMode(.softLight)
    }
}

// MARK: - 内容卡片

/// 液态玻璃只留给系统悬浮导航层。内容卡片使用纯白 / 深灰实色，避免玻璃叠玻璃显脏。
private struct SolidCardModifier: ViewModifier {
    var cornerRadius: CGFloat
    var padding: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .background {
                shape
                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
            }
            .overlay {
                shape.strokeBorder(
                    Color.primary.opacity(0.06),
                    lineWidth: 1
                )
            }
    }
}

extension View {
    /// 统一内容卡片：浅色模式纯白、深色模式深灰，细描边与轻柔阴影。
    /// `fillOpacity` 仅为兼容旧调用保留，不再参与渲染。
    func glassCard(
        cornerRadius: CGFloat = 24,
        padding: CGFloat = 16,
        fillOpacity: Double = 0.34
    ) -> some View {
        modifier(SolidCardModifier(cornerRadius: cornerRadius, padding: padding))
    }

    /// 让系统 List / Form 也使用全局渐变背景。
    func appFormBackground() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background {
                AppBackground()
            }
    }
}

// MARK: - 图标与容器

/// 彩色圆形图标底：统一的尺寸、白描边与柔和投影。
struct AppIconBadge: View {
    let systemName: String
    var tint: Color = AppPalette.accent
    var size: CGFloat = 46

    var body: some View {
        ZStack {
            Circle()
                .fill(tint)
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .medium))
                .foregroundStyle(Color.white)
        }
        .frame(width: size, height: size)
        .shadow(color: tint.opacity(0.18), radius: 6, x: 0, y: 3)
    }
}

/// 标题旁的状态小圆点：绿色表示已登录/在线，灰色表示未连接。
struct AppStatusDot: View {
    let isActive: Bool
    var size: CGFloat = 8

    var body: some View {
        Circle()
            .fill(isActive ? AppPalette.accent : Color.secondary.opacity(0.45))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

struct AppSectionTitle: View {
    let title: String
    var subtitle: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 按钮样式

/// 主按钮：胶囊形、唯一主色实心填充。
struct CapsuleButtonStyle: ButtonStyle {
    var tint: Color = AppPalette.accent
    var fillsWidth: Bool = false
    var height: CGFloat = 46
    var horizontalPadding: CGFloat = 18
    var font: Font = .subheadline.weight(.semibold)

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(Color.white)
            .padding(.horizontal, horizontalPadding)
            .frame(minHeight: height)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .background {
                Capsule().fill(tint)
            }
            .shadow(
                color: tint.opacity(0.20),
                radius: configuration.isPressed ? 3 : 8,
                x: 0,
                y: configuration.isPressed ? 1 : 4
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

/// 圆形图标按钮：主题色浅底，用于扫码和校园网快捷操作。
struct GlassIconButtonStyle: ButtonStyle {
    var tint: Color = AppPalette.accent
    var size: CGFloat = 44
    var emphasized: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = Circle()
        configuration.label
            .font(.system(size: size * 0.37, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background {
                shape.fill(tint.opacity(emphasized ? 0.18 : 0.09))
            }
            .overlay {
                shape.strokeBorder(
                    tint.opacity(emphasized ? 0.35 : 0.12),
                    lineWidth: 1
                )
            }
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
