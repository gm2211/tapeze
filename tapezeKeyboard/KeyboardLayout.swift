import CoreGraphics
import Foundation

// MARK: - Direction

enum SwipeDirection: String, CaseIterable, Codable, Identifiable {
    case topLeft, top, topRight
    case left, right
    case bottomLeft, bottom, bottomRight

    var id: String { rawValue }

    var rowOffset: Int {
        switch self {
        case .topLeft, .top, .topRight: return -1
        case .left, .right: return 0
        case .bottomLeft, .bottom, .bottomRight: return 1
        }
    }

    var colOffset: Int {
        switch self {
        case .topLeft, .left, .bottomLeft: return -1
        case .top, .bottom: return 0
        case .topRight, .right, .bottomRight: return 1
        }
    }

    /// Angle in radians (0 = right, counter-clockwise)
    var angle: Double {
        switch self {
        case .right:       return 0
        case .topRight:    return .pi / 4
        case .top:         return .pi / 2
        case .topLeft:     return 3 * .pi / 4
        case .left:        return .pi
        case .bottomLeft:  return 5 * .pi / 4
        case .bottom:      return 3 * .pi / 2
        case .bottomRight: return 7 * .pi / 4
        }
    }

    static func fromAngle(_ angle: Double) -> SwipeDirection {
        // Normalize to 0..<2π
        var a = angle.truncatingRemainder(dividingBy: 2 * .pi)
        if a < 0 { a += 2 * .pi }

        // Each direction covers 45° sector
        let sector = Int((a + .pi / 8) / (.pi / 4)) % 8
        switch sector {
        case 0: return .right
        case 1: return .topRight
        case 2: return .top
        case 3: return .topLeft
        case 4: return .left
        case 5: return .bottomLeft
        case 6: return .bottom
        case 7: return .bottomRight
        default: return .right
        }
    }
}

// MARK: - Special Actions

enum SpecialAction {
    case globe
    case toggleLayer
    case backspace
    case enter
    case space
    case shift
    case tab
    case clipboard
    case dictation
}

// MARK: - Key Configuration

struct KeyConfig {
    let tap: String
    let swipes: [SwipeDirection: String]
    let specialAction: SpecialAction?
    let displayLabel: String? // Override display (e.g., icons)

    init(
        tap: String,
        swipes: [SwipeDirection: String] = [:],
        specialAction: SpecialAction? = nil,
        displayLabel: String? = nil
    ) {
        self.tap = tap
        self.swipes = swipes
        self.specialAction = specialAction
        self.displayLabel = displayLabel
    }

    var isSpecial: Bool { specialAction != nil }
}

// MARK: - Grid Position

struct GridPosition: Hashable {
    let row: Int
    let col: Int
}

// MARK: - Keyboard Layer

enum KeyboardLayer: CaseIterable {
    case letters
    case numbers
    case symbolsOnly
}

// MARK: - Layout Data

struct KeyboardLayoutData {
    static let customLayoutDefaultsKey = "customKeyboardLayout"

    // MARK: Letter Layer - Main 3x3 Grid

    static let letterGrid: [[KeyConfig]] = [
        // Row 0: a, n, i
        [
            KeyConfig(tap: "a", swipes: [.bottomRight: "v"]),
            KeyConfig(tap: "n", swipes: [.bottom: "l"]),
            KeyConfig(tap: "i", swipes: [.bottomLeft: "x"]),
        ],
        // Row 1: h, o, r
        [
            KeyConfig(tap: "h", swipes: [.right: "k"]),
            KeyConfig(tap: "o", swipes: [
                .topLeft: "q", .top: "u", .topRight: "p",
                .left: "c", .right: "b",
                .bottomLeft: "g", .bottom: "d", .bottomRight: "j",
            ]),
            KeyConfig(tap: "r", swipes: [.left: "m"]),
        ],
        // Row 2: t, e, s
        [
            KeyConfig(tap: "t", swipes: [.topRight: "y"]),
            KeyConfig(tap: "e", swipes: [
                .top: "w", .topRight: "'", .right: "z",
                .bottomLeft: ",", .bottom: ".", .bottomRight: ":",
            ]),
            KeyConfig(tap: "s", swipes: [
                .topLeft: "f", .bottomLeft: ";",
            ]),
        ],
    ]

    // MARK: Number Layer - Main 3x3 Grid

    static let numberGrid: [[KeyConfig]] = [
        // Row 0: 1, 2, 3
        [
            KeyConfig(tap: "1", swipes: [
                .topRight: "£", .left: "<", .right: "-",
                .bottomLeft: "$",
            ]),
            KeyConfig(tap: "2", swipes: [
                .topLeft: "`", .top: "^", .topRight: "´",
                .left: "+", .right: "!",
                .bottomLeft: "/", .bottomRight: "\\",
            ]),
            KeyConfig(tap: "3", swipes: [
                .left: "?", .right: "≥",
                .bottom: "=", .bottomRight: "€",
            ]),
        ],
        // Row 1: 4, 5, 6
        [
            KeyConfig(tap: "4", swipes: [
                .topLeft: "{", .topRight: "%",
                .left: "(", .bottomLeft: "[", .bottomRight: "_",
            ]),
            KeyConfig(tap: "5", swipes: [:]),
            KeyConfig(tap: "6", swipes: [
                .topLeft: "|", .topRight: "}",
                .right: ")", .bottomLeft: "@", .bottomRight: "]",
            ]),
        ],
        // Row 2: 7, 8, 9
        [
            KeyConfig(tap: "7", swipes: [
                .topLeft: "~", .top: "¨",
                .left: "<", .right: "*",
            ]),
            KeyConfig(tap: "8", swipes: [
                .topLeft: "\"", .topRight: "'",
                .bottomLeft: ",", .bottom: ".", .bottomRight: ":",
            ]),
            KeyConfig(tap: "9", swipes: [
                .topLeft: "&", .topRight: "°",
                .left: "#", .right: ">", .bottomLeft: ";",
            ]),
        ],
    ]

    // MARK: Symbol Overlay - Letter taps with symbol swipes

    static let symbolOverlayGrid: [[KeyConfig]] = [
        [
            KeyConfig(tap: "a", swipes: [.right: "-", .bottomLeft: "$", .bottom: "."]),
            KeyConfig(tap: "n", swipes: [
                .topLeft: "`", .top: "^", .topRight: "´",
                .left: "+", .right: "!",
                .bottomLeft: "/", .bottomRight: "\\",
            ]),
            KeyConfig(tap: "i", swipes: [.left: "?", .bottom: "=", .bottomRight: "€"]),
        ],
        [
            KeyConfig(tap: "h", swipes: [
                .topLeft: "{", .topRight: "%",
                .left: "(", .bottomLeft: "[", .bottomRight: "_",
            ]),
            KeyConfig(tap: "o", swipes: [:]),
            KeyConfig(tap: "r", swipes: [
                .topLeft: "|", .topRight: "}",
                .right: ")", .bottomLeft: "@", .bottomRight: "]",
            ]),
        ],
        [
            KeyConfig(tap: "t", swipes: [.topLeft: "~", .top: "¨", .left: "<", .right: "*"]),
            KeyConfig(tap: "e", swipes: [
                .topLeft: "\"", .topRight: "'",
                .bottomLeft: ",", .bottom: ".", .bottomRight: ":",
            ]),
            KeyConfig(tap: "s", swipes: [
                .top: "&", .topRight: "°",
                .left: "#", .right: ">", .bottomLeft: ";",
            ]),
        ],
    ]

    // MARK: Command Bar (right column)

    static func commandBar(for layer: KeyboardLayer) -> [KeyConfig] {
        [
            KeyConfig(tap: "", specialAction: .globe, displayLabel: "globe"),
            KeyConfig(
                tap: layer == .letters ? "123" : "abc",
                specialAction: .toggleLayer,
                displayLabel: layer == .letters ? "123" : "abc"
            ),
            KeyConfig(tap: "", specialAction: .backspace, displayLabel: "delete.left"),
        ]
    }

    // MARK: Bottom Row

    static func bottomRow(for layer: KeyboardLayer) -> [KeyConfig] {
        if layer == .letters {
            return [
                KeyConfig(tap: " ", specialAction: .space, displayLabel: "space"),
            ]
        } else {
            return [
                KeyConfig(tap: "0", swipes: [:]),
            ]
        }
    }

    // MARK: Persistent Overlays

    /// Characters that appear on specific keys regardless of layer
    struct PersistentOverlay {
        let position: GridPosition
        let direction: SwipeDirection
        let action: SpecialAction
        let displayLabel: String
    }

    static let persistentOverlays: [PersistentOverlay] = [
        // Tab on key (2,0) bottomRight
        PersistentOverlay(position: GridPosition(row: 2, col: 0), direction: .bottomRight, action: .tab, displayLabel: "⇥"),
        // Clipboard on key (0,0) topLeft
        PersistentOverlay(position: GridPosition(row: 0, col: 0), direction: .topLeft, action: .clipboard, displayLabel: "C"),
    ]

    /// Swiping up-left on the top-left key pastes, shown by the "C" badge.
    static let pasteBadgePosition = GridPosition(row: 0, col: 0)
    static let pasteBadgeDirection: SwipeDirection = .topLeft

    /// ".com" shortcut on h key
    static let dotComPosition = GridPosition(row: 1, col: 0)

    static func activeLetterGrid() -> [[KeyConfig]] {
        resolvedGrids().letters
    }

    static func activeNumberGrid() -> [[KeyConfig]] {
        resolvedGrids().numbers
    }

    static func activeSymbolOverlayGrid() -> [[KeyConfig]] {
        resolvedGrids().symbolOverlay
    }

    /// What each small diamond between the keys does when tapped, from the
    /// saved layout or the defaults.
    static func activeDiamondAction(_ slot: DiamondSlot) -> DiamondAction {
        resolvedGrids().diamonds[slot] ?? EditableKeyboardLayout.defaultDiamonds[slot] ?? .nextKeyboard
    }

    /// The diamond in `slot` as a key to draw on `layer`.
    static func diamondConfig(_ slot: DiamondSlot, layer: KeyboardLayer) -> KeyConfig {
        activeDiamondAction(slot).keyConfig(layer: layer)
    }

    private struct ResolvedGrids {
        let letters: [[KeyConfig]]
        let numbers: [[KeyConfig]]
        let symbolOverlay: [[KeyConfig]]
        let diamonds: [DiamondSlot: DiamondAction]
    }

    /// The grids are read on every render and every keypress, and the keyboard
    /// re-renders on each touch sample. Decoding the saved layout from the app
    /// group each time put a JSON decode on the input path, so resolve once and
    /// drop the cache when the layout can have changed: on save/restore in this
    /// process, and when the keyboard reappears after the app edited it.
    private static var cachedGrids: ResolvedGrids?

    private static func resolvedGrids() -> ResolvedGrids {
        if let cachedGrids { return cachedGrids }
        let saved = savedEditableLayout()
        let grids = ResolvedGrids(
            letters: saved?.letterGrid.map { row in row.map(\.keyConfig) } ?? letterGrid,
            numbers: saved?.numberGrid.map { row in row.map(\.keyConfig) } ?? numberGrid,
            symbolOverlay: saved?.symbolOverlayGrid.map { row in row.map(\.keyConfig) } ?? symbolOverlayGrid,
            diamonds: saved?.diamonds ?? EditableKeyboardLayout.defaultDiamonds
        )
        cachedGrids = grids
        return grids
    }

    static func invalidateLayoutCache() {
        cachedGrids = nil
    }

    static func savedEditableLayout() -> EditableKeyboardLayout? {
        guard let data = UserDefaults(suiteName: KeyboardState.appGroupSuiteName)?.data(forKey: customLayoutDefaultsKey) else {
            return nil
        }
        guard var layout = try? JSONDecoder().decode(EditableKeyboardLayout.self, from: data) else {
            return nil
        }

        let containsZ = layout.letterGrid
            .flatMap { $0 }
            .contains { $0.cells.values.contains("z") }
        if !containsZ,
           layout.letterGrid.indices.contains(2),
           layout.letterGrid[2].indices.contains(1) {
            layout.letterGrid[2][1].setValue("z", at: .right)
            saveEditableLayout(layout)
        }

        return layout
    }

    static func saveEditableLayout(_ layout: EditableKeyboardLayout) {
        guard let data = try? JSONEncoder().encode(layout) else { return }
        UserDefaults(suiteName: KeyboardState.appGroupSuiteName)?.set(data, forKey: customLayoutDefaultsKey)
        invalidateLayoutCache()
    }

    static func restoreDefaultEditableLayout() {
        UserDefaults(suiteName: KeyboardState.appGroupSuiteName)?.removeObject(forKey: customLayoutDefaultsKey)
        invalidateLayoutCache()
    }
}

