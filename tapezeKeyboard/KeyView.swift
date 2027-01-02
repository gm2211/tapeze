import SwiftUI

// MARK: - Key label font

/// The typefaces offered for key labels. The four system designs carry every
/// weight; the others are fonts every iPhone ships with, picked by face name
/// for the weight nearest the one asked for.
enum KeyTypeface: String, CaseIterable, Identifiable {
    case rounded, standard, serif, mono, avenir, futura, typewriter, chalkboard

    var id: String { rawValue }

    var name: String {
        switch self {
        case .rounded: return "Rounded"
        case .standard: return "Classic"
        case .serif: return "Serif"
        case .mono: return "Mono"
        case .avenir: return "Avenir"
        case .futura: return "Futura"
        case .typewriter: return "Typewriter"
        case .chalkboard: return "Chalk"
        }
    }

    fileprivate var systemDesign: Font.Design? {
        switch self {
        case .rounded: return .rounded
        case .standard: return .default
        case .serif: return .serif
        case .mono: return .monospaced
        default: return nil
        }
    }

    /// Faces of a bundled family, lightest first, each with the weight index
    /// (into `KeyLabelFont.weights`) it stands for.
    fileprivate var faces: [(index: Int, name: String)] {
        switch self {
        case .avenir:
            return [(0, "AvenirNext-UltraLight"), (3, "AvenirNext-Regular"), (4, "AvenirNext-Medium"),
                    (5, "AvenirNext-DemiBold"), (6, "AvenirNext-Bold"), (7, "AvenirNext-Heavy")]
        case .futura:
            return [(4, "Futura-Medium"), (6, "Futura-Bold")]
        case .typewriter:
            return [(2, "AmericanTypewriter-Light"), (3, "AmericanTypewriter"),
                    (5, "AmericanTypewriter-Semibold"), (6, "AmericanTypewriter-Bold")]
        case .chalkboard:
            return [(2, "ChalkboardSE-Light"), (3, "ChalkboardSE-Regular"), (6, "ChalkboardSE-Bold")]
        default:
            return []
        }
    }
}

/// How key labels are drawn: a typeface, a weight shift applied to every
/// label (taps stay heavier than swipes), and a size scale.
struct KeyLabelFont: Equatable {
    static let weights: [Font.Weight] = [.ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black]
    /// The weight choices offered for the tap labels, which are bold by default.
    struct WeightChoice: Identifiable {
        let name: String
        let shift: Int
        var id: Int { shift }
    }
    static let weightChoices: [WeightChoice] = [
        .init(name: "Light", shift: -4), .init(name: "Regular", shift: -3), .init(name: "Medium", shift: -2),
        .init(name: "Semi", shift: -1), .init(name: "Bold", shift: 0), .init(name: "Heavy", shift: 1)
    ]
    static let scaleRange: ClosedRange<Double> = 0.8...1.25
    static let standard = KeyLabelFont()

    var typeface: KeyTypeface = .rounded
    var weightShift: Int = 0
    var scale: CGFloat = 1

    func font(size: CGFloat, weight: Font.Weight, scales: Bool = true) -> Font {
        let base = Self.weights.firstIndex(of: weight) ?? 4
        // Never thinner than light, so swipe labels stay readable.
        let index = min(max(base + weightShift, 2), Self.weights.count - 1)
        let pointSize = scales ? size * scale : size
        if let design = typeface.systemDesign {
            return .system(size: pointSize, weight: Self.weights[index], design: design)
        }
        let face = typeface.faces.min { abs($0.index - index) < abs($1.index - index) }
        guard let face else { return .system(size: pointSize, weight: Self.weights[index], design: .rounded) }
        return .custom(face.name, fixedSize: pointSize)
    }
}

private struct KeyLabelFontKey: EnvironmentKey {
    static let defaultValue = KeyLabelFont.standard
}

extension EnvironmentValues {
    var keyLabelFont: KeyLabelFont {
        get { self[KeyLabelFontKey.self] }
        set { self[KeyLabelFontKey.self] = newValue }
    }
}

private struct KeyLabelFontModifier: ViewModifier {
    @Environment(\.keyLabelFont) private var keyLabelFont
    let size: CGFloat
    let weight: Font.Weight
    let scales: Bool

    func body(content: Content) -> some View {
        content.font(keyLabelFont.font(size: size, weight: weight, scales: scales))
    }
}

extension View {
    /// Sets a key label's font from the user's typeface, weight and size.
    func keyFont(size: CGFloat, weight: Font.Weight, scales: Bool = true) -> some View {
        modifier(KeyLabelFontModifier(size: size, weight: weight, scales: scales))
    }
}

// MARK: - Theme

struct KeyboardTheme: Identifiable {
    let id: String
    let name: String
    let keyboardBackground: Color
    let emptyColumnBackground: Color
    let keyBackground: Color
    let commandBackground: Color
    let spaceBackground: Color
    let tapColor: Color
    let swipeColor: Color
    let specialTextColor: Color
    let keyBorder: Color
    let activeKeyBackground: Color
    let keyGradientTop: Color?
    let keyGradientBottom: Color?
    let commandGradientTop: Color?
    let commandGradientBottom: Color?
    let spaceGradientTop: Color?
    let spaceGradientBottom: Color?
    let keyBorderWidth: CGFloat
    let innerHighlight: Color
    let keyShadowColor: Color
    let keyShadowRadius: CGFloat
    let keyShadowYOffset: CGFloat
    let labelShadowColor: Color
    let labelShadowRadius: CGFloat
    let labelShadowYOffset: CGFloat
    let textureOpacity: CGFloat

