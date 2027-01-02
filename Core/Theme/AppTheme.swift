import SwiftUI

/// 全局色彩。主色沿用 Assets 里的 AccentColor（青绿色），其余用于图标底色与状态提示。
enum AppPalette {
    static let accent = Color(red: 0.055, green: 0.529, blue: 0.482)
    static let accentBlue = Color(red: 0.20, green: 0.56, blue: 0.94)
    static let blue = Color(red: 0.26, green: 0.52, blue: 0.95)
    static let violet = Color(red: 0.54, green: 0.44, blue: 0.92)
    static let amber = Color(red: 0.96, green: 0.67, blue: 0.17)
    static let orange = Color(red: 0.96, green: 0.52, blue: 0.22)
    static let green = Color(red: 0.20, green: 0.72, blue: 0.50)
    static let red = Color(red: 0.91, green: 0.32, blue: 0.32)
}

/// 全 App 统一的浅蓝灰 → 浅紫灰渐变背景，带两团极淡的光晕与细微颗粒。
/// 最低支持 iOS 16，不依赖 iOS 26 的 Liquid Glass API。
struct AppBackground: View {
    var body: some View {
        GeometryReader { proxy in
            ZStack {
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

// MARK: - 磨砂玻璃卡片

private struct GlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat
    var padding: CGFloat
    var fillOpacity: Double

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .padding(padding)
            .background {
                ZStack {
                    shape.fill(Material.ultraThinMaterial)
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(fillOpacity),
                                Color.white.opacity(fillOpacity * 0.56)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
                .compositingGroup()
                .shadow(color: Color.black.opacity(0.06), radius: 18, x: 0, y: 8)
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.92),
                            Color.white.opacity(0.28),
                            Color.white.opacity(0.55)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
    }
}

extension View {
    /// 统一卡片：超薄材质 + 半透明白色渐变 + 极细高光描边 + 柔和阴影。
    func glassCard(
        cornerRadius: CGFloat = 24,
        padding: CGFloat = 16,
        fillOpacity: Double = 0.34
    ) -> some View {
        modifier(GlassCardModifier(cornerRadius: cornerRadius, padding: padding, fillOpacity: fillOpacity))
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
                .fill(
                    LinearGradient(
                        colors: [tint, tint.opacity(0.66)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Circle()
                .strokeBorder(Color.white.opacity(0.55), lineWidth: 1)
            Image(systemName: systemName)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(Color.white)
        }
        .frame(width: size, height: size)
        .shadow(color: tint.opacity(0.26), radius: 8, x: 0, y: 4)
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

/// 主按钮：胶囊形、主题色渐变、细高光与彩色投影。
struct CapsuleButtonStyle: ButtonStyle {
    var tint: Color = AppPalette.accent
    var fillsWidth: Bool = false
    var height: CGFloat = 46
    var horizontalPadding: CGFloat = 18

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, horizontalPadding)
            .frame(minHeight: height)
            .frame(maxWidth: fillsWidth ? .infinity : nil)
            .background {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint, tint.opacity(0.76)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(0.4), lineWidth: 1)
            }
            .shadow(
                color: tint.opacity(0.28),
                radius: configuration.isPressed ? 4 : 12,
                x: 0,
                y: configuration.isPressed ? 2 : 6
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.88 : 1)
            .animation(.easeOut(duration: 0.16), value: configuration.isPressed)
    }
}

/// 圆形图标按钮：磨砂玻璃底，用于退出、扫码和校园网快捷操作。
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
                ZStack {
                    shape.fill(Material.ultraThinMaterial)
                    shape.fill(tint.opacity(emphasized ? 0.2 : 0.08))
                }
            }
            .overlay {
                shape.strokeBorder(
                    emphasized ? tint.opacity(0.45) : Color.white.opacity(0.75),
                    lineWidth: 1
                )
            }
            .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 3)
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