enum KeyCellPosition: String, CaseIterable, Codable, Identifiable {
    case topLeft, top, topRight
    case left, center, right
    case bottomLeft, bottom, bottomRight

    var id: String { rawValue }

    var swipeDirection: SwipeDirection? {
        switch self {
        case .topLeft: return .topLeft
        case .top: return .top
        case .topRight: return .topRight
        case .left: return .left
        case .center: return nil
        case .right: return .right
        case .bottomLeft: return .bottomLeft
        case .bottom: return .bottom
        case .bottomRight: return .bottomRight
        }
    }

    init(direction: SwipeDirection) {
        switch direction {
        case .topLeft: self = .topLeft
        case .top: self = .top
        case .topRight: self = .topRight
        case .left: self = .left
        case .right: self = .right
        case .bottomLeft: self = .bottomLeft
        case .bottom: self = .bottom
        case .bottomRight: self = .bottomRight
        }
    }
}

struct EditableKeyConfig: Codable, Equatable {
    var cells: [KeyCellPosition: String]

    init(cells: [KeyCellPosition: String] = [:]) {
        self.cells = cells.filter { !$0.value.isEmpty }
    }

    init(keyConfig: KeyConfig) {
        var cells: [KeyCellPosition: String] = [:]
        if !keyConfig.tap.isEmpty {
            cells[.center] = keyConfig.tap
        }
        for (direction, value) in keyConfig.swipes where !value.isEmpty {
            cells[KeyCellPosition(direction: direction)] = value
        }
        self.cells = cells
    }

    var keyConfig: KeyConfig {
        var swipes: [SwipeDirection: String] = [:]
        for (position, value) in cells where position != .center && !value.isEmpty {
            if let direction = position.swipeDirection {
                swipes[direction] = value
            }
        }
        return KeyConfig(tap: cells[.center] ?? "", swipes: swipes)
    }

    func value(at position: KeyCellPosition) -> String {
        cells[position] ?? ""
    }

    mutating func setValue(_ value: String, at position: KeyCellPosition) {
        if value.isEmpty {
            cells.removeValue(forKey: position)
        } else {
            cells[position] = value
        }
    }
}

struct EditableKeyboardLayout: Codable, Equatable {
    var letterGrid: [[EditableKeyConfig]]
    var numberGrid: [[EditableKeyConfig]]
    var symbolOverlayGrid: [[EditableKeyConfig]]
    /// The four small diamonds between the keys. Shared by every layer.
    var diamonds: [DiamondSlot: DiamondAction] = EditableKeyboardLayout.defaultDiamonds

    static let defaultDiamonds: [DiamondSlot: DiamondAction] = [
        .topLeft: .nextKeyboard,
        .topRight: .toggleLayer,
        .bottomLeft: .shift,
        .bottomRight: .dictation,
    ]

    static var `default`: EditableKeyboardLayout {
        EditableKeyboardLayout(
            letterGrid: KeyboardLayoutData.letterGrid.map { row in row.map(EditableKeyConfig.init(keyConfig:)) },
            numberGrid: KeyboardLayoutData.numberGrid.map { row in row.map(EditableKeyConfig.init(keyConfig:)) },
            symbolOverlayGrid: KeyboardLayoutData.symbolOverlayGrid.map { row in row.map(EditableKeyConfig.init(keyConfig:)) }
        )
    }

    static var savedOrDefault: EditableKeyboardLayout {
        KeyboardLayoutData.savedEditableLayout() ?? .default
    }

    /// The diamond action in `slot`, falling back to the default.
    func diamond(_ slot: DiamondSlot) -> DiamondAction {
        diamonds[slot] ?? Self.defaultDiamonds[slot] ?? .nextKeyboard
    }
}

extension EditableKeyboardLayout {
    private enum CodingKeys: String, CodingKey {
        case letterGrid, numberGrid, symbolOverlayGrid, diamonds
    }

    /// Layouts saved before the diamonds were editable have no `diamonds`;
    /// they keep the default diamonds instead of failing to decode, which
    /// would have thrown away every other edit.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        letterGrid = try container.decode([[EditableKeyConfig]].self, forKey: .letterGrid)
        numberGrid = try container.decode([[EditableKeyConfig]].self, forKey: .numberGrid)
        symbolOverlayGrid = try container.decode([[EditableKeyConfig]].self, forKey: .symbolOverlayGrid)
        let saved = (try? container.decodeIfPresent([DiamondSlot: DiamondAction].self, forKey: .diamonds)) ?? nil
        diamonds = Self.defaultDiamonds.merging(saved ?? [:]) { _, saved in saved }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(letterGrid, forKey: .letterGrid)
        try container.encode(numberGrid, forKey: .numberGrid)
        try container.encode(symbolOverlayGrid, forKey: .symbolOverlayGrid)
        try container.encode(diamonds, forKey: .diamonds)
    }
}

// MARK: - Diamonds

/// The four small diamonds where the main keys meet. Their swipes stay with
/// the position (the top-left one resizes, moves and splits the keyboard;
/// the bottom-right one resizes it); only the tap is editable.
enum DiamondSlot: String, CaseIterable, Codable, Identifiable {
    case topLeft, topRight, bottomLeft, bottomRight

    var id: String { rawValue }

    /// The command-column row the keyboard files this diamond's taps under.
    var commandRow: Int {
        switch self {
        case .topLeft: return 0
        case .topRight: return 1
        case .bottomRight: return 3
        case .bottomLeft: return 4
        }
    }

    init?(commandRow: Int) {
        guard let slot = Self.allCases.first(where: { $0.commandRow == commandRow }) else { return nil }
        self = slot
    }

    var title: String {
        switch self {
        case .topLeft: return "Top-left diamond"
        case .topRight: return "Top-right diamond"
        case .bottomLeft: return "Bottom-left diamond"
        case .bottomRight: return "Bottom-right diamond"
        }
    }

    var shortTitle: String {
        switch self {
        case .topLeft: return "top-left"
        case .topRight: return "top-right"
        case .bottomLeft: return "bottom-left"
        case .bottomRight: return "bottom-right"
        }
    }

    /// Swipes that start on this diamond and do not depend on what it taps.
    var swipeNote: String? {
        switch self {
        case .topLeft: return "Swipes here still resize, widen, move and split the keyboard."
        case .bottomRight: return "Swipes up and down here still resize the keyboard."
        case .topRight, .bottomLeft: return nil
        }
    }
}

/// What tapping a diamond does.
enum DiamondAction: Codable, Hashable {
    case nextKeyboard
    case toggleLayer
    case shift
    case dictation
    case enter
    case backspace
    case tab
    case paste
    case character(String)

    /// The actions offered in the editor, in menu order.
    static let commands: [DiamondAction] = [
        .nextKeyboard, .toggleLayer, .shift, .dictation, .enter, .backspace, .tab, .paste,
    ]

    var title: String {
        switch self {
        case .nextKeyboard: return "Next keyboard"
        case .toggleLayer: return "123 / abc"
        case .shift: return "Shift"
        case .dictation: return "Dictation"
        case .enter: return "Return"
        case .backspace: return "Delete"
        case .tab: return "Tab"
        case .paste: return "Paste"
        case .character(let value): return "Type \"\(value)\""
        }
    }

    /// SF Symbol for the action, or nil when it is drawn as text.
    var symbol: String? {
        switch self {
        case .nextKeyboard: return "globe"
        case .toggleLayer: return nil
        case .shift: return "shift"
        case .dictation: return "mic"
        case .enter: return "return.left"
        case .backspace: return "delete.left"
        case .tab: return "arrow.right.to.line"
        case .paste: return "doc.on.clipboard"
        case .character: return nil
        }
    }

    var isCharacter: Bool {
        if case .character = self { return true }
        return false
    }

    func keyConfig(layer: KeyboardLayer) -> KeyConfig {
        switch self {
        case .nextKeyboard:
            return KeyConfig(tap: "", specialAction: .globe, displayLabel: "globe")
        case .toggleLayer:
            let label = layer == .letters ? "123" : "abc"
            return KeyConfig(tap: label, specialAction: .toggleLayer, displayLabel: label)
        case .shift:
            return KeyConfig(tap: "", specialAction: .shift, displayLabel: "shift")
        case .dictation:
            return KeyConfig(tap: "", specialAction: .dictation, displayLabel: "dictation")
        case .enter:
            return KeyConfig(tap: "", specialAction: .enter, displayLabel: "return")
        case .backspace:
            return KeyConfig(tap: "", specialAction: .backspace, displayLabel: "delete")
        case .tab:
            return KeyConfig(tap: "", specialAction: .tab, displayLabel: "tab")
        case .paste:
            return KeyConfig(tap: "", specialAction: .clipboard, displayLabel: "paste")
        case .character(let value):
            return KeyConfig(tap: value)
        }
    }
}

// MARK: - Split Keyboard

/// When the keyboard shows a second half for the other thumb.
enum SplitKeyboardMode: String, CaseIterable, Identifiable {
    /// One keyboard, always.
    case off
    /// Split on large screens (iPad, unfolded foldables) in any orientation,
    /// and elsewhere only where both halves fit at full key size.
    case wideScreens
    /// Split on every screen and orientation, narrowing keys when needed.
    case always

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: return "Off"
        case .wideScreens: return "Wide screens"
        case .always: return "Always"
        }
    }
}

/// The kind of screen the keyboard is on, so a split or single choice can be
/// remembered separately for each: a closed foldable's outer screen, the
/// unfolded inner screen upright, and the inner screen sideways each keep
/// their own. Works the same for any device (iPhone, iPad, foldable).
enum ScreenConfiguration: String, CaseIterable {
    case smallPortrait
    case smallLandscape
    case largePortrait
    case largeLandscape

    /// Screens whose short side reaches this are "large": iPads and unfolded
    /// foldables (669pt). Every other iPhone is under 450pt across.
    static let largeScreenMinimumShortSide: CGFloat = 600

    static func classify(screenSize: CGSize, bothSizeClassesRegular: Bool) -> ScreenConfiguration {
        let isLarge = bothSizeClassesRegular
            || min(screenSize.width, screenSize.height) >= largeScreenMinimumShortSide
        let isLandscape = screenSize.width > screenSize.height
        switch (isLarge, isLandscape) {
        case (false, false): return .smallPortrait
        case (false, true): return .smallLandscape
        case (true, false): return .largePortrait
        case (true, true): return .largeLandscape
        }
    }

    var isLarge: Bool { self == .largePortrait || self == .largeLandscape }
}

enum SplitPreference {
    /// The split mode to lay out with. A choice saved for this kind of screen
    /// (from the globe's out-and-back swipe) wins. Otherwise the app setting
    /// applies, and "Wide screens" splits every large screen, upright too,
    /// since there is room for a half under each thumb.
    static func effectiveMode(
        base: SplitKeyboardMode,
        configuration: ScreenConfiguration?,
        savedChoices: [String: Bool]
    ) -> SplitKeyboardMode {
        guard let configuration else { return base }
        if let split = savedChoices[configuration.rawValue] {
            return split ? .always : .off
        }
        if base == .wideScreens, configuration.isLarge {
            return .always
        }
        return base
    }
}

/// Key and rail widths for the chosen split mode at a given keyboard width.
struct SplitSizing: Equatable {
    let isSplit: Bool
    let keyWidth: CGFloat
    let railWidth: CGFloat

    /// Gap kept between the halves when "Always" narrows keys to fit both.
    static let minimumSqueezedGap: CGFloat = 12

    static func resolve(
        mode: SplitKeyboardMode,
        totalWidth: CGFloat,
        fullKeyWidth: CGFloat,
        fullRailWidth: CGFloat,
        spacing: CGFloat
    ) -> SplitSizing {
        let single = SplitSizing(isSplit: false, keyWidth: fullKeyWidth, railWidth: fullRailWidth)
        let full = SplitSizing(isSplit: true, keyWidth: fullKeyWidth, railWidth: fullRailWidth)
        // One half: three keys, two gaps, the gap before the rail, the rail.
        let fullHalf = fullKeyWidth * 3 + spacing * 3 + fullRailWidth
        let fitsFullSize = totalWidth >= fullHalf * 2 + fullKeyWidth * SplitMirrorLayout.minimumGapInKeys

        switch mode {
        case .off:
            return single
        case .wideScreens:
            return fitsFullSize ? full : single
        case .always:
            if fitsFullSize { return full }
            // Narrow keys so two halves (four key-wide columns each, rail
            // included) plus a small middle gap fill the width.
            let usable = totalWidth - minimumSqueezedGap - spacing * 6
            let keyWidth = max(min(fullKeyWidth, usable / 8), 1)
            let railRoom = usable / 2 - keyWidth * 3
            let railWidth = max(min(fullRailWidth, railRoom), keyWidth)
            return SplitSizing(isSplit: true, keyWidth: keyWidth, railWidth: railWidth)
        }
    }
}