    init(
        id: String,
        name: String,
        keyboardBackground: Color,
        emptyColumnBackground: Color,
        keyBackground: Color,
        commandBackground: Color,
        spaceBackground: Color,
        tapColor: Color,
        swipeColor: Color,
        specialTextColor: Color,
        keyBorder: Color,
        activeKeyBackground: Color,
        keyGradientTop: Color? = nil,
        keyGradientBottom: Color? = nil,
        commandGradientTop: Color? = nil,
        commandGradientBottom: Color? = nil,
        spaceGradientTop: Color? = nil,
        spaceGradientBottom: Color? = nil,
        keyBorderWidth: CGFloat = 0.5,
        innerHighlight: Color = .clear,
        keyShadowColor: Color = .clear,
        keyShadowRadius: CGFloat = 0,
        keyShadowYOffset: CGFloat = 0,
        labelShadowColor: Color = .clear,
        labelShadowRadius: CGFloat = 0,
        labelShadowYOffset: CGFloat = 0,
        textureOpacity: CGFloat = 0
    ) {
        self.id = id
        self.name = name
        self.keyboardBackground = keyboardBackground
        self.emptyColumnBackground = emptyColumnBackground
        self.keyBackground = keyBackground
        self.commandBackground = commandBackground
        self.spaceBackground = spaceBackground
        self.tapColor = tapColor
        self.swipeColor = swipeColor
        self.specialTextColor = specialTextColor
        self.keyBorder = keyBorder
        self.activeKeyBackground = activeKeyBackground
        self.keyGradientTop = keyGradientTop
        self.keyGradientBottom = keyGradientBottom
        self.commandGradientTop = commandGradientTop
        self.commandGradientBottom = commandGradientBottom
        self.spaceGradientTop = spaceGradientTop
        self.spaceGradientBottom = spaceGradientBottom
        self.keyBorderWidth = keyBorderWidth
        self.innerHighlight = innerHighlight
        self.keyShadowColor = keyShadowColor
        self.keyShadowRadius = keyShadowRadius
        self.keyShadowYOffset = keyShadowYOffset
        self.labelShadowColor = labelShadowColor
        self.labelShadowRadius = labelShadowRadius
        self.labelShadowYOffset = labelShadowYOffset
        self.textureOpacity = textureOpacity
    }

    static let tapeze = KeyboardTheme(
        id: "tapeze",
        name: "Tapeze",
        keyboardBackground: Color(red: 0.54, green: 0.59, blue: 0.60),
        emptyColumnBackground: Color(red: 0.47, green: 0.52, blue: 0.53),
        keyBackground: Color(red: 0.15, green: 0.21, blue: 0.27),
        commandBackground: Color(red: 0.16, green: 0.25, blue: 0.30),
        spaceBackground: Color(red: 0.74, green: 0.77, blue: 0.77),
        tapColor: Color(red: 0.50, green: 0.91, blue: 0.87),
        swipeColor: Color(red: 0.72, green: 0.80, blue: 0.88),
        specialTextColor: Color(red: 0.86, green: 0.95, blue: 0.96),
        keyBorder: Color(red: 0.11, green: 0.13, blue: 0.14),
        activeKeyBackground: Color(red: 0.15, green: 0.35, blue: 0.40),
        keyGradientTop: Color(red: 0.21, green: 0.30, blue: 0.37),
        keyGradientBottom: Color(red: 0.10, green: 0.15, blue: 0.20),
        commandGradientTop: Color(red: 0.30, green: 0.45, blue: 0.50),
        commandGradientBottom: Color(red: 0.16, green: 0.24, blue: 0.30),
        spaceGradientTop: Color(red: 0.27, green: 0.34, blue: 0.41),
        spaceGradientBottom: Color(red: 0.14, green: 0.19, blue: 0.25),
        keyBorderWidth: 1,
        innerHighlight: Color.white.opacity(0.11),
        keyShadowColor: Color.black.opacity(0.32),
        keyShadowRadius: 2.2,
        keyShadowYOffset: 1.4,
        labelShadowColor: Color.black.opacity(0.52),
        labelShadowRadius: 1.4,
        labelShadowYOffset: 2.1,
        textureOpacity: 0.04
    )

    static let ember = KeyboardTheme(
        id: "monokai",
        name: "Ember",
        keyboardBackground: Color(red: 0.20, green: 0.20, blue: 0.18),
        emptyColumnBackground: Color(red: 0.24, green: 0.24, blue: 0.21),
        keyBackground: Color(red: 0.13, green: 0.14, blue: 0.12),
        commandBackground: Color(red: 0.18, green: 0.19, blue: 0.16),
        spaceBackground: Color(red: 0.22, green: 0.23, blue: 0.20),
        tapColor: Color(red: 0.96, green: 0.72, blue: 0.38),
        swipeColor: Color(red: 0.79, green: 0.78, blue: 0.70),
        specialTextColor: Color(red: 0.72, green: 0.84, blue: 0.56),
        keyBorder: Color(red: 0.08, green: 0.08, blue: 0.07),
        activeKeyBackground: Color(red: 0.31, green: 0.29, blue: 0.18),
        keyGradientTop: Color(red: 0.19, green: 0.20, blue: 0.17),
        keyGradientBottom: Color(red: 0.11, green: 0.11, blue: 0.10),
        commandGradientTop: Color(red: 0.24, green: 0.25, blue: 0.21),
        commandGradientBottom: Color(red: 0.15, green: 0.16, blue: 0.14),
        spaceGradientTop: Color(red: 0.27, green: 0.28, blue: 0.24),
        spaceGradientBottom: Color(red: 0.17, green: 0.18, blue: 0.16),
        keyBorderWidth: 1,
        innerHighlight: Color.white.opacity(0.08),
        keyShadowColor: Color.black.opacity(0.38),
        keyShadowRadius: 2,
        keyShadowYOffset: 1.5,
        labelShadowColor: Color.black.opacity(0.58),
        labelShadowRadius: 1.3,
        labelShadowYOffset: 1.8,
        textureOpacity: 0.025
    )