extension SplitSizing {
    /// Split key shapes (width:height) the resize handle may pick. Narrower
    /// keys bring each half's middle key closer to the screen edge, under a
    /// thumb that holds the device there; wider ones suit a centred grip.
    static let aspectRange: ClosedRange<CGFloat> = 0.6...1.6

    static func clampedAspect(_ aspect: CGFloat) -> CGFloat {
        min(max(aspect, aspectRange.lowerBound), aspectRange.upperBound)
    }

    /// The widest split key at which two full halves (three keys and a rail
    /// at least `minimumRail` wide each, rail as wide as a key) still leave
    /// `SplitMirrorLayout.minimumGapInKeys` between them, so "Wide screens"
    /// stays split and "Always" never has to squeeze the keys.
    static func widestFullKeyWidth(totalWidth: CGFloat, spacing: CGFloat, minimumRail: CGFloat) -> CGFloat {
        let gapKeys = SplitMirrorLayout.minimumGapInKeys
        // Rail as wide as a key: 2 * (4k + 3s) + gap * k.
        let railMatchesKey = (totalWidth - spacing * 6) / (8 + gapKeys)
        if railMatchesKey >= minimumRail { return max(railMatchesKey.rounded(.down), 1) }
        // Rail at its minimum: 2 * (3k + 3s + rail) + gap * k.
        return max(((totalWidth - spacing * 6 - minimumRail * 2) / (6 + gapKeys)).rounded(.down), 1)
    }
}

/// Rows of the keyboard: three key rows and a space bar one row tall (at
/// least `minimumSpaceBarHeight`), with `spacing` between them.
enum KeyRows {
    static let gridRows: CGFloat = 3
    static let minimumSpaceBarHeight: CGFloat = 56

    static func keyHeight(totalHeight: CGFloat, spacing: CGFloat) -> CGFloat {
        let byRowRatio = max((totalHeight - spacing * gridRows) / (gridRows + 1), 1)
        let bySpaceFloor = max((totalHeight - spacing * gridRows - minimumSpaceBarHeight) / gridRows, 1)
        return min(byRowRatio, bySpaceFloor)
    }
}

/// Dragging a split half's corner handle: across sets the key width, up and
/// down the keyboard's height. The result is a height and a key shape, so a
/// later change of height keeps the shape.
struct SplitResize: Equatable {
    /// The handle is on this half's inner top corner.
    let isLeft: Bool
    let startKeyWidth: CGFloat
    /// The keyboard height the user picked, as shown when the drag began.
    let startHeight: CGFloat
    /// The height the keys were laid out in then (the view may be shorter).
    let startLayoutHeight: CGFloat
    let heightRange: ClosedRange<CGFloat>
    /// No wider than this, so the halves stay split at full size.
    let widestKeyWidth: CGFloat
    let minimumRail: CGFloat
    let spacing: CGFloat

    struct Result: Equatable {
        let height: CGFloat
        let aspect: CGFloat
        let keyWidth: CGFloat
        let keyHeight: CGFloat
    }

    /// The handle dragged `dx` right and `dy` down from where it started.
    func result(dx: CGFloat, dy: CGFloat) -> Result {
        let height = min(max((startHeight - dy).rounded(), heightRange.lowerBound), heightRange.upperBound)
        let keyHeight = KeyRows.keyHeight(
            totalHeight: startLayoutHeight + (height - startHeight), spacing: spacing
        )
        // The inner corner follows the finger: a rail as wide as a key widens
        // with the three keys, one at its minimum doesn't.
        let columns: CGFloat = startKeyWidth >= minimumRail ? 4 : 3
        let inward = isLeft ? dx : -dx
        let wanted = startKeyWidth + inward / columns
        let lowest = keyHeight * SplitSizing.aspectRange.lowerBound
        let highest = min(keyHeight * SplitSizing.aspectRange.upperBound, max(widestKeyWidth, lowest))
        let keyWidth = min(max(wanted, lowest), highest)
        return Result(
            height: height,
            aspect: SplitSizing.clampedAspect(keyWidth / keyHeight),
            keyWidth: keyWidth,
            keyHeight: keyHeight
        )
    }
}

/// How far the split keyboard reaches past the input view, into the strips
/// of tray iOS leaves beside a landscape keyboard (about 68pt a side on a
/// wide phone, 16% of the width, otherwise left empty). The halves start at
/// the tray's edges instead of the input view's, and their keys widen into
/// the room so it becomes bigger targets rather than a wider middle gap.
struct TrayReach: Equatable {
    var left: CGFloat
    var right: CGFloat

    static let zero = TrayReach(left: 0, right: 0)

    /// Tray rim left showing between the keys and the screen edge, so the
    /// keyboard still sits inside the tray rather than running off it.
    static let edgeMargin: CGFloat = 8
    /// Keys widen into the reach up to this width:height; past it they read
    /// as slabs, and the rest goes to the gap between the halves.
    static let maxKeyAspect: CGFloat = 1.3

    var total: CGFloat { left + right }

    /// The reach for strips of `bleed` beside the input view.
    static func make(bleed: SplitHalfOffsets) -> TrayReach {
        TrayReach(
            left: max(bleed.left - edgeMargin, 0).rounded(.down),
            right: max(bleed.right - edgeMargin, 0).rounded(.down)
        )
    }

    /// Bleed still beyond the reach, which a dragged half may move into.
    func remaining(of bleed: SplitHalfOffsets) -> SplitHalfOffsets {
        SplitHalfOffsets(left: max(bleed.left - left, 0), right: max(bleed.right - right, 0))
    }

    /// Split key and rail widths grown into the reach. Each half gains half
    /// of it, spread over its three keys and its rail, until the keys reach
    /// `maxKeyAspect`. Keys already wider than that stay as they are.
    static func grow(_ base: SplitSizing, reach: CGFloat, keyHeight: CGFloat) -> SplitSizing {
        guard base.isSplit, reach > 0 else { return base }
        let cap = max(keyHeight * maxKeyAspect, base.keyWidth)
        let keyWidth = min(base.keyWidth + reach / 8, cap)
        let grown = keyWidth - base.keyWidth
        return SplitSizing(isSplit: true, keyWidth: keyWidth, railWidth: base.railWidth + grown)
    }
}

/// How far each split half has been dragged in from its outer edge, in
/// points. Set by holding the globe and dragging a half; saved per screen.
struct SplitHalfOffsets: Equatable {
    var left: CGFloat
    var right: CGFloat

    static let zero = SplitHalfOffsets(left: 0, right: 0)

    /// Offsets that keep both halves on screen and apart: never further
    /// out than the outer edge plus `bleed` (screen the window has beyond
    /// the input view, which a half may move into), and always leaving
    /// `minimumGap` between the halves. When both ask for more room than
    /// there is, each gives up the same share of what it asked for.
    func clamped(
        totalWidth: CGFloat, halfWidth: CGFloat, minimumGap: CGFloat, bleed: SplitHalfOffsets = .zero
    ) -> SplitHalfOffsets {
        let bl = max(bleed.left, 0), br = max(bleed.right, 0)
        let room = max(totalWidth - halfWidth * 2 - minimumGap, 0)
        // Travel from each half's furthest-out spot.
        let span = room + bl + br
        var a = min(max(left + bl, 0), span)
        var b = min(max(right + br, 0), span)
        let excess = a + b - span
        if excess > 0 {
            let total = a + b
            a -= excess * a / total
            b -= excess * b / total
        }
        return SplitHalfOffsets(left: a - bl, right: b - br)
    }
}

/// Where the split keyboard's two halves sit, and how touches on the mirror
/// half map onto the primary half that owns the hit regions.
///
/// Each half has its own backspace rail (and return corner) side, picked by
/// drawing a circle on that half's globe; both default to the right. The
/// left half is always the primary, whose rail side is the keyboard's
/// `commandBarOnRight`; the right half is the mirror.
struct SplitMirrorLayout: Equatable {
    /// Left edge of the primary half's 3x3 grid.
    let primaryGridX: CGFloat
    /// Left edge of the mirror's 3x3 grid.
    let gridX: CGFloat
    /// Left edge of the mirror's backspace rail.
    let railX: CGFloat
    let railWidth: CGFloat
    let spacing: CGFloat
    /// The mirror (right) half's rail side.
    let railOnRight: Bool
    /// Shift from a mirror grid / space-bar point to the primary one.
    let gridOffset: CGFloat
    /// Shift from a mirror rail / return-corner point to the primary one.
    let railOffset: CGFloat
    /// The mirror half's extent.
    let minX: CGFloat
    let maxX: CGFloat
    /// The clear space between the two halves, edge to edge.
    let gapMinX: CGFloat
    let gapMaxX: CGFloat
    /// The offsets actually applied, after clamping.
    let offsets: SplitHalfOffsets
    /// One half's width: grid, gap, rail.
    let halfWidth: CGFloat
    let totalWidth: CGFloat
    /// Screen beyond each side of the input view that the halves may use.
    let bleed: SplitHalfOffsets

    /// Left half's extent (grid + rail).
    var leftHalf: ClosedRange<CGFloat> { offsets.left...(offsets.left + halfWidth) }
    /// Right half's extent (rail + grid).
    var rightHalf: ClosedRange<CGFloat> { gapMaxX...(gapMaxX + halfWidth) }

    /// Narrower than this, the gap between halves is left empty rather
    /// than squeezing the tool column into a sliver.
    static let minimumToolColumnWidth: CGFloat = 44

    /// The tool column in the gap between the halves, keeping a key gap
    /// clear on each side, or nil when the gap is too narrow. It is sized
    /// by the same spare-width setting as beside a single keyboard, and
    /// centred, so any width it doesn't use is shared by both sides.
    func toolColumn(
        height: CGFloat, mode: ToolColumnConfig.SpareWidth
    ) -> (frame: CGRect, columns: Int)? {
        let available = gapMaxX - gapMinX - spacing * 2
        guard available >= Self.minimumToolColumnWidth else { return nil }
        let resolved = ToolColumnLayout.resolve(available: available, mode: mode, gap: spacing)
        let frame = CGRect(
            x: gapMinX + spacing + resolved.stripe / 2, y: 0,
            width: resolved.width, height: height
        )
        return (frame, resolved.columns)
    }

    /// In "Wide screens" mode the halves need at least this much clear space
    /// between them, in keys, so each half is still a full-size keyboard.
    static let minimumGapInKeys: CGFloat = 1.5

    /// Dragged halves always keep at least this much space between them.
    static let minimumDraggedGap: CGFloat = 12

    static func make(
        enabled: Bool,
        totalWidth: CGFloat,
        keyWidth: CGFloat,
        spacing: CGFloat,
        mainGridWidth: CGFloat,
        railWidth: CGFloat,
        primaryRailOnRight: Bool,
        mirrorRailOnRight: Bool,
        offsets requested: SplitHalfOffsets = .zero,
        bleed: SplitHalfOffsets = .zero
    ) -> SplitMirrorLayout? {
        let halfWidth = mainGridWidth + spacing + railWidth
        // `SplitSizing` decides whether to split; this only refuses overlap.
        guard enabled,
              keyWidth > 0,
              totalWidth >= halfWidth * 2 else {
            return nil
        }
        let offsets = requested.clamped(
            totalWidth: totalWidth,
            halfWidth: halfWidth,
            minimumGap: min(minimumDraggedGap, totalWidth - halfWidth * 2),
            bleed: bleed
        )

        // Each half: grid then rail, or rail then grid.
        func place(minX: CGFloat, railOnRight: Bool) -> (grid: CGFloat, rail: CGFloat) {
            railOnRight
                ? (minX, minX + mainGridWidth + spacing)
                : (minX + railWidth + spacing, minX)
        }
        let leftMinX = offsets.left
        let rightMinX = totalWidth - halfWidth - offsets.right
        // The left half is the primary, the right half the mirror.
        let primary = place(minX: leftMinX, railOnRight: primaryRailOnRight)
        let mirror = place(minX: rightMinX, railOnRight: mirrorRailOnRight)
        let primaryGridX = primary.grid
        let primaryRailX = primary.rail
        let mirrorGridX = mirror.grid
        let mirrorRailX = mirror.rail
        let mirrorMinX = rightMinX

        return SplitMirrorLayout(
            primaryGridX: primaryGridX,
            gridX: mirrorGridX,
            railX: mirrorRailX,
            railWidth: railWidth,
            spacing: spacing,
            railOnRight: mirrorRailOnRight,
            gridOffset: primaryGridX - mirrorGridX,
            railOffset: primaryRailX - mirrorRailX,
            minX: mirrorMinX,
            maxX: mirrorMinX + halfWidth,
            gapMinX: leftMinX + halfWidth,
            gapMaxX: rightMinX,
            offsets: offsets,
            halfWidth: halfWidth,
            totalWidth: totalWidth,
            bleed: bleed
        )
    }

    /// The offsets after dragging one half `dx` points from where it was at
    /// `start`. The other half stays where it is now; the dragged one stops
    /// at the screen edge (the input view's edge plus any bleed) and short
    /// of the other half.
    func dragging(left isLeft: Bool, from start: SplitHalfOffsets, by dx: CGFloat) -> SplitHalfOffsets {
        let free = max(totalWidth - halfWidth * 2, 0)
        let room = max(free - min(Self.minimumDraggedGap, free), 0)
        // Furthest out each half may go. `0 - x`, not `-x`: with no bleed,
        // `-x` is -0.0, which a half stopped at the edge would then report.
        let outL = 0 - max(bleed.left, 0), outR = 0 - max(bleed.right, 0)
        if isLeft {
            let left = min(max(start.left + dx, outL), max(room - offsets.right, outL))
            return SplitHalfOffsets(left: left, right: offsets.right)
        }
        let right = min(max(start.right - dx, outR), max(room - offsets.left, outR))
        return SplitHalfOffsets(left: offsets.left, right: right)
    }

    /// True on the left half, false on the right, nil between or beside them.
    func isLeftHalf(atX x: CGFloat) -> Bool? {
        if leftHalf.contains(x) { return true }
        if rightHalf.contains(x) { return false }
        return nil
    }

    /// The shift for a touch that lands at `x`, or 0 when it is not on the mirror.
    func offset(forX x: CGFloat) -> CGFloat {
        guard x >= minX, x <= maxX else { return 0 }
        // The whole key gap goes with the rail, as `EdgeControlColumn` has it.
        let inRailColumn = railOnRight
            ? x > railX - spacing
            : x < railX + railWidth + spacing
        guard inRailColumn else { return gridOffset }
        // With the halves' rails on opposite sides, the first half's gap is
        // on the other side of its rail from this one, so a shifted gap
        // touch would miss it: move it the gap's width onto the rail.
        let inGap = railOnRight ? x < railX : x > railX + railWidth
        guard inGap, railOffset != gridOffset else { return railOffset }
        return railOffset + (railOnRight ? spacing : -spacing)
    }
}

// MARK: - Diacritics

/// Accented forms offered when a letter is held. Ordered by how often they
/// come up across the European languages that use them, most common first.
enum Diacritics {
    static let variants: [String: [String]] = [
        "a": ["à", "á", "â", "ä", "æ", "ã", "å", "ā"],
        "c": ["ç", "ć", "č"],
        "d": ["ď", "đ"],
        "e": ["é", "è", "ê", "ë", "ē", "ė", "ę"],
        "g": ["ğ"],
        "i": ["í", "ì", "î", "ï", "ī", "į"],
        "l": ["ł", "ľ", "ĺ"],
        "n": ["ñ", "ń", "ň"],
        "o": ["ó", "ò", "ô", "ö", "õ", "ø", "œ", "ō"],
        "r": ["ř", "ŕ"],
        "s": ["ß", "ś", "š", "ş"],
        "t": ["ť", "ţ", "þ"],
        "u": ["ú", "ù", "û", "ü", "ū", "ů", "ű"],
        "y": ["ý", "ÿ"],
        "z": ["ž", "ź", "ż"],
    ]

    /// Accented forms of `letter`, in its case. Forms with no single-letter
    /// capital (ß) are left out of the uppercase list.
    static func variants(of letter: String) -> [String] {
        let lower = letter.lowercased()
        guard let forms = variants[lower] else { return [] }
        guard letter != lower else { return forms }
        return forms.map { $0.uppercased() }.filter { $0.count == 1 }
    }
}

/// The strip of choices shown while a letter is held, and which one the
/// finger is on. The finger picks by sliding sideways from where the strip
/// opened; lifting types the picked choice.
struct HoldPicker: Equatable {
    let choices: [String]
    /// Where the finger was when the strip opened, in keyboard coordinates.
    let anchor: CGPoint
    /// Choice under the finger when the strip opened.
    let initialIndex: Int
    let cellWidth: CGFloat
    private(set) var selectedIndex: Int

    init(choices: [String], anchor: CGPoint, initialIndex: Int = 0, cellWidth: CGFloat) {
        self.choices = choices
        self.anchor = anchor
        self.initialIndex = min(max(initialIndex, 0), max(choices.count - 1, 0))
        self.cellWidth = max(cellWidth, 1)
        self.selectedIndex = self.initialIndex
    }

    var selected: String? {
        choices.indices.contains(selectedIndex) ? choices[selectedIndex] : nil
    }

    /// Moves the selection with the finger. Returns true when it changed.
    @discardableResult
    mutating func track(_ point: CGPoint) -> Bool {
        let steps = Int(((point.x - anchor.x) / cellWidth).rounded())
        let index = min(max(initialIndex + steps, 0), choices.count - 1)
        guard index != selectedIndex else { return false }
        selectedIndex = index
        return true
    }

    /// Choices for holding a key's own letter: its number first, so a hold
    /// that lifts without sliding types the number as before, then the
    /// letter's accents.
    static func choicesForHeldKey(letter: String, number: String) -> [String] {
        [number] + Diacritics.variants(of: letter)
    }
}

// MARK: - Clipboard

/// What the paste key should do with what is on the clipboard. A keyboard
/// can only insert text into the field (`UITextDocumentProxy.insertText`),
/// and it can't raise the app's own Paste menu either ("the keyboard has no
/// access to it", Apple's custom keyboard guide). So an image can't be pasted
/// from here. What we can do is point at the two places that can: the text
/// box's own Paste, and on iOS 27 the Apple keyboard's paste button, which
/// pastes a copied image in one tap. A second tap on paste hands over to it.
enum ClipboardPaste: Equatable {
    case text(String)
    case notice(String)
    /// An image and nothing typeable: show `imageTip`, and hand over to the
    /// Apple keyboard if paste is tapped again while the tip is up.
    case image

    static let imageNotice = "To paste the image, tap the text box, then Paste."
    static let imageHandOffNotice = "To paste the image, tap the text box, then Paste. Or tap paste again to use the Apple keyboard's paste button."

    /// The tip for an image, and whether a second tap may hand over to the
    /// Apple keyboard (only iOS 27 and later show its paste button).
    static func imageTip(canHandOff: Bool) -> String {
        canHandOff ? imageHandOffNotice : imageNotice
    }

    /// A tap on paste while the image tip is up switches keyboards.
    static func shouldHandOff(currentNotice: String?, canHandOff: Bool) -> Bool {
        canHandOff && currentNotice == imageHandOffNotice
    }
    static let otherNotice = "That can't be pasted as text. Tap the text box, then Paste."
    static let emptyNotice = "The clipboard is empty."
    static let noAccessNotice = "Turn on Full Access for Tapeze to paste."

    static func resolve(
        hasFullAccess: Bool,
        string: String?,
        url: URL?,
        hasImages: Bool,
        itemCount: Int
    ) -> ClipboardPaste {
        if let string, !string.isEmpty { return .text(string) }
        if let url { return .text(url.absoluteString) }
        if !hasFullAccess { return .notice(noAccessNotice) }
        if hasImages { return .image }
        if itemCount == 0 { return .notice(emptyNotice) }
        return .notice(otherNotice)
    }
}

// MARK: - Tool Column

/// What the scrolling column beside the keys holds, top to bottom.
enum ToolColumnItem: Equatable, Hashable {
    case undo, redo, paste, copy
    /// Marks where the cursor is, so moving it selects (see
    /// `KeyboardSelection`).
    case select
    case emoji(String)
    /// Opens the full emoji picker. Always the last cell.
    case allEmoji
    /// What the column holds while a selection is open instead.
    case selectionCut, selectionCopy, selectionDelete, selectionDone

    var symbol: String? {
        switch self {
        case .undo: return "arrow.uturn.backward"
        case .redo: return "arrow.uturn.forward"
        case .paste: return "doc.on.clipboard"
        case .copy, .selectionCopy: return "doc.on.doc"
        case .select: return "selection.pin.in.out"
        case .allEmoji: return "face.smiling"
        case .emoji: return nil
        case .selectionCut: return "scissors"
        case .selectionDelete: return "delete.left"
        case .selectionDone: return "xmark"
        }
    }

    var caption: String? {
        switch self {
        case .undo: return "undo"
        case .redo: return "redo"
        case .paste: return "paste"
        case .copy, .selectionCopy: return "copy"
        case .select: return "select"
        case .allEmoji: return "all emoji"
        case .emoji: return nil
        case .selectionCut: return "cut"
        case .selectionDelete: return "delete"
        case .selectionDone: return "cancel"
        }
    }

    /// The column while a selection is open.
    static let selectionItems: [ToolColumnItem] = [.selectionCut, .selectionCopy, .selectionDelete, .selectionDone]

    static func items(emoji: [String]) -> [ToolColumnItem] {
        ToolColumnConfig.default.items(recents: emoji)
    }
}

/// What the tool column shows, in what order, and what it does with spare
/// width. Chosen in the app's Left column screen and stored in the app group
/// so the keyboard can read it.
struct ToolColumnConfig: Codable, Equatable {
    enum Entry: String, Codable, CaseIterable, Identifiable {
        case undo, redo, paste, copy, select, pinnedEmoji, recentEmoji
        var id: String { rawValue }

        var title: String {
            switch self {
            case .undo: return "Undo"
            case .redo: return "Redo"
            case .paste: return "Paste"
            case .copy: return "Copy"
            case .select: return "Select"
            case .pinnedEmoji: return "Pinned emoji"
            case .recentEmoji: return "Most-used emoji"
            }
        }

        var symbol: String {
            switch self {
            case .undo: return "arrow.uturn.backward"
            case .redo: return "arrow.uturn.forward"
            case .paste: return "doc.on.clipboard"
            case .copy: return "doc.on.doc"
            case .select: return "selection.pin.in.out"
            case .pinnedEmoji: return "star"
            case .recentEmoji: return "clock"
            }
        }
    }

    struct Slot: Codable, Equatable, Identifiable {
        var entry: Entry
        var isOn: Bool
        var id: String { entry.rawValue }
    }

    /// What the column does with width the keys leave over.
    enum SpareWidth: String, Codable, CaseIterable, Identifiable {
        case twoColumns, oneColumn, widen
        var id: String { rawValue }

        var title: String {
            switch self {
            case .twoColumns: return "Two columns when they fit"
            case .oneColumn: return "Always one column"
            case .widen: return "Widen the one column"
            }
        }
    }

    var slots: [Slot]
    var pinnedEmoji: [String]
    var recentCount: Int
    var spareWidth: SpareWidth
    /// A short bar pinned to the top of the column that hides the keyboard.
    var showsHideBar: Bool = true
    /// Its mirror at the bottom of the column, which opens the app's settings.
    var showsSettingsBar: Bool = true

    static let defaultsKey = "toolColumnConfig"
    /// Opens the app's Left column screen.
    static let settingsURL = URL(string: "tapeze://left-column")!
    /// Opens the app on its settings, from the column's settings bar.
    static let appSettingsURL = URL(string: "tapeze://settings")!
    static let recentCountRange = 0...24

    static let `default` = ToolColumnConfig(
        slots: Entry.allCases.map { Slot(entry: $0, isOn: true) },
        pinnedEmoji: [],
        recentCount: 12,
        spareWidth: .twoColumns
    )

    /// Every entry exactly once, in the stored order, with any entry a newer
    /// version added appended at the end; counts kept in range.
    func normalized() -> ToolColumnConfig {
        var seen = Set<Entry>()
        var slots = self.slots.filter { seen.insert($0.entry).inserted }
        // An entry a newer version added goes where it sits by default,
        // after the entry before it, not below every emoji.
        for (index, entry) in Entry.allCases.enumerated() where !seen.contains(entry) {
            let previous = index > 0 ? Entry.allCases[index - 1] : nil
            let at = previous.flatMap { p in slots.firstIndex { $0.entry == p } }.map { $0 + 1 } ?? 0
            slots.insert(Slot(entry: entry, isOn: true), at: at)
            seen.insert(entry)
        }
        var pinnedSeen = Set<String>()
        let pinned = pinnedEmoji.filter { !$0.isEmpty && pinnedSeen.insert($0).inserted }
        let count = min(max(recentCount, Self.recentCountRange.lowerBound), Self.recentCountRange.upperBound)
        return ToolColumnConfig(
            slots: slots, pinnedEmoji: pinned, recentCount: count,
            spareWidth: spareWidth, showsHideBar: showsHideBar,
            showsSettingsBar: showsSettingsBar
        )
    }