    static let graphite = KeyboardTheme(
        id: "darcula",
        name: "Graphite",
        keyboardBackground: Color(red: 0.24, green: 0.25, blue: 0.25),
        emptyColumnBackground: Color(red: 0.28, green: 0.29, blue: 0.29),
        keyBackground: Color(red: 0.16, green: 0.16, blue: 0.16),
        commandBackground: Color(red: 0.20, green: 0.21, blue: 0.21),
        spaceBackground: Color(red: 0.19, green: 0.20, blue: 0.21),
        tapColor: Color(red: 1.00, green: 0.78, blue: 0.43),
        swipeColor: Color(red: 0.67, green: 0.72, blue: 0.77),
        specialTextColor: Color(red: 0.80, green: 0.47, blue: 0.27),
        keyBorder: Color(red: 0.09, green: 0.09, blue: 0.09),
        activeKeyBackground: Color(red: 0.33, green: 0.27, blue: 0.18),
        keyGradientTop: Color(red: 0.22, green: 0.22, blue: 0.22),
        keyGradientBottom: Color(red: 0.13, green: 0.13, blue: 0.13),
        commandGradientTop: Color(red: 0.26, green: 0.27, blue: 0.27),
        commandGradientBottom: Color(red: 0.17, green: 0.18, blue: 0.18),
        spaceGradientTop: Color(red: 0.24, green: 0.25, blue: 0.26),
        spaceGradientBottom: Color(red: 0.15, green: 0.16, blue: 0.17),
        keyBorderWidth: 1,
        innerHighlight: Color.white.opacity(0.09),
        keyShadowColor: Color.black.opacity(0.40),
        keyShadowRadius: 2.1,
        keyShadowYOffset: 1.5,
        labelShadowColor: Color.black.opacity(0.62),
        labelShadowRadius: 1.4,
        labelShadowYOffset: 1.9,
        textureOpacity: 0.02
    )

    static let all: [KeyboardTheme] = [.tapeze, .ember, .graphite]

    static func theme(for id: String) -> KeyboardTheme {
        all.first(where: { $0.id == id }) ?? .tapeze
    }
}

enum KeySurfaceRole {
    case character
    case command
    case space
}

enum CommandVisualSide {
    case left
    case right
}

enum KeyCorner: Hashable {
    case topLeft
    case topRight
    case bottomRight
    case bottomLeft
}

private struct DiamondControlSurface: View {
    let isActive: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat

    var body: some View {
        let shape = DiamondKeyShape(cornerRadius: cornerRadius)
        let base = isActive ? theme.activeKeyBackground : theme.commandBackground
        let top = isActive ? theme.activeKeyBackground : (theme.commandGradientTop ?? base)
        let bottom = isActive ? theme.activeKeyBackground : (theme.commandGradientBottom ?? base)

        shape
            .fill(
                LinearGradient(
                    colors: [top, base, bottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .shadow(color: theme.keyShadowColor, radius: theme.keyShadowRadius + 0.5, x: 0, y: theme.keyShadowYOffset + 0.8)
            .overlay(
                shape
                    .strokeBorder(theme.innerHighlight, lineWidth: 1)
                    .blendMode(.screen)
                    .padding(theme.keyBorderWidth)
            )
            .overlay(
                shape
                    .strokeBorder(theme.keyBorder, lineWidth: theme.keyBorderWidth)
            )
            .overlay {
                if theme.textureOpacity > 0 {
                    KeycapTexture(opacity: theme.textureOpacity)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
    }
}

private struct FloatingControlSurface: View {
    let isActive: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat

    var body: some View {
        let shape = OctagonalKeyShape(cornerRadius: cornerRadius)
        let base = isActive ? theme.activeKeyBackground : theme.commandBackground
        let top = isActive ? theme.activeKeyBackground : (theme.commandGradientTop ?? base)
        let bottom = isActive ? theme.activeKeyBackground : (theme.commandGradientBottom ?? base)

        shape
            .fill(
                LinearGradient(
                    colors: [top, base, bottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .shadow(color: theme.keyShadowColor, radius: theme.keyShadowRadius + 0.4, x: 0, y: theme.keyShadowYOffset + 0.8)
            .overlay(
                shape
                    .strokeBorder(theme.innerHighlight, lineWidth: 1)
                    .blendMode(.screen)
            )
            .overlay(
                shape
                    .strokeBorder(theme.keyBorder.opacity(0.55), lineWidth: 0.8)
            )
    }
}

struct LatticeFillerDiamondView: View {
    let role: KeySurfaceRole
    let theme: KeyboardTheme
    let cornerRadius: CGFloat

    var body: some View {
        let shape = DiamondKeyShape(cornerRadius: cornerRadius)
        let base = baseColor
        let top = gradientTop ?? base
        let bottom = gradientBottom ?? base

        shape
            .fill(
                LinearGradient(
                    colors: [top, base, bottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(
                shape
                    .strokeBorder(theme.innerHighlight, lineWidth: max(theme.keyBorderWidth, 1))
                    .blendMode(.screen)
                    .padding(theme.keyBorderWidth)
            )
            .overlay(
                shape
                    .strokeBorder(theme.keyBorder, lineWidth: theme.keyBorderWidth)
            )
            .overlay {
                if theme.textureOpacity > 0 {
                    KeycapTexture(opacity: theme.textureOpacity)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
    }

    private var baseColor: Color {
        switch role {
        case .character:
            return theme.keyBackground
        case .command:
            return theme.commandBackground
        case .space:
            return theme.spaceBackground
        }
    }

    private var gradientTop: Color? {
        switch role {
        case .character:
            return theme.keyGradientTop
        case .command:
            return theme.commandGradientTop
        case .space:
            return theme.spaceGradientTop
        }
    }

    private var gradientBottom: Color? {
        switch role {
        case .character:
            return theme.keyGradientBottom
        case .command:
            return theme.commandGradientBottom
        case .space:
            return theme.spaceGradientBottom
        }
    }
}

struct KeySurface: View {
    let role: KeySurfaceRole
    let isActive: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat
    let cutCorners: Set<KeyCorner>

    init(
        role: KeySurfaceRole,
        isActive: Bool,
        theme: KeyboardTheme,
        cornerRadius: CGFloat,
        cutCorners: Set<KeyCorner> = []
    ) {
        self.role = role
        self.isActive = isActive
        self.theme = theme
        self.cornerRadius = cornerRadius
        self.cutCorners = cutCorners
    }

    var body: some View {
        let shape = SelectiveCornerKeyShape(cornerRadius: cornerRadius, cutCorners: cutCorners)

        shape
            .fill(fillStyle)
            .shadow(color: theme.keyShadowColor, radius: theme.keyShadowRadius, x: 0, y: theme.keyShadowYOffset)
            .overlay(
                shape
                    .strokeBorder(theme.innerHighlight, lineWidth: max(theme.keyBorderWidth, 1))
                    .blendMode(.screen)
                    .padding(theme.keyBorderWidth)
            )
            .overlay(
                shape
                    .strokeBorder(theme.keyBorder, lineWidth: theme.keyBorderWidth)
            )
            .overlay {
                if theme.textureOpacity > 0 {
                    KeycapTexture(opacity: theme.textureOpacity)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
    }

    private var fillStyle: LinearGradient {
        let base = isActive ? theme.activeKeyBackground : baseColor
        let top = isActive ? theme.activeKeyBackground : (gradientTop ?? base)
        let bottom = isActive ? theme.activeKeyBackground : (gradientBottom ?? base)

        return LinearGradient(
            colors: [top, base, bottom],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var baseColor: Color {
        switch role {
        case .character:
            return theme.keyBackground
        case .command:
            return theme.commandBackground
        case .space:
            return theme.spaceBackground
        }
    }

    private var gradientTop: Color? {
        switch role {
        case .character:
            return theme.keyGradientTop
        case .command:
            return theme.commandGradientTop
        case .space:
            return theme.spaceGradientTop
        }
    }

    private var gradientBottom: Color? {
        switch role {
        case .character:
            return theme.keyGradientBottom
        case .command:
            return theme.commandGradientBottom
        case .space:
            return theme.spaceGradientBottom
        }
    }
}

struct SelectiveCornerKeyShape: InsettableShape {
    var cornerRadius: CGFloat
    var cutCorners: Set<KeyCorner>
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> SelectiveCornerKeyShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let cut = min(min(r.width, r.height) * 0.30, min(r.width, r.height) * 0.5)
        var points: [CGPoint] = []

        if cutCorners.contains(.topLeft) {
            points.append(CGPoint(x: r.minX + cut, y: r.minY))
        } else {
            points.append(CGPoint(x: r.minX, y: r.minY))
        }

        if cutCorners.contains(.topRight) {
            points.append(CGPoint(x: r.maxX - cut, y: r.minY))
            points.append(CGPoint(x: r.maxX, y: r.minY + cut))
        } else {
            points.append(CGPoint(x: r.maxX, y: r.minY))
        }

        if cutCorners.contains(.bottomRight) {
            points.append(CGPoint(x: r.maxX, y: r.maxY - cut))
            points.append(CGPoint(x: r.maxX - cut, y: r.maxY))
        } else {
            points.append(CGPoint(x: r.maxX, y: r.maxY))
        }

        if cutCorners.contains(.bottomLeft) {
            points.append(CGPoint(x: r.minX + cut, y: r.maxY))
            points.append(CGPoint(x: r.minX, y: r.maxY - cut))
        } else {
            points.append(CGPoint(x: r.minX, y: r.maxY))
        }

        if cutCorners.contains(.topLeft) {
            points.append(CGPoint(x: r.minX, y: r.minY + cut))
        }

        let radius = min(max(cornerRadius, 0), min(r.width, r.height) * 0.10)
        guard radius > 0 else {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }

        var path = Path()
        for index in points.indices {
            let current = points[index]
            let previous = points[(index + points.count - 1) % points.count]
            let next = points[(index + 1) % points.count]
            let start = point(from: current, toward: previous, distance: radius)
            let end = point(from: current, toward: next, distance: radius)

            if index == points.startIndex {
                path.move(to: start)
            } else {
                path.addLine(to: start)
            }
            path.addQuadCurve(to: end, control: current)
        }
        path.closeSubpath()
        return path
    }

    private func point(from origin: CGPoint, toward target: CGPoint, distance: CGFloat) -> CGPoint {
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let length = max(sqrt(dx * dx + dy * dy), 0.001)
        let scale = min(distance / length, 0.45)
        return CGPoint(x: origin.x + dx * scale, y: origin.y + dy * scale)
    }
}

struct DiamondKeyShape: InsettableShape {
    var cornerRadius: CGFloat
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> DiamondKeyShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let points = [
            CGPoint(x: r.midX, y: r.minY),
            CGPoint(x: r.maxX, y: r.midY),
            CGPoint(x: r.midX, y: r.maxY),
            CGPoint(x: r.minX, y: r.midY)
        ]
        let radius = min(max(cornerRadius, 0), min(r.width, r.height) * 0.09)
        guard radius > 0 else {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }

        var path = Path()
        for index in points.indices {
            let current = points[index]
            let previous = points[(index + points.count - 1) % points.count]
            let next = points[(index + 1) % points.count]
            let start = point(from: current, toward: previous, distance: radius)
            let end = point(from: current, toward: next, distance: radius)

            if index == points.startIndex {
                path.move(to: start)
            } else {
                path.addLine(to: start)
            }
            path.addQuadCurve(to: end, control: current)
        }
        path.closeSubpath()
        return path
    }

    private func point(from origin: CGPoint, toward target: CGPoint, distance: CGFloat) -> CGPoint {
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let length = max(sqrt(dx * dx + dy * dy), 0.001)
        let scale = min(distance / length, 0.45)
        return CGPoint(x: origin.x + dx * scale, y: origin.y + dy * scale)
    }
}

struct OctagonalKeyShape: InsettableShape {
    var cornerRadius: CGFloat
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> OctagonalKeyShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let insetRect = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let w = insetRect.width
        let h = insetRect.height
        let sideCut = min(min(w, h) * 0.30, min(w, h) * 0.5)
        let points = [
            CGPoint(x: insetRect.minX + sideCut, y: insetRect.minY),
            CGPoint(x: insetRect.maxX - sideCut, y: insetRect.minY),
            CGPoint(x: insetRect.maxX, y: insetRect.minY + sideCut),
            CGPoint(x: insetRect.maxX, y: insetRect.maxY - sideCut),
            CGPoint(x: insetRect.maxX - sideCut, y: insetRect.maxY),
            CGPoint(x: insetRect.minX + sideCut, y: insetRect.maxY),
            CGPoint(x: insetRect.minX, y: insetRect.maxY - sideCut),
            CGPoint(x: insetRect.minX, y: insetRect.minY + sideCut)
        ]
        let maxRadius = min(w, h) * 0.10
        let radius = min(max(cornerRadius, 0), maxRadius)

        guard radius > 0 else {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }

        var path = Path()
        for index in points.indices {
            let current = points[index]
            let previous = points[(index + points.count - 1) % points.count]
            let next = points[(index + 1) % points.count]
            let start = point(from: current, toward: previous, distance: radius)
            let end = point(from: current, toward: next, distance: radius)

            if index == points.startIndex {
                path.move(to: start)
            } else {
                path.addLine(to: start)
            }
            path.addQuadCurve(to: end, control: current)
        }
        path.closeSubpath()
        return path
    }

    private func point(from origin: CGPoint, toward target: CGPoint, distance: CGFloat) -> CGPoint {
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let length = max(sqrt(dx * dx + dy * dy), 0.001)
        let scale = min(distance / length, 0.45)
        return CGPoint(x: origin.x + dx * scale, y: origin.y + dy * scale)
    }
}

private struct KeycapTexture: View {
    let opacity: CGFloat

    var body: some View {
        Canvas { context, size in
            for index in 0..<90 {
                let xSeed = CGFloat((index * 37) % 101) / 100
                let ySeed = CGFloat((index * 53) % 101) / 100
                let diameter = CGFloat((index % 3) + 1) * 0.45
                let rect = CGRect(
                    x: xSeed * size.width,
                    y: ySeed * size.height,
                    width: diameter,
                    height: diameter
                )
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)))
            }
        }
    }
}

extension View {
    func labelDepth(for theme: KeyboardTheme) -> some View {
        self
            .shadow(
                color: theme.id == KeyboardTheme.tapeze.id ? Color.white.opacity(0.18) : .clear,
                radius: 0.35,
                x: -0.35,
                y: -0.45
            )
            .shadow(
                color: theme.labelShadowColor,
                radius: theme.labelShadowRadius,
                x: 0,
                y: theme.labelShadowYOffset
            )
            .shadow(
                color: theme.id == KeyboardTheme.tapeze.id ? Color.black.opacity(0.24) : .clear,
                radius: 0.45,
                x: 0,
                y: 0.8
            )
    }

    func commandLabelDepth(for theme: KeyboardTheme) -> some View {
        self
            .shadow(
                color: theme.id == KeyboardTheme.tapeze.id ? Color.white.opacity(0.22) : .clear,
                radius: 0.25,
                x: -0.25,
                y: -0.35
            )
            .shadow(
                color: theme.id == KeyboardTheme.tapeze.id ? Color.black.opacity(0.24) : theme.labelShadowColor,
                radius: theme.id == KeyboardTheme.tapeze.id ? 1.0 : theme.labelShadowRadius,
                x: 0,
                y: theme.id == KeyboardTheme.tapeze.id ? 1.0 : theme.labelShadowYOffset
            )
    }
}

// MARK: - Main Character Key View

struct CharacterKeyView: View {
    let config: KeyConfig
    let letterSwipeLabels: [SwipeDirection: String]?
    let isActive: Bool
    let showCenter: Bool
    let showSwipes: Bool
    let showSymbolOverlay: Bool
    let isShifted: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat
    let cutCorners: Set<KeyCorner>
    var labelHorizontalShift: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack {
                KeySurface(role: .character, isActive: isActive, theme: theme, cornerRadius: cornerRadius, cutCorners: cutCorners)

                ZStack {
                    if showCenter {
                        Text(displayText(config.tap))
                            .keyFont(size: centerFontSize(geo), weight: .bold)
                            .foregroundColor(theme.tapColor)
                            .labelDepth(for: theme)
                            .offset(x: labelHorizontalShift)
                    }

                    if showSymbolOverlay {
                        ForEach(symbolOverlayDirections, id: \.self) { dir in
                            if let char = displayedSymbolOverlayLabels[dir] {
                                Text(char)
                                    .keyFont(size: symbolOverlayFontSize(geo), weight: .medium)
                                    .foregroundColor(theme.swipeColor.opacity(0.62))
                                    .labelDepth(for: theme)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.65)
                                    .frame(
                                        width: symbolOverlayLabelSize(geo),
                                        height: symbolOverlayLabelSize(geo)
                                    )
                                    .position(symbolOverlayPositionForDirection(dir, in: geo.size))
                            }
                        }
                    }

                    if showSwipes {
                        ForEach(swipeLabelDirections, id: \.self) { dir in
                            if let char = displayedSwipeLabels[dir] {
                                Text(displayText(char))
                                    .keyFont(size: swipeFontSize(geo), weight: .medium)
                                    .foregroundColor(theme.swipeColor)
                                    .labelDepth(for: theme)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(
                                        width: swipeLabelSize(geo),
                                        height: swipeLabelSize(geo)
                                    )
                                    .position(positionForDirection(dir, in: geo.size))
                            }
                        }
                    }
                }
            }
        }
    }

    private var displayedSwipeLabels: [SwipeDirection: String] {
        letterSwipeLabels ?? config.swipes
    }

    private var displayedSymbolOverlayLabels: [SwipeDirection: String] {
        guard let letterSwipeLabels else { return config.swipes }
        return config.swipes.filter { direction, symbol in
            letterSwipeLabels[direction] != symbol
        }
    }

    private var swipeLabelDirections: [SwipeDirection] {
        SwipeDirection.allCases.filter { displayedSwipeLabels[$0] != nil }
    }

    private var symbolOverlayDirections: [SwipeDirection] {
        SwipeDirection.allCases.filter { displayedSymbolOverlayLabels[$0] != nil }
    }

    private func displayText(_ text: String) -> String {
        if isShifted && text.count == 1 && text.first?.isLetter == true {
            return text.uppercased()
        }
        return text
    }

    private func centerFontSize(_ geo: GeometryProxy) -> CGFloat {
        min(geo.size.width, geo.size.height) * 0.40
    }

    private func swipeFontSize(_ geo: GeometryProxy) -> CGFloat {
        // 0.20 drew the secondary letters at half the primary's size, loud
        // enough to compete with it. MessagEase keeps them near 0.17.
        min(geo.size.width, geo.size.height) * 0.17
    }

    private func symbolOverlayFontSize(_ geo: GeometryProxy) -> CGFloat {
        min(geo.size.width, geo.size.height) * 0.15
    }

    private func swipeLabelSize(_ geo: GeometryProxy) -> CGFloat {
        min(geo.size.width, geo.size.height) * 0.22
    }

    private func symbolOverlayLabelSize(_ geo: GeometryProxy) -> CGFloat {
        min(geo.size.width, geo.size.height) * 0.24
    }

    private func positionForDirection(_ dir: SwipeDirection, in size: CGSize) -> CGPoint {
        Self.labelPosition(for: dir, in: size)
    }

    private func symbolOverlayPositionForDirection(_ dir: SwipeDirection, in size: CGSize) -> CGPoint {
        Self.labelPosition(for: dir, in: size)
    }

    /// Satellite labels sit out by the key's edges, the way MessagEase draws
    /// them, so they frame the primary letter instead of crowding it. At the
    /// old 0.22 offset the ring around "o" touched the glyph itself.
    /// Edge labels go further out than corner ones: the corners of inner keys
    /// are cut away for the command diamonds, and a corner label at the same
    /// offset would sit on that cut.
    static func labelPosition(for dir: SwipeDirection, in size: CGSize) -> CGPoint {
        let edgeOffset: CGFloat = 0.34
        let cornerOffset: CGFloat = 0.28
        let isCorner = dir.colOffset != 0 && dir.rowOffset != 0
        let offset = isCorner ? cornerOffset : edgeOffset

        return CGPoint(
            x: (0.5 + CGFloat(dir.colOffset) * offset) * size.width,
            y: (0.5 + CGFloat(dir.rowOffset) * offset) * size.height
        )
    }
}

// MARK: - Command Key View

struct DiamondCommandKeyView: View {
    let config: KeyConfig
    let isActive: Bool
    let isShifted: Bool
    let isCapsLocked: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat

    init(
        config: KeyConfig,
        isActive: Bool,
        isShifted: Bool = false,
        isCapsLocked: Bool = false,
        theme: KeyboardTheme,
        cornerRadius: CGFloat
    ) {
        self.config = config
        self.isActive = isActive
        self.isShifted = isShifted
        self.isCapsLocked = isCapsLocked
        self.theme = theme
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                DiamondControlSurface(isActive: isActive, theme: theme, cornerRadius: cornerRadius)
                commandContent(size: geo.size)
            }
        }
    }

    @ViewBuilder
    private func commandContent(size: CGSize) -> some View {
        switch config.specialAction {
        case .globe:
            Image(systemName: "globe")
                .font(.system(size: size.height * 0.34))
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)

        case .enter:
            Image(systemName: "return.left")
                .font(.system(size: size.height * 0.34))
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)

        case .dictation:
            DictationMicBadge(size: size, scale: 0.62, isActive: isActive, theme: theme)

        case .tab, .clipboard, .backspace:
            // Diamonds the layout editor assigned one of these actions.
            Image(systemName: config.specialAction == .tab ? "arrow.right.to.line"
                  : config.specialAction == .clipboard ? "doc.on.clipboard" : "delete.left")
                .font(.system(size: size.height * 0.30))
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)

        case .shift:
            Image(systemName: isCapsLocked ? "capslock.fill" : (isShifted ? "shift.fill" : "shift"))
                .font(.system(size: size.height * 0.34))
                .foregroundColor(theme.tapColor)
                .commandLabelDepth(for: theme)

        case .toggleLayer:
            Text(config.displayLabel ?? "")
                .keyFont(size: size.height * 0.28, weight: .medium)
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)
                .minimumScaleFactor(0.65)
                .lineLimit(1)

        case nil:
            // A diamond the layout editor set to type a character.
            Text(config.tap)
                .keyFont(size: size.height * 0.34, weight: .semibold)
                .foregroundColor(theme.tapColor)
                .commandLabelDepth(for: theme)
                .minimumScaleFactor(0.5)
                .lineLimit(1)

        default:
            Text(config.displayLabel ?? config.tap)
                .keyFont(size: size.height * 0.26, weight: .medium)
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)
        }
    }
}

/// The mic key's face: a thin mic, sized like the other diamond icons.
private struct DictationMicBadge: View {
    let size: CGSize
    /// Kept for call sites; the icon follows the same 0.34 ratio as globe/shift.
    let scale: CGFloat
    let isActive: Bool
    let theme: KeyboardTheme