    static func load(from defaults: UserDefaults) -> ToolColumnConfig {
        guard let data = defaults.data(forKey: defaultsKey),
              let config = try? JSONDecoder().decode(ToolColumnConfig.self, from: data) else {
            return .default
        }
        return config.normalized()
    }

    func save(to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(normalized()) {
            defaults.set(data, forKey: Self.defaultsKey)
        }
    }

    func isOn(_ entry: Entry) -> Bool {
        slots.first { $0.entry == entry }?.isOn ?? false
    }

    /// The column's cells: the chosen entries in order, recents without the
    /// pinned ones, and the All emoji button last.
    func items(recents: [String]) -> [ToolColumnItem] {
        var items: [ToolColumnItem] = []
        for slot in slots where slot.isOn {
            switch slot.entry {
            case .undo: items.append(.undo)
            case .redo: items.append(.redo)
            case .paste: items.append(.paste)
            case .copy: items.append(.copy)
            case .select: items.append(.select)
            case .pinnedEmoji:
                items += pinnedEmoji.map { .emoji($0) }
            case .recentEmoji:
                let pinned = isOn(.pinnedEmoji) ? Set(pinnedEmoji) : []
                items += recents.filter { !pinned.contains($0) }.prefix(recentCount).map { .emoji($0) }
            }
        }
        items.append(.allEmoji)
        return items
    }
}

extension ToolColumnConfig {
    enum CodingKeys: String, CodingKey {
        case slots, pinnedEmoji, recentCount, spareWidth, showsHideBar, showsSettingsBar
    }

    /// Settings saved before a key existed keep everything else and take
    /// that key's default, instead of falling back to the whole default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            slots: try c.decode([Slot].self, forKey: .slots),
            pinnedEmoji: try c.decode([String].self, forKey: .pinnedEmoji),
            recentCount: try c.decode(Int.self, forKey: .recentCount),
            spareWidth: try c.decode(SpareWidth.self, forKey: .spareWidth),
            showsHideBar: try c.decodeIfPresent(Bool.self, forKey: .showsHideBar) ?? true,
            showsSettingsBar: try c.decodeIfPresent(Bool.self, forKey: .showsSettingsBar) ?? true
        )
    }
}

/// How wide the tool column is and how many cells sit side by side, given the
/// width the keys and the backspace rail leave over. Width the column can't
/// use becomes an empty stripe, shared evenly by both sides of the column so
/// its padding matches the gap beside the keys.
///
/// When two columns don't quite fit, the backspace rail may give up some of
/// its width (`railSlack`, down to its minimum) so they do: the keys keep
/// their size and move toward the rail, instead of leaving a stripe beside a
/// lone column. A 466pt-wide portrait keyboard at 314pt tall had 89pt keys,
/// one 92pt tool cell and a 12pt stripe; now the rail is 70pt, the keys sit
/// 18pt further right and the tools are two columns.
enum ToolColumnLayout {
    /// Narrowest cell worth splitting into two columns for.
    static let minimumCellWidth: CGFloat = 60

    struct Resolved: Equatable {
        var columns: Int
        var width: CGFloat
        var stripe: CGFloat
        /// Width taken from the backspace rail to fit two columns.
        var railTrim: CGFloat = 0
    }

    static func resolve(
        available: CGFloat, mode: ToolColumnConfig.SpareWidth, gap: CGFloat, railSlack: CGFloat = 0
    ) -> Resolved {
        let one = ToolColumnMetrics.width
        guard available > one else {
            return Resolved(columns: 1, width: max(available, 0), stripe: 0)
        }
        switch mode {
        case .widen:
            return Resolved(columns: 1, width: available, stripe: 0)
        case .oneColumn:
            return Resolved(columns: 1, width: one, stripe: available - one)
        case .twoColumns:
            let twoMinimum = minimumCellWidth * 2 + gap
            guard available >= twoMinimum else {
                let trim = twoMinimum - available
                if trim <= max(railSlack, 0) {
                    return Resolved(columns: 2, width: twoMinimum, stripe: 0, railTrim: trim)
                }
                return Resolved(columns: 1, width: one, stripe: available - one)
            }
            let width = min(available, one * 2 + gap)
            return Resolved(columns: 2, width: width, stripe: available - width)
        }
    }

    static func rowCount(itemCount: Int, columns: Int) -> Int {
        let columns = max(columns, 1)
        return (itemCount + columns - 1) / columns
    }

    /// Cell under a point in column coordinates, or nil past the last item.
    static func index(
        at point: CGPoint, offset: CGFloat, rowHeight: CGFloat,
        width: CGFloat, columns: Int, itemCount: Int
    ) -> Int? {
        let columns = max(columns, 1)
        guard let row = ToolColumnMetrics.index(
            atY: point.y, offset: offset, rowHeight: rowHeight,
            itemCount: rowCount(itemCount: itemCount, columns: columns)
        ) else { return nil }
        let column = min(max(Int(point.x / max(width / CGFloat(columns), 1)), 0), columns - 1)
        let index = row * columns + column
        return index < itemCount ? index : nil
    }
}

/// Sideways on a phone the keys are short (about 57pt on the Duo's cover
/// screen), so the 1.15 width cap left them narrow: 65pt keys beside two
/// 92pt tool cells and a 60pt empty stripe, the tool column taking nearly
/// half the keyboard. Here the keys widen until the room left over holds
/// exactly the tool column the setting asks for, so keys and tool cells
/// come out about the same size and no stripe is left. Past `maxKeyAspect`
/// keys read as slabs; whatever is still left stays a stripe.
enum LandscapeKeyWidening {
    static let maxKeyAspect: CGFloat = 1.6

    /// Key width (the backspace rail matches it) for one keyboard of
    /// three keys and a rail across `totalWidth`, never below `baseKeyWidth`.
    static func keyWidth(
        totalWidth: CGFloat,
        keyHeight: CGFloat,
        baseKeyWidth: CGFloat,
        minimumRailWidth: CGFloat,
        mode: ToolColumnConfig.SpareWidth,
        spacing: CGFloat
    ) -> CGFloat {
        let one = ToolColumnMetrics.width
        let toolWidth: CGFloat
        switch mode {
        case .widen: return baseKeyWidth
        case .oneColumn: toolWidth = one
        case .twoColumns: toolWidth = one * 2 + spacing
        }
        // Three keys, three gaps (the last before the rail), the rail, then
        // the gap before the tool column.
        let fitted = (totalWidth - toolWidth - spacing * 4) / 4
        let capped = min(fitted, keyHeight * maxKeyAspect)
        // A rail held at its minimum would not shrink with the keys, and the
        // sum above would no longer add up.
        guard capped > baseKeyWidth, capped >= minimumRailWidth else { return baseKeyWidth }
        return capped.rounded(.down)
    }
}

/// Geometry of the tool column's wheel. Each row is one key row tall
/// (`rowHeight` = key height + gap), so at rest its cells line up with the
/// letter rows and the space bar beside them.
enum ToolColumnMetrics {
    static let width: CGFloat = 92
    /// Height of the hide-keyboard bar pinned above the wheel, gap included.
    static let hideBarHeight: CGFloat = 30
    /// Height of the settings bar pinned below the wheel, gap included.
    static let settingsBarHeight: CGFloat = 30
    /// Movement under which a touch on the column is a tap, not a scroll.
    static let tapSlop: CGFloat = 10
    /// How far a flick carries on, in seconds of its release speed.
    static let momentum: CGFloat = 0.22

    /// The last row has no gap below it.
    static func contentHeight(itemCount: Int, rowHeight: CGFloat, gap: CGFloat) -> CGFloat {
        max(CGFloat(itemCount) * rowHeight - gap, 0)
    }

    static func maxOffset(itemCount: Int, rowHeight: CGFloat, gap: CGFloat, height: CGFloat) -> CGFloat {
        let overflow = contentHeight(itemCount: itemCount, rowHeight: rowHeight, gap: gap) - height
        guard overflow > 0 else { return 0 }
        // Rest on whole rows at the end too, so the last screen stays aligned.
        return (overflow / rowHeight).rounded(.up) * rowHeight
    }

    /// Row under `y` (column coordinates) when the wheel is scrolled by `offset`.
    static func index(atY y: CGFloat, offset: CGFloat, rowHeight: CGFloat, itemCount: Int) -> Int? {
        let raw = (y + offset) / rowHeight
        guard raw >= 0 else { return nil }
        let index = Int(raw)
        return index < itemCount ? index : nil
    }

    /// Offset while dragging: past either end the wheel gives way slowly.
    static func dragged(_ offset: CGFloat, maxOffset: CGFloat) -> CGFloat {
        if offset < 0 { return offset / 3 }
        if offset > maxOffset { return maxOffset + (offset - maxOffset) / 3 }
        return offset
    }

    /// Where a released wheel comes to rest: carried on by its speed (points
    /// per second, positive scrolls further down the list), snapped to a whole
    /// row, and kept inside the content.
    static func resting(offset: CGFloat, velocity: CGFloat, rowHeight: CGFloat, maxOffset: CGFloat) -> CGFloat {
        let projected = offset + velocity * momentum
        let snapped = (projected / rowHeight).rounded() * rowHeight
        return min(max(snapped, 0), maxOffset)
    }
}

/// The emoji the tool column offers, most-picked first. The order is worked
/// out when the keyboard appears, never while it is up, so an emoji does not
/// move while a thumb is reaching for it.
enum EmojiUsage {
    static let defaults = ["😂", "❤️", "👍", "🙏", "😭", "🔥", "😊", "🎉", "👀", "✨", "😅", "💯"]
    static let countsKey = "toolColumnEmojiCounts"
    static let visibleCount = 12

    static func ranked(counts: [String: Int], limit: Int = visibleCount) -> [String] {
        let pool = defaults + counts.keys.filter { !defaults.contains($0) }.sorted()
        let order = Dictionary(uniqueKeysWithValues: pool.enumerated().map { ($1, $0) })
        return pool
            .sorted { lhs, rhs in
                let l = counts[lhs] ?? 0, r = counts[rhs] ?? 0
                return l != r ? l > r : order[lhs]! < order[rhs]!
            }
            .prefix(max(limit, 0))
            .map { $0 }
    }
}

// MARK: - Emoji picker

/// The emoji the full picker offers, by category. Built from Unicode ranges
/// and kept to code points the system draws as emoji, so the list follows the
/// iOS version without a hand-kept table.
enum EmojiCatalog {
    struct Category: Identifiable, Equatable {
        let id: String
        let icon: String
        let emoji: [String]
    }

    static let recentID = "recent"

    private static func build(_ ranges: [ClosedRange<UInt32>], extra: [String] = []) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for string in extra where seen.insert(string).inserted { result.append(string) }
        for range in ranges {
            for value in range {
                guard let scalar = Unicode.Scalar(value),
                      scalar.properties.isEmojiPresentation else { continue }
                let string = String(Character(scalar))
                if seen.insert(string).inserted { result.append(string) }
            }
        }
        return result
    }

    static let categories: [Category] = [
        Category(id: "smileys", icon: "😀", emoji: build([
            0x1F600...0x1F637, 0x1F641...0x1F644, 0x1F910...0x1F915, 0x1F917...0x1F92F,
            0x1F970...0x1F97A, 0x1F9D0...0x1F9D0, 0x1FAE0...0x1FAE8,
            0x1F44B...0x1F450, 0x1F64C...0x1F64F, 0x1F590...0x1F596, 0x1F918...0x1F91F,
            0x1F932...0x1F933, 0x1FAF0...0x1FAF8, 0x1F4AA...0x1F4AA,
            0x1F466...0x1F469, 0x1F474...0x1F478, 0x1F47C...0x1F47C, 0x1F9D1...0x1F9D3,
            0x1F648...0x1F64A, 0x1F638...0x1F640, 0x1F47B...0x1F47F, 0x1F480...0x1F480,
            0x1F4A9...0x1F4A9, 0x1F916...0x1F916,
        ])),
        Category(id: "nature", icon: "🐻", emoji: build([
            0x1F400...0x1F43F, 0x1F980...0x1F9AE, 0x1F330...0x1F344, 0x1F490...0x1F490,
            0x1F33F...0x1F33F, 0x1FAB0...0x1FABD, 0x1F30D...0x1F31F, 0x1F308...0x1F308,
            0x2B50...0x2B50, 0x26A1...0x26A1, 0x2744...0x2744, 0x1F30A...0x1F30A,
        ])),
        Category(id: "food", icon: "🍔", emoji: build([
            0x1F345...0x1F37F, 0x1F950...0x1F96F, 0x1F9C0...0x1F9CB, 0x2615...0x2615,
            0x1FAD0...0x1FADB,
        ])),
        Category(id: "activity", icon: "⚽️", emoji: build([
            0x26BD...0x26BE, 0x1F3C0...0x1F3CA, 0x1F3A3...0x1F3BD, 0x1F94A...0x1F94F,
            0x1F3AF...0x1F3AF, 0x1F396...0x1F39F, 0x1F947...0x1F949, 0x1F3CF...0x1F3D3,
        ])),
        Category(id: "travel", icon: "🚗", emoji: build([
            0x1F680...0x1F6C5, 0x1F6EB...0x1F6FC, 0x1F3E0...0x1F3F0, 0x1F5FB...0x1F5FF,
            0x26F0...0x26FD,
        ])),
        Category(id: "objects", icon: "💡", emoji: build([
            0x1F4A1...0x1F4A1, 0x1F4BB...0x1F4FC, 0x1F50B...0x1F52E, 0x231A...0x231B,
            0x23F0...0x23F3, 0x1F380...0x1F393, 0x1F9F0...0x1F9FF, 0x1FA70...0x1FA7C,
        ])),
        Category(id: "symbols", icon: "❤️", emoji: build([
            0x1F493...0x1F49F, 0x1F9E1...0x1F9E1, 0x1F90D...0x1F90E, 0x1F5A4...0x1F5A4,
            0x1FA75...0x1FA77, 0x1F4AF...0x1F4AF, 0x1F4A2...0x1F4A8, 0x1F4AB...0x1F4AB,
            0x2705...0x2705, 0x274C...0x274C, 0x2728...0x2728, 0x2753...0x2757,
            0x1F534...0x1F539, 0x1F7E0...0x1F7EB, 0x2795...0x2797,
        ], extra: ["❤️"])),
    ]
}

/// Where everything in the emoji picker sits: a scrolling grid with each
/// category starting on a new row, and a bar along the bottom with ABC, the
/// category tabs and backspace.
struct EmojiPickerLayout: Equatable {
    static let preferredCellSize: CGFloat = 42
    static let barHeight: CGFloat = 40
    static let abcWidth: CGFloat = 52
    static let backspaceWidth: CGFloat = 48

    static let searchWidth: CGFloat = 40

    enum BarTarget: Equatable {
        case abc, search, backspace, category(Int)
    }

    let size: CGSize
    let sections: [[String]]
    let columns: Int
    let cellWidth: CGFloat
    let cellHeight: CGFloat
    /// First row of each section.
    let sectionStartRows: [Int]
    let rowCount: Int

    init(size: CGSize, sections: [[String]]) {
        self.size = size
        self.sections = sections
        let columns = max(Int(size.width / Self.preferredCellSize), 1)
        self.columns = columns
        cellWidth = size.width / CGFloat(columns)
        cellHeight = Self.preferredCellSize
        var starts: [Int] = []
        var row = 0
        for section in sections {
            starts.append(row)
            row += max((section.count + columns - 1) / columns, 1)
        }
        sectionStartRows = starts
        rowCount = row
    }

    var gridHeight: CGFloat { max(size.height - Self.barHeight, 0) }

    var maxOffset: CGFloat {
        max(CGFloat(rowCount) * cellHeight - gridHeight, 0)
    }

    func offset(forSection index: Int) -> CGFloat {
        guard sectionStartRows.indices.contains(index) else { return 0 }
        return min(CGFloat(sectionStartRows[index]) * cellHeight, maxOffset)
    }

    /// The section showing at the top of the grid.
    func section(atOffset offset: CGFloat) -> Int {
        let row = Int((offset + cellHeight / 2) / cellHeight)
        return sectionStartRows.lastIndex { $0 <= row } ?? 0
    }

    /// Emoji under a point in picker coordinates, if the point is on the grid.
    func emoji(at point: CGPoint, offset: CGFloat) -> String? {
        guard point.y >= 0, point.y < gridHeight, point.x >= 0, point.x < size.width else { return nil }
        let row = Int((point.y + offset) / cellHeight)
        let column = min(Int(point.x / cellWidth), columns - 1)
        guard let section = sectionStartRows.lastIndex(where: { $0 <= row }) else { return nil }
        let index = (row - sectionStartRows[section]) * columns + column
        return sections[section].indices.contains(index) ? sections[section][index] : nil
    }

    func barTarget(at point: CGPoint) -> BarTarget? {
        guard point.y >= gridHeight else { return nil }
        if point.x < Self.abcWidth { return .abc }
        if point.x < Self.abcWidth + Self.searchWidth { return .search }
        if point.x >= size.width - Self.backspaceWidth { return .backspace }
        let tabsStart = Self.abcWidth + Self.searchWidth
        let tabsWidth = size.width - tabsStart - Self.backspaceWidth
        guard !sections.isEmpty, tabsWidth > 0 else { return nil }
        let index = Int((point.x - tabsStart) / (tabsWidth / CGFloat(sections.count)))
        return .category(min(max(index, 0), sections.count - 1))
    }
}

/// Finds emoji by name. Names come from Unicode ("FACE WITH TEARS OF JOY"),
/// so they follow the system without a hand-kept table; a few everyday words
/// people search by ("lol", "love", "yes") are added on top.
enum EmojiSearch {
    /// Extra words for emoji whose Unicode name misses how people ask for them.
    static let aliases: [String: String] = [
        "😂": "lol laugh haha funny", "🤣": "lol laugh rofl haha funny",
        "😀": "happy smile grin", "😃": "happy smile", "😄": "happy smile laugh",
        "😁": "happy grin", "😊": "happy smile blush", "🙂": "smile ok",
        "😍": "love heart eyes crush", "🥰": "love hearts adore", "😘": "kiss love",
        "😗": "kiss", "😉": "wink", "😎": "cool sunglasses", "🤔": "think hmm",
        "🙄": "eyeroll whatever", "😏": "smirk", "😢": "sad cry tear",
        "😭": "sad cry sob tears", "😡": "angry mad rage", "😠": "angry mad",
        "😱": "scream shock scared omg", "😳": "flushed embarrassed blush",
        "😴": "sleep tired zzz", "🥱": "tired bored yawn", "🤮": "sick vomit gross",
        "🤢": "sick nausea gross", "🥳": "party birthday celebrate", "🤯": "mind blown wow",
        "🥺": "please puppy eyes", "😬": "awkward grimace yikes", "🤗": "hug",
        "🤫": "shh quiet secret", "🤐": "quiet secret zip", "😇": "angel innocent halo",
        "😅": "phew nervous sweat", "😆": "laugh haha", "🫠": "melt", "🥲": "sad happy",
        "💀": "dead skull lol", "💩": "poop", "🤡": "clown", "👻": "ghost boo",
        "❤️": "love heart red", "💔": "broken heart sad", "💕": "love hearts",
        "💖": "love heart sparkle", "💯": "hundred perfect 100", "🔥": "fire lit hot flame",
        "✨": "sparkles magic shiny stars", "🎉": "party celebrate congrats tada",
        "🎊": "party celebrate confetti", "🎂": "birthday cake", "🎁": "gift present birthday",
        "👍": "thumbs up yes like ok good", "👎": "thumbs down no dislike bad",
        "👏": "clap applause bravo", "🙏": "please thanks pray hope", "👋": "hi hello bye wave",
        "💪": "strong muscle flex", "👌": "ok perfect", "✌️": "peace victory",
        "🤞": "luck fingers crossed hope", "🙌": "hooray yay praise", "👀": "eyes look see",
        "✅": "check done yes ok", "❌": "no cross wrong x", "⭐": "star",
        "☕": "coffee tea", "🍺": "beer drink cheers", "🍻": "beers cheers drinks",
        "🍷": "wine drink", "🐶": "dog puppy", "🐱": "cat kitty", "🌈": "rainbow pride",
        "☀️": "sun sunny", "🌙": "moon night", "⚡": "lightning zap power",
        "🚀": "rocket launch ship", "💡": "idea light bulb", "💰": "money cash rich",
        "💸": "money spend cash", "🏠": "home house", "🚗": "car drive",
        "✈️": "plane flight travel", "📱": "phone mobile", "💻": "laptop computer",
    ]

    private static let ignored: Set<String> = ["with", "of", "and", "the", "a", "sign", "symbol"]

    /// Lowercase words of an emoji's Unicode name, without its aliases.
    static func nameWords(for emoji: String) -> [String] {
        var words: [String] = []
        for scalar in emoji.unicodeScalars {
            guard let name = scalar.properties.name, scalar.properties.isEmoji else { continue }
            words += name.lowercased()
                .split(whereSeparator: { $0 == " " || $0 == "-" })
                .map(String.init)
                .filter { !ignored.contains($0) }
        }
        return words
    }

    /// Lowercase words of an emoji's name and aliases.
    static func words(for emoji: String) -> [String] {
        var words = nameWords(for: emoji)
        let bare = emoji.replacingOccurrences(of: "\u{FE0F}", with: "")
        if let extra = aliases[emoji] ?? aliases[bare] ?? aliases[bare + "\u{FE0F}"] {
            words += extra.split(separator: " ").map(String.init)
        }
        return words
    }

    private static var cache: [String: (words: [String], nameLength: Int)] = [:]

    /// An emoji's words, and how many of them its Unicode name has. Ranking
    /// goes by the name alone, so aliases don't push 😂 behind 😹.
    private static func cachedWords(for emoji: String) -> (words: [String], nameLength: Int) {
        if let entry = cache[emoji] { return entry }
        let entry = (words: words(for: emoji), nameLength: nameWords(for: emoji).count)
        cache[emoji] = entry
        return entry
    }

    /// Emoji from `pool` whose words start with every word of `query`.
    /// Whole-word hits come before prefixes, short names before long ones
    /// ("cat" finds 🐈 before 😹), and otherwise the pool's own order holds,
    /// so the most-used emoji win a tie.
    static func results(for query: String, in pool: [String]) -> [String] {
        let terms = query.lowercased()
            .split(whereSeparator: { $0 == " " || $0 == "-" })
            .map(String.init)
        guard !terms.isEmpty else { return [] }
        var seen = Set<String>()
        var scored: [(emoji: String, exact: Int, length: Int, index: Int)] = []
        for (index, emoji) in pool.enumerated() where seen.insert(emoji).inserted {
            let (words, nameLength) = cachedWords(for: emoji)
            var allExact = true
            var matches = true
            for term in terms {
                if words.contains(term) { continue }
                if words.contains(where: { $0.hasPrefix(term) }) {
                    allExact = false
                } else {
                    matches = false
                    break
                }
            }
            guard matches else { continue }
            scored.append((emoji, allExact ? 0 : 1, nameLength, index))
        }
        scored.sort { ($0.exact, $0.length, $0.index) < ($1.exact, $1.length, $1.index) }
        return scored.map(\.emoji)
    }
}

/// Where everything in emoji search sits. It takes the tool column's place,
/// so the keys stay free to type the query: a field at the top, the matches
/// in a scrolling grid, and a Done bar at the foot.
struct EmojiSearchLayout: Equatable {
    static let fieldHeight: CGFloat = 36
    static let doneHeight: CGFloat = 32
    static let preferredCellSize: CGFloat = 40

    enum Target: Equatable {
        case field, done, emoji(String)
    }

    let size: CGSize
    let results: [String]
    let columns: Int
    let cellWidth: CGFloat
    let cellHeight: CGFloat

    init(size: CGSize, results: [String]) {
        self.size = size
        self.results = results
        columns = max(Int(size.width / Self.preferredCellSize), 1)
        cellWidth = size.width / CGFloat(columns)
        cellHeight = Self.preferredCellSize
    }

    var rowCount: Int { (results.count + columns - 1) / columns }

    var gridHeight: CGFloat { max(size.height - Self.fieldHeight - Self.doneHeight, 0) }

    var maxOffset: CGFloat { max(CGFloat(rowCount) * cellHeight - gridHeight, 0) }

    /// What a point in panel coordinates is on.
    func target(at point: CGPoint, offset: CGFloat) -> Target? {
        guard point.x >= 0, point.x < size.width, point.y >= 0, point.y < size.height else { return nil }
        if point.y < Self.fieldHeight { return .field }
        if point.y >= size.height - Self.doneHeight { return .done }
        let row = Int((point.y - Self.fieldHeight + offset) / cellHeight)
        let column = min(Int(point.x / cellWidth), columns - 1)
        let index = row * columns + column
        return results.indices.contains(index) ? .emoji(results[index]) : nil
    }
}

// MARK: - Shift

/// Shift and caps lock as plain values, so the native gesture suite and the
/// Quint model in formal/ShiftState.qnt can check the rules KeyboardState
/// applies. `isAutomatic` is true while the shift was raised by
/// autocapitalization rather than by the user.
struct ShiftLogic: Equatable {
    var isShifted = false
    var isCapsLocked = false
    var isAutomatic = false