    var body: some View {
        Image(systemName: "mic")
            .font(.system(size: size.height * (scale > 0.7 ? 0.4 : 0.34), weight: .regular))
            .foregroundColor(theme.specialTextColor)
            .commandLabelDepth(for: theme)
    }
}

struct DeleteColumnKeyView: View {
    let isActive: Bool
    let side: CommandVisualSide
    let theme: KeyboardTheme
    let cornerRadius: CGFloat

    var body: some View {
        let shape = DeleteColumnFangShape(side: side, cornerRadius: cornerRadius)
        let base = isActive ? theme.activeKeyBackground : theme.commandBackground
        let top = isActive ? theme.activeKeyBackground : (theme.commandGradientTop ?? base)
        let bottom = isActive ? theme.activeKeyBackground : (theme.commandGradientBottom ?? base)

        shape
            .fill(
                LinearGradient(
                    colors: [top, base, bottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .shadow(color: theme.keyShadowColor, radius: theme.keyShadowRadius + 0.4, x: 0, y: theme.keyShadowYOffset + 0.4)
            .overlay(
                shape
                    .strokeBorder(theme.innerHighlight, lineWidth: max(theme.keyBorderWidth, 1))
                    .blendMode(.screen)
                    .padding(theme.keyBorderWidth)
            )
            .overlay(
                shape
                    .strokeBorder(theme.keyBorder, lineWidth: theme.keyBorderWidth)
            )
            .overlay {
                if theme.textureOpacity > 0 {
                    KeycapTexture(opacity: theme.textureOpacity)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
    }
}

struct DeleteColumnFangShape: InsettableShape {
    var side: CommandVisualSide
    var cornerRadius: CGFloat
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> DeleteColumnFangShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let radius = min(max(cornerRadius, 0), min(r.width, r.height) * 0.10)
        return Path(roundedRect: r, cornerSize: CGSize(width: radius, height: radius))
    }
}

struct CommandKeyView: View {
    let config: KeyConfig
    let isActive: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if config.specialAction == .backspace {
                    DeleteFangSurface(isActive: isActive, theme: theme, cornerRadius: cornerRadius)
                    commandContent(size: geo.size)
                } else {
                    FloatingControlSurface(isActive: isActive, theme: theme, cornerRadius: cornerRadius)
                        .frame(width: min(geo.size.width, geo.size.height) * 0.82, height: min(geo.size.width, geo.size.height) * 0.82)
                    commandContent(size: CGSize(width: min(geo.size.width, geo.size.height) * 0.82, height: min(geo.size.width, geo.size.height) * 0.82))
                }
            }
        }
    }

    @ViewBuilder
    private func commandContent(size: CGSize) -> some View {
        switch config.specialAction {
        case .globe:
            Image(systemName: "globe")
                .font(.system(size: size.height * 0.4))
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)

        case .backspace:
            Image(systemName: "delete.backward.fill")
                .font(.system(size: size.height * 0.3))
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)

        case .enter:
            Image(systemName: "return.left")
                .font(.system(size: size.height * 0.4))
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)