    /// A shift tap: off → shift → caps lock → off. An automatic shift is
    /// dismissed instead of locked: turning it into caps lock would punish the
    /// common "no, lowercase" correction at the start of a sentence.
    mutating func toggle() {
        if isCapsLocked {
            isCapsLocked = false
            isShifted = false
        } else if isShifted && isAutomatic {
            isShifted = false
        } else if isShifted {
            isCapsLocked = true
        } else {
            isShifted = true
        }
        isAutomatic = false
    }

    /// A character was typed: a one-shot shift ends, caps lock stays.
    mutating func characterInserted() {
        if isShifted && !isCapsLocked {
            isShifted = false
        }
        isAutomatic = false
    }

    /// Autocapitalization asks for `shouldShift`. Caps lock and a shift the
    /// user pressed are deliberate choices and are left alone.
    mutating func autocapitalize(_ shouldShift: () -> Bool) {
        guard !isCapsLocked else { return }
        guard !(isShifted && !isAutomatic) else { return }
        let shift = shouldShift()
        isShifted = shift
        isAutomatic = shift
    }
}

// MARK: - Edit History

/// Undo and redo for what this keyboard typed or deleted. iOS gives keyboards
/// no access to the app's own undo, so the keyboard keeps its own record and
/// replays it through the text proxy. Typing a word and the space after it is
/// one step, like the system keyboard; a backspace run within a word is one.
struct EditHistory: Equatable {
    enum Edit: Equatable {
        case inserted(String)
        case deleted(String)
    }

    static let limit = 50

    private(set) var undoStack: [Edit] = []
    private(set) var redoStack: [Edit] = []

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// Whether the last step is still being typed or deleted one character
    /// at a time, so the next character can join it. A paste or a word
    /// delete is a step of its own.
    private var stepIsOpen = false

    mutating func recordInsert(_ text: String) {
        guard !text.isEmpty else { return }
        redoStack.removeAll()
        if text.count == 1, stepIsOpen,
           case .inserted(let previous)? = undoStack.last,
           let last = previous.last, !last.isWhitespace {
            undoStack[undoStack.count - 1] = .inserted(previous + text)
        } else {
            push(.inserted(text))
        }
        stepIsOpen = text.count == 1
    }

    mutating func recordDelete(_ text: String) {
        guard !text.isEmpty else { return }
        redoStack.removeAll()
        if text.count == 1, stepIsOpen,
           case .deleted(let previous)? = undoStack.last,
           let first = previous.first,
           !(text.first!.isWhitespace && !first.isWhitespace) {
            undoStack[undoStack.count - 1] = .deleted(text + previous)
        } else {
            push(.deleted(text))
        }
        stepIsOpen = text.count == 1
    }

    /// The step to reverse, moved onto the redo stack.
    mutating func takeUndo() -> Edit? {
        stepIsOpen = false
        guard let edit = undoStack.popLast() else { return nil }
        redoStack.append(edit)
        return edit
    }

    /// The step to repeat, moved back onto the undo stack.
    mutating func takeRedo() -> Edit? {
        stepIsOpen = false
        guard let edit = redoStack.popLast() else { return nil }
        undoStack.append(edit)
        return edit
    }

    mutating func reset() {
        stepIsOpen = false
        undoStack.removeAll()
        redoStack.removeAll()
    }

    private mutating func push(_ edit: Edit) {
        undoStack.append(edit)
        if undoStack.count > Self.limit {
            undoStack.removeFirst(undoStack.count - Self.limit)
        }
    }
}

/// The keyboard layout each finger is read in, fixed when it lands.
///
/// Every touch sample used to be measured against the layout as it stood at
/// that sample. On a wide landscape screen that layout depends on the strips
/// iOS leaves beside the input view, which the controller re-measures on
/// every layout pass. When a keystroke's layout pass read the strips
/// differently (68pt, then 0, then 68pt again), the canvas slid sideways under
/// a finger that never moved: a tap on "s" read as a swipe right (">") or a
/// swipe out and back (a capital "S"). A finger now keeps the layout it
/// landed in until it lifts.
struct TouchFrames<Touch: Hashable, Frame> {
    private(set) var frames: [Touch: Frame] = [:]
    /// Fingers that never reported a lift (their view went away) are dropped
    /// past this many, so the table can't grow without bound.
    static var limit: Int { 10 }

    /// A finger landed: it is read in `frame` until it lifts.
    @discardableResult
    mutating func began(_ touch: Touch, in frame: Frame) -> Frame {
        if frames.count >= Self.limit { frames.removeAll() }
        frames[touch] = frame
        return frame
    }

    /// The frame a finger landed in, or nil for one that was never taken up.
    func frame(for touch: Touch) -> Frame? {
        frames[touch]
    }

    /// The finger lifted or was cancelled: its last sample is read in the
    /// frame it landed in, which is then forgotten.
    mutating func ended(_ touch: Touch) -> Frame? {
        frames.removeValue(forKey: touch)
    }

    mutating func removeAll() {
        frames.removeAll()
    }

    /// Forgets fingers UIKit no longer tracks, whose lift never arrived.
    mutating func keepOnly(_ live: Set<Touch>) {
        guard frames.keys.contains(where: { !live.contains($0) }) else { return }
        frames = frames.filter { live.contains($0.key) }
    }
}

/// Lines across the keyboard's window on which iOS reports touchdowns that
/// were really somewhere past them.
///
/// On the iPhone Duo's inner display a finger landing beyond some line was
/// reported on that line for its touchdown and at its true place from the
/// next sample on: ten taps on the right half's backspace all "began" 33pt
/// short of the rail at the tap's own height (build 133's report). The
/// suspect is a keyboard scene iOS still sizes for the outer screen, which
/// would pin anything past 678pt across or 466pt down, so the lower key
/// rows as well as the rail. A touchdown on such a line can't be trusted:
/// it is held back and the finger is read from its next sample.
///
/// A line is known two ways: the window reaches past its own screen (the
/// screen's far edge is then a line), or a touchdown was seen to jump off
/// it faster than a finger moves.
struct PinnedTouchdowns: Equatable {
    /// A touchdown this close to a line is on it.
    static var tolerance: CGFloat { 0.75 }
    /// A jump moves the finger at least this far along an axis for the
    /// touchdown's place on that axis to count as a line.
    static var learnedAxisShift: CGFloat { 5 }
    static var maxLines: Int { 6 }

    private(set) var xLines: [CGFloat] = []
    private(set) var yLines: [CGFloat] = []

    var isEmpty: Bool { xLines.isEmpty && yLines.isEmpty }

    /// The window as it sits on its screen. Where it reaches past the
    /// screen's far edges, those edges are lines.
    mutating func noteWindow(origin: CGPoint, size: CGSize, screen: CGSize) {
        guard screen.width > 1, screen.height > 1 else { return }
        if origin.x + size.width > screen.width + 1 { Self.add(screen.width - origin.x, to: &xLines) }
        if origin.y + size.height > screen.height + 1 { Self.add(screen.height - origin.y, to: &yLines) }
    }

    /// A touchdown at `touchdown` whose next sample was at `next`, a jump
    /// no finger makes (see `TouchSequencer.touchdownWasMisplaced`).
    mutating func learn(touchdown: CGPoint, next: CGPoint) {
        if abs(next.x - touchdown.x) >= Self.learnedAxisShift { Self.add(touchdown.x, to: &xLines) }
        if abs(next.y - touchdown.y) >= Self.learnedAxisShift { Self.add(touchdown.y, to: &yLines) }
    }

    /// Whether a touchdown here, in the window's coordinates, sits on a line.
    func isPinned(_ point: CGPoint) -> Bool {
        xLines.contains { abs($0 - point.x) <= Self.tolerance }
            || yLines.contains { abs($0 - point.y) <= Self.tolerance }
    }

    mutating func reset() {
        xLines = []
        yLines = []
    }

    // Static: an instance method taking one of its own arrays `inout` is an
    // overlapping access to `self`.
    private static func add(_ value: CGFloat, to lines: inout [CGFloat]) {
        guard value.isFinite, !lines.contains(where: { abs($0 - value) <= tolerance }) else { return }
        lines.append(value)
        if lines.count > maxLines { lines.removeFirst(lines.count - maxLines) }
    }
}

/// Stops a measured value that keeps flipping from re-laying out the
/// keyboard forever.
///
/// The controller measures the strips beside the input view (and the height
/// it was given) on every layout pass and hands changes to SwiftUI, whose
/// redraw causes another layout pass. When a reading flips back and forth
/// (the strips were seen reading 68pt, 0, 68pt...), that loop never settles:
/// the main thread stays busy, the keys stop answering, and iOS gives up on
/// the keyboard and swaps in its own, with no crash report. Past `limit`
/// changes inside `window` seconds the value is held where it is until
/// `reset()` (the keyboard's next appearance).
struct ChurnGuard {
    let limit: Int
    let window: TimeInterval
    private(set) var changes: [TimeInterval] = []
    private(set) var isTripped = false

    init(limit: Int = 8, window: TimeInterval = 2) {
        self.limit = limit
        self.window = window
    }

    /// Asks to apply a change at time `now`. False once the value has
    /// changed too often: leave it as it is.
    mutating func allowChange(at now: TimeInterval) -> Bool {
        guard !isTripped else { return false }
        changes = changes.filter { now - $0 < window }
        guard changes.count < limit else {
            isTripped = true
            changes.removeAll()
            return false
        }
        changes.append(now)
        return true
    }

    mutating func reset() {
        changes.removeAll()
        isTripped = false
    }
}

/// A key grid that is on screen somewhere other than where its touches are
/// being read.
///
/// The keys are drawn by SwiftUI and hit-tested from numbers worked out again
/// for each touch. The two are built from the same inputs, but they have come
/// apart more than once: a resize SwiftUI had not caught up with, a strip
/// beside the input view measured differently between two passes. Each time
/// taps landed on the wrong key until the keyboard was reopened. So every
/// finger that lands is checked against where the grid under it really is on
/// screen, and when the two differ the finger is read where the keys are
/// drawn: what is on screen is what the thumb aimed at.
struct LayoutDrift: Equatable {
    /// The grid's frame as touches are about to be read.
    let expected: CGRect
    /// The grid's frame as drawn, in the same space.
    let drawn: CGRect

    /// Differences below this are rounding, not drift.
    static let tolerance: CGFloat = 1.5

    /// Nil when the grid is drawn where touches expect it, or when `drawn`
    /// can't be trusted: missing, empty, or so far from the expected size
    /// that it is a view mid-teardown rather than the keys on screen.
    static func check(expected: CGRect, drawn: CGRect?) -> LayoutDrift? {
        guard let drawn,
              expected.width > 1, expected.height > 1,
              drawn.minX.isFinite, drawn.minY.isFinite,
              drawn.width.isFinite, drawn.height.isFinite,
              drawn.width > expected.width * 0.5, drawn.width < expected.width * 2,
              drawn.height > expected.height * 0.5, drawn.height < expected.height * 2
        else { return nil }
        let off = max(
            abs(drawn.minX - expected.minX), abs(drawn.minY - expected.minY),
            abs(drawn.maxX - expected.maxX), abs(drawn.maxY - expected.maxY)
        )
        return off > tolerance ? LayoutDrift(expected: expected, drawn: drawn) : nil
    }

    /// Moves a point on the drawn keys to the same spot of the expected
    /// layout, so the key under the finger is the key that is hit.
    func corrected(_ point: CGPoint) -> CGPoint {
        CGPoint(
            x: expected.minX + (point.x - drawn.minX) * expected.width / drawn.width,
            y: expected.minY + (point.y - drawn.minY) * expected.height / drawn.height
        )
    }

    /// Of two halves, the one `x` belongs to: the nearer drawn grid.
    static func isNearer(_ x: CGFloat, to a: CGRect, than b: CGRect) -> Bool {
        func gap(_ r: CGRect) -> CGFloat { max(r.minX - x, x - r.maxX, 0) }
        return gap(a) <= gap(b)
    }

    var summary: String {
        func f(_ v: CGFloat) -> String { String(format: "%.1f", v) }
        func r(_ rect: CGRect) -> String { "(\(f(rect.minX)),\(f(rect.minY)) \(f(rect.width))x\(f(rect.height)))" }
        return "drawn \(r(drawn)) read \(r(expected))"
    }
}

/// Saved notes about single touches that went wrong, for the app's report.
///
/// It must never amount to a record of what was typed, and key positions
/// spell text as well as characters do. So there is no log of touches at
/// all: a glitch is one sentence of geometry about one touch (how far the
/// keyboard moved, how far the finger moved, what it was read as), with no
/// key, no character and nothing about the touches around it.
struct GlitchLog {
    /// Saved glitches, oldest first.
    private(set) var glitches: [String] = []
    /// A touch that may be about to type something it shouldn't, and until
    /// when that holds.
    private var suspicion: (reason: String, kind: String, until: TimeInterval)?
    private var lastSaved: [String: TimeInterval] = [:]
    /// Whether a character was typed since the last delete.
    private var typedSinceDelete = false
    /// The contact now on the unsplit keyboard's rail, landed just after a
    /// key: its radius and how long after.
    private var unsplitRailContact: (radius: CGFloat, sinceKeyLift: TimeInterval)?

    /// A rail contact deleting what was typed this soon after a key was let
    /// go is saved: it may be the hand, not the thumb (#135).
    static let unsplitDeleteWindow: TimeInterval = 1
    /// Typo fixing looks the same, so these are spaced out to leave room in
    /// the report for other kinds.
    static let unsplitDeleteInterval: TimeInterval = 60

    /// The newest this many are kept; older ones drop off the front.
    static let glitchLimit = 40
    /// The same kind of glitch is saved at most this often.
    static let repeatInterval: TimeInterval = 3

    init(glitches: [String] = []) {
        self.glitches = Array(glitches.suffix(Self.glitchLimit))
    }

    /// Which screen the keyboard thinks it is on, for each entry's header
    /// (#149): sizes and timings of the keyboard itself, nothing about a
    /// touch. `sceneScreen` is the window scene's screen, nil before there
    /// is a window.
    static func screenContext(
        sceneScreen: CGSize?,
        mainScreen: CGSize,
        orientation: String,
        heightCap: CGFloat?,
        sinceAppeared: TimeInterval?
    ) -> String {
        func size(_ s: CGSize) -> String { String(format: "%.0fx%.0f", s.width, s.height) }
        return "scene screen \(sceneScreen.map(size) ?? "unknown") main screen \(size(mainScreen))"
            + " orientation \(orientation)"
            + " height cap \(heightCap.map { String(format: "%.0f", $0) } ?? "none")"
            + " shown \(sinceAppeared.map { String(format: "%.1fs", $0) } ?? "unknown") ago"
    }

    /// What to store once `entry` is saved: the entries stored right now,
    /// which the app's Clear may have emptied while this keyboard was still
    /// running, plus `entry`. Writing the keyboard's own copy instead put
    /// every cleared entry back on the next save.
    static func appending(_ entry: String, to stored: [String]) -> [String] {
        Array((stored + [entry]).suffix(glitchLimit))
    }

    /// The touch described by `reason` is only a glitch if it goes on to
    /// type a character within `window` seconds rather than delete one.
    mutating func suspect(_ reason: String, kind: String, at time: TimeInterval, window: TimeInterval = 1) {
        suspicion = (reason, kind, time + window)
    }

    /// A character was typed (which one is never passed in). Returns
    /// whether a suspected touch was saved as a glitch.
    @discardableResult
    mutating func typed(at time: TimeInterval, header: String) -> Bool {
        typedSinceDelete = true
        guard let pending = suspicion, time <= pending.until else {
            suspicion = nil
            return false
        }
        suspicion = nil
        return save("\(pending.reason); it typed a character", kind: pending.kind, at: time, header: header)
    }

    /// A finger came down on the unsplit keyboard's rail. `sinceKeyLift`
    /// is 0 while a finger is still on a key, nil when no key came before.
    mutating func unsplitRailLanded(radius: CGFloat, sinceKeyLift: TimeInterval?) {
        unsplitRailContact = sinceKeyLift.flatMap {
            $0 >= 0 && $0 < Self.unsplitDeleteWindow ? (radius, $0) : nil
        }
    }

    /// That finger's gesture is over.
    mutating func unsplitRailReleased() {
        unsplitRailContact = nil
    }

    /// Backspace or a word delete went through: nothing wrong was typed.
    /// Returns whether it was saved as a rail contact deleting what had just
    /// been typed. The entry holds the contact's size and timing only.
    @discardableResult
    mutating func deleted(at time: TimeInterval = 0, header: String = "") -> Bool {
        suspicion = nil
        let contact = typedSinceDelete ? unsplitRailContact : nil
        typedSinceDelete = false
        unsplitRailContact = nil
        guard let contact else { return false }
        return save(
            String(
                format: "Backspace on the unsplit rail deleted a character just typed: contact radius %.0fpt, %.2fs after a key was let go",
                contact.radius, contact.sinceKeyLift
            ),
            kind: "unsplit rail delete", at: time, header: header, every: Self.unsplitDeleteInterval
        )
    }

    /// Saves `reason`. False when the same kind of glitch was saved less
    /// than `interval` ago.
    @discardableResult
    mutating func save(
        _ reason: String,
        kind: String,
        at time: TimeInterval,
        header: String,
        every interval: TimeInterval = GlitchLog.repeatInterval
    ) -> Bool {
        if let last = lastSaved[kind], time - last >= 0, time - last < interval { return false }
        lastSaved[kind] = time
        glitches.append("\(reason)\n  \(header)")
        if glitches.count > Self.glitchLimit {
            glitches.removeFirst(glitches.count - Self.glitchLimit)
        }
        return true
    }

    mutating func clear() {
        glitches.removeAll()
        suspicion = nil
        typedSinceDelete = false
        unsplitRailContact = nil
        lastSaved.removeAll()
    }
}

/// What was on screen when a finger was aimed, as opposed to what is there
/// the instant it lands.
///
/// A touch is measured inside the keyboard's own view and read against a
/// layout for that view's size. When iOS moves or resizes the view right as
/// a finger comes down, the finger is read against a keyboard its owner
/// never saw: a press on backspace lands on the key beside it. A thumb takes
/// longer than `reactionTime` to re-aim, so a finger that lands sooner than
/// that after a change is read against what was there before the change.
struct AimHistory<Shown: Equatable> {
    static var reactionTime: TimeInterval { 0.15 }

    private var current: (value: Shown, since: TimeInterval)?
    /// The last thing that stayed on screen for `reactionTime`.
    private var stable: Shown?

    /// Records what is on screen now. Called often, so a change is noticed
    /// near the time it happens.
    mutating func observe(_ shown: Shown, at time: TimeInterval) {
        guard let was = current else {
            current = (shown, time)
            return
        }
        guard was.value != shown else { return }
        if time - was.since >= Self.reactionTime { stable = was.value }
        current = (shown, time)
    }

    /// What a finger landing at `time` was aimed at, given what is there
    /// now.
    mutating func aimed(live: Shown, at time: TimeInterval) -> Shown {
        // What was there before any change this call is the first to see.
        let before = current.flatMap { time - $0.since >= Self.reactionTime ? $0.value : stable }
        let changedNow = current.map { $0.value != live } ?? false
        observe(live, at: time)
        if changedNow { return before ?? live }
        guard let now = current, time - now.since < Self.reactionTime else { return live }
        return stable ?? live
    }
}

/// Notices one character coming out again and again: ")))))))" typed while
/// the thumb was pressing backspace. It is told only whether each
/// character repeats the one before it and how it was made, never which
/// character it is, so the report can say "the same character, five
/// times, each a swipe" without saying what was typed.
struct RunawayWatch {
    /// This many of the same character in a row...
    static let count = 4
    /// ...each this soon after the one before, is a runaway.
    static let gap: TimeInterval = 1.5

    private var run: [(time: TimeInterval, how: String)] = []

    /// A character was typed. `repeatsLast` is whether it is the same as the
    /// character typed just before it (whitespace never counts). Returns how
    /// each character of the run was made when a run reaches `count`.
    mutating func typed(at time: TimeInterval, repeatsLast: Bool, how: String) -> [String]? {
        if !repeatsLast || run.last.map({ time - $0.time < 0 || time - $0.time > Self.gap }) ?? true {
            // A new run starts with this character.
            run = []
        }
        run.append((time, how))
        guard run.count >= Self.count else { return nil }
        defer { run.removeAll() }
        return run.map(\.how)
    }

    /// A delete breaks the run.
    mutating func deleted() {
        run.removeAll()
    }

    /// The glitch report's sentence for a run.
    static func describe(_ hows: [String]) -> String {
        let counts = Dictionary(grouping: hows, by: { $0 }).mapValues(\.count)
        let each = counts.sorted { $0.value > $1.value }
            .map { "\($0.value)x \($0.key)" }
            .joined(separator: "; ")
        return "The same character was typed \(hows.count) times in a row, each within \(String(format: "%.1f", gap))s of the last: \(each)"
    }
}

/// How far each launch of the keyboard got, kept between launches so a
/// keyboard that never showed can say so the next time it does.
///
/// When iOS reserves the keyboard's space but nothing draws in it (the field
/// moves up over an empty area until the user cycles keyboards), the process
/// was still launching, stuck, or killed. None of those leaves a glitch entry
/// on its own, because the code that would write one never ran. So each step
/// of a launch is written down as it happens, and the next launch reads the
/// last one back. Only lifecycle steps and timings are kept: nothing about a
/// touch, a key or the text.
struct LaunchDiary: Equatable {
    enum Stage: String {
        case loaded, willAppear, didAppear, drawn, left

        var words: String {
            switch self {
            case .loaded: return "loading its view"
            case .willAppear: return "being told it would appear"
            case .didAppear: return "appearing (the keys never drew)"
            case .drawn: return "drawing its keys"
            case .left: return "being put away"
            }
        }
    }

    /// The process this launch ran in.
    var pid: Int32
    var stage: Stage
    /// Wall-clock time the view loaded, seconds since 1970.
    var loadedAt: TimeInterval
    /// Seconds from loading to `stage`.
    var stageAfter: TimeInterval
    /// Seconds from loading to the first appearance, once there was one.
    var appearedAfter: TimeInterval?

    static let defaultsKey = "launchDiary"
    /// A first draw that takes longer than this after loading is worth a
    /// glitch entry: iOS gives up on a keyboard that is slow to come up.
    static let slowLaunch: TimeInterval = 1.5
    /// How long after appearing the keys must have drawn.
    static let drawDeadline: TimeInterval = 1.0

    static func started(pid: Int32, at time: TimeInterval) -> LaunchDiary {
        LaunchDiary(pid: pid, stage: .loaded, loadedAt: time, stageAfter: 0, appearedAfter: nil)
    }

    /// Moves on to `stage` at wall-clock `time`.
    mutating func reach(_ stage: Stage, at time: TimeInterval) {
        self.stage = stage
        stageAfter = max(0, time - loadedAt)
        if stage == .didAppear, appearedAfter == nil {
            appearedAfter = stageAfter
        }
    }

    var encoded: [String: Any] {
        var out: [String: Any] = [
            "pid": Int(pid), "stage": stage.rawValue, "loadedAt": loadedAt, "stageAfter": stageAfter,
        ]
        if let appearedAfter { out["appearedAfter"] = appearedAfter }
        return out
    }

    init(pid: Int32, stage: Stage, loadedAt: TimeInterval, stageAfter: TimeInterval, appearedAfter: TimeInterval?) {
        self.pid = pid
        self.stage = stage
        self.loadedAt = loadedAt
        self.stageAfter = stageAfter
        self.appearedAfter = appearedAfter
    }

    init?(_ stored: [String: Any]?) {
        guard let stored,
              let pid = stored["pid"] as? Int,
              let raw = stored["stage"] as? String, let stage = Stage(rawValue: raw),
              let loadedAt = stored["loadedAt"] as? Double,
              let stageAfter = stored["stageAfter"] as? Double else { return nil }
        self.init(pid: Int32(truncatingIfNeeded: pid), stage: stage, loadedAt: loadedAt,
                  stageAfter: stageAfter, appearedAfter: stored["appearedAfter"] as? Double)
    }

    /// What to report about the launch before this one, read by a new
    /// process: nil when it drew its keys or was put away normally.
    static func unfinished(_ previous: LaunchDiary?, currentPID: Int32) -> String? {
        guard let previous, previous.pid != currentPID else { return nil }
        switch previous.stage {
        case .drawn, .left: return nil
        case .loaded, .willAppear, .didAppear:
            return String(
                format: "The keyboard's last launch ended before its keys drew: it got as far as %@, %.1fs after loading, then its process was gone (killed by iOS or crashed)",
                previous.stage.words, previous.stageAfter
            )
        }
    }

    /// What to report once the keys first draw: nil unless that took longer
    /// than `slowLaunch` from loading.
    func slowFirstDraw() -> String? {
        guard stage == .drawn, stageAfter > Self.slowLaunch else { return nil }
        let appeared = appearedAfter.map { String(format: "%.1fs", $0) } ?? "unknown"
        return String(format: "The keyboard took %.1fs from loading to drawing its keys (appeared after %@)",
                      stageAfter, appeared)
    }
}