        case .dictation:
            DictationMicBadge(size: size, scale: 0.72, isActive: isActive, theme: theme)

        case .toggleLayer:
            Text(config.displayLabel ?? "")
                .keyFont(size: size.height * 0.35, weight: .medium)
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)

        default:
            Text(config.displayLabel ?? config.tap)
                .keyFont(size: size.height * 0.3, weight: .medium)
                .foregroundColor(theme.specialTextColor)
                .commandLabelDepth(for: theme)
        }
    }
}

// MARK: - Space Bar View

private struct DeleteFangSurface: View {
    let isActive: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat

    var body: some View {
        let shape = DeleteFangShape(cornerRadius: cornerRadius)
        let base = isActive ? theme.activeKeyBackground : theme.commandBackground
        let top = isActive ? theme.activeKeyBackground : (theme.commandGradientTop ?? base)
        let bottom = isActive ? theme.activeKeyBackground : (theme.commandGradientBottom ?? base)

        shape
            .fill(
                LinearGradient(
                    colors: [top, base, bottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .shadow(color: theme.keyShadowColor, radius: theme.keyShadowRadius, x: 0, y: theme.keyShadowYOffset)
            .overlay(
                shape
                    .strokeBorder(theme.innerHighlight, lineWidth: max(theme.keyBorderWidth, 1))
                    .blendMode(.screen)
                    .padding(theme.keyBorderWidth)
            )
            .overlay(
                shape
                    .strokeBorder(theme.keyBorder, lineWidth: theme.keyBorderWidth)
            )
            .overlay {
                if theme.textureOpacity > 0 {
                    KeycapTexture(opacity: theme.textureOpacity)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
    }
}

private struct DeleteFangShape: InsettableShape {
    var cornerRadius: CGFloat
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> DeleteFangShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let cut = min(r.width * 0.32, r.height * 0.22)
        let midY = r.midY
        let points = [
            CGPoint(x: r.minX + cut, y: r.minY),
            CGPoint(x: r.maxX, y: r.minY),
            CGPoint(x: r.maxX, y: r.maxY),
            CGPoint(x: r.minX + cut, y: r.maxY),
            CGPoint(x: r.minX, y: midY)
        ]

        let radius = min(max(cornerRadius, 0), min(r.width, r.height) * 0.10)
        guard radius > 0 else {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            return path
        }

        var path = Path()
        for index in points.indices {
            let current = points[index]
            let previous = points[(index + points.count - 1) % points.count]
            let next = points[(index + 1) % points.count]
            let start = point(from: current, toward: previous, distance: radius)
            let end = point(from: current, toward: next, distance: radius)

            if index == points.startIndex {
                path.move(to: start)
            } else {
                path.addLine(to: start)
            }
            path.addQuadCurve(to: end, control: current)
        }
        path.closeSubpath()
        return path
    }

    private func point(from origin: CGPoint, toward target: CGPoint, distance: CGFloat) -> CGPoint {
        let dx = target.x - origin.x
        let dy = target.y - origin.y
        let length = max(sqrt(dx * dx + dy * dy), 0.001)
        let scale = min(distance / length, 0.45)
        return CGPoint(x: origin.x + dx * scale, y: origin.y + dy * scale)
    }
}

struct SpaceBarView: View {
    let isActive: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat
    let fangCenters: [CGFloat]

    init(isActive: Bool, theme: KeyboardTheme, cornerRadius: CGFloat, fangCenters: [CGFloat] = []) {
        self.isActive = isActive
        self.theme = theme
        self.cornerRadius = cornerRadius
        self.fangCenters = fangCenters
    }

    var body: some View {
        GeometryReader { geo in
            SpaceFangSurface(isActive: isActive, theme: theme, cornerRadius: cornerRadius, fangCenters: fangCenters)
        }
    }
}

private struct SpaceFangSurface: View {
    let isActive: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat
    let fangCenters: [CGFloat]

    var body: some View {
        let shape = SpaceFangShape(cornerRadius: cornerRadius, fangCenters: fangCenters)
        let base = isActive ? theme.activeKeyBackground : theme.spaceBackground
        let top = isActive ? theme.activeKeyBackground : (theme.spaceGradientTop ?? base)
        let bottom = isActive ? theme.activeKeyBackground : (theme.spaceGradientBottom ?? base)

        shape
            .fill(
                LinearGradient(
                    colors: [top, base, bottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .shadow(color: theme.keyShadowColor, radius: theme.keyShadowRadius, x: 0, y: theme.keyShadowYOffset)
            .overlay(
                shape
                    .strokeBorder(theme.innerHighlight, lineWidth: max(theme.keyBorderWidth, 1))
                    .blendMode(.screen)
                    .padding(theme.keyBorderWidth)
            )
            .overlay(
                shape
                    .strokeBorder(theme.keyBorder, lineWidth: theme.keyBorderWidth)
            )
            .overlay {
                if theme.textureOpacity > 0 {
                    KeycapTexture(opacity: theme.textureOpacity)
                        .clipShape(shape)
                        .allowsHitTesting(false)
                }
            }
    }
}

struct SpaceFangShape: InsettableShape {
    var cornerRadius: CGFloat
    var fangCenters: [CGFloat]
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> SpaceFangShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount, dy: insetAmount)
        let radius = min(max(cornerRadius, 0), r.height * 0.12)
        return Path(roundedRect: r, cornerSize: CGSize(width: radius, height: radius))
    }
}

// MARK: - Number Bottom Row Key (0)

struct BottomNumberKeyView: View {
    let config: KeyConfig
    let isActive: Bool
    let theme: KeyboardTheme
    let cornerRadius: CGFloat

    var body: some View {
        GeometryReader { geo in
            ZStack {
                KeySurface(role: .character, isActive: isActive, theme: theme, cornerRadius: cornerRadius)

                Text(config.tap)
                    .keyFont(size: min(geo.size.width, geo.size.height) * 0.4, weight: .bold)
                    .foregroundColor(theme.tapColor)
                    .labelDepth(for: theme)
            }
        }
    }
}
