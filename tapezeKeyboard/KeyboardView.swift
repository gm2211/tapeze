import SwiftUI
import UIKit
import Combine

// MARK: - Main Keyboard View

struct KeyboardView: View {
    @ObservedObject var state: KeyboardState
    let onCharacter: (String) -> Void
    let onBackspace: () -> Void
    let onDeleteWord: () -> Void
    /// A short swipe on backspace: deletes back to the nearest symbol
    /// instead of the whole word (see `WordPart`). Holds and swipe-and-return
    /// still delete whole words.
    var onDeleteWordPart: (() -> Void)? = nil
    let onDeleteLine: () -> Void
    let onEnter: () -> Void
    let onMoveCursor: (Int) -> Void
    /// Moves the cursor by whole words: negative is left, positive right.
    var onMoveCursorByWord: (Int) -> Void = { _ in }
    /// Moves the cursor a line up (negative) or down, from the space-bar
    /// joystick.
    var onMoveCursorByLine: (Int) -> Void = { _ in }
    let onNextKeyboard: (() -> Void)?
<<<<<<< HEAD
    /// Set when this view is one half of the landscape split keyboard. It pins
    /// the backspace/return rail to a side regardless of the saved preference,
    /// so both halves can face their rails toward the middle of the screen.
    var commandBarSideOverride: Bool? = nil
=======
    /// Undo, redo and copy from the tool column.
    var onToolAction: (ToolColumnAction) -> Void = { _ in }
    var onDictation: (() -> Void)? = nil
    /// Opens the app's Left column settings (long-press on the column).
    var onOpenToolSettings: (() -> Void)? = nil
    /// Opens the app on its settings (the settings bar under the column).
    var onOpenSettings: (() -> Void)? = nil
    /// True in the keyboard extension, whose controller delivers touches
    /// through `KeyboardState.touchHandler` instead of a SwiftUI overlay.
    var usesHostTouchSurface: Bool = false
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda

    @State private var keyRegions: [GridPosition: CGRect] = [:]
    @State private var spaceBarRegion: CGRect = .zero
    @State private var spaceBarGutterRegion: CGRect = .zero
    @State private var globeRegion: CGRect = .zero
    @State private var gestureEngine = GestureEngine()
    /// The layout the engine's hit regions were last built from. A reference
    /// so checking it on every touch never re-renders the keyboard.
    @State private var registeredHitLayout = RegisteredHitLayout()
    @State private var activeBridge: ActiveBridge = .none
    /// Where the gesture on the keys came down, for the glitch recorder.
    @State private var gestureStart: CGPoint = .zero
    /// How the finger driving the current gesture was first heard of, for
    /// the glitch report (see `landingNote`).
    @State private var gestureLanding: String?
    @State private var backspacePath: [CGPoint] = []
    @State private var backspaceScrub = BackspaceScrubTracker()
    @State private var backspaceRepeater = BackspaceRepeater()
    @State private var spaceCursor = SpaceCursorTracker()
    @State private var joystick = SpaceJoystickModel()
    @State private var currentKeySide: CGFloat = 1
    @State private var longPressTask: DispatchWorkItem?
    @State private var longPressTriggered = false
    /// Starts dictation once the mic key has been held long enough.
    @State private var micHoldTask: DispatchWorkItem?
    /// Where the finger came down on the mic key, while it is held.
    @State private var micHoldStart: CGPoint?
    /// The accent strip open under a held finger, if any.
    @State private var holdPicker: HoldPicker?
    /// Where the finger last settled. The hold timer restarts whenever the
    /// finger moves away from it, so it only fires once the finger is still.
    @State private var holdAnchor: CGPoint = .zero
    /// The tool column's scroll position, pressed row and scroll bar state.
    /// Held as a plain reference, not observed here, so a drag redraws only
    /// the column and not the whole keyboard on every finger sample.
    @State private var toolWheel = ToolWheelModel()
    @State private var toolOffsetLoaded = false
    /// Wheel offset and finger height when the current column touch began.
    @State private var toolDragStart: (offset: CGFloat, y: CGFloat)?
    /// Recent finger heights on the column, for the release speed.
    @State private var toolSamples: [(y: CGFloat, time: TimeInterval)] = []
    @State private var toolDidScroll = false
    /// Whether the current column touch came down on the hide bar.
    @State private var toolTouchOnHideBar = false
    @State private var toolTouchOnSettingsBar = false
    @State private var toolSettleToken = 0
    /// Fires when a finger rests on the column, to open its settings.
    @State private var toolHoldTask: DispatchWorkItem?
    @State private var emojiPicker = EmojiPickerModel()
    @State private var emojiDragStart: (offset: CGFloat, y: CGFloat)?
    @State private var emojiSamples: [(y: CGFloat, time: TimeInterval)] = []
    @State private var emojiDidScroll = false
    /// The tool column touch in progress landed on emoji search.
    @State private var toolTouchIsSearch = false
    /// Which finger drives the current logical gesture, and where it is.
    @State private var touchSequencer = TouchSequencer<ObjectIdentifier>()
    /// Horizontal shift applied to each finger that landed on the split
    /// keyboard's mirror half, so it is read as the same spot on the primary
    /// half. Fixed at touchdown so a swipe keeps its direction and length.
    @State private var splitTouchOffsets: [ObjectIdentifier: CGFloat] = [:]
    /// While a gesture is finished because the next finger landed: how long
    /// its own finger had been silent, for the glitch report.
    @State private var rolloverSilence: TimeInterval?
    /// A finger silent this long when the next one lands has probably
    /// lifted without its lift reaching the keyboard.
    static let silentFingerThreshold: TimeInterval = 0.6
    /// The layout each finger landed in, kept until it lifts. A reference so
    /// touches never re-render the keyboard.
    @State private var touchFrames = TouchFrameStore()
    /// Whether the logical gesture being typed came down on the split
    /// keyboard's mirror half. Each half has its own layer, so the gesture's
    /// keys are read on the layer of the half it was typed on.
    @State private var gestureHalfIsMirror = false
    /// Shift from hit-test space back to where the finger really is, for the
    /// finger that just landed. The trail stores real positions, so a trail
    /// already drawn on one half stays there when the next tap lands on the
    /// other half (shifting the whole trail view moved it across).
    @State private var pendingTrailOffsetX: CGFloat = 0
    /// The same shift for the gesture currently drawing its trail.
    @State private var activeTrailOffsetX: CGFloat = 0
    /// Whether the last layout pass drew two halves, for the globe toggle.
    @State private var isSplitShown = false
    /// Fingers dragging a split half while repositioning.
    @State private var repositionDrags: [ObjectIdentifier: RepositionDrag] = [:]
    /// The finger that held the globe to start repositioning; it can drag
    /// its half straight away, and lifting it doesn't end repositioning.
    @State private var repositionHoldTouch: ObjectIdentifier?

    private let gridRows = 3
    private let gridCols = 3
    /// MessagEase leaves 2pt between keys, including above the space row.
    private let spacing: CGFloat = 2
    private let maxTrailDisplayPoints = 42
    private let minTrailPointDistance: CGFloat = 7
    private let numberHoldDuration: TimeInterval = 0.6
    /// How long a finger must rest at the end of a swipe to open that
    /// letter's accents. Shorter than the touchdown hold: the finger has
    /// already committed to a letter, and a normal swipe lifts without a pause.
    private let swipeHoldDuration: TimeInterval = 0.45
    /// Movement that counts as the finger leaving where it settled.
    private let holdStillnessRadius: CGFloat = 10
    /// How long the globe must be held to start moving the split halves.
    private let globeRepositionHoldDuration: TimeInterval = 0.5

    /// The layout for an input view of `viewSize`. Split on iOS 26, where the
    /// keyboard sits in a tray that runs to the screen edges, the layout is
    /// done on a canvas widened into the strips beside the input view, and
    /// drawn shifted left by `reach.left`; touches are shifted right by it.
    private func canvasLayout(
        viewSize: CGSize,
        bleed: SplitHalfOffsets
    ) -> (g: KeyboardGeometry, reach: TrayReach) {
        let base = layoutGeometry(size: viewSize, bleed: bleed)
        guard #available(iOS 26, *), base.splitMirror != nil else { return (base, .zero) }
        let reach = TrayReach.make(bleed: bleed)
        guard reach.total > 0 else { return (base, .zero) }
        let canvas = CGSize(width: max(viewSize.width, 1) + reach.total, height: viewSize.height)
        // Keys with a shape the user picked keep it; the reach only moves
        // the halves out to the tray's edges.
        let g = layoutGeometry(
            size: canvas,
            splitOverride: state.splitKeyAspect == nil
                ? TrayReach.grow(base.splitSizing, reach: reach.total, keyHeight: base.keyHeight)
                : nil,
            bleed: reach.remaining(of: bleed)
        )
        return (g, reach)
    }

    private func layoutGeometry(
        size: CGSize,
        splitOverride: SplitSizing? = nil,
        bleed: SplitHalfOffsets? = nil
    ) -> KeyboardGeometry {
        let totalWidth = max(size.width, 1)
        let totalHeight = max(size.height, 1)

        let minimumControlExtent: CGFloat = 60
        /// Floor for very short keyboards so the bar stays a usable target.
        let minimumSpaceBarHeight: CGFloat = 56
        /// Space bar height as a multiple of one key row. MessagEase draws four equal
        /// 72pt rows, so the space row matches a key row.
        let spaceBarRowRatio: CGFloat = 1.0
        /// Keys and the command column share the width in four equal columns.
        /// Holding keys to MessagEase's 78:72 shape left 84pt empty on the
        /// left of a 402pt iPhone (122pt on a Pro Max), which reviewers read
        /// as wasted space. Keys now stretch to fill a phone's width; the cap
        /// only stops them turning into slabs on very wide screens, where
        /// the split keyboard is the better fit.
        /// 1.6 made keys look like wide slabs once the tool column took
        /// its share; 1.15 keeps them close to MessagEase's 78:72, and the
        /// width left over widens the tool column.
        let maxKeyAspectRatio: CGFloat = 1.15
        // Solve for the row height so that `gridRows` key rows plus a space bar
        // sized at `spaceBarRowRatio` key rows, plus the inter-row spacing
        // (including the gap above the space row), exactly fill the available height.
        let keyHeightByRowRatio = max(
            (totalHeight - spacing * CGFloat(gridRows)) / (CGFloat(gridRows) + spaceBarRowRatio),
            1
        )
        let keyHeightBySpaceFloor = max(
            (totalHeight - spacing * CGFloat(gridRows) - minimumSpaceBarHeight) / CGFloat(gridRows),
            1
        )
        let keyHeight = min(keyHeightByRowRatio, keyHeightBySpaceFloor)
        // Three key columns plus a command column of the same width.
        let maxKeyWidthByWidth = max(
            (totalWidth - spacing * CGFloat(gridCols)) / CGFloat(gridCols + 1),
            1
        )
        /// Each split half keeps MessagEase's 78:72 keys, so whether both
        /// halves fit is judged at that size, not at the stretched one.
        /// A shape picked with the resize handle replaces 78:72.
        let splitKeyWidth = min(keyHeight * (state.splitKeyAspect ?? 78.0 / 72.0), maxKeyWidthByWidth)
        // Split mode may narrow keys so a half fits under each thumb.
        let resolvedSplit = splitOverride ?? SplitSizing.resolve(
            mode: state.effectiveSplitMode,
            totalWidth: totalWidth,
            fullKeyWidth: splitKeyWidth,
            fullRailWidth: railWidth(forKeyWidth: splitKeyWidth, totalWidth: totalWidth, minimum: minimumControlExtent),
            spacing: spacing
        )
        /// One keyboard gets the tool column on the side away from the
        /// backspace rail; the keys share what is left. A split keyboard
        /// puts it in the gap between its halves instead (below).
        let reservesToolColumn = !resolvedSplit.isSplit
        let minimumToolColumnWidth: CGFloat = reservesToolColumn ? ToolColumnMetrics.width : 0
        let roomForKeys = totalWidth - (reservesToolColumn ? minimumToolColumnWidth + spacing : 0)
        let maxKeyWidthBySingle = max((roomForKeys - spacing * CGFloat(gridCols)) / CGFloat(gridCols + 1), 1)
        let cappedKeyWidth = min(keyHeight * maxKeyAspectRatio, maxKeyWidthBySingle)
        // A sideways phone gives its spare width to the keys rather than
        // to a stripe beside an oversized tool column.
        let fullKeyWidth = reservesToolColumn && state.screenConfiguration == .smallLandscape
            ? min(
                LandscapeKeyWidening.keyWidth(
                    totalWidth: totalWidth,
                    keyHeight: keyHeight,
                    baseKeyWidth: cappedKeyWidth,
                    minimumRailWidth: minimumControlExtent,
                    mode: state.toolColumnConfig.spareWidth,
                    spacing: spacing
                ),
                maxKeyWidthBySingle
            )
            : cappedKeyWidth
        let baseRailWidth = railWidth(forKeyWidth: fullKeyWidth, totalWidth: roomForKeys, minimum: minimumControlExtent)
        // Width the capped keys leave over goes to the tool column: one
        // column up to its cap, then two side by side once they fit, per the
        // app's setting. The rail may narrow (never below its minimum) so two
        // columns fit; what the column still can't use is shared evenly by
        // its two sides. The backspace rail never grows.
        let keysBlockWidth = fullKeyWidth * CGFloat(gridCols) + spacing * CGFloat(gridCols) + baseRailWidth
        let toolLayout = reservesToolColumn
            ? ToolColumnLayout.resolve(
                available: max(totalWidth - keysBlockWidth - spacing, 0),
                mode: state.toolColumnConfig.spareWidth,
                gap: spacing,
                railSlack: max(baseRailWidth - minimumControlExtent, 0)
            )
            : ToolColumnLayout.Resolved(columns: 1, width: 0, stripe: 0)
        let fullRailWidth = baseRailWidth - toolLayout.railTrim
        let splitSizing = resolvedSplit.isSplit
            ? resolvedSplit
            : SplitSizing(isSplit: false, keyWidth: fullKeyWidth, railWidth: fullRailWidth)
        let keyWidth = splitSizing.keyWidth
        // Diamonds, label sizes and gesture thresholds key off the shorter side.
        let keySide = keyHeight

        let shouldDisableCompact = false
        let commandColWidth: CGFloat = 0
        let mainGridWidth = keyWidth * CGFloat(gridCols) + spacing * CGFloat(gridCols - 1)
        let mainGridHeight = keyHeight * CGFloat(gridRows) + spacing * CGFloat(gridRows - 1)

        let spaceBarHeight = max(totalHeight - mainGridHeight, minimumSpaceBarHeight)
        let topInset = max(totalHeight - mainGridHeight - spaceBarHeight, 0)

        let backspaceRailWidth = splitSizing.railWidth
        let sidePadding = max(totalWidth - mainGridWidth - spacing - backspaceRailWidth, 0)

        let armWidth = keySide * 0.40
        let splitMirror = SplitMirrorLayout.make(
            enabled: splitSizing.isSplit,
            totalWidth: totalWidth,
            keyWidth: keyWidth,
            spacing: spacing,
            mainGridWidth: mainGridWidth,
            railWidth: backspaceRailWidth,
            primaryRailOnRight: state.commandBarOnRight,
            mirrorRailOnRight: state.splitRightRailOnRight,
            offsets: state.splitHalfOffsets,
            bleed: bleed ?? state.horizontalBleed
        )
        // Split, the halves place themselves (the left half is the primary);
        // one keyboard sits against its rail's edge.
        let layoutOriginX = splitMirror?.primaryGridX ?? (state.commandBarOnRight
            ? sidePadding
            : backspaceRailWidth + spacing)
        let hitLayout = LatticeHitLayout(
            originX: layoutOriginX,
            originY: topInset,
            layoutWidth: totalWidth,
            mainGridWidth: mainGridWidth,
            mainGridHeight: mainGridHeight,
            commandColWidth: commandColWidth,
            keySide: keyWidth,
            rowHeight: keyHeight,
            bottomRowHeight: spaceBarHeight,
            commandBarOnRight: state.commandBarOnRight
        )

        // Split: the tool column sits in the gap between the halves, so the
        // middle of a wide screen isn't left empty.
        let splitToolColumn = splitMirror?.toolColumn(
            height: totalHeight, mode: state.toolColumnConfig.spareWidth
        )
        let showsToolColumn = reservesToolColumn || splitToolColumn != nil
        let toolColumns = splitToolColumn?.columns ?? toolLayout.columns
        let toolColumnFrame: CGRect
        if let splitToolColumn {
            toolColumnFrame = splitToolColumn.frame
        } else if reservesToolColumn {
            toolColumnFrame = CGRect(
                x: state.commandBarOnRight
                    ? toolLayout.stripe / 2
                    : totalWidth - toolLayout.stripe / 2 - toolLayout.width,
                y: 0,
                width: toolLayout.width,
                height: totalHeight
            )
        } else {
            toolColumnFrame = .zero
        }
        let toolColumnWidth = toolColumnFrame.width

        // The emoji picker covers everything beside the tool column: the keys,
        // the space bar and the rail. Split, that is the half that types; the
        // mirror half stays visible but inert.
        let emojiPickerFrame: CGRect = {
            guard showsToolColumn else { return CGRect(x: 0, y: 0, width: totalWidth, height: totalHeight) }
            // Beside one keyboard the column is away from the rail; split, it
            // sits between the halves, so the picker goes on the primary's side.
            let pickerOnRight = splitToolColumn != nil
                ? layoutOriginX > toolColumnFrame.midX
                : state.commandBarOnRight
            if pickerOnRight {
                let minX = toolColumnFrame.maxX + spacing
                return CGRect(x: minX, y: 0, width: totalWidth - minX, height: totalHeight)
            }
            return CGRect(x: 0, y: 0, width: toolColumnFrame.minX - spacing, height: totalHeight)
        }()

        return KeyboardGeometry(
            totalWidth: totalWidth,
            totalHeight: totalHeight,
            minimumControlExtent: minimumControlExtent,
            minimumSpaceBarHeight: minimumSpaceBarHeight,
            spaceBarRowRatio: spaceBarRowRatio,
            maxKeyAspectRatio: maxKeyAspectRatio,
            keyHeightByRowRatio: keyHeightByRowRatio,
            keyHeightBySpaceFloor: keyHeightBySpaceFloor,
            keyHeight: keyHeight,
            maxKeyWidthByWidth: maxKeyWidthByWidth,
            splitKeyWidth: splitKeyWidth,
            resolvedSplit: resolvedSplit,
            showsToolColumn: showsToolColumn,
            minimumToolColumnWidth: minimumToolColumnWidth,
            roomForKeys: roomForKeys,
            maxKeyWidthBySingle: maxKeyWidthBySingle,
            fullKeyWidth: fullKeyWidth,
            fullRailWidth: fullRailWidth,
            keysBlockWidth: keysBlockWidth,
            toolColumnWidth: toolColumnWidth,
            splitSizing: splitSizing,
            keyWidth: keyWidth,
            keySide: keySide,
            shouldDisableCompact: shouldDisableCompact,
            commandColWidth: commandColWidth,
            mainGridWidth: mainGridWidth,
            mainGridHeight: mainGridHeight,
            spaceBarHeight: spaceBarHeight,
            topInset: topInset,
            backspaceRailWidth: backspaceRailWidth,
            sidePadding: sidePadding,
            armWidth: armWidth,
            layoutOriginX: layoutOriginX,
            splitMirror: splitMirror,
            hitLayout: hitLayout,
            toolColumnFrame: toolColumnFrame,
            toolColumns: toolColumns,
            emojiPickerFrame: emojiPickerFrame
        )
    }

    private var commandBarOnRight: Bool {
        commandBarSideOverride ?? state.commandBarOnRight
    }

    private var isSplitHalf: Bool { commandBarSideOverride != nil }

    /// In split mode both halves observe the same shared highlight and trail
    /// state; only the half that last received a touch draws them.
    private var showsSharedVisuals: Bool {
        !isSplitHalf || state.activeSplitHalf == commandBarSideOverride
    }

    private func isHighlighted(_ position: GridPosition) -> Bool {
        showsSharedVisuals && state.activeKeyPosition == position
    }

    /// Width one half of the split keyboard needs at `height` so the 3x3 grid
    /// and its rail fill it exactly, using the same sizing rules as `body`.
    static func splitHalfWidth(forHeight height: CGFloat) -> CGFloat {
        let rows: CGFloat = 3
        let gap: CGFloat = 1
        let keySide = max((height - gap * (rows - 1)) / (rows + 0.92), 1)
        let rail = min(88, max(60, keySide * 0.62))
        return keySide * 3 + gap * 3 + rail
    }

    var body: some View {
        GeometryReader { outerGeo in
<<<<<<< HEAD
            let totalWidth = max(outerGeo.size.width, 1)
            let totalHeight = max(outerGeo.size.height, 1)

            let minimumControlExtent: CGFloat = 60
            let absoluteMaximumControlExtent: CGFloat = 88
            // spaceBarHeightScale no longer drives the primary space bar height
            // (that's spaceBarRowRatio below, tied to the key-row height). It only
            // scales minimumControlExtent to produce a floor the space bar won't
            // shrink below.
            let spaceBarHeightScale: CGFloat = 1.26
            let minimumSpaceBarHeight = minimumControlExtent * spaceBarHeightScale
            /// Space bar height as a multiple of one key row. 10% shorter than the 1.02 ratio
            /// measured from the reference layout (252px over 3 rows with an 86px bar).
            let spaceBarRowRatio: CGFloat = 0.92
            let maxKeySideByWidth = max(
                (totalWidth - minimumControlExtent - spacing * CGFloat(gridCols)) / CGFloat(gridCols),
                1
            )
            // Solve for the key side so that `gridRows` key rows plus a space bar
            // sized at `spaceBarRowRatio` key rows, plus the inter-row spacing,
            // exactly fill the available height. This ties the space bar's height
            // directly to the key rows instead of pinning it between an independent
            // min/max derived from the (unrelated) horizontal rail width.
            let keySideByRowRatio = max(
                (totalHeight - spacing * CGFloat(gridRows - 1)) / (CGFloat(gridRows) + spaceBarRowRatio),
                1
            )
            let keySide = min(maxKeySideByWidth, keySideByRowRatio)

            let shouldDisableCompact = false
            let commandColWidth: CGFloat = 0
            let mainGridWidth = keySide * CGFloat(gridCols) + spacing * CGFloat(gridCols - 1)
            let mainGridHeight = keySide * CGFloat(gridRows) + spacing * CGFloat(gridRows - 1)
            let maximumControlExtent = min(
                absoluteMaximumControlExtent,
                max(minimumControlExtent, keySide * 0.62)
            )

            // Floor only: a very short keyboard still gets a usable bar, but there is
            // no longer an upper clamp — the bar simply matches `spaceBarRowRatio`
            // key rows whenever the derived keySide isn't width-constrained.
            let spaceBarHeight = max(keySide * spaceBarRowRatio, minimumSpaceBarHeight)
            let topInset = max(totalHeight - mainGridHeight - spaceBarHeight, 0)

            let availableRailWidth = max(totalWidth - mainGridWidth - spacing, minimumControlExtent)
            let backspaceRailWidth = min(availableRailWidth, maximumControlExtent)
            let sidePadding = max(totalWidth - mainGridWidth - spacing - backspaceRailWidth, 0)

            let armWidth = keySide * 0.40
            let layoutOriginX = commandBarOnRight
                ? sidePadding
                : backspaceRailWidth + spacing
            let hitLayout = LatticeHitLayout(
                originX: layoutOriginX,
                originY: topInset,
                layoutWidth: totalWidth,
                mainGridWidth: mainGridWidth,
                mainGridHeight: mainGridHeight,
                commandColWidth: commandColWidth,
                keySide: keySide,
                rowHeight: keySide,
                bottomRowHeight: spaceBarHeight,
                commandBarOnRight: commandBarOnRight
            )
=======
            // Touches are read against the strips the keys were laid out
            // for here, not a newer reading SwiftUI hasn't drawn yet.
            let canvas = canvasLayout(viewSize: outerGeo.size, bleed: touchFrames.recordDrawn(state.horizontalBleed))
            let g = canvas.g
            let reach = canvas.reach
            let totalWidth = g.totalWidth
            let totalHeight = g.totalHeight
            let keyHeight = g.keyHeight
            let showsToolColumn = g.showsToolColumn
            let keyWidth = g.keyWidth
            let keySide = g.keySide
            let shouldDisableCompact = g.shouldDisableCompact
            let commandColWidth = g.commandColWidth
            let mainGridWidth = g.mainGridWidth
            let mainGridHeight = g.mainGridHeight
            let spaceBarHeight = g.spaceBarHeight
            let topInset = g.topInset
            let backspaceRailWidth = g.backspaceRailWidth
            let armWidth = g.armWidth
            let layoutOriginX = g.layoutOriginX
            let splitMirror = g.splitMirror
            let hitLayout = g.hitLayout
            let toolColumnFrame = g.toolColumnFrame
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda

            ZStack(alignment: .topLeading) {
                bridgeBackground(
                    totalWidth: totalWidth,
                    totalHeight: totalHeight,
                    stripHeight: topInset,
                    mainGridHeight: mainGridHeight,
                    rowHeight: keySide,
                    layoutOriginX: layoutOriginX,
                    mainGridWidth: mainGridWidth,
                    backspaceRailWidth: backspaceRailWidth,
                    railOnRight: state.commandBarOnRight,
                    layer: state.primaryLayer
                )

                latticeKeyboard(
                    layoutWidth: mainGridWidth,
                    mainGridWidth: mainGridWidth,
                    mainGridHeight: mainGridHeight,
                    commandColWidth: commandColWidth,
                    keySide: keyWidth,
                    rowHeight: keyHeight,
                    bottomRowHeight: spaceBarHeight,
                    armWidth: armWidth,
                    layer: state.primaryLayer
                )
                .frame(width: mainGridWidth, height: mainGridHeight)
                .background(LayoutProbe(store: state.layoutProbes, isMirror: false))
                .position(x: layoutOriginX + mainGridWidth / 2, y: topInset + mainGridHeight / 2)

                if showsToolColumn {
                    ToolColumnView(
                        items: toolItems,
                        wheel: toolWheel,
                        rowHeight: keyHeight + spacing,
                        gap: spacing,
                        columns: g.toolColumns,
                        hideBarHeight: toolHideBarHeight,
                        settingsBarHeight: toolSettingsBarHeight,
                        theme: state.theme
                    )
                    .frame(width: toolColumnFrame.width, height: toolColumnFrame.height)
                    .position(x: toolColumnFrame.midX, y: toolColumnFrame.midY)
                    .allowsHitTesting(false)
                    .onAppear {
                        guard !toolOffsetLoaded else { return }
                        toolOffsetLoaded = true
                        toolWheel.offset = min(
                            max(state.toolColumnOffset, 0),
                            ToolColumnMetrics.maxOffset(
                                itemCount: ToolColumnLayout.rowCount(itemCount: toolItems.count, columns: g.toolColumns),
                                rowHeight: keyHeight + spacing,
                                gap: spacing, height: toolColumnFrame.height - toolHideBarHeight - toolSettingsBarHeight
                            )
                        )
                    }
                }

                if showsToolColumn, let query = state.emojiSearchQuery {
                    EmojiSearchView(
                        model: emojiPicker,
                        query: query,
                        layout: emojiSearchLayout(size: toolColumnFrame.size),
                        theme: state.theme
                    )
                    .frame(width: toolColumnFrame.width, height: toolColumnFrame.height)
                    .position(x: toolColumnFrame.midX, y: toolColumnFrame.midY)
                    .allowsHitTesting(false)
                }

                if state.isEmojiPickerOpen {
                    EmojiPickerView(
                        model: emojiPicker,
                        layout: emojiPickerLayout(size: g.emojiPickerFrame.size),
                        theme: state.theme
                    )
                    .frame(width: g.emojiPickerFrame.width, height: g.emojiPickerFrame.height)
                    .position(x: g.emojiPickerFrame.midX, y: g.emojiPickerFrame.midY)
                    .allowsHitTesting(false)
                }

                // Wide screens: a second, draw-only copy on the far side with its
                // backspace rail on the outer edge. Its touches are shifted onto
                // the primary half, so both halves type exactly the same thing.
                if let splitMirror {
                    bridgeBackground(
                        totalWidth: totalWidth,
                        totalHeight: totalHeight,
                        stripHeight: topInset,
                        mainGridHeight: mainGridHeight,
                        rowHeight: keySide,
                        layoutOriginX: splitMirror.gridX,
                        mainGridWidth: mainGridWidth,
                        backspaceRailWidth: backspaceRailWidth,
                        railOnRight: splitMirror.railOnRight,
                        layer: state.mirrorLayer
                    )

                    latticeKeyboard(
                        layoutWidth: mainGridWidth,
                        mainGridWidth: mainGridWidth,
                        mainGridHeight: mainGridHeight,
                        commandColWidth: commandColWidth,
                        keySide: keyWidth,
                        rowHeight: keyHeight,
                        bottomRowHeight: spaceBarHeight,
                        armWidth: armWidth,
                        layer: state.mirrorLayer,
                        registersRegions: false
                    )
                    .frame(width: mainGridWidth, height: mainGridHeight)
                    .background(LayoutProbe(store: state.layoutProbes, isMirror: true))
                    .position(x: splitMirror.gridX + mainGridWidth / 2, y: topInset + mainGridHeight / 2)

                    if state.isRepositioningSplit {
                        SplitRepositionOverlay(
                            layout: splitMirror,
                            height: totalHeight,
                            keySize: CGSize(width: keyWidth, height: keyHeight),
                            showsReset: state.splitKeyAspect != nil,
                            theme: state.theme
                        )
                            .frame(width: totalWidth, height: totalHeight)
                            .allowsHitTesting(false)
                    }
                }
            }
            .frame(width: totalWidth)
            .frame(maxHeight: totalHeight)
            .background(state.theme.keyboardBackground)
            .modifier(TrayCornerClip(reachesTrayEdges: reach.total > 0))
            .onAppear {
                if shouldDisableCompact {
                    state.isFullWidth = true
                }
                registerHitLayout(hitLayout)
            }
            .onChange(of: shouldDisableCompact) { disableCompact in
                if disableCompact {
                    state.isFullWidth = true
                }
            }
            .onChange(of: hitLayout) { newLayout in
                registerHitLayout(newLayout)
            }
            .onAppear {
                isSplitShown = splitMirror != nil
                state.keysReachTrayEdges = reach.total > 0
            }
            .onChange(of: reach.total > 0) { reaches in
                state.keysReachTrayEdges = reaches
            }
            .onChange(of: splitMirror != nil) { shown in
                isSplitShown = shown
                // A half that appears starts on the layer the keyboard was
                // showing; one that goes away hands typing back to the left.
                state.mirrorLayer = state.primaryLayer
                gestureHalfIsMirror = false
                activateHalf(onMirror: false)
            }
            .onChange(of: state.currentLayer) { _ in
                registerHitLayout(hitLayout)
            }
            .overlay {
<<<<<<< HEAD
                if showsSharedVisuals && state.showGestureTrail && !state.gestureTrailPoints.isEmpty {
                    GestureTrailView(points: state.gestureTrailPoints, theme: state.theme)
=======
                // In the keyboard extension the controller owns the touch
                // view (pinned to the input view by Auto Layout, so its frame
                // can never go stale) and routes touches to `routeTouch`. The
                // app's preview has no controller, so it keeps its own.
                if !usesHostTouchSurface {
                    MultiTouchSurface { touch, phase, sample in
                        routeTouch(touch, phase: phase, sample: sample)
                    }
                }
            }
            .overlay(alignment: .top) {
                GlitchDot(recorder: state.glitches, color: state.theme.tapColor)
                    .allowsHitTesting(false)
            }
            .overlay {
                if state.showGestureTrail {
                    GestureTrailView(model: state.gestureTrail, theme: state.theme)
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .top) {
                if let notice = state.notice {
                    Text(notice)
                        .keyFont(size: 14, weight: .medium, scales: false)
                        .foregroundColor(state.theme.specialTextColor)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(state.theme.activeKeyBackground)
                                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 6)
                        .transition(.opacity.combined(with: .move(edge: .top)))
                        .allowsHitTesting(false)
                }
            }
            .animation(.easeOut(duration: 0.2), value: state.notice)
            .overlay(alignment: .top) {
                if let preview = state.selectionPreview {
                    Text(KeyboardState.describe(preview))
                        .keyFont(size: 14, weight: .medium, scales: false)
                        .foregroundColor(state.theme.specialTextColor)
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            Capsule(style: .continuous)
                                .fill(state.theme.activeKeyBackground)
                                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
                        )
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topLeading) {
                SpaceJoystickView(
                    model: joystick,
                    offsetX: activeTrailOffsetX,
                    totalWidth: totalWidth,
                    theme: state.theme
                )
                .allowsHitTesting(false)
            }
            .overlay(alignment: .topLeading) {
                if let holdPicker {
                    HoldPickerView(
                        picker: holdPicker,
                        fingerX: holdPicker.anchor.x + activeTrailOffsetX,
                        totalWidth: totalWidth,
                        totalHeight: totalHeight,
                        theme: state.theme
                    )
                    .allowsHitTesting(false)
                }
            }
            // Split on iOS 26 the canvas starts in the strip left of the
            // input view.
            .offset(x: -reach.left)
            .coordinateSpace(name: "keyboard")
        }
<<<<<<< HEAD
        .frame(height: state.effectiveKeyboardHeight)
=======
        // Lay out at the height the input view really has, as UIKit measured
        // it, up to the chosen height. When iOS shrank the keyboard after it
        // appeared, SwiftUI could keep laying out at the old height: the keys
        // were drawn squeezed into the real space while every tap was still
        // hit-tested against the taller grid, so taps landed a row off,
        // worse toward the bottom, until the keyboard was reopened. Pinned to
        // the top so a root that still thinks it is taller can't push the
        // keys down; with the measured height the two edges coincide anyway.
        .frame(maxWidth: .infinity, maxHeight: state.layoutHeight, alignment: .top)
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .environment(\.keyLabelFont, state.keyLabelFont)
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        .onAppear {
            state.touchHandler = { touch, phase, sample in
                routeTouch(touch, phase: phase, sample: sample)
            }
            // The keyboard is leaving the screen: no finger still down will
            // be heard from again. A held backspace went on deleting.
            state.cancelTouches = {
                touchSequencer.cancelAll()
                touchFrames.frames.keepOnly([])
                abandonStaleGesture()
            }
        }
        .onDisappear {
            cancelNumberLongPress()
            endRepositioning()
        }
    }

    // MARK: - Main 3x3 Grid

    @ViewBuilder
    private func latticeKeyboard(
        layoutWidth: CGFloat,
        mainGridWidth: CGFloat,
        mainGridHeight: CGFloat,
        commandColWidth: CGFloat,
        keySide: CGFloat,
        rowHeight: CGFloat,
        bottomRowHeight: CGFloat,
        armWidth: CGFloat = 0,
        layer: KeyboardLayer,
        registersRegions: Bool = true
    ) -> some View {
        let mainX = commandBarOnRight ? 0 : commandColWidth
        let diamondSide = min(keySide, rowHeight) * 0.60
        let commandBarCol = commandBarOnRight ? 3 : -1

        ZStack(alignment: .topLeading) {
            mainGrid(
                width: mainGridWidth,
                height: mainGridHeight,
                rowHeight: rowHeight,
                armWidth: armWidth,
                layer: layer,
                registersRegions: registersRegions
            )
                .frame(width: mainGridWidth, height: mainGridHeight)
                .position(x: mainX + mainGridWidth / 2, y: mainGridHeight / 2)

            internalCommandDiamond(
                config: KeyboardLayoutData.diamondConfig(.topLeft, layer: layer),
                position: GridPosition(row: 0, col: commandBarCol),
                size: diamondSide,
                center: CGPoint(x: mainX + keySide + spacing / 2, y: rowHeight + spacing / 2),
                updatesGlobe: true,
                isMirror: !registersRegions
            )

            internalCommandDiamond(
                config: KeyboardLayoutData.diamondConfig(.topRight, layer: layer),
                position: GridPosition(row: 1, col: commandBarCol),
                size: diamondSide,
                center: CGPoint(x: mainX + keySide * 2 + spacing * 1.5, y: rowHeight + spacing / 2),
                updatesGlobe: false,
                isMirror: !registersRegions
            )

            internalCommandDiamond(
                config: KeyboardLayoutData.diamondConfig(.bottomRight, layer: layer),
                position: GridPosition(row: 3, col: commandBarCol),
                size: diamondSide,
                center: CGPoint(x: mainX + keySide * 2 + spacing * 1.5, y: rowHeight * 2 + spacing * 1.5),
                updatesGlobe: false,
                updatesResize: true,
                isMirror: !registersRegions
            )

            internalCommandDiamond(
                config: KeyboardLayoutData.diamondConfig(.bottomLeft, layer: layer),
                position: GridPosition(row: 4, col: commandBarCol),
                size: diamondSide,
                center: CGPoint(x: mainX + keySide + spacing / 2, y: rowHeight * 2 + spacing * 1.5),
                updatesGlobe: false,
                isMirror: !registersRegions
            )
        }
        .frame(width: layoutWidth, height: mainGridHeight, alignment: .topLeading)
    }

    /// The command column for keys of `keyWidth`: one key wide, never below a
    /// usable target, and never wider than what the keys leave free.
    private func railWidth(forKeyWidth keyWidth: CGFloat, totalWidth: CGFloat, minimum: CGFloat) -> CGFloat {
        let gridWidth = keyWidth * CGFloat(gridCols) + spacing * CGFloat(gridCols - 1)
        let available = max(totalWidth - gridWidth - spacing, minimum)
        return min(available, max(keyWidth, minimum))
    }

    // MARK: - Bridge Views

    private func bridgeBackground(
        totalWidth: CGFloat,
        totalHeight: CGFloat,
        stripHeight: CGFloat,
        mainGridHeight: CGFloat,
        rowHeight: CGFloat,
        layoutOriginX: CGFloat,
        mainGridWidth: CGFloat,
        backspaceRailWidth: CGFloat,
        railOnRight: Bool,
        layer: KeyboardLayer
    ) -> some View {
        let gridBottom = stripHeight + mainGridHeight
<<<<<<< HEAD
        let spaceHeight = max(totalHeight - gridBottom, 0)
        let railX = commandBarOnRight
            ? layoutOriginX + mainGridWidth + spacing
            : 0
=======
        // The bottom row is drawn below a `spacing` gap like the key rows. Its touch
        // targets still start at the grid bottom, so the gap is not a dead zone.
        let spaceTop = gridBottom + spacing
        let spaceHeight = max(totalHeight - spaceTop, 0)
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        let railWidth = max(backspaceRailWidth, 0)
        let railX = railOnRight
            ? layoutOriginX + mainGridWidth + spacing
            : max(layoutOriginX - spacing - railWidth, 0)
        let railHeight = max(mainGridHeight, 0)
<<<<<<< HEAD
        let cornerMinX = commandBarOnRight ? layoutOriginX + mainGridWidth : 0
        let cornerMaxX = commandBarOnRight ? railX + railWidth : layoutOriginX
        let cornerWidth = max(cornerMaxX - cornerMinX, 0)
=======
        // Return sits under backspace in the same column, so their edges line
        // up and both keep the key gap from the grid.
        let cornerMinX = railX
        let cornerWidth = railWidth
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        let bottomControls = bottomControlMetrics(
            layoutOriginX: layoutOriginX,
            mainGridWidth: mainGridWidth,
            layer: layer
        )

        return ZStack(alignment: .topLeading) {
            bridgeKey(role: .space)
                .frame(width: bottomControls.spaceWidth, height: spaceHeight)
                .position(
                    x: bottomControls.spaceX + bottomControls.spaceWidth / 2,
                    y: spaceTop + spaceHeight / 2
                )

            if bottomControls.hasZeroKey {
                bridgeKey(role: .command)
                    .frame(width: bottomControls.zeroWidth, height: spaceHeight)
                    .position(
                        x: bottomControls.zeroX + bottomControls.zeroWidth / 2,
                        y: spaceTop + spaceHeight / 2
                    )

                Text("0")
                    .keyFont(size: min(max(spaceHeight * 0.48, 24), 38), weight: .medium)
                    .foregroundColor(state.theme.specialTextColor)
                    .commandLabelDepth(for: state.theme)
                    .frame(width: bottomControls.zeroWidth, height: spaceHeight)
                    .position(
                        x: bottomControls.zeroX + bottomControls.zeroWidth / 2,
                        y: spaceTop + spaceHeight / 2
                    )
            }

            bridgeKey(role: .command)
                .frame(width: railWidth, height: railHeight)
                .position(x: railX + railWidth / 2, y: stripHeight + railHeight / 2)

            bridgeKey(role: .command)
                .frame(width: cornerWidth, height: spaceHeight)
                .position(x: cornerMinX + cornerWidth / 2, y: spaceTop + spaceHeight / 2)

            Image(systemName: "delete.left")
                .font(.system(size: min(railWidth, rowHeight) * 0.42, weight: .medium))
                .foregroundColor(state.theme.specialTextColor)
                .frame(width: railWidth, height: railHeight)
                .position(x: railX + railWidth / 2, y: stripHeight + railHeight / 2)

            Image(systemName: "return.left")
                // At cornerWidth ~61pt / spaceHeight ~90.8pt, 0.42 drew the arrow at
                // ~25.6pt, visibly smaller than the ~30pt space-bar symbol next to it.
                // 0.60 gives ~36.6pt, which still fits comfortably inside the corner block.
                .font(.system(size: min(cornerWidth, spaceHeight) * 0.60, weight: .medium))
                .foregroundColor(state.theme.specialTextColor)
                .commandLabelDepth(for: state.theme)
                .frame(width: cornerWidth, height: spaceHeight)
                .position(x: cornerMinX + cornerWidth / 2, y: spaceTop + spaceHeight / 2)

            Group {
                if layer == .letters && state.showCenterLabels {
                    Text("␣")
                        .keyFont(size: min(max(spaceHeight * 0.34, 19), 30), weight: .medium)
                } else if layer != .letters {
                    Image(systemName: "space")
                        .font(.system(size: min(max(spaceHeight * 0.38, 20), 30), weight: .medium))
                }
            }
            .foregroundColor(state.theme.specialTextColor)
            .frame(width: bottomControls.spaceWidth, height: spaceHeight)
            .position(
                x: bottomControls.spaceX + bottomControls.spaceWidth / 2,
                y: spaceTop + spaceHeight / 2
            )
        }
        .frame(width: totalWidth, height: totalHeight, alignment: .topLeading)
    }

    private func backspaceBridge(
        totalWidth: CGFloat,
        mainGridWidth: CGFloat,
        mainGridHeight: CGFloat,
        layoutOriginX: CGFloat,
        stripHeight: CGFloat,
        armWidth: CGFloat,
        rowHeight: CGFloat
    ) -> some View {
        let midY = stripHeight + mainGridHeight / 2
        let totalH = stripHeight + rowHeight
        return ExtendedBridgeShape(
            side: .top,
            totalWidth: totalWidth,
            mainGridWidth: mainGridWidth,
            layoutOriginX: layoutOriginX,
            stripHeight: stripHeight,
            armWidth: armWidth,
            rowHeight: rowHeight,
            midY: midY
        )
        .fill(bridgeFill)
        .overlay(
            Image(systemName: "delete.left")
                .font(.system(size: stripHeight * 0.6, weight: .medium))
                .foregroundColor(state.theme.specialTextColor)
                .frame(maxWidth: .infinity)
                .frame(height: stripHeight)
            , alignment: .top
        )
        .frame(width: totalWidth, height: totalH)
    }

    private func spaceBridge(
        totalWidth: CGFloat,
        mainGridWidth: CGFloat,
        mainGridHeight: CGFloat,
        layoutOriginX: CGFloat,
        stripHeight: CGFloat,
        armWidth: CGFloat,
        rowHeight: CGFloat
    ) -> some View {
        let midY = stripHeight + mainGridHeight / 2
        let totalH = stripHeight + rowHeight
        return ExtendedBridgeShape(
            side: .bottom,
            totalWidth: totalWidth,
            mainGridWidth: mainGridWidth,
            layoutOriginX: layoutOriginX,
            stripHeight: stripHeight,
            armWidth: armWidth,
            rowHeight: rowHeight,
            midY: midY
        )
        .fill(bridgeFill)
        .overlay(
            Text("space")
                .font(.system(size: stripHeight * 0.4, weight: .medium))
                .foregroundColor(state.theme.specialTextColor)
                .frame(maxWidth: .infinity)
                .frame(height: stripHeight)
            , alignment: .bottom
        )
        .frame(width: totalWidth, height: totalH)
    }

    private var bridgeFill: LinearGradient {
        LinearGradient(
            colors: [state.theme.commandGradientTop ?? state.theme.commandBackground,
                     state.theme.commandGradientBottom ?? state.theme.commandBackground],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Backspace, return and the space bar drawn as keys like the letters:
    /// same corner radius, border, highlight and texture.
    private func bridgeKey(role: KeySurfaceRole) -> some View {
        KeySurface(role: role, isActive: false, theme: state.theme, cornerRadius: state.keyCornerRadius)
    }

    // MARK: - Bridge Hit Testing

    private func bridgeAt(
        _ point: CGPoint,
        totalWidth: CGFloat,
        totalHeight: CGFloat,
        stripHeight: CGFloat,
        armWidth: CGFloat,
        rowHeight: CGFloat,
        layoutOriginX: CGFloat,
        mainGridWidth: CGFloat,
        backspaceRailWidth: CGFloat,
        toolColumnFrame: CGRect = .zero,
        emojiPickerFrame: CGRect = .zero
    ) -> ActiveBridge {
        if toolColumnFrame.contains(point) {
            return .toolColumn
        }
        if state.isEmojiPickerOpen {
            // Nothing under the picker types while it is open.
            return emojiPickerFrame.contains(point) ? .emojiPicker : .inert
        }

        let keySide = rowHeight
        let mainGridHeight = keySide * CGFloat(gridRows) + spacing * CGFloat(gridRows - 1)
        let gridBottom = stripHeight + mainGridHeight
<<<<<<< HEAD
        let railX = commandBarOnRight
            ? layoutOriginX + mainGridWidth + spacing
            : 0
        let railEndX = railX + backspaceRailWidth
        let cornerMinX = commandBarOnRight ? layoutOriginX + mainGridWidth : 0
        let cornerMaxX = commandBarOnRight ? railEndX : layoutOriginX

        if point.x >= cornerMinX,
           point.x <= cornerMaxX,
           point.y >= gridBottom,
           point.y <= totalHeight {
            return .enter
        }

        // Backspace rail mirrors to the side selected by the globe circle gesture.
        if point.x >= railX,
           point.x <= railEndX,
           point.y >= stripHeight,
           point.y < gridBottom {
            return .backspace
=======
        // The rail is beside the grid on its side, which the globe circle
        // gesture flips; return sits under it.
        let edgeColumn = EdgeControlColumn.make(
            railOnRight: state.commandBarOnRight,
            layoutOriginX: layoutOriginX,
            mainGridWidth: mainGridWidth,
            spacing: spacing,
            railWidth: backspaceRailWidth,
            top: stripHeight,
            gridBottom: gridBottom,
            bottom: totalHeight
        )
        if let control = edgeColumn.control(at: point) {
            return control
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        }

        // The unused gutter beside the bottom row is an invisible space target.
        if spaceBarGutterRegion.contains(point) {
            return .space
        }

        // Visible bottom controls retain their existing space/zero split.
        if point.x >= layoutOriginX,
           point.x <= layoutOriginX + mainGridWidth,
           point.y >= gridBottom {
            let bottomControls = bottomControlMetrics(
                layoutOriginX: layoutOriginX,
                mainGridWidth: mainGridWidth
            )
            if bottomControls.hasZeroKey,
               point.x >= bottomControls.zeroX,
               point.x <= bottomControls.zeroX + bottomControls.zeroWidth {
                return .zero
            }
            return .space
        }

        return .none
    }

    // MARK: - Logical Gesture Lifecycle

    /// Routes per-finger touches into the single logical gesture (see
    /// `TouchSequencer`). `onMirror` is whether the finger came down on the
    /// split keyboard's mirror half; `point` is already shifted onto the
    /// primary half.
    private func handleTouch(
        _ touch: ObjectIdentifier,
        phase: MultiTouchSurface.Phase,
        at point: CGPoint,
        onMirror: Bool,
        isSplit: Bool,
        time: TimeInterval,
        radius: CGFloat,
        landingNote: String? = nil,
        ctx: GestureLayoutContext
    ) {
        let sequencerPhase: TouchSequencer<ObjectIdentifier>.Phase
        switch phase {
        case .began: sequencerPhase = .began
        case .moved: sequencerPhase = .moved
        case .ended: sequencerPhase = .ended
        case .cancelled: sequencerPhase = .cancelled
        }
        // The left half is the primary, so its rail is on its inner side
        // when it is on the right; the right half's when it is on the left.
        let railOnRight = onMirror ? state.splitRightRailOnRight : state.commandBarOnRight
        let sinceKeyLift = touchSequencer.lastKeyLiftTime.map { time - $0 }
        // How long the finger already down had been silent, for the report.
        let earlierSilence = phase == .began && touchSequencer.isActive
            ? time - touchSequencer.lastSampleTime
            : nil
        let landingZone = bridge(at: point, ctx: ctx).landingZone
        let steps = touchSequencer.handle(
            touch,
            phase: sequencerPhase,
            at: point,
            landing: TouchLanding(
                zone: landingZone,
                onMirror: onMirror,
                radius: radius,
                edgeOnInnerSide: isSplit && railOnRight != onMirror
            ),
            isSplit: isSplit,
            time: time,
            radius: radius
        )
        // A contact set aside next to an edge control: if a character is
        // typed in the next moment, it may be the wrong one of the two.
        if state.glitches.isEnabled, touchSequencer.lastNote == .relocated {
            state.glitches.save(
                "A touchdown was reported away from the finger: the next sample was over \(Int(TouchSequencer<ObjectIdentifier>.misplacedJump))pt off within \(Int(TouchSequencer<ObjectIdentifier>.misplacedWindow * 1000))ms. The gesture was read from that sample, \(Self.describeZone(landingZone)). \(gestureLanding ?? "")",
                kind: "touchdown misplaced"
            )
        } else if state.glitches.isEnabled, let note = touchSequencer.lastNote, note != .committedEarlier {
            let side = isSplit && railOnRight != onMirror ? "inner" : "outer"
            state.glitches.suspect(
                "Two contacts on one half, one on backspace or return (rail on the half's \(side) side): one was \(note.rawValue), contact radius \(Int(radius))pt",
                kind: "two contacts"
            )
        }
        // Backspace or return pressed while a finger that has stopped
        // reporting holds the keys: the press does nothing, whatever comes
        // next, so it is saved now rather than only if a character follows.
        if state.glitches.isEnabled, touchSequencer.lastNote == .ignoredNew,
           landingZone == .edgeControl, let silence = earlierSilence,
           silence >= Self.silentFingerThreshold {
            state.glitches.save(
                String(format: "A press on backspace or return was ignored because a finger on the keys was still down, silent for %.1fs", silence),
                kind: "edge ignored beside silent finger"
            )
        }
        for step in steps {
            // A step finishing the earlier finger's gesture keeps that
            // finger's half; a new gesture takes the half it landed on.
            if case .begin = step {
                gestureHalfIsMirror = onMirror
                // A gesture begun again from its first move keeps the note
                // of how its finger was first heard of.
                if phase == .began { gestureLanding = landingNote }
            }
            activateHalf(onMirror: gestureHalfIsMirror)
            switch step {
            case .begin(let point):
                beginLogicalGesture(at: point, ctx: ctx)
                continueLogicalGesture(at: point, ctx: ctx)
            case .move(let point):
                continueLogicalGesture(at: point, ctx: ctx)
            case .finish(let point):
                // Finished by the next finger landing, not by its own lift.
                if phase == .began, let silence = earlierSilence {
                    rolloverSilence = silence
                }
                finishLogicalGesture(at: point, ctx: ctx)
                rolloverSilence = nil
            case .abandon:
                abandonStaleGesture()
            }
        }
        if state.glitches.isEnabled, activeBridge == .backspace,
           steps.contains(.begin(point)) {
            state.glitches.railLanding = Self.describeRailLanding(
                fromKeys: railOnRight
                    ? point.x - (ctx.layoutOriginX + ctx.mainGridWidth)
                    : ctx.layoutOriginX - point.x,
                radius: radius,
                sinceKeyLift: sinceKeyLift,
                rolledOver: touchSequencer.lastNote == .committedEarlier,
                side: isSplit ? (railOnRight != onMirror ? "inner" : "outer") : nil
            )
            if !isSplit {
                state.glitches.unsplitRailLanded(
                    radius: radius,
                    sinceKeyLift: touchSequencer.lastNote == .committedEarlier ? 0 : sinceKeyLift
                )
            }
        }
    }

<<<<<<< HEAD
    private func beginLogicalGesture(at point: CGPoint, ctx: GestureLayoutContext) {
        logicalGestureActive = true
        if isSplitHalf {
            state.activeSplitHalf = commandBarSideOverride
        }
        longPressTriggered = false
        activeBridge = bridgeAt(
=======
    private static func describeZone(_ zone: TouchLanding.Zone) -> String {
        switch zone {
        case .edgeControl: return "on backspace or return"
        case .typing: return "on the keys"
        case .other: return "off the keys"
        }
    }

    /// Where and how a finger came down on a backspace rail, for the glitch
    /// report: what tells a thumb pressing backspace from the base of the
    /// thumb or the hand landing there. No key, no character.
    static func describeRailLanding(
        fromKeys: CGFloat,
        radius: CGFloat,
        sinceKeyLift: TimeInterval?,
        rolledOver: Bool,
        side: String?
    ) -> String {
        var parts = [String(format: "landing %.0fpt from the keys", fromKeys)]
        if let side { parts.append("rail on the half's \(side) side") }
        parts.append("contact radius \(Int(radius))pt")
        if rolledOver {
            parts.append("while a finger was still on a key")
        } else if let gap = sinceKeyLift, gap >= 0, gap < 5 {
            parts.append(String(format: "%.2fs after a finger left a key", gap))
        }
        return parts.joined(separator: ", ")
    }

    /// The shape of a gesture on the keys, for the glitch report: never its
    /// key or what it typed.
    static func describeShape(of result: GestureResult) -> String {
        switch result {
        case .tap(let pos):
            return pos.col == 3 || pos.col == -1 ? "a tap beside the keys" : "a tap"
        case .swipe(_, _, let reach):
            return String(format: "a swipe reaching %.2f of a half key", reach)
        case .swipeBack(_, _, let reach):
            return String(format: "a swipe out and back reaching %.2f of a half key", reach)
        case .circle:
            return "a circle"
        case .specialSwipe(let special):
            return "a \(special) stroke"
        case .none:
            return "nothing"
        }
    }

    /// Points the state's layer at one split half, and re-registers the hit
    /// regions when that half shows another layer (the number layer's zero
    /// key narrows the space bar).
    private func activateHalf(onMirror: Bool) {
        guard state.activeHalfIsMirror != onMirror else { return }
        state.activeHalfIsMirror = onMirror
        if let layout = registeredHitLayout.key?.layout {
            syncHitLayout(layout)
        }
    }

    /// Whether a stroke on the keys began in the column beside its half's
    /// backspace rail and headed for the rail: what a thumb aiming at
    /// backspace types when it is read as being on the key next to it.
    /// Returns how far from the rail it began, nil for any other stroke.
    private func strokeTowardRail(from start: CGPoint, direction: SwipeDirection, ctx: GestureLayoutContext) -> CGFloat? {
        // Points are read on the primary half's grid; the rail side is that
        // of the half the gesture was typed on.
        let railOnRight = gestureHalfIsMirror ? state.splitRightRailOnRight : state.commandBarOnRight
        let keyWidth = (ctx.mainGridWidth - spacing * CGFloat(gridCols - 1)) / CGFloat(gridCols)
        let fromRail = railOnRight
            ? ctx.layoutOriginX + ctx.mainGridWidth - start.x
            : start.x - ctx.layoutOriginX
        guard fromRail >= 0, fromRail <= keyWidth * 0.5 else { return nil }
        let toward: Bool
        switch direction {
        case .right, .topRight, .bottomRight: toward = railOnRight
        case .left, .topLeft, .bottomLeft: toward = !railOnRight
        case .top, .bottom: toward = false
        }
        return toward ? fromRail : nil
    }

    private func bridge(at point: CGPoint, ctx: GestureLayoutContext) -> ActiveBridge {
        bridgeAt(
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
            point,
            totalWidth: ctx.totalWidth,
            totalHeight: ctx.totalHeight,
            stripHeight: ctx.stripHeight,
            armWidth: ctx.armWidth,
            rowHeight: ctx.keySide,
            layoutOriginX: ctx.layoutOriginX,
            mainGridWidth: ctx.mainGridWidth,
            backspaceRailWidth: ctx.backspaceRailWidth,
            toolColumnFrame: ctx.toolColumnFrame,
            emojiPickerFrame: ctx.emojiPickerFrame
        )
    }

    /// The shift that moves this finger from the split mirror onto the same
    /// spot of the primary half (0 off the mirror). Decided at touchdown and
    /// kept until lift, so a swipe that leaves the mirror keeps its shape.
    private func splitTouchOffset(
        _ touch: ObjectIdentifier,
        phase: MultiTouchSurface.Phase,
        at point: CGPoint,
        mirror: SplitMirrorLayout?
    ) -> CGFloat {
        switch phase {
        case .began:
            let dx = mirror?.offset(forX: point.x) ?? 0
            splitTouchOffsets[touch] = dx == 0 ? nil : dx
            pendingTrailOffsetX = -dx
            // Light up only the half under the finger, not both copies.
            let onMirror = dx != 0
            if state.keyHighlight.isOnMirror != onMirror {
                state.keyHighlight.isOnMirror = onMirror
            }
            return dx
        case .moved:
            return splitTouchOffsets[touch] ?? 0
        case .ended, .cancelled:
            let dx = splitTouchOffsets[touch] ?? 0
            splitTouchOffsets[touch] = nil
            return dx
        }
    }

    private func beginLogicalGesture(at point: CGPoint, ctx: GestureLayoutContext) {
        // The previous gesture has been committed by now, so its trail kept
        // its own shift; this one takes the shift of the finger that landed.
        activeTrailOffsetX = pendingTrailOffsetX
        longPressTriggered = false
        activeBridge = bridge(at: point, ctx: ctx)
        #if DEBUG
        TouchProbe.log("zone", ["zone": "\(activeBridge)", "half": gestureHalfIsMirror ? "right" : "left", "at": TouchProbe.point(point)])
        #endif

        switch activeBridge {
        case .space:
            gestureEngine.touchBegan(at: point)
            spaceCursor.begin(
                at: point, time: ProcessInfo.processInfo.systemUptime,
                roomBelow: ctx.totalHeight - point.y
            )
            startJoystickClock()
        case .backspace:
            backspacePath = [point]
            backspaceScrub.reset(start: point)
            backspaceRepeater.start(
                deleteCharacter: {
                    state.glitches.describing(
                        "backspace held on the rail (\(state.glitches.railLanding ?? "landing unknown"))",
                        onBackspace
                    )
                },
                deleteWord: onDeleteWord
            )
        case .none:
            gestureStart = point
            gestureEngine.touchBegan(at: point)
            resetGestureTrail(at: point)
            scheduleHold(at: point, delay: numberHoldDuration)
            beginMicHold(at: point)
        case .toolColumn:
            beginToolTouch(at: point, ctx: ctx)
        case .emojiPicker:
            beginEmojiTouch(at: point, ctx: ctx)
        case .enter, .zero, .inert:
            break
        }
    }

    private func continueLogicalGesture(at point: CGPoint, ctx: GestureLayoutContext) {
        switch activeBridge {
        case .space:
            gestureEngine.touchMoved(to: point)
            trackSpaceCursor(at: point)
        case .backspace:
            backspacePath.append(point)
            // A finger that slides is scrubbing or swiping, not holding.
            // Stillness is measured from where the hold began: the touchdown,
            // or the spot a scrub came back to.
            if let anchor = backspaceRepeater.anchor ?? backspacePath.first,
               distance(anchor, point) > BackspaceRepeater.stillnessRadius {
                backspaceRepeater.stop()
            }
            if backspaceScrub.observe(point, keySide: ctx.keySide) {
                onDeleteWord()
                // Swiped out and back, then held: keep deleting words until
                // the finger lifts or moves on.
                backspaceRepeater.holdWords(at: point, deleteWord: onDeleteWord)
            }
        case .none:
            guard !longPressTriggered else {
                if var picker = holdPicker, picker.track(point) {
                    holdPicker = picker
                }
                return
            }
            gestureEngine.touchMoved(to: point)
            if let start = micHoldStart, distance(start, point) > MicHoldModel.driftAllowance {
                cancelMicHold()
            }
            if distance(holdAnchor, point) > holdStillnessRadius {
                scheduleHold(at: point, delay: swipeHoldDuration)
            }
            if state.showGestureTrail {
                appendGestureTrailPoint(point)
            } else {
                state.gestureTrailPoints = []
            }
            updateActiveKey(at: point)
        case .toolColumn:
            moveToolTouch(to: point, ctx: ctx)
        case .emojiPicker:
            moveEmojiTouch(to: point, ctx: ctx)
        case .enter, .zero, .inert:
            break
        }
    }

    private func finishLogicalGesture(at point: CGPoint, ctx: GestureLayoutContext) {
        #if DEBUG
        defer { TouchProbe.log("finish", ["at": TouchProbe.point(point)]) }
        #endif
        let bridge = activeBridge
        cancelNumberLongPress()
        cancelMicHold()
        activeBridge = .none
        setActiveKey(nil)

        switch bridge {
        case .toolColumn:
            endToolTouch(at: point, ctx: ctx)

        case .emojiPicker:
            endEmojiTouch(at: point, ctx: ctx)

        case .inert:
            state.gestureTrailPoints = []

        case .enter:
            onEnter()
            state.gestureTrailPoints = []

        case .zero:
            onCharacter("0")
            state.afterCharacterInserted()
            state.gestureTrailPoints = []

        case .backspace:
            backspacePath.append(point)
            let heldDown = backspaceRepeater.didRepeat
            backspaceRepeater.reset()
            if !heldDown, backspaceScrub.observe(point, keySide: ctx.keySide) {
                onDeleteWord()
            }
            // A hold already deleted as it repeated; lifting adds nothing.
            if !heldDown, !backspaceScrub.deletedWord {
                switch analyzeBackspacePath(backspacePath, keySide: ctx.keySide) {
                case .single:
                    state.glitches.describing(
                        "a press on the rail (\(state.glitches.railLanding ?? "landing unknown"))",
                        onBackspace
                    )
                case .word:
                    (onDeleteWordPart ?? onDeleteWord)()
                case .cancel:
                    break
                }
            }
            backspacePath = []
            backspaceScrub.reset()
            state.glitches.railLanding = nil
            state.glitches.unsplitRailReleased()
            state.gestureTrailPoints = []

        case .space:
            trackSpaceCursor(at: point)
            stopJoystick()
            if spaceCursor.didMoveCursor {
                // The finger already moved the cursor while it was down (a
                // trackpad drag or a word scrub), so lifting adds nothing.
                gestureEngine.touchCancelled()
                spaceCursor = SpaceCursorTracker()
                state.gestureTrailPoints = []
                break
            }
            spaceCursor = SpaceCursorTracker()
            // Let gestureEngine evaluate first — it may recognize a space-swipe gesture.
            let result = gestureEngine.touchEnded(at: point)
            switch result {
            case .specialSwipe(let special) where
                special == .spaceSwipeUp
                || special == .spaceSwipeUpAndBack
                || special == .spaceCursorLeft
                || special == .spaceCursorRight:
                handleGestureResult(result)
            default:
                onCharacter(" ")
            }
            state.gestureTrailPoints = []

        case .none:
            if longPressTriggered {
                longPressTriggered = false
                if let pick = holdPicker?.selected {
                    onCharacter(pick)
                    state.afterCharacterInserted()
                }
                holdPicker = nil
                gestureEngine.touchCancelled()
                state.gestureTrailPoints = []
                return
            }
            if state.showGestureTrail {
                appendGestureTrailPoint(point, force: true)
            }
            let path = gestureEngine.points + [point]
            let result = gestureEngine.touchEnded(at: point)
            if isBackspaceRunIn(path, ctx: ctx) {
                // A thumb swiping backspace from the key's edge: delete as
                // a stroke on the rail would, and type nothing.
                if state.glitches.isEnabled {
                    recordStrokeOntoRail(result, path: path, ctx: ctx, readAsBackspace: true)
                }
                switch analyzeBackspacePath(path, keySide: ctx.keySide) {
                case .single:
                    state.glitches.describing("a stroke from the key beside the rail onto it", onBackspace)
                case .word:
                    (onDeleteWordPart ?? onDeleteWord)()
                case .cancel:
                    break
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    state.gestureTrailPoints = []
                }
                break
            }
            if state.glitches.isEnabled {
                recordGestureResult(result, ctx: ctx)
                recordStrokeOntoRail(result, path: path, ctx: ctx)
            }
            handleGestureResult(result)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                state.gestureTrailPoints = []
            }
        }
        longPressTriggered = false
    }

    /// Flags a swipe that began right beside backspace and headed for it.
    /// Only the stroke's shape is kept: not its key, not what it typed.
    private func recordGestureResult(_ result: GestureResult, ctx: GestureLayoutContext) {
        let direction: SwipeDirection
        let reach: CGFloat
        let shape: String
        switch result {
        case .swipe(_, let d, let r):
            direction = d
            reach = r
            shape = "swipe"
        case .swipeBack(_, let d, let r):
            direction = d
            reach = r
            shape = "swipe out and back"
        default:
            return
        }
        guard let fromRail = strokeTowardRail(from: gestureStart, direction: direction, ctx: ctx) else { return }
        state.glitches.suspect(
            String(format: "A %@ toward backspace began %.0fpt from the rail, on the key beside it, and travelled %.2f of a half key", shape, fromRail, reach),
            kind: "swipe toward backspace"
        )
    }

    /// A stroke read on the keys that ran onto backspace and typed: what a
    /// press or swipe on backspace types when the keyboard hears the finger
    /// only once it is over the key beside the rail (")" from the key left
    /// of the rail, ">" below it). Saved with how the finger was first
    /// heard of, which says whether the start of the stroke was missed.
    private func recordStrokeOntoRail(
        _ result: GestureResult,
        path: [CGPoint],
        ctx: GestureLayoutContext,
        readAsBackspace: Bool = false
    ) {
        switch result {
        case .tap, .swipe, .swipeBack, .circle: break
        default: return
        }
        guard let start = path.first,
              let onRail = path.firstIndex(where: { bridge(at: $0, ctx: ctx) == .backspace }) else { return }
        let railOnRight = gestureHalfIsMirror ? state.splitRightRailOnRight : state.commandBarOnRight
        let fromRail = railOnRight
            ? ctx.layoutOriginX + ctx.mainGridWidth - start.x
            : start.x - ctx.layoutOriginX
        let end = path[path.count - 1]
        let endsOnRail = bridge(at: end, ctx: ctx) == .backspace
        state.glitches.save(
            String(
                format: "%@ on the keys ran onto backspace and \(readAsBackspace ? "was read as backspace" : "typed"): it began %.0fpt from the rail, reached the rail after %d of %d samples, and %@ %.0fpt toward the rail and %.0fpt %@ from where it began. %@",
                { let d = Self.describeShape(of: result); return d.prefix(1).uppercased() + d.dropFirst() }(), fromRail, onRail, path.count,
                endsOnRail ? "lifted on the rail" : "lifted back on the keys",
                railOnRight ? end.x - start.x : start.x - end.x,
                abs(end.y - start.y), end.y >= start.y ? "down" : "up",
                gestureLanding ?? "How the finger was first heard of is unknown."
            ),
            kind: readAsBackspace ? "stroke onto backspace, deleted" : "stroke onto backspace"
        )
    }

    /// Whether a stroke on the keys was a thumb swiping backspace from the
    /// edge of the key beside the rail (see `RailRunIn`).
    private func isBackspaceRunIn(_ path: [CGPoint], ctx: GestureLayoutContext) -> Bool {
        let railOnRight = gestureHalfIsMirror ? state.splitRightRailOnRight : state.commandBarOnRight
        let keyWidth = (ctx.mainGridWidth - spacing * CGFloat(gridCols - 1)) / CGFloat(gridCols)
        return RailRunIn.isBackspace(
            path: path,
            railOnRight: railOnRight,
            gridEdgeX: railOnRight ? ctx.layoutOriginX + ctx.mainGridWidth : ctx.layoutOriginX,
            keyWidth: keyWidth,
            onRail: { bridge(at: $0, ctx: ctx) == .backspace }
        )
    }

    /// The keyboard's own build, for the glitch report: says which build
    /// a report came from (build 129's fix was judged on a report that may
    /// have come from 128).
    static let buildNumber = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"

    /// How a finger was first heard of, for the glitch report.
    private func landingNote(_ sample: MultiTouchSurface.Sample) -> String {
        var parts: [String] = []
        if let latency = sample.beganLatency {
            parts.append(String(format: "The keyboard first heard of the finger %.0fms after it landed", latency * 1000))
        } else {
            parts.append("The keyboard first heard of the finger at an unknown time")
        }
        parts.append(String(format: "with %d queued samples, the first %.0fpt from there", sample.coalescedCount, sample.coalescedShift))
        parts.append("contact radius \(Int(sample.radius))pt")
        // Which screen the keyboard was on, and how far across its window
        // the finger was: a touchdown pinned to a window's edge shows here.
        if let window = sample.window, let size = sample.windowSize, let screen = sample.screenSize {
            parts.append(String(
                format: "%.0fpt across a window %.0fx%.0f on a screen %.0fx%.0f",
                window.x, size.width, size.height, screen.width, screen.height
            ))
        }
        if let from = sample.pinnedFrom, let window = sample.window {
            parts.append(String(
                format: "its touchdown was reported on a line known to pin touchdowns, %.0fpt across and %.0fpt down from here, and was read from the next sample",
                from.x - window.x, from.y - window.y
            ))
        }
        if let live = sample.liveTouches {
            parts.append("\(max(live.count - 1, 0)) other fingers down")
        }
        return parts.joined(separator: ", ") + "."
    }

    /// Moves the cursor live while a finger drags or scrubs on the space bar.
    private func trackSpaceCursor(at point: CGPoint) {
        let move = spaceCursor.observe(point, time: ProcessInfo.processInfo.systemUptime)
        syncJoystick()
        if let move { performSpaceMove(move) }
    }

    private func performSpaceMove(_ move: SpaceCursorTracker.Move) {
        switch move {
        case .characters(let offset):
            onMoveCursor(offset)
        case .words(let offset):
            onMoveCursorByWord(offset)
        case .lines(let offset):
            onMoveCursorByLine(offset)
        }
    }

    /// A thumb held still on the space bar sends no samples, so a clock
    /// opens the joystick and repeats its lines.
    private func startJoystickClock() {
        let cursor: State<SpaceCursorTracker> = _spaceCursor
        joystick.start {
            let move = cursor.wrappedValue.tick(time: ProcessInfo.processInfo.systemUptime)
            return (move, cursor.wrappedValue)
        } apply: { move in
            performSpaceMove(move)
        }
    }

    private func syncJoystick() {
        joystick.show(spaceCursor)
    }

    private func stopJoystick() {
        joystick.stop()
    }

    private func abandonStaleGesture() {
        state.glitches.unsplitRailReleased()
        toolDragStart = nil
        toolWheel.pressedIndex = nil
        cancelToolHold()
        emojiDragStart = nil
        emojiPicker.pressed = nil
        emojiPicker.searchPressed = nil
        toolTouchIsSearch = false
        gestureEngine.touchCancelled()
        cancelNumberLongPress()
        cancelMicHold()
        longPressTriggered = false
        holdPicker = nil
        activeBridge = .none
        backspacePath = []
        backspaceScrub.reset()
        backspaceRepeater.reset()
        spaceCursor = SpaceCursorTracker()
        stopJoystick()
        state.gestureTrailPoints = []
        setActiveKey(nil)
    }

    /// Handles one finger. The layout is rebuilt here from the size of the
    /// view that received the touch, not taken from the last SwiftUI pass:
    /// after iOS resized the keyboard (or the resize gesture did), SwiftUI
    /// could redraw the keys at the new size while the touch handler it had
    /// handed out kept the old layout, so taps were tested against a grid
    /// that was no longer on screen until the keyboard was reopened.
    private func routeTouch(
        _ touch: ObjectIdentifier,
        phase: MultiTouchSurface.Phase,
        sample: MultiTouchSurface.Sample
    ) {
        if let live = sample.liveTouches {
            forgetLostTouches(live: live, current: touch, time: sample.time)
        }
        // A finger is read in the layout it landed in until it lifts. The
        // layout depends on the strips beside the input view, which are
        // re-measured on every layout pass; read afresh for each sample, a
        // changed reading slid the canvas under a finger that never moved,
        // so taps typed swipes (">" from "s") and capitals ("S").
        let frame: TouchFrameStore.Frame
        switch phase {
        case .began:
            // The finger is read against the keyboard it was aimed at: if
            // the view moved or resized in the moment before it landed, that
            // is the keyboard from before the change.
            let aim = usesHostTouchSurface && sample.window != nil
                ? state.layoutProbes.aim(at: sample.time)
                : nil
            let surfaceSize = aim?.aimed.surface.size ?? sample.surfaceSize
            let size = CGSize(
                width: surfaceSize.width,
                height: min(state.effectiveKeyboardHeight, surfaceSize.height)
            )
            let canvas = canvasLayout(viewSize: size, bleed: touchFrames.drawnBleed ?? state.horizontalBleed)
            if state.glitches.isEnabled {
                state.glitches.layoutSummary = String(
                    format: "build %@ view %.0fx%.0f canvas %.0fx%.0f split %@ rails %@/%@ strips %.0f/%.0f grid x %.0f key %.0fx%.0f rail %.0f",
                    Self.buildNumber, surfaceSize.width, surfaceSize.height, canvas.g.totalWidth, canvas.g.totalHeight,
                    canvas.g.splitMirror != nil ? "yes" : "no",
                    state.commandBarOnRight ? "right" : "left", state.splitRightRailOnRight ? "right" : "left",
                    canvas.reach.left, canvas.reach.right,
                    canvas.g.layoutOriginX, canvas.g.keyWidth, canvas.g.keyHeight, canvas.g.backspaceRailWidth
                )
            }
            // Before the finger is read, check the keys under it are drawn
            // where this layout puts them; if not, read it where they are.
            var landed = TouchFrameStore.Frame(
                geometry: canvas.g, reach: canvas.reach,
                origin: aim?.aimed.surface.origin, liveOrigin: aim?.live.surface.origin
            )
            if let aim {
                if aim.aimed != aim.live {
                    state.glitches.save(
                        "The keyboard changed in the \(Int(AimHistory<Int>.reactionTime * 1000))ms before a finger landed; the finger was read against the one it was aimed at. Was \(Self.describe(aim.aimed)), became \(Self.describe(aim.live))",
                        kind: "changed before touch"
                    )
                }
                landed.drift = layoutDrift(
                    geometry: canvas.g, reach: canvas.reach, shown: aim.aimed, surfaceX: landed.local(sample).x
                )
            }
            // Touches from beside the input view only matter when a split
            // half has been moved out there.
            let x = landed.canvasPoint(sample).x
            if x < 0 || x > landed.geometry.totalWidth {
                guard let mirror = landed.geometry.splitMirror,
                      mirror.isLeftHalf(atX: x) != nil else { return }
            }
            frame = touchFrames.frames.began(touch, in: landed)
        case .moved:
            guard let landed = touchFrames.frames.frame(for: touch) else { return }
            frame = landed
        case .ended, .cancelled:
            guard let landed = touchFrames.frames.ended(touch) else { return }
            frame = landed
        }
        let g = frame.geometry
        // Into canvas coordinates, which start `reach.left` left of the view.
        let point = frame.canvasPoint(sample)
        // The view moved under a finger that was down. The finger was still
        // read where it is on the glass; say so, and lay out again.
        // Resizing while moving the halves moves the view on purpose.
        if phase == .ended || phase == .cancelled, !state.isRepositioningSplit,
           let landedOrigin = frame.liveOrigin, let origin = sample.surfaceOrigin,
           hypot(origin.x - landedOrigin.x, origin.y - landedOrigin.y) > 2 {
            state.glitches.save(
                String(
                    format: "The keyboard's view moved %.0fpt across and %.0fpt down while a finger was on it; the finger was read by its place on the glass",
                    origin.x - landedOrigin.x, origin.y - landedOrigin.y
                ),
                kind: "moved under finger"
            )
            state.onLayoutDrift?()
        }
        if state.isRepositioningSplit {
            if let mirror = g.splitMirror, !state.isEmojiPickerOpen {
                repositionTouch(touch, phase: phase, at: point, geometry: g, mirror: mirror)
                // Only the lift of the finger that held the globe goes on, so
                // the gesture it started is closed without typing anything.
                guard phase == .ended || phase == .cancelled,
                      touchSequencer.primary == touch else { return }
            } else {
                endRepositioning()
            }
        }
        if phase == .began {
            syncHitLayout(g.hitLayout)
        }
        #if DEBUG
        if phase == .began {
            let shown = state.layoutProbes.live()
            TouchProbe.log("read", [
                "canvasPoint": TouchProbe.point(point),
                "canvas": [Double(g.totalWidth), Double(g.totalHeight)],
                "reach": [Double(frame.reach.left), Double(frame.reach.right)],
                "drift": frame.drift?.summary ?? "",
                "split": g.splitMirror != nil,
                "gridX": Double(g.layoutOriginX), "gridW": Double(g.mainGridWidth),
                "mirrorGridX": g.splitMirror.map { Double($0.gridX) } ?? -1,
                "mirrorDx": Double(g.splitMirror?.offset(forX: point.x) ?? 0),
                "railW": Double(g.backspaceRailWidth), "keyW": Double(g.keyWidth), "keyH": Double(g.keyHeight),
                "drawnSurface": TouchProbe.rect(shown?.surface),
                "drawnGrid": TouchProbe.rect(shown?.primary),
                "drawnMirror": TouchProbe.rect(shown?.mirror),
            ])
        }
        #endif
        // While the emoji picker is open, the mirror half is inert rather than
        // shifted onto the picker, which covers the primary half.
        let dx = splitTouchOffset(
            touch, phase: phase, at: point,
            mirror: state.isEmojiPickerOpen ? nil : g.splitMirror
        )
        handleTouch(
            touch,
            phase: phase,
            at: CGPoint(x: point.x + dx, y: point.y),
            onMirror: dx != 0,
            isSplit: g.splitMirror != nil,
            time: sample.time,
            radius: sample.radius,
            landingNote: phase == .began ? landingNote(sample) : nil,
            ctx: GestureLayoutContext(
                totalWidth: g.totalWidth,
                totalHeight: g.totalHeight,
                stripHeight: g.topInset,
                armWidth: g.armWidth,
                keySide: g.keySide,
                layoutOriginX: g.layoutOriginX,
                mainGridWidth: g.mainGridWidth,
                backspaceRailWidth: g.backspaceRailWidth,
                toolColumnFrame: g.toolColumnFrame,
                toolRowHeight: g.keyHeight + spacing,
                toolColumns: g.toolColumns,
                emojiPickerFrame: g.emojiPickerFrame
            )
        )
    }

    /// Drops what is kept for fingers UIKit no longer tracks: their lift
    /// never arrived. The driving finger's open gesture is forgotten
    /// without typing, so it can neither be typed by the next finger as a
    /// rollover nor make backspace ignore presses beside it.
    private func forgetLostTouches(live: Set<ObjectIdentifier>, current: ObjectIdentifier, time: TimeInterval) {
        var live = live
        live.insert(current)
        if let silent = touchSequencer.dropLostPrimary(live: live, at: time) {
            let bridge = activeBridge
            abandonStaleGesture()
            state.glitches.save(
                String(
                    format: "A finger's lift never reached the keyboard; its gesture (%@, last heard from %.1fs earlier) was dropped without typing when the next finger landed",
                    Self.describeBridge(bridge), silent
                ),
                kind: "lost lift"
            )
        }
        touchFrames.frames.keepOnly(live)
        if splitTouchOffsets.keys.contains(where: { !live.contains($0) }) {
            splitTouchOffsets = splitTouchOffsets.filter { live.contains($0.key) }
        }
    }

    /// What a gesture was on, for the glitch report: never which key.
    private static func describeBridge(_ bridge: ActiveBridge) -> String {
        switch bridge {
        case .none: return "on the keys"
        case .backspace: return "on backspace"
        case .space: return "on the space bar"
        case .enter: return "on return"
        case .zero: return "on zero"
        case .toolColumn: return "on the tool column"
        case .emojiPicker: return "on the emoji picker"
        case .inert: return "on nothing"
        }
    }

    private static func describe(_ shown: LayoutProbeStore.Shown) -> String {
        func r(_ rect: CGRect?) -> String {
            guard let rect else { return "none" }
            return String(format: "(%.0f,%.0f %.0fx%.0f)", rect.minX, rect.minY, rect.width, rect.height)
        }
        return "view \(r(shown.surface)) left grid \(r(shown.primary)) right grid \(r(shown.mirror))"
    }

    /// Checks the grid under a landing finger against where it is drawn.
    /// Returns the correction to read the finger with when the two differ,
    /// and has the keyboard laid out again so the next one agrees.
    private func layoutDrift(
        geometry g: KeyboardGeometry,
        reach: TrayReach,
        shown: LayoutProbeStore.Shown,
        surfaceX: CGFloat
    ) -> LayoutDrift? {
        // In the touch surface's coordinates, which start at the input view.
        func expected(_ gridX: CGFloat) -> CGRect {
            CGRect(x: gridX - reach.left, y: g.topInset, width: g.mainGridWidth, height: g.mainGridHeight)
        }
        func drawn(_ rect: CGRect?) -> CGRect? {
            rect?.offsetBy(dx: -shown.surface.minX, dy: -shown.surface.minY)
        }
        let primaryExpected = expected(g.layoutOriginX)
        guard let primaryDrawn = drawn(shown.primary) else { return nil }
        let mirrorDrawn = drawn(shown.mirror)
        var drift = LayoutDrift.check(expected: primaryExpected, drawn: primaryDrawn)
        if let mirror = g.splitMirror {
            let mirrorExpected = expected(mirror.gridX)
            if !LayoutDrift.isNearer(surfaceX, to: primaryDrawn, than: mirrorDrawn ?? mirrorExpected) {
                drift = LayoutDrift.check(expected: mirrorExpected, drawn: mirrorDrawn)
            }
        }
        // One keyboard drawn while touches expect two halves, or the reverse.
        let splitDiffers = (g.splitMirror != nil) != (mirrorDrawn != nil)
        guard drift != nil || splitDiffers else { return nil }

        let what = drift?.summary
            ?? "split drawn: \(mirrorDrawn != nil), split read: \(g.splitMirror != nil)"
        state.glitches.save(
            "The keys were drawn away from their touch targets; the finger was read where they are drawn: \(what)",
            kind: "layout drift"
        )
        state.onLayoutDrift?()
        return drift
    }

    /// Re-registers the hit regions only when the engine holds a different
    /// layout or layer than the one this touch was drawn with.
    private func syncHitLayout(_ layout: LatticeHitLayout) {
        let key = RegisteredHitLayout.Key(layout: layout, layer: state.currentLayer)
        guard registeredHitLayout.key != key else { return }
        registerHitLayout(layout)
    }

    private func registerHitLayout(_ layout: LatticeHitLayout) {
        registeredHitLayout.key = RegisteredHitLayout.Key(layout: layout, layer: state.currentLayer)
        let commandCol = layout.commandBarOnRight ? 3 : -1
        let mainX = layout.originX
        let originY = layout.originY
        // Diamond hit rects are smaller than the visual to avoid overlapping letter cells.
        let diamondSide = min(layout.keySide, layout.rowHeight) * 0.44
        let diamondHalf = diamondSide / 2
        // Keep the forgiving tap target close to the visible diamond (0.60 of a
        // key). A larger region swallows taps aimed at adjacent letter corners
        // and switches to the number layer instead of typing the letter.
        let commandTapSide = min(layout.keySide, layout.rowHeight) * 0.64
        let commandTapHalf = commandTapSide / 2
        // The bottom-right diamond (the mic by default) also resizes, so it
        // only owns strokes that start near its centre, about 0.17 of a key
        // out, while it's drawn to about 0.28. Taps on the rest of it typed
        // the letter underneath. A tap anywhere on the drawn diamond counts;
        // the target stops at its edge (0.52 × 1.08 / 2 ≈ 0.28), a little
        // smaller than 123's and shift's, since it used to fire by mistake.
        let micTapSide = min(layout.keySide, layout.rowHeight) * 0.52
        let micTapHalf = micTapSide / 2

        // Letter cells come from the same layout numbers that draw the grid,
        // all in one pass. They used to be written by a GeometryReader per key,
        // and after a size change (fold, rotate, screen switch) this function
        // could run with the old cell frames and write them back, so taps hit
        // the previous grid until the keyboard was reopened.
        var regions: [GridPosition: CGRect] = [:]
        for row in 0..<gridRows {
            for col in 0..<gridCols {
                regions[GridPosition(row: row, col: col)] = CGRect(
                    x: mainX + CGFloat(col) * (layout.keySide + spacing),
                    y: originY + CGFloat(row) * (layout.rowHeight + spacing),
                    width: layout.keySide,
                    height: layout.rowHeight
                )
            }
        }

        let globeCenter = CGPoint(
            x: mainX + layout.keySide + spacing / 2,
            y: originY + layout.rowHeight + spacing / 2
        )
        let layerCenter = CGPoint(
            x: mainX + layout.keySide * 2 + spacing * 1.5,
            y: originY + layout.rowHeight + spacing / 2
        )
        let shiftCenter = CGPoint(
            x: mainX + layout.keySide + spacing / 2,
            y: originY + layout.rowHeight * 2 + spacing * 1.5
        )
        let enterCenter = CGPoint(
            x: mainX + layout.keySide * 2 + spacing * 1.5,
            y: originY + layout.rowHeight * 2 + spacing * 1.5
        )

        regions[GridPosition(row: 0, col: commandCol)] = CGRect(
            x: globeCenter.x - diamondHalf,
            y: globeCenter.y - diamondHalf,
            width: diamondSide,
            height: diamondSide
        )
        regions[GridPosition(row: 1, col: commandCol)] = CGRect(
            x: layerCenter.x - diamondHalf,
            y: layerCenter.y - diamondHalf,
            width: diamondSide,
            height: diamondSide
        )
        regions[GridPosition(row: 4, col: commandCol)] = CGRect(
            x: shiftCenter.x - diamondHalf,
            y: shiftCenter.y - diamondHalf,
            width: diamondSide,
            height: diamondSide
        )
        regions[GridPosition(row: 3, col: commandCol)] = CGRect(
            x: enterCenter.x - diamondHalf,
            y: enterCenter.y - diamondHalf,
            width: diamondSide,
            height: diamondSide
        )
        keyRegions = regions
        // Keep the gutter separate: on number layers the zero key lies between
        // it and the visible spacebar, so a single expanded rect would swallow 0.
        let bottomControls = bottomControlMetrics(
            layoutOriginX: layout.originX,
            mainGridWidth: layout.mainGridWidth
        )
        let bottomBridgeStripRect = CGRect(
            x: bottomControls.spaceX,
            y: originY + layout.mainGridHeight,
            width: bottomControls.spaceWidth,
            height: layout.bottomRowHeight
        )
        spaceBarRegion = bottomBridgeStripRect
        spaceBarGutterRegion = layout.spaceBarGutterRegion
        globeRegion = regions[GridPosition(row: 0, col: commandCol)] ?? .zero
        gestureEngine.updateKeyRegions(regions)
        gestureEngine.labeledDirections = { [state] pos in
            Self.assignedSwipeDirections(at: pos, state: state)
        }
        gestureEngine.hiddenTargetDirections = { [state] pos in
            Self.hiddenSymbolDirections(at: pos, state: state)
        }
        gestureEngine.hiddenTargetMinimumReach = { [state] in
            Self.symbolSwipeMinimumReach(state: state)
        }
        gestureEngine.updateSpaceBarRegion(bottomBridgeStripRect, gutterRegion: spaceBarGutterRegion)
        gestureEngine.updateGlobeRegion(globeRegion)
        gestureEngine.updateResizeRegion(regions[GridPosition(row: 3, col: commandCol)] ?? .zero)
        gestureEngine.updateForgivingCommandRegions([
            GridPosition(row: 1, col: commandCol): CGRect(
                x: layerCenter.x - commandTapHalf,
                y: layerCenter.y - commandTapHalf,
                width: commandTapSide,
                height: commandTapSide
            ),
            GridPosition(row: 4, col: commandCol): CGRect(
                x: shiftCenter.x - commandTapHalf,
                y: shiftCenter.y - commandTapHalf,
                width: commandTapSide,
                height: commandTapSide
            ),
            GridPosition(row: 3, col: commandCol): CGRect(
                x: enterCenter.x - micTapHalf,
                y: enterCenter.y - micTapHalf,
                width: micTapSide,
                height: micTapSide
            )
        ])
    }

    /// Directions on a main-grid key that type something the user can see or
    /// has learned: the key's own swipes, the symbol overlay while it is
    /// shown, and the persistent tab and ".com" shortcuts.
    private static func assignedSwipeDirections(at pos: GridPosition, state: KeyboardState) -> Set<SwipeDirection> {
        let grid = state.currentGrid
        guard grid.indices.contains(pos.row), grid[pos.row].indices.contains(pos.col) else { return [] }

        var directions = Set(grid[pos.row][pos.col].swipes.keys)
        if state.currentLayer == .letters && state.isSymbolOverlayActive && state.showSymbolLabels {
            directions.formUnion(KeyboardLayoutData.activeSymbolOverlayGrid()[pos.row][pos.col].swipes.keys)
        }
        if pos == GridPosition(row: 2, col: 0) {
            directions.insert(.bottomRight)
        }
        if pos == KeyboardLayoutData.pasteBadgePosition, pasteBadgeIsActive(grid: grid, layer: state.currentLayer) {
            directions.insert(KeyboardLayoutData.pasteBadgeDirection)
        }
        if state.currentLayer == .letters && state.isURLField && pos == KeyboardLayoutData.dotComPosition {
            directions.insert(.bottom)
        }
        return directions
    }

    /// The paste badge owns its slot only while nothing else is assigned
    /// there, on the layer being drawn or typed on.
    /// On the letter layer the symbol overlay's slot counts too.
    static func pasteBadgeIsActive(grid: [[KeyConfig]], layer: KeyboardLayer) -> Bool {
        let pos = KeyboardLayoutData.pasteBadgePosition
        let direction = KeyboardLayoutData.pasteBadgeDirection
        func isFree(_ grid: [[KeyConfig]]) -> Bool {
            guard grid.indices.contains(pos.row), grid[pos.row].indices.contains(pos.col) else { return true }
            return grid[pos.row][pos.col].swipes[direction] == nil
        }
        guard grid.indices.contains(pos.row), grid[pos.row].indices.contains(pos.col) else { return false }
        if layer == .letters, !isFree(KeyboardLayoutData.activeSymbolOverlayGrid()) { return false }
        return isFree(grid)
    }

    /// Symbol-overlay directions on the letter layer that still type their
    /// symbol while its label is hidden (see `hiddenSymbolSwipe`).
    private static func hiddenSymbolDirections(at pos: GridPosition, state: KeyboardState) -> Set<SwipeDirection> {
        guard state.currentLayer == .letters else { return [] }
        let overlay = KeyboardLayoutData.activeSymbolOverlayGrid()
        guard overlay.indices.contains(pos.row), overlay[pos.row].indices.contains(pos.col) else { return [] }
        return Set(overlay[pos.row][pos.col].swipes.keys)
            .subtracting(assignedSwipeDirections(at: pos, state: state))
    }

    private func bottomControlMetrics(
        layoutOriginX: CGFloat,
        mainGridWidth: CGFloat,
        layer: KeyboardLayer? = nil
    ) -> BottomControlMetrics {
        guard (layer ?? state.currentLayer) != .letters else {
            return BottomControlMetrics(
                spaceX: layoutOriginX,
                spaceWidth: mainGridWidth,
                zeroX: layoutOriginX,
                zeroWidth: 0
            )
        }

        let spaceWidth = mainGridWidth / 3
        let zeroWidth = max(mainGridWidth - spaceWidth - spacing, 0)
        if commandBarOnRight {
            return BottomControlMetrics(
                spaceX: layoutOriginX + zeroWidth + spacing,
                spaceWidth: spaceWidth,
                zeroX: layoutOriginX,
                zeroWidth: zeroWidth
            )
        }
        return BottomControlMetrics(
            spaceX: layoutOriginX,
            spaceWidth: spaceWidth,
            zeroX: layoutOriginX + spaceWidth + spacing,
            zeroWidth: zeroWidth
        )
    }

    private func isCommandPosition(pos: GridPosition) -> Bool {
        pos.col == 3 || pos.col == -1
    }

    private func compactEmptyColumn(width: CGFloat) -> some View {
        state.theme.emptyColumnBackground
            .frame(width: width)
            .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func internalCommandDiamond(
        config: KeyConfig,
        position: GridPosition,
        size: CGFloat,
        center: CGPoint,
        updatesGlobe: Bool,
        updatesResize: Bool = false,
        isMirror: Bool = false
    ) -> some View {
<<<<<<< HEAD
        DiamondCommandKeyView(
            config: config,
            isActive: isHighlighted(position),
            isShifted: config.specialAction == .shift ? state.isShifted : false,
            isCapsLocked: config.specialAction == .shift ? state.isCapsLocked : false,
            theme: state.theme,
            cornerRadius: state.keyCornerRadius
        )
=======
        ActiveKeyReader(highlight: state.keyHighlight, position: position, isMirror: isMirror) { isActive in
            DiamondCommandKeyView(
                config: config,
                isActive: isActive,
                isShifted: config.specialAction == .shift ? state.isShifted : false,
                isCapsLocked: config.specialAction == .shift ? state.isCapsLocked : false,
                theme: state.theme,
                cornerRadius: state.keyCornerRadius
            )
        }
        .modifier(MicPressEffect(
            model: state.micHold, theme: state.theme, position: position, isMirror: isMirror,
            isMic: config.specialAction == .dictation
        ))
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        .frame(width: size, height: size)
        .position(center)
    }

    private func commandHitRegion(row: Int, col: Int) -> some View {
        GeometryReader { geo in
            let frame = geo.frame(in: .named("keyboard"))
            Color.clear.onAppear {
                keyRegions[GridPosition(row: row, col: col)] = frame
                gestureEngine.updateKeyRegions(keyRegions)
            }
            .onChange(of: frame) { newFrame in
                keyRegions[GridPosition(row: row, col: col)] = newFrame
                gestureEngine.updateKeyRegions(keyRegions)
            }
        }
    }

    private func cutCornersForKey(row: Int, col: Int) -> Set<KeyCorner> {
        var corners: Set<KeyCorner> = []
        if row > 0 && col > 0 { corners.insert(.topLeft) }
        if row > 0 && col < gridCols - 1 { corners.insert(.topRight) }
        if row < gridRows - 1 && col < gridCols - 1 { corners.insert(.bottomRight) }
        if row < gridRows - 1 && col > 0 { corners.insert(.bottomLeft) }
        return corners
    }

    @ViewBuilder
    private func mainGrid(
        width: CGFloat,
        height: CGFloat,
        rowHeight: CGFloat,
        armWidth: CGFloat = 0,
        layer: KeyboardLayer,
        registersRegions: Bool = true
    ) -> some View {
        let colWidth = max((width - spacing * CGFloat(gridCols - 1)) / CGFloat(gridCols), 1)
        let grid = state.grid(for: layer)
        let isSymbolOverlay = layer == .letters && state.isSymbolOverlayActive && state.showSymbolLabels
        let showCenter = layer == .letters ? state.showCenterLabels : true
        let showSwipes = layer == .letters ? state.showCenterLabels : state.showSymbolLabels

        VStack(spacing: spacing) {
            ForEach(0..<gridRows, id: \.self) { row in
                HStack(spacing: spacing) {
                    ForEach(0..<gridCols, id: \.self) { col in
                        let pos = GridPosition(row: row, col: col)
                        let config = grid[row][col]
                        let visualConfig = isSymbolOverlay ? KeyboardLayoutData.activeSymbolOverlayGrid()[row][col] : config
                        let letterSwipeLabels = isSymbolOverlay ? KeyboardLayoutData.activeLetterGrid()[row][col].swipes : nil
<<<<<<< HEAD
                        let isActive = isHighlighted(pos)
=======
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
                        let labelShift: CGFloat = 0

                        ActiveKeyReader(highlight: state.keyHighlight, position: pos, isMirror: !registersRegions) { isActive in
                            CharacterKeyView(
                                config: visualConfig,
                                letterSwipeLabels: letterSwipeLabels,
                                isActive: isActive,
                                showCenter: showCenter,
                                showSwipes: showSwipes,
                                showSymbolOverlay: isSymbolOverlay,
                                isShifted: state.isShifted || state.isCapsLocked,
                                theme: state.theme,
                                cornerRadius: state.keyCornerRadius,
                                cutCorners: cutCornersForKey(row: row, col: col),
                                labelHorizontalShift: labelShift
                            )
                        }
                        .frame(width: colWidth, height: rowHeight)
                        .overlay(
                            overlaysForKey(at: pos, size: CGSize(width: colWidth, height: rowHeight), layer: layer)
                        )
                    }
                }
            }
        }
        .frame(width: width)
    }

    // MARK: - Command Bar

    @ViewBuilder
    private func commandBar(width: CGFloat, totalHeight: CGFloat) -> some View {
        let commands = state.currentCommandBar
        let rowHeight = (totalHeight - spacing * CGFloat(commands.count - 1)) / CGFloat(commands.count)
        let side: CommandVisualSide = commandBarOnRight ? .right : .left

        ZStack {
            if let backspaceIndex = commands.firstIndex(where: { $0.specialAction == .backspace }) {
                let backspacePos = GridPosition(row: backspaceIndex, col: commandBarOnRight ? 3 : -1)

<<<<<<< HEAD
                DeleteColumnKeyView(
                    isActive: isHighlighted(backspacePos),
                    side: side,
                    theme: state.theme,
                    cornerRadius: state.keyCornerRadius
                )
=======
                ActiveKeyReader(highlight: state.keyHighlight, position: backspacePos) { isActive in
                    DeleteColumnKeyView(
                        isActive: isActive,
                        side: side,
                        theme: state.theme,
                        cornerRadius: state.keyCornerRadius
                    )
                }
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
                .frame(width: width * 0.96, height: totalHeight)

                Image(systemName: "delete.backward.fill")
                    .font(.system(size: rowHeight * 0.26))
                    .foregroundColor(state.theme.specialTextColor)
                    .commandLabelDepth(for: state.theme)
                    .position(
                        x: commandBarOnRight ? width * 0.62 : width * 0.38,
                        y: rowCenter(for: backspaceIndex, rowHeight: rowHeight)
                    )
            }

            ForEach(0..<commands.count, id: \.self) { idx in
                let config = commands[idx]
                if config.specialAction != .backspace {
<<<<<<< HEAD
                    DiamondCommandKeyView(
                        config: config,
                        isActive: isHighlighted(GridPosition(row: idx, col: commandBarOnRight ? 3 : -1)),
                        theme: state.theme,
                        cornerRadius: state.keyCornerRadius
                    )
=======
                    ActiveKeyReader(highlight: state.keyHighlight, position: GridPosition(row: idx, col: state.commandBarOnRight ? 3 : -1)) { isActive in
                        DiamondCommandKeyView(
                            config: config,
                            isActive: isActive,
                            theme: state.theme,
                            cornerRadius: state.keyCornerRadius
                        )
                    }
                    .modifier(MicPressEffect(
                        model: state.micHold, theme: state.theme,
                        position: GridPosition(row: idx, col: state.commandBarOnRight ? 3 : -1),
                        isMirror: false,
                        isMic: config.specialAction == .dictation
                    ))
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
                    .frame(width: rowHeight * 0.72, height: rowHeight * 0.72)
                    .position(
                        x: commandBarOnRight ? width * 0.08 : width * 0.92,
                        y: rowCenter(for: idx, rowHeight: rowHeight)
                    )
                }
            }

            ForEach(0..<commands.count, id: \.self) { idx in
                let config = commands[idx]
                let commandPos = GridPosition(row: idx, col: commandBarOnRight ? 3 : -1)

                Color.clear
                    .frame(width: width, height: rowHeight)
                    .position(x: width / 2, y: rowCenter(for: idx, rowHeight: rowHeight))
                .background(
                    GeometryReader { geo in
                        let frame = geo.frame(in: .named("keyboard"))
                        Color.clear.onAppear {
                            if config.specialAction == .globe {
                                globeRegion = frame
                                gestureEngine.updateGlobeRegion(globeRegion)
                            }
                            keyRegions[commandPos] = frame
                            gestureEngine.updateKeyRegions(keyRegions)
                        }
                        .onChange(of: frame) { newFrame in
                            if config.specialAction == .globe {
                                globeRegion = newFrame
                                gestureEngine.updateGlobeRegion(globeRegion)
                            }
                            keyRegions[commandPos] = newFrame
                            gestureEngine.updateKeyRegions(keyRegions)
                        }
                    }
                )
            }
        }
        .frame(width: width, height: totalHeight)
    }

    private func rowCenter(for index: Int, rowHeight: CGFloat) -> CGFloat {
        CGFloat(index) * (rowHeight + spacing) + rowHeight / 2
    }

    // MARK: - Bottom Row

    @ViewBuilder
    private func bottomRow(width: CGFloat, height: CGFloat) -> some View {
        if state.currentLayer == .letters {
<<<<<<< HEAD
            SpaceBarView(
                isActive: isHighlighted(GridPosition(row: 3, col: 0)),
                theme: state.theme,
                cornerRadius: state.keyCornerRadius
            )
=======
            ActiveKeyReader(highlight: state.keyHighlight, position: GridPosition(row: 3, col: 0)) { isActive in
                SpaceBarView(
                    isActive: isActive,
                    theme: state.theme,
                    cornerRadius: state.keyCornerRadius
                )
            }
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
                .frame(width: width, height: height)
                .background(
                    GeometryReader { geo in
                        let frame = geo.frame(in: .named("keyboard"))
                        Color.clear.onAppear {
                            spaceBarRegion = frame
                            gestureEngine.updateSpaceBarRegion(spaceBarRegion)
                        }
                        .onChange(of: frame) { newFrame in
                            spaceBarRegion = newFrame
                            gestureEngine.updateSpaceBarRegion(spaceBarRegion)
                        }
                    }
                )
        } else {
            let parts = state.currentBottomRow
            HStack(spacing: spacing) {
                ForEach(0..<parts.count, id: \.self) { idx in
                    let config = parts[idx]
                    BottomNumberKeyView(
                        config: config,
                        isActive: false,
                        theme: state.theme,
                        cornerRadius: state.keyCornerRadius
                    )
                    .frame(height: height)
                }

                // Remaining space
                SpaceBarView(isActive: false, theme: state.theme, cornerRadius: state.keyCornerRadius)
                    .frame(height: height)
                    .background(
                        GeometryReader { geo in
                            let frame = geo.frame(in: .named("keyboard"))
                            Color.clear.onAppear {
                                spaceBarRegion = frame
                                gestureEngine.updateSpaceBarRegion(spaceBarRegion)
                            }
                            .onChange(of: frame) { newFrame in
                                spaceBarRegion = newFrame
                                gestureEngine.updateSpaceBarRegion(spaceBarRegion)
                            }
                        }
                    )
            }
            .frame(width: width)
        }
    }

    // MARK: - Enter Key

    @ViewBuilder
    private func enterKey(width: CGFloat, height: CGFloat) -> some View {
        let pos = GridPosition(row: 3, col: commandBarOnRight ? 3 : -1)

        ZStack {
<<<<<<< HEAD
            DiamondCommandKeyView(
                config: KeyConfig(tap: "", specialAction: .enter, displayLabel: "return"),
                isActive: isHighlighted(pos),
                theme: state.theme,
                cornerRadius: state.keyCornerRadius
            )
=======
            ActiveKeyReader(highlight: state.keyHighlight, position: pos) { isActive in
                DiamondCommandKeyView(
                    config: KeyConfig(tap: "", specialAction: .enter, displayLabel: "return"),
                    isActive: isActive,
                    theme: state.theme,
                    cornerRadius: state.keyCornerRadius
                )
            }
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
            .frame(width: height * 0.72, height: height * 0.72)
            .position(x: commandBarOnRight ? width * 0.08 : width * 0.92, y: height / 2)

            Color.clear
                .background(
                    GeometryReader { geo in
                        let frame = geo.frame(in: .named("keyboard"))
                        Color.clear.onAppear {
                            keyRegions[pos] = frame
                            gestureEngine.updateKeyRegions(keyRegions)
                            gestureEngine.updateResizeRegion(frame)
                        }
                        .onChange(of: frame) { newFrame in
                            keyRegions[pos] = newFrame
                            gestureEngine.updateKeyRegions(keyRegions)
                            gestureEngine.updateResizeRegion(newFrame)
                        }
                    }
                )
        }
        .frame(width: width, height: height)
    }

    // MARK: - Overlays

    @ViewBuilder
    private func overlaysForKey(at pos: GridPosition, size: CGSize, layer: KeyboardLayer) -> some View {
        ZStack {
            // Tab indicator on key (2,0)
            if pos.row == 2 && pos.col == 0 {
                Image(systemName: "arrow.right.to.line")
                    .font(.system(size: 10))
                    .foregroundColor(state.theme.tapColor)
                    .position(x: size.width * 0.80, y: size.height * 0.82)
            }

            // Clipboard indicator on key (0,0), unless a letter or symbol
            // was put in that slot: then the slot types it and the badge
            // would only cover its label.
            if pos == KeyboardLayoutData.pasteBadgePosition,
               Self.pasteBadgeIsActive(grid: state.grid(for: layer), layer: layer) {
                Text("C")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(state.theme.tapColor)
                    .padding(2)
                    .background(
                        RoundedRectangle(cornerRadius: 2)
                            .fill(state.theme.tapColor.opacity(0.3))
                    )
                    .position(x: size.width * 0.14, y: size.height * 0.15)
            }

            // URL shortcut on h key.
            if pos == KeyboardLayoutData.dotComPosition && layer == .letters && state.isURLField && state.showCenterLabels {
                Text(".com")
                    .keyFont(size: min(size.width, size.height) * 0.16, weight: .medium)
                    .foregroundColor(state.theme.swipeColor)
                    .position(x: size.width * 0.5, y: size.height * 0.88)
            }

            // Punctuation on bottom keys (comma, period, colon, semicolon)
            // These are already in the swipe maps, handled by KeyView
        }
    }

    // MARK: - Active Key Tracking

    private func updateActiveKey(at point: CGPoint) {
        if let pos = gestureEngine.keyPosition(at: point) {
            setActiveKey(pos)
            return
        }
        if spaceBarRegion.contains(point) {
            setActiveKey(GridPosition(row: 3, col: 0))
        }
    }

    /// Runs on every touch sample. A @Published write re-renders the whole
    /// keyboard even when the value is unchanged, so only write on a change.
    private func setActiveKey(_ pos: GridPosition?) {
        if state.activeKeyPosition != pos {
            state.activeKeyPosition = pos
        }
        if pos == nil, state.swipeDirection != nil {
            state.swipeDirection = nil
        }
    }

    // MARK: - Tool column

    private var toolItems: [ToolColumnItem] {
        if state.selectionPreview != nil { return ToolColumnItem.selectionItems }
        return state.toolColumnConfig.items(recents: state.toolEmoji)
    }

    /// Height of the hide-keyboard bar above the wheel, zero when it is off.
    private var toolHideBarHeight: CGFloat {
        state.toolColumnConfig.showsHideBar ? ToolColumnMetrics.hideBarHeight : 0
    }

    private func isOnToolHideBar(_ point: CGPoint, ctx: GestureLayoutContext) -> Bool {
        point.y - ctx.toolColumnFrame.minY < toolHideBarHeight
    }

    /// Height of the settings bar below the wheel, zero when it is off.
    private var toolSettingsBarHeight: CGFloat {
        state.toolColumnConfig.showsSettingsBar ? ToolColumnMetrics.settingsBarHeight : 0
    }

    private func isOnToolSettingsBar(_ point: CGPoint, ctx: GestureLayoutContext) -> Bool {
        ctx.toolColumnFrame.maxY - point.y < toolSettingsBarHeight
    }

    private func toolMaxOffset(_ ctx: GestureLayoutContext) -> CGFloat {
        ToolColumnMetrics.maxOffset(
            itemCount: ToolColumnLayout.rowCount(itemCount: toolItems.count, columns: ctx.toolColumns),
            rowHeight: ctx.toolRowHeight,
            gap: spacing, height: ctx.toolColumnFrame.height - toolHideBarHeight - toolSettingsBarHeight
        )
    }

    private func toolIndex(at point: CGPoint, ctx: GestureLayoutContext) -> Int? {
        guard !isOnToolHideBar(point, ctx: ctx), !isOnToolSettingsBar(point, ctx: ctx) else { return nil }
        return ToolColumnLayout.index(
            at: CGPoint(
                x: point.x - ctx.toolColumnFrame.minX,
                y: point.y - ctx.toolColumnFrame.minY - toolHideBarHeight
            ),
            offset: toolWheel.offset, rowHeight: ctx.toolRowHeight,
            width: ctx.toolColumnFrame.width, columns: ctx.toolColumns,
            itemCount: toolItems.count
        )
    }

    private func beginToolTouch(at point: CGPoint, ctx: GestureLayoutContext) {
        toolTouchIsSearch = state.emojiSearchQuery != nil
        if toolTouchIsSearch {
            beginSearchTouch(at: point, ctx: ctx)
            return
        }
        let now = ProcessInfo.processInfo.systemUptime
        toolDragStart = (toolWheel.offset, point.y)
        toolSamples = [(point.y, now)]
        toolDidScroll = false
        toolTouchOnHideBar = isOnToolHideBar(point, ctx: ctx)
        toolWheel.hidePressed = toolTouchOnHideBar
        toolTouchOnSettingsBar = isOnToolSettingsBar(point, ctx: ctx)
        toolWheel.settingsPressed = toolTouchOnSettingsBar
        toolWheel.pressedIndex = toolIndex(at: point, ctx: ctx)
        cancelToolHold()
        if let open = onOpenToolSettings {
            // A finger resting on the column opens its settings in the app.
            // It counts up like the mic: the cell sinks, a ring runs round
            // it with firmer ticks, and a firm one when the app opens.
            toolWheel.holdHaptics.begin(duration: Self.toolHoldDuration)
            toolWheel.isHolding = true
            let task = DispatchWorkItem {
                guard toolDragStart != nil, !toolDidScroll else {
                    cancelToolHold()
                    return
                }
                toolWheel.holdHaptics.commit()
                toolWheel.isHolding = false
                toolDragStart = nil
                toolWheel.pressedIndex = nil
                toolWheel.hidePressed = false
                toolWheel.settingsPressed = false
                open()
            }
            toolHoldTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + Self.toolHoldDuration, execute: task)
        }
    }

    /// How long a finger rests on the tool column to open its settings.
    private static let toolHoldDuration: TimeInterval = 0.8

    private func cancelToolHold() {
        toolHoldTask?.cancel()
        toolWheel.holdHaptics.cancel()
        if toolWheel.isHolding { toolWheel.isHolding = false }
    }

    private func moveToolTouch(to point: CGPoint, ctx: GestureLayoutContext) {
        if toolTouchIsSearch {
            moveSearchTouch(to: point, ctx: ctx)
            return
        }
        guard let start = toolDragStart else { return }
        let dy = point.y - start.y
        if !toolDidScroll, abs(dy) > ToolColumnMetrics.tapSlop {
            toolDidScroll = true
            cancelToolHold()
            toolWheel.pressedIndex = nil
            toolWheel.hidePressed = false
            toolWheel.settingsPressed = false
            toolSettleToken += 1
            withAnimation(.easeOut(duration: 0.15)) { toolWheel.isScrolling = true }
        }
        guard toolDidScroll else { return }
        // Dragging the finger up moves the list up: further down it.
        toolWheel.offset = ToolColumnMetrics.dragged(start.offset - dy, maxOffset: toolMaxOffset(ctx))
        let now = ProcessInfo.processInfo.systemUptime
        toolSamples.append((point.y, now))
        toolSamples.removeAll { now - $0.time > 0.1 }
    }

    private func endToolTouch(at point: CGPoint, ctx: GestureLayoutContext) {
        if toolTouchIsSearch {
            toolTouchIsSearch = false
            endSearchTouch(at: point, ctx: ctx)
            return
        }
        cancelToolHold()
        defer {
            toolDragStart = nil
            toolWheel.pressedIndex = nil
            toolWheel.hidePressed = false
            toolWheel.settingsPressed = false
            toolTouchOnHideBar = false
            toolTouchOnSettingsBar = false
            toolSamples = []
        }
        guard toolDragStart != nil else { return }
        let items = toolItems

        if !toolDidScroll, toolTouchOnHideBar {
            // Only a tap that lifts on the bar hides the keyboard.
            if isOnToolHideBar(point, ctx: ctx), ctx.toolColumnFrame.contains(point) {
                state.isEmojiPickerOpen = false
                onToolAction(.dismiss)
            }
            return
        }

        if !toolDidScroll, toolTouchOnSettingsBar {
            // Only a tap that lifts on the bar leaves for the app.
            if isOnToolSettingsBar(point, ctx: ctx), ctx.toolColumnFrame.contains(point) {
                state.isEmojiPickerOpen = false
                onOpenSettings?()
            }
            return
        }

        if !toolDidScroll {
            if let index = toolIndex(at: point, ctx: ctx) {
                performToolItem(items[index])
            }
            return
        }

        var velocity: CGFloat = 0
        if let first = toolSamples.first, let last = toolSamples.last, last.time - first.time > 0.008 {
            // Finger moving up (negative dy) scrolls further down the list.
            velocity = -(last.y - first.y) / CGFloat(last.time - first.time)
        }
        let resting = ToolColumnMetrics.resting(
            offset: toolWheel.offset, velocity: velocity,
            rowHeight: ctx.toolRowHeight, maxOffset: toolMaxOffset(ctx)
        )
        // A soft, critically damped settle: no bounce past the row.
        withAnimation(.spring(response: 0.42, dampingFraction: 1)) {
            toolWheel.offset = resting
        }
        state.toolColumnOffset = resting
        // Dim the scroll bar again once the spring has settled.
        toolSettleToken += 1
        let token = toolSettleToken
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            guard token == toolSettleToken else { return }
            withAnimation(.easeOut(duration: 0.2)) { toolWheel.isScrolling = false }
        }
    }

    /// Types the clipboard's text, or explains why there is none to type.
    @discardableResult
    private func pasteFromClipboard() -> Bool {
        switch ClipboardPaste.resolveGeneral(hasFullAccess: state.hasFullAccess) {
        case .text(let content):
            onCharacter(content)
            return true
        case .notice(let message):
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            withAnimation(.easeOut(duration: 0.2)) { state.showNotice(message) }
            return false
        case .image:
            // Nothing went wrong: the image is one Paste away. Point there,
            // and on a second tap hand over to the Apple keyboard.
            var canHandOff = false
            if #available(iOS 27, *) { canHandOff = onNextKeyboard != nil }
            if ClipboardPaste.shouldHandOff(currentNotice: state.notice, canHandOff: canHandOff) {
                onNextKeyboard?()
                return false
            }
            UISelectionFeedbackGenerator().selectionChanged()
            withAnimation(.easeOut(duration: 0.2)) {
                state.showNotice(ClipboardPaste.imageTip(canHandOff: canHandOff), for: 6)
            }
            return false
        }
    }

    private func performToolItem(_ item: ToolColumnItem) {
        switch item {
        case .undo:
            onToolAction(.undo)
        case .redo:
            onToolAction(.redo)
        case .copy:
            onToolAction(.copy)
        case .select:
            // The column swaps to the selection's actions; show them from
            // the top.
            toolWheel.offset = 0
            onToolAction(.select)
        case .selectionCut:
            onToolAction(.selectionCut)
        case .selectionCopy:
            onToolAction(.selectionCopy)
        case .selectionDelete:
            onToolAction(.selectionDelete)
        case .selectionDone:
            onToolAction(.selectionCancel)
        case .paste:
            if pasteFromClipboard() {
                state.afterCharacterInserted()
            }
        case .emoji(let emoji):
            typeEmoji(emoji)
        case .allEmoji:
            if state.isEmojiPickerOpen {
                state.isEmojiPickerOpen = false
            } else {
                emojiPicker.offset = 0
                emojiPicker.section = 0
                state.isEmojiPickerOpen = true
            }
        }
    }

    private func typeEmoji(_ emoji: String) {
        // While search is open the keys type the query; a picked emoji
        // still goes to the field.
        state.isTypingPickedEmoji = true
        onCharacter(emoji)
        state.isTypingPickedEmoji = false
        state.recordEmojiUse(emoji)
        state.afterCharacterInserted()
    }

    // MARK: - Emoji picker

    private var emojiSections: [[String]] {
        [state.rankedEmoji] + EmojiCatalog.categories.map(\.emoji)
    }

    private func emojiPickerLayout(size: CGSize) -> EmojiPickerLayout {
        EmojiPickerLayout(size: size, sections: emojiSections)
    }

    private func emojiLocal(_ point: CGPoint, _ ctx: GestureLayoutContext) -> CGPoint {
        CGPoint(x: point.x - ctx.emojiPickerFrame.minX, y: point.y - ctx.emojiPickerFrame.minY)
    }

    private func beginEmojiTouch(at point: CGPoint, ctx: GestureLayoutContext) {
        let layout = emojiPickerLayout(size: ctx.emojiPickerFrame.size)
        let local = emojiLocal(point, ctx)
        emojiDidScroll = false
        if layout.barTarget(at: local) != nil {
            emojiDragStart = nil
            return
        }
        emojiDragStart = (emojiPicker.offset, point.y)
        emojiSamples = [(point.y, ProcessInfo.processInfo.systemUptime)]
        emojiPicker.pressed = layout.emoji(at: local, offset: emojiPicker.offset)
    }

    private func moveEmojiTouch(to point: CGPoint, ctx: GestureLayoutContext) {
        guard let start = emojiDragStart else { return }
        let dy = point.y - start.y
        if !emojiDidScroll, abs(dy) > ToolColumnMetrics.tapSlop {
            emojiDidScroll = true
            emojiPicker.pressed = nil
        }
        guard emojiDidScroll else { return }
        let layout = emojiPickerLayout(size: ctx.emojiPickerFrame.size)
        emojiPicker.offset = ToolColumnMetrics.dragged(start.offset - dy, maxOffset: layout.maxOffset)
        emojiPicker.section = layout.section(atOffset: emojiPicker.offset)
        let now = ProcessInfo.processInfo.systemUptime
        emojiSamples.append((point.y, now))
        emojiSamples.removeAll { now - $0.time > 0.1 }
    }

    private func endEmojiTouch(at point: CGPoint, ctx: GestureLayoutContext) {
        defer {
            emojiDragStart = nil
            emojiPicker.pressed = nil
            emojiSamples = []
        }
        let layout = emojiPickerLayout(size: ctx.emojiPickerFrame.size)
        let local = emojiLocal(point, ctx)

        if emojiDragStart == nil {
            switch layout.barTarget(at: local) {
            case .abc:
                state.isEmojiPickerOpen = false
            case .search:
                openEmojiSearch()
            case .backspace:
                onBackspace()
            case .category(let index):
                withAnimation(.spring(response: 0.42, dampingFraction: 1)) {
                    emojiPicker.offset = layout.offset(forSection: index)
                }
                emojiPicker.section = index
            case nil:
                break
            }
            return
        }

        if !emojiDidScroll {
            if let emoji = layout.emoji(at: local, offset: emojiPicker.offset) {
                typeEmoji(emoji)
            }
            return
        }

        var velocity: CGFloat = 0
        if let first = emojiSamples.first, let last = emojiSamples.last, last.time - first.time > 0.008 {
            velocity = -(last.y - first.y) / CGFloat(last.time - first.time)
        }
        let resting = ToolColumnMetrics.resting(
            offset: emojiPicker.offset, velocity: velocity,
            rowHeight: layout.cellHeight, maxOffset: layout.maxOffset
        )
        withAnimation(.spring(response: 0.42, dampingFraction: 1)) {
            emojiPicker.offset = resting
        }
        emojiPicker.section = layout.section(atOffset: resting)
    }

    // MARK: - Emoji search

    /// Search takes the tool column's place and hands the keys back, so they
    /// type the query.
    private func openEmojiSearch() {
        emojiPicker.searchOffset = 0
        emojiPicker.searchPressed = nil
        state.isEmojiPickerOpen = false
        state.emojiSearchQuery = ""
    }

    private var emojiSearchResults: [String] {
        emojiPicker.searchResults(for: state.emojiSearchQuery ?? "", recents: state.rankedEmoji)
    }

    private func emojiSearchLayout(size: CGSize) -> EmojiSearchLayout {
        EmojiSearchLayout(size: size, results: emojiSearchResults)
    }

    private func searchLocal(_ point: CGPoint, _ ctx: GestureLayoutContext) -> CGPoint {
        CGPoint(x: point.x - ctx.toolColumnFrame.minX, y: point.y - ctx.toolColumnFrame.minY)
    }

    private func beginSearchTouch(at point: CGPoint, ctx: GestureLayoutContext) {
        let layout = emojiSearchLayout(size: ctx.toolColumnFrame.size)
        // A new query may have fewer rows than the old scroll reached.
        emojiPicker.searchOffset = min(emojiPicker.searchOffset, layout.maxOffset)
        emojiDidScroll = false
        emojiDragStart = (emojiPicker.searchOffset, point.y)
        emojiSamples = [(point.y, ProcessInfo.processInfo.systemUptime)]
        emojiPicker.searchPressed = layout.target(at: searchLocal(point, ctx), offset: emojiPicker.searchOffset)
    }

    private func moveSearchTouch(to point: CGPoint, ctx: GestureLayoutContext) {
        guard let start = emojiDragStart else { return }
        let dy = point.y - start.y
        if !emojiDidScroll, abs(dy) > ToolColumnMetrics.tapSlop {
            emojiDidScroll = true
            emojiPicker.searchPressed = nil
        }
        guard emojiDidScroll else { return }
        let layout = emojiSearchLayout(size: ctx.toolColumnFrame.size)
        emojiPicker.searchOffset = ToolColumnMetrics.dragged(start.offset - dy, maxOffset: layout.maxOffset)
        let now = ProcessInfo.processInfo.systemUptime
        emojiSamples.append((point.y, now))
        emojiSamples.removeAll { now - $0.time > 0.1 }
    }

    private func endSearchTouch(at point: CGPoint, ctx: GestureLayoutContext) {
        let began = emojiPicker.searchPressed
        defer {
            emojiDragStart = nil
            emojiPicker.searchPressed = nil
            emojiSamples = []
        }
        guard emojiDragStart != nil else { return }
        let layout = emojiSearchLayout(size: ctx.toolColumnFrame.size)

        if !emojiDidScroll {
            // Only a tap that lifts on what it pressed counts.
            let target = layout.target(at: searchLocal(point, ctx), offset: emojiPicker.searchOffset)
            guard let target, target == began else { return }
            switch target {
            case .field:
                state.editEmojiSearch(.clear)
                emojiPicker.searchOffset = 0
            case .done:
                state.editEmojiSearch(.finish)
            case .emoji(let emoji):
                typeEmoji(emoji)
            }
            return
        }

        var velocity: CGFloat = 0
        if let first = emojiSamples.first, let last = emojiSamples.last, last.time - first.time > 0.008 {
            velocity = -(last.y - first.y) / CGFloat(last.time - first.time)
        }
        let resting = ToolColumnMetrics.resting(
            offset: emojiPicker.searchOffset, velocity: velocity,
            rowHeight: layout.cellHeight, maxOffset: layout.maxOffset
        )
        withAnimation(.spring(response: 0.42, dampingFraction: 1)) {
            emojiPicker.searchOffset = resting
        }
    }

    // MARK: - Hold: numbers and accents

    /// Arms the hold timer for a finger resting at `point`. Holding a key's
    /// own letter offers its number and accents; resting at the end of a swipe
    /// offers the swiped letter's accents. A key with no accents keeps the old
    /// behaviour and types its number as soon as the hold fires.
    private func scheduleHold(at point: CGPoint, delay: TimeInterval) {
        cancelNumberLongPress()
        holdAnchor = point
        // Holding the globe still picks up the split halves to move them.
        // Any movement first is one of the globe's swipes instead.
        if isSplitShown, let start = gestureEngine.points.first, globeRegion.contains(start) {
            guard distance(start, point) <= holdStillnessRadius else { return }
            let task = DispatchWorkItem {
                guard gestureEngine.hasActiveGesture, activeBridge == .none, !longPressTriggered,
                      distance(start, touchSequencer.lastPoint ?? start) <= holdStillnessRadius else { return }
                beginRepositioning()
            }
            longPressTask = task
            DispatchQueue.main.asyncAfter(deadline: .now() + globeRepositionHoldDuration, execute: task)
            return
        }
        guard state.currentLayer == .letters,
              let startPoint = gestureEngine.points.first,
              let startKey = gestureEngine.keyPosition(at: startPoint),
              (0..<gridRows).contains(startKey.row),
              (0..<gridCols).contains(startKey.col) else {
            return
        }

        let task = DispatchWorkItem {
            guard gestureEngine.hasActiveGesture, activeBridge == .none, !longPressTriggered else { return }
            openHold(at: touchSequencer.lastPoint ?? point)
        }
        longPressTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: task)
    }

    private func openHold(at point: CGPoint) {
        let grid = state.currentGrid
        func key(_ pos: GridPosition) -> KeyConfig? {
            guard (0..<gridRows).contains(pos.row),
                  (0..<gridCols).contains(pos.col),
                  pos.row < grid.count, pos.col < grid[pos.row].count else { return nil }
            let config = grid[pos.row][pos.col]
            return config.specialAction == nil ? config : nil
        }

        switch gestureEngine.provisionalResult(at: point) {
        case .tap(let pos):
            guard let config = key(pos) else { return }
            let number = String(pos.row * gridCols + pos.col + 1)
            let choices = HoldPicker.choicesForHeldKey(letter: state.applyCase(config.tap), number: number)
            longPressTriggered = true
            if choices.count == 1 {
                onCharacter(number)
                state.afterCharacterInserted()
            } else {
                showHoldPicker(choices, at: point)
            }

        case .swipe(let pos, let direction, _):
            openSwipeHold(key(pos)?.swipes[direction], uppercase: false, at: point)

        case .swipeBack(let pos, let direction, _):
            openSwipeHold(key(pos)?.swipes[direction], uppercase: true, at: point)

        default:
            return
        }
    }

    /// Accents for a letter reached by a swipe; a swipe that came back is a
    /// capital, as it is when it lifts.
    private func openSwipeHold(_ letter: String?, uppercase: Bool, at point: CGPoint) {
        guard let letter else { return }
        let cased = uppercase ? letter.uppercased() : state.applyCase(letter)
        let choices = Diacritics.variants(of: cased)
        guard !choices.isEmpty else { return }
        longPressTriggered = true
        showHoldPicker(choices, at: point)
    }

    private func showHoldPicker(_ choices: [String], at point: CGPoint) {
        holdPicker = HoldPicker(choices: choices, anchor: point, cellWidth: HoldPickerView.cellStride)
        state.gestureTrailPoints = []
        setActiveKey(nil)
    }

    private func cancelNumberLongPress() {
        longPressTask?.cancel()
        longPressTask = nil
    }

    // MARK: - Hold: dictation

    /// The key a tap at `pos` would press, if it is the mic.
    private func isDictationKey(_ pos: GridPosition) -> Bool {
        if pos.col == 3 || pos.col == -1 {
            guard let slot = DiamondSlot(commandRow: pos.row) else { return false }
            return KeyboardLayoutData.diamondConfig(slot, layer: state.currentLayer).specialAction == .dictation
        }
        let grid = state.currentGrid
        guard grid.indices.contains(pos.row), grid[pos.row].indices.contains(pos.col) else { return false }
        return grid[pos.row][pos.col].specialAction == .dictation
    }

    /// A finger that lands on the mic sinks it, with a soft tick, and an aura
    /// grows around it while firmer ticks count up; holding until the aura
    /// reaches its rim starts dictation with a firm thunk. The mic is decided
    /// where the finger lands: wandering up to `MicHoldModel.driftAllowance`
    /// afterwards still holds it (re-checking the key at the end cancelled
    /// holds whose thumb had rolled off the small diamond, after the ring
    /// had already closed). Lifting or sliding further first cancels, and the
    /// lift types nothing.
    private func beginMicHold(at point: CGPoint) {
        cancelMicHold()
        guard case .tap(let pos) = gestureEngine.provisionalResult(at: point),
              isDictationKey(pos) else { return }
        let target = MicHoldTarget(position: pos, isMirror: gestureHalfIsMirror)
        micHoldStart = point
        state.micHold.target = target
        state.micHold.haptics.begin(duration: MicHoldModel.duration)
        let task = DispatchWorkItem {
            let now = touchSequencer.lastPoint ?? point
            guard gestureEngine.hasActiveGesture, activeBridge == .none, !longPressTriggered,
                  let start = micHoldStart,
                  distance(start, now) <= MicHoldModel.driftAllowance else {
                cancelMicHold()
                return
            }
            state.micHold.haptics.commit()
            state.micHold.committed = target
            cancelMicHold()
            cancelNumberLongPress()
            longPressTriggered = true
            gestureEngine.touchCancelled()
            state.gestureTrailPoints = []
            setActiveKey(nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + MicPressEffect.popDuration) {
                if state.micHold.committed == target { state.micHold.committed = nil }
            }
            onDictation?()
        }
        micHoldTask = task
        DispatchQueue.main.asyncAfter(deadline: .now() + MicHoldModel.duration, execute: task)
    }

    private func cancelMicHold() {
        micHoldTask?.cancel()
        micHoldTask = nil
        micHoldStart = nil
        state.micHold.haptics.cancel()
        if state.micHold.target != nil {
            state.micHold.target = nil
        }
    }

    // MARK: - Moving the split halves

    /// Holding the globe: the halves follow the finger until a tap that
    /// doesn't drag. The finger on the globe keeps no gesture, so lifting it
    /// switches no keyboard.
    private func beginRepositioning() {
        longPressTriggered = true
        gestureEngine.touchCancelled()
        activeBridge = .inert
        state.gestureTrailPoints = []
        setActiveKey(nil)
        repositionDrags = [:]
        repositionHoldTouch = touchSequencer.primary
        state.isRepositioningSplit = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func endRepositioning() {
        guard state.isRepositioningSplit else { return }
        state.isRepositioningSplit = false
        repositionDrags = [:]
        repositionHoldTouch = nil
        state.setSplitHalfOffsets(state.splitHalfOffsets, persist: true)
    }

    /// One finger while repositioning, in canvas coordinates. A finger on
    /// a half's corner handle resizes the keys, one elsewhere on a half drags
    /// it sideways; "Reset shape" goes back to the automatic key shape; a tap that
    /// doesn't drag, or a touch between the halves, finishes.
    private func repositionTouch(
        _ touch: ObjectIdentifier,
        phase: MultiTouchSurface.Phase,
        at point: CGPoint,
        geometry g: KeyboardGeometry,
        mirror: SplitMirrorLayout
    ) {
        let x = point.x
        switch phase {
        case .began:
            if state.splitKeyAspect != nil,
               let reset = SplitRepositionOverlay.resetFrame(layout: mirror, height: g.totalHeight),
               reset.insetBy(dx: -6, dy: -6).contains(point) {
                state.setSplitKeyAspect(nil, persist: true)
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                return
            }
            if let isLeft = SplitRepositionOverlay.handle(at: point, layout: mirror, height: g.totalHeight) {
                let resize = SplitResize(
                    isLeft: isLeft,
                    startKeyWidth: g.keyWidth,
                    startHeight: state.effectiveKeyboardHeight,
                    startLayoutHeight: g.totalHeight,
                    heightRange: state.minHeight...max(state.minHeight, state.tallestAllowedHeight),
                    widestKeyWidth: SplitSizing.widestFullKeyWidth(
                        totalWidth: mirror.totalWidth, spacing: spacing, minimumRail: g.minimumControlExtent
                    ),
                    minimumRail: g.minimumControlExtent,
                    spacing: spacing
                )
                repositionDrags[touch] = RepositionDrag(
                    isLeft: isLeft, startX: x, start: mirror.offsets, isHoldFinger: false,
                    startY: point.y, resize: resize
                )
                return
            }
            guard let isLeft = mirror.isLeftHalf(atX: x) else {
                endRepositioning()
                return
            }
            repositionDrags[touch] = RepositionDrag(
                isLeft: isLeft, startX: x, start: mirror.offsets, isHoldFinger: false
            )

        case .moved:
            if repositionDrags[touch] == nil, touch == repositionHoldTouch {
                repositionDrags[touch] = RepositionDrag(
                    isLeft: x < (mirror.gapMinX + mirror.gapMaxX) / 2,
                    startX: x, start: mirror.offsets, isHoldFinger: true
                )
            }
            guard var drag = repositionDrags[touch] else { return }
            let dx = x - drag.startX
            let dy = point.y - drag.startY
            if hypot(dx, drag.resize == nil ? 0 : dy) > holdStillnessRadius { drag.moved = true }
            repositionDrags[touch] = drag
            guard drag.moved else { return }
            if let resize = drag.resize {
                let result = resize.result(dx: dx, dy: dy)
                state.setSplitKeyAspect(result.aspect, persist: false)
                if abs(state.keyboardHeight - result.height) >= 1 {
                    state.keyboardHeight = result.height
                }
                return
            }
            // The canvas the drag started on: its halves may have resized since.
            state.setSplitHalfOffsets(
                mirror.dragging(left: drag.isLeft, from: drag.start, by: dx),
                persist: false
            )

        case .ended, .cancelled:
            if touch == repositionHoldTouch { repositionHoldTouch = nil }
            guard let drag = repositionDrags.removeValue(forKey: touch) else { return }
            if drag.resize != nil {
                if drag.moved { state.setSplitKeyAspect(state.splitKeyAspect, persist: true) }
            } else if drag.moved {
                state.setSplitHalfOffsets(state.splitHalfOffsets, persist: true)
            } else if !drag.isHoldFinger, phase == .ended {
                endRepositioning()
            }
        }
    }

    // MARK: - Gesture Trail

    private func resetGestureTrail(at point: CGPoint) {
        state.gestureTrailPoints = state.showGestureTrail ? [trailPoint(point)] : []
    }

    /// Where the finger really is, for a point in hit-test space.
    private func trailPoint(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x + activeTrailOffsetX, y: point.y)
    }

    private func appendGestureTrailPoint(_ hitPoint: CGPoint, force: Bool = false) {
        let point = trailPoint(hitPoint)
        guard state.showGestureTrail else {
            state.gestureTrailPoints = []
            return
        }

        guard let lastPoint = state.gestureTrailPoints.last else {
            state.gestureTrailPoints = [point]
            return
        }

        guard force || distance(point, lastPoint) >= minTrailPointDistance else { return }

        state.gestureTrailPoints.append(point)
        if state.gestureTrailPoints.count > maxTrailDisplayPoints {
            state.gestureTrailPoints.removeFirst(state.gestureTrailPoints.count - maxTrailDisplayPoints)
        }
    }

    private func distance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat {
        let dx = lhs.x - rhs.x
        let dy = lhs.y - rhs.y
        return sqrt(dx * dx + dy * dy)
    }

    // MARK: - Backspace Bridge Gesture

    private enum BackspaceAction {
        case single
        case word
        case cancel
    }

    private func analyzeBackspacePath(_ path: [CGPoint], keySide: CGFloat) -> BackspaceAction {
        guard let start = path.first, let end = path.last else { return .cancel }
        let total = distance(end, start)

        if path.count < 3 || total < keySide * 0.18 {
            return .single
        }

        var maxLeft: CGFloat = 0
        var maxRight: CGFloat = 0
        var maxVertical: CGFloat = 0
        for point in path {
            let dx = point.x - start.x
            let dy = point.y - start.y
            maxLeft = max(maxLeft, -dx)
            maxRight = max(maxRight, dx)
            maxVertical = max(maxVertical, abs(dy))
        }

        let horizontalExcursion = max(maxLeft, maxRight)
        // Cancel-by-large-vertical-slide.
        if maxVertical > horizontalExcursion * 1.3, maxVertical > keySide * 0.7 {
            return .cancel
        }

        // Horizontal swipe → delete word.
        if horizontalExcursion >= keySide * 0.5,
           horizontalExcursion > maxVertical * 1.1 {
            return .word
        }

        // Modest drag → still a single backspace.
        return .single
    }

    // MARK: - Gesture Result Handling

    private func handleGestureResult(_ result: GestureResult) {
        var how = Self.describeShape(of: result)
        if let silence = rolloverSilence {
            how += String(format: ", finished when the next finger landed, %.2fs after this one last moved", silence)
        }
        state.glitches.describing(how) {
            performGestureResult(result)
        }
    }

    private func performGestureResult(_ result: GestureResult) {
        switch result {
        case .tap(let pos):
            handleTap(at: pos)

        case .swipe(let pos, let dir, let reach):
            handleSwipe(from: pos, direction: dir, uppercase: false, reach: reach)

        case .swipeBack(let pos, let dir, let reach):
            handleSwipe(from: pos, direction: dir, uppercase: true, reach: reach)

        case .circle(let pos):
            handleCircle(at: pos)

        case .specialSwipe(let special):
            handleSpecialSwipe(special)

        case .none:
            break
        }
    }

    private func handleTap(at pos: GridPosition) {
        // Spacebar
        if pos == GridPosition(row: 3, col: 0) {
            onCharacter(" ")
            return
        }

        // Command bar keys
        if pos.col == 3 || pos.col == -1 {
            handleCommandTap(row: pos.row)
            return
        }

        // Main grid
        let grid = state.currentGrid
        guard pos.row >= 0 && pos.row < grid.count,
              pos.col >= 0 && pos.col < grid[pos.row].count else { return }

        let config = grid[pos.row][pos.col]

        if let action = config.specialAction {
            handleSpecialAction(action)
            return
        }

        let char = state.applyCase(config.tap)
        if !char.isEmpty {
            onCharacter(char)
            state.afterCharacterInserted()
        }
    }

    private func handleSwipe(from pos: GridPosition, direction: SwipeDirection, uppercase: Bool, reach: CGFloat) {
        if handleCommandSwipe(from: pos, isBackAndForth: uppercase) {
            return
        }

        let grid = state.currentGrid
        guard pos.row >= 0 && pos.row < grid.count,
              pos.col >= 0 && pos.col < grid[pos.row].count else { return }

        let config = grid[pos.row][pos.col]

        // A visible number-layer symbol owns its direction. Persistent commands
        // and hidden letter fallbacks only apply when that cell is unassigned.
        if state.currentLayer != .letters, let char = config.swipes[direction] {
            insertSwipeCharacter(char, uppercase: uppercase, capitalFallback: config.tap)
            return
        }

        // Check for special overlays first
        if pos == KeyboardLayoutData.pasteBadgePosition,
           direction == KeyboardLayoutData.pasteBadgeDirection,
           Self.pasteBadgeIsActive(grid: grid, layer: state.currentLayer) {
            // The "C" badge: paste the clipboard. Without this the swipe
            // fell through to the unassigned-direction fallback and typed "a".
            if pasteFromClipboard() {
                state.afterCharacterInserted()
            }
            return
        }
        if pos.row == 2 && pos.col == 0 && direction == .bottomRight {
            // Tab
            onCharacter("\t")
            return
        }
        if state.currentLayer == .letters && state.isURLField && pos == KeyboardLayoutData.dotComPosition && direction == .bottom {
            onCharacter(".com")
            state.afterCharacterInserted()
            return
        }

        if let char = config.swipes[direction] {
            insertSwipeCharacter(char, uppercase: uppercase, capitalFallback: config.tap)
            return
        }

        // Symbol-overlay swipes stay reachable whether or not their labels are
        // showing. While hidden they are unlabeled targets, so they demand a
        // committed swipe — a fast-typing wobble off a tap must not reach them.
        // Never on an uppercase swipe-back: that gesture means a letter.
        if !uppercase, reach >= symbolSwipeMinimumReach,
           let char = hiddenSymbolSwipe(from: pos, direction: direction) {
            insertSwipeCharacter(char, uppercase: false)
            return
        }

        if let char = numberLayerLetterSwipe(from: pos, direction: direction) {
            insertSwipeCharacter(char, uppercase: uppercase, capitalFallback: config.tap)
            return
        }

        // Unassigned direction: the finger wobbled off a plain tap or a circle
        // fell short. Type the key's base character instead of dropping input.
        if config.specialAction == nil, !config.tap.isEmpty {
            insertSwipeCharacter(config.tap, uppercase: uppercase, capitalFallback: config.tap)
        }
    }

    /// How far a swipe must travel, in key half-sides, to select a symbol whose
    /// label is not currently drawn. Visible labels fire at normal sensitivity;
    /// this only guards the unlabeled ones.
    private var symbolSwipeMinimumReach: CGFloat {
        Self.symbolSwipeMinimumReach(state: state)
    }

    private static func symbolSwipeMinimumReach(state: KeyboardState) -> CGFloat {
        state.isSymbolOverlayActive ? 0 : 0.80
    }

    private func insertSwipeCharacter(_ char: String, uppercase: Bool, capitalFallback: String = "") {
        guard uppercase else {
            onCharacter(state.applyCase(char))
            state.afterCharacterInserted()
            return
        }

        // An uppercase gesture — a loop, or a swipe that came back — is a
        // request for a capital. Punctuation has none, so rather than typing a
        // symbol the gesture never meant to reach, fall back to the key's own
        // letter. On the number layer the fallback is a digit, which has no
        // capital either, so the symbol stands.
        onCharacter(Self.capital(of: char, orElse: capitalFallback))
        state.afterCharacterInserted()
    }

    /// The capital of `char`, or of `fallback` when `char` has no distinct
    /// uppercase form. Returns `char` unchanged when neither does.
    private static func capital(of char: String, orElse fallback: String) -> String {
        let uppercased = char.uppercased()
        if uppercased != char { return uppercased }

        let uppercasedFallback = fallback.uppercased()
        if uppercasedFallback != fallback { return uppercasedFallback }

        return char
    }

    private func hiddenSymbolSwipe(from pos: GridPosition, direction: SwipeDirection) -> String? {
        guard state.currentLayer == .letters else { return nil }
        let symbolOverlayGrid = KeyboardLayoutData.activeSymbolOverlayGrid()
        guard pos.row >= 0 && pos.row < symbolOverlayGrid.count,
              pos.col >= 0 && pos.col < symbolOverlayGrid[pos.row].count else {
            return nil
        }

        return symbolOverlayGrid[pos.row][pos.col].swipes[direction]
    }

    private func numberLayerLetterSwipe(from pos: GridPosition, direction: SwipeDirection) -> String? {
        guard state.currentLayer != .letters else { return nil }
        let letterGrid = KeyboardLayoutData.activeLetterGrid()
        guard pos.row >= 0 && pos.row < letterGrid.count,
              pos.col >= 0 && pos.col < letterGrid[pos.row].count else {
            return nil
        }

        return letterGrid[pos.row][pos.col].swipes[direction]
    }

    private func handleCommandSwipe(from pos: GridPosition, isBackAndForth _: Bool) -> Bool {
        guard pos.col == 3 || pos.col == -1 else { return false }
        let commands = state.currentCommandBar
        guard pos.row >= 0 && pos.row < commands.count else { return false }
        guard commands[pos.row].specialAction == .backspace else { return false }

        (onDeleteWordPart ?? onDeleteWord)()
        return true
    }

    private func handleCircle(at pos: GridPosition) {
        let grid = state.currentGrid
        guard pos.row >= 0 && pos.row < grid.count,
              pos.col >= 0 && pos.col < grid[pos.row].count else { return }

        let config = grid[pos.row][pos.col]
        let char = config.tap.uppercased()
        if !char.isEmpty {
            onCharacter(char)
            state.afterCharacterInserted()
        }
    }

    private func handleCommandTap(row: Int) {
        // Rows 0, 1, 3 and 4 are the diamonds between the keys; what each
        // one does comes from the layout editor (globe, 123, dictation and
        // shift by default). Row 2 is the delete column.
        guard let slot = DiamondSlot(commandRow: row) else {
            if row == 2 { handleSpecialAction(.backspace) }
            return
        }
        let config = KeyboardLayoutData.diamondConfig(slot, layer: state.currentLayer)
        if let action = config.specialAction {
            handleSpecialAction(action)
        } else if !config.tap.isEmpty {
            onCharacter(state.applyCase(config.tap))
            state.afterCharacterInserted()
        }
    }

    private func handleSpecialAction(_ action: SpecialAction) {
        switch action {
        case .globe:
            onNextKeyboard?()
        case .toggleLayer:
            state.toggleLayer()
        case .backspace:
            onBackspace()
        case .enter:
            onEnter()
        case .space:
            onCharacter(" ")
        case .shift:
            state.toggleShift()
        case .tab:
            onCharacter("\t")
        case .clipboard:
            pasteFromClipboard()
        case .dictation:
            // A tap on the mic does nothing: it starts only once held
            // (`beginMicHold`), since casual taps kept starting it.
            break
        }
    }

    private func handleSpecialSwipe(_ special: GestureResult.SpecialSwipe) {
        switch special {
        case .spaceSwipeUp:
            state.toggleSymbolsOnly()
        case .spaceSwipeUpAndBack:
            state.toggleCenterLabels()
        case .spaceCursorLeft:
            onMoveCursor(-1)
        case .spaceCursorRight:
            onMoveCursor(1)
        case .keyboardSpace:
            onCharacter(" ")
        case .keyboardBackspace:
            onBackspace()
        case .globeSwipeLeft, .globeSwipeRight:
            state.toggleFullWidth()
        case .globeSwipeUp:
            state.increaseHeight()
        case .globeSwipeDown:
            state.decreaseHeight()
        case .globeCircle:
            // Split, each half's globe flips that half's backspace and return.
            if isSplitShown, state.keyHighlight.isOnMirror {
                state.splitRightRailOnRight.toggle()
            } else {
                state.toggleCommandBarSide()
            }
        case .globeBackAndForth:
            state.toggleSplit(currentlySplit: isSplitShown)
        }
    }
}

private struct GestureTrailView: View {
    @ObservedObject var model: GestureTrailModel
    let theme: KeyboardTheme

    private var points: [CGPoint] { model.points }

    var body: some View {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: first)
            for point in points.dropFirst() {
                path.addLine(to: point)
            }
        }
        .stroke(
            theme.tapColor.opacity(0.85),
            style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)
        )
        .shadow(color: .black.opacity(0.2), radius: 2)
    }
}

/// An invisible view over a key grid. SwiftUI places it with the keys, so
/// its frame is where that grid really is on screen (see `LayoutDrift`).
private struct LayoutProbe: UIViewRepresentable {
    let store: LayoutProbeStore
    let isMirror: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.backgroundColor = .clear
        view.isOpaque = false
        register(view)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        register(view)
    }

    private func register(_ view: UIView) {
        if isMirror {
            store.mirror = view
        } else {
            store.primary = view
        }
    }
}

/// All the glitch recorder ever shows: a small dot at the keyboard's top
/// edge for a moment after it saved a glitch.
private struct GlitchDot: View {
    @ObservedObject var recorder: GlitchRecorder
    let color: Color

    var body: some View {
        if recorder.justSaved {
            Circle()
                .fill(color.opacity(0.7))
                .frame(width: 5, height: 5)
                .padding(.top, 3)
        }
    }
}

private final class TouchFrameStore {
    struct Frame {
        let geometry: KeyboardGeometry
        let reach: TrayReach
        /// Set when the keys were drawn away from this layout as the finger
        /// landed; the finger is then read where the keys are drawn.
        var drift: LayoutDrift? = nil

        /// Where the touch surface was, in its window, for the keyboard the
        /// finger was aimed at. The finger is placed by where it is on the
        /// glass relative to this, so the view moving or resizing under it
        /// can't turn a still finger into a swipe. Nil in the app's preview.
        var origin: CGPoint? = nil
        /// Where the touch surface really was as the finger landed, to tell
        /// at the lift whether it moved meanwhile.
        var liveOrigin: CGPoint? = nil

        /// The finger's place in the touch surface as it was at touchdown.
        func local(_ sample: MultiTouchSurface.Sample) -> CGPoint {
            guard let origin, let window = sample.window else { return sample.local }
            return CGPoint(x: window.x - origin.x, y: window.y - origin.y)
        }

        /// The finger in canvas coordinates, which start `reach.left` left
        /// of the input view.
        func canvasPoint(_ sample: MultiTouchSurface.Sample) -> CGPoint {
            let at = local(sample)
            let p = drift?.corrected(at) ?? at
            return CGPoint(x: p.x + reach.left, y: p.y)
        }
    }

    var frames = TouchFrames<ObjectIdentifier, Frame>()
    /// The strips beside the input view as of the keyboard's last layout.
    private(set) var drawnBleed: SplitHalfOffsets?

    func recordDrawn(_ bleed: SplitHalfOffsets) -> SplitHalfOffsets {
        drawnBleed = bleed
        return bleed
    }
}

private final class RegisteredHitLayout {
    struct Key: Equatable {
        let layout: LatticeHitLayout
        let layer: KeyboardLayer
    }

    var key: Key?
}

/// Every size and position the keyboard is drawn and hit-tested with, for
/// one keyboard size. Body and touch handling both build it, so taps are
/// always tested against the layout for the size the keyboard really has.
private struct KeyboardGeometry {
    let totalWidth: CGFloat
    let totalHeight: CGFloat
    let minimumControlExtent: CGFloat
    let minimumSpaceBarHeight: CGFloat
    let spaceBarRowRatio: CGFloat
    let maxKeyAspectRatio: CGFloat
    let keyHeightByRowRatio: CGFloat
    let keyHeightBySpaceFloor: CGFloat
    let keyHeight: CGFloat
    let maxKeyWidthByWidth: CGFloat
    let splitKeyWidth: CGFloat
    let resolvedSplit: SplitSizing
    let showsToolColumn: Bool
    let minimumToolColumnWidth: CGFloat
    let roomForKeys: CGFloat
    let maxKeyWidthBySingle: CGFloat
    let fullKeyWidth: CGFloat
    let fullRailWidth: CGFloat
    let keysBlockWidth: CGFloat
    let toolColumnWidth: CGFloat
    let splitSizing: SplitSizing
    let keyWidth: CGFloat
    let keySide: CGFloat
    let shouldDisableCompact: Bool
    let commandColWidth: CGFloat
    let mainGridWidth: CGFloat
    let mainGridHeight: CGFloat
    let spaceBarHeight: CGFloat
    let topInset: CGFloat
    let backspaceRailWidth: CGFloat
    let sidePadding: CGFloat
    let armWidth: CGFloat
    let layoutOriginX: CGFloat
    let splitMirror: SplitMirrorLayout?
    let hitLayout: LatticeHitLayout
    let toolColumnFrame: CGRect
    let toolColumns: Int
    let emojiPickerFrame: CGRect
}

/// A finger dragging one split half sideways.
private struct RepositionDrag {
    let isLeft: Bool
    /// Where the finger was, and where the halves were, when it started.
    let startX: CGFloat
    let start: SplitHalfOffsets
    /// The finger that held the globe.
    let isHoldFinger: Bool
    var startY: CGFloat = 0
    /// Set when the finger landed on a corner handle: it resizes instead.
    var resize: SplitResize? = nil
    /// Past the stillness radius: a drag, not a tap.
    var moved = false
}

/// Outlines both split halves while they can be moved, with a hint between,
/// a resize handle on each half's inner top corner, and "Reset shape" once
/// the keys have a shape of their own.
private struct SplitRepositionOverlay: View {
    let layout: SplitMirrorLayout
    let height: CGFloat
    let keySize: CGSize
    let showsReset: Bool
    let theme: KeyboardTheme

    static let handleRadius: CGFloat = 20
    /// A finger this close to a handle's centre takes it.
    static let handleHitRadius: CGFloat = 32

    /// Centre of each half's resize handle: the top corner nearest the middle.
    static func handleCenter(isLeft: Bool, layout: SplitMirrorLayout) -> CGPoint {
        let inset = handleRadius + 4
        return isLeft
            ? CGPoint(x: layout.leftHalf.upperBound - inset, y: inset)
            : CGPoint(x: layout.rightHalf.lowerBound + inset, y: inset)
    }

    /// Which half's handle is under `point`: true left, false right, nil none.
    static func handle(at point: CGPoint, layout: SplitMirrorLayout, height: CGFloat) -> Bool? {
        for isLeft in [true, false] {
            let c = handleCenter(isLeft: isLeft, layout: layout)
            if hypot(point.x - c.x, point.y - c.y) <= handleHitRadius { return isLeft }
        }
        return nil
    }

    /// The "Reset shape" button at the foot of the middle, or nil when the
    /// middle is too narrow for it.
    static func resetFrame(layout: SplitMirrorLayout, height: CGFloat) -> CGRect? {
        let gap = layout.gapMaxX - layout.gapMinX
        guard gap >= 72 else { return nil }
        let width = min(gap - 12, 124)
        let h: CGFloat = 36
        return CGRect(x: (layout.gapMinX + layout.gapMaxX - width) / 2, y: height - h - 8, width: width, height: h)
    }

    var body: some View {
        let gapWidth = layout.gapMaxX - layout.gapMinX
        ZStack(alignment: .topLeading) {
            halfOutline(layout.leftHalf)
            halfOutline(layout.rightHalf)
            handle(isLeft: true)
            handle(isLeft: false)

            let hint = VStack(spacing: 3) {
                Text("Drag a half to move it")
                    .font(.system(size: 13, weight: .semibold))
                Text("Drag a corner to resize")
                    .font(.system(size: 13, weight: .semibold))
                Text(String(format: "Keys %.0f × %.0f pt", keySize.width, keySize.height))
                    .font(.system(size: 12).monospacedDigit())
                    .opacity(0.8)
                Text("Tap to finish")
                    .font(.system(size: 12))
                    .opacity(0.8)
            }
            .multilineTextAlignment(.center)
            .foregroundColor(theme.specialTextColor)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                // Opaque, so the tool column's labels don't show through.
                RoundedRectangle(cornerRadius: 12)
                    .fill(theme.keyboardBackground)
                    .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(theme.tapColor, lineWidth: 1.5)
            )
            .fixedSize()

            if gapWidth >= 150 {
                hint.position(x: (layout.gapMinX + layout.gapMaxX) / 2, y: height / 2 - (showsReset ? 20 : 0))
            } else {
                hint.position(x: layout.leftHalf.upperBound + gapWidth / 2, y: 64)
            }

            if showsReset, let reset = Self.resetFrame(layout: layout, height: height) {
                Label("Reset shape", systemImage: "arrow.uturn.backward")
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundColor(theme.keyboardBackground)
                    .frame(width: reset.width, height: reset.height)
                    .background(Capsule().fill(theme.tapColor))
                    .position(x: reset.midX, y: reset.midY)
            }
        }
    }

    private func handle(isLeft: Bool) -> some View {
        let c = Self.handleCenter(isLeft: isLeft, layout: layout)
        return ZStack {
            Circle().fill(theme.tapColor)
            Image(systemName: isLeft ? "arrow.down.left.and.arrow.up.right" : "arrow.up.left.and.arrow.down.right")
                .font(.system(size: 17, weight: .bold))
                .foregroundColor(theme.keyboardBackground)
        }
        .frame(width: Self.handleRadius * 2, height: Self.handleRadius * 2)
        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        .position(x: c.x, y: c.y)
    }

    private func halfOutline(_ range: ClosedRange<CGFloat>) -> some View {
        let width = range.upperBound - range.lowerBound
        return ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(theme.tapColor.opacity(0.14))
            RoundedRectangle(cornerRadius: 10)
                .stroke(theme.tapColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
            Image(systemName: "arrow.left.and.right.circle.fill")
                .font(.system(size: 34, weight: .semibold))
                .foregroundColor(theme.tapColor)
        }
        .frame(width: max(width - 4, 0), height: max(height - 4, 0))
        .position(x: range.lowerBound + width / 2, y: height / 2)
    }
}

private struct LatticeHitLayout: Equatable {
    let originX: CGFloat
    let originY: CGFloat
    let layoutWidth: CGFloat
    let mainGridWidth: CGFloat
    let mainGridHeight: CGFloat
    let commandColWidth: CGFloat
    let keySide: CGFloat
    let rowHeight: CGFloat
    let bottomRowHeight: CGFloat
    let commandBarOnRight: Bool

    var spaceBarGutterRegion: CGRect {
        let gridEndX = originX + mainGridWidth
        return CGRect(
            x: commandBarOnRight ? 0 : gridEndX,
            y: originY + mainGridHeight,
            width: max(commandBarOnRight ? originX : layoutWidth - gridEndX, 0),
            height: bottomRowHeight
        )
    }
}

// MARK: - Key Highlight

/// Pressing into the mic: while it is held the key sinks and an aura grows
/// outward from it, past the thumb so it stays visible, to a faint rim; when
/// the hold goes through the key pops back up with a flash. A cancel lets
/// the aura shrink away rather than vanish. Only the copy under the finger
/// reacts; other keys pass through untouched.
private struct MicPressEffect: ViewModifier {
    @ObservedObject var model: MicHoldModel
    let theme: KeyboardTheme
    let position: GridPosition
    let isMirror: Bool
    let isMic: Bool

    static let popDuration: TimeInterval = 0.35
    /// The aura's full width, in diamond frames.
    private static let auraReach: CGFloat = 2.6

    @State private var progress: CGFloat = 0
    @State private var flash: CGFloat = 0

    private var me: MicHoldTarget { MicHoldTarget(position: position, isMirror: isMirror) }
    private var isHeld: Bool { isMic && model.target == me }
    private var isPopping: Bool { isMic && model.committed == me }

    @ViewBuilder
    func body(content: Content) -> some View {
        if isMic {
            content
                .scaleEffect(isPopping ? 1.12 : (isHeld ? 0.86 : 1))
                .brightness(isHeld ? -0.05 : 0)
                .shadow(color: theme.tapColor.opacity(isPopping ? 0.9 : 0), radius: 10)
                .animation(.easeOut(duration: 0.08), value: isHeld)
                .animation(.spring(response: 0.25, dampingFraction: 0.45), value: isPopping)
                .background { aura }
                .onChange(of: isHeld) { held in
                    if held {
                        progress = 0
                        withAnimation(.easeOut(duration: MicHoldModel.duration)) { progress = 1 }
                    } else if !isPopping {
                        withAnimation(.easeOut(duration: 0.15)) { progress = 0 }
                    }
                }
                .onChange(of: isPopping) { popping in
                    guard popping else { return }
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        progress = 0
                        flash = 1
                    }
                    withAnimation(.easeOut(duration: Self.popDuration)) { flash = 0 }
                }
        } else {
            content
        }
    }

    private var aura: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height) * Self.auraReach
            let tint = theme.tapColor
            ZStack {
                // The rim the aura grows to: reaching it means "almost there".
                Circle()
                    .stroke(tint.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4, 4]))
                    .opacity(isHeld ? 1 : 0)
                Circle()
                    .fill(RadialGradient(
                        gradient: Gradient(stops: [
                            .init(color: tint.opacity(0), location: 0.45),
                            .init(color: tint.opacity(0.18 + 0.27 * progress), location: 0.8),
                            .init(color: tint.opacity(0), location: 1),
                        ]),
                        center: .center, startRadius: 0, endRadius: side / 2
                    ))
                    .overlay(Circle().stroke(tint.opacity(0.3 + 0.5 * progress), lineWidth: 2))
                    .scaleEffect(0.4 + 0.6 * progress)
                    .opacity(progress > 0.001 ? 1 : 0)
                Circle()
                    .fill(RadialGradient(
                        gradient: Gradient(colors: [tint.opacity(0.8), tint.opacity(0.3), tint.opacity(0)]),
                        center: .center, startRadius: 0, endRadius: side / 2
                    ))
                    .scaleEffect(0.6 + 0.4 * (1 - flash))
                    .opacity(flash)
            }
            .frame(width: side, height: side)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .allowsHitTesting(false)
    }
}

/// Renders `content` with whether `position` is the pressed key. It listens to
/// the highlight on its own, so a press re-renders only the key it lands on
/// and the key it leaves, not the whole keyboard.
private struct ActiveKeyReader<Content: View>: View {
    let highlight: KeyHighlightModel
    let position: GridPosition
    /// Whether this key is drawn on the split keyboard's mirror half.
    var isMirror: Bool = false
    @ViewBuilder let content: (Bool) -> Content
    @State private var isActive = false

    var body: some View {
        content(isActive)
            .onReceive(
                highlight.$position
                    .combineLatest(highlight.$isOnMirror)
                    .map { [position, isMirror] in $0.0 == position && $0.1 == isMirror }
                    .removeDuplicates()
            ) { active in
                if isActive != active {
                    isActive = active
                }
            }
    }
}

// MARK: - Multi-touch Surface

/// A transparent UIKit view that reports every finger on its own, identified
/// across its lifetime, in the view's own coordinates (the same space as the
/// "keyboard" coordinate space it overlays).
struct MultiTouchSurface: UIViewRepresentable {
    enum Phase {
        case began, moved, ended, cancelled
    }

    /// A finger's position in the touch view, with that view's size when it
    /// was read.
    struct Sample {
        let local: CGPoint
        let surfaceSize: CGSize
        /// Size of the contact patch. A thumb tip is small; the base of the
        /// thumb or a palm is several times larger.
        var radius: CGFloat = 0
        /// When the finger was last seen (`UITouch.timestamp`).
        var time: TimeInterval = 0
        /// The finger in its window: its place on the glass, whatever the
        /// touch view does.
        var window: CGPoint? = nil
        /// The touch view's origin in that window, now.
        var surfaceOrigin: CGPoint? = nil
        /// Every finger UIKit is tracking in this event, on any of the
        /// keyboard's touch views, nil when unknown. A finger missing from
        /// it has lifted, whether or not its lift was ever delivered.
        var liveTouches: Set<ObjectIdentifier>? = nil
        /// At touchdown only: how long after the finger landed this first
        /// report arrived (`systemUptime` minus `UITouch.timestamp`), and the
        /// samples UIKit had queued for it, with how far the first of them
        /// is from where it is now. A late first report means part of the
        /// stroke happened before the keyboard heard of it.
        var beganLatency: TimeInterval? = nil
        /// At touchdown only: the touch's window and that window's screen.
        var windowSize: CGSize? = nil
        var screenSize: CGSize? = nil
        /// The window's origin on its screen.
        var windowOriginOnScreen: CGPoint? = nil
        /// Set when the touchdown was held back as pinned (see
        /// `PinnedTouchdowns`) and this sample stands in for it: where, in
        /// the window, the touchdown was reported.
        var pinnedFrom: CGPoint? = nil
        var coalescedCount: Int = 0
        var coalescedShift: CGFloat = 0
    }

    let onTouch: (ObjectIdentifier, Phase, Sample) -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.onTouch = onTouch
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.onTouch = onTouch
    }

    final class TouchView: UIView {
        var onTouch: ((ObjectIdentifier, Phase, Sample) -> Void)?
        /// Report positions and size in this view's space instead (for the
        /// strips beside the input view, which report in the keyboard's).
        weak var reportingSpace: UIView?

        override init(frame: CGRect) {
            super.init(frame: frame)
            isMultipleTouchEnabled = true
            isExclusiveTouch = false
            backgroundColor = .clear
            isOpaque = false
        }

        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            report(touches, .began, event)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            report(touches, .moved, event)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            report(touches, .ended, event)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            report(touches, .cancelled, event)
        }

        private func report(_ touches: Set<UITouch>, _ phase: Phase, _ event: UIEvent?) {
            // Fingers that change in the same frame are replayed oldest first.
            let space = reportingSpace ?? self
            let live = event?.allTouches.map { Set($0.map(ObjectIdentifier.init)) }
            for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
                #if DEBUG
                TouchProbe.touch(touch, phase: "\(phase)", event: event, view: space)
                #endif
                var latency: TimeInterval?
                var queued = 0
                var shift: CGFloat = 0
                if phase == .began {
                    latency = ProcessInfo.processInfo.systemUptime - touch.timestamp
                    if let samples = event?.coalescedTouches(for: touch), let first = samples.first {
                        queued = samples.count
                        let a = first.location(in: space), b = touch.location(in: space)
                        shift = hypot(a.x - b.x, a.y - b.y)
                    }
                }
                var sample = Sample(
                    local: touch.location(in: space),
                    surfaceSize: space.bounds.size,
                    radius: touch.majorRadius,
                    time: touch.timestamp,
                    window: touch.location(in: nil),
                    surfaceOrigin: space.convert(CGPoint.zero, to: nil),
                    liveTouches: live
                )
                sample.beganLatency = latency
                if phase == .began, let window = space.window {
                    sample.windowSize = window.bounds.size
                    let screen = window.windowScene?.screen ?? window.screen
                    sample.screenSize = screen.bounds.size
                    sample.windowOriginOnScreen = window.convert(CGPoint.zero, to: screen.coordinateSpace)
                }
                sample.coalescedCount = queued
                sample.coalescedShift = shift
                onTouch?(ObjectIdentifier(touch), phase, sample)
            }
        }
    }
}

private struct GestureLayoutContext {
    let totalWidth: CGFloat
    let totalHeight: CGFloat
    let stripHeight: CGFloat
    let armWidth: CGFloat
    let keySide: CGFloat
    let layoutOriginX: CGFloat
    let mainGridWidth: CGFloat
    let backspaceRailWidth: CGFloat
    var toolColumnFrame: CGRect = .zero
    var toolRowHeight: CGFloat = 74
    var toolColumns: Int = 1
    var emojiPickerFrame: CGRect = .zero
}

private struct BottomControlMetrics {
    let spaceX: CGFloat
    let spaceWidth: CGFloat
    let zeroX: CGFloat
    let zeroWidth: CGFloat

    var hasZeroKey: Bool { zeroWidth > 0 }
}

private struct BackspaceScrubTracker {
    private(set) var deletedWord = false
    private var start: CGPoint?
    private var isArmed = false

    mutating func reset(start: CGPoint? = nil) {
        self.start = start
        isArmed = false
        deletedWord = false
    }

    mutating func observe(_ point: CGPoint, keySide: CGFloat) -> Bool {
        guard let start else { return false }
        let horizontal = abs(point.x - start.x)
        let vertical = abs(point.y - start.y)
        let outwardThreshold = max(keySide * 0.42, 28)
        let returnThreshold = max(keySide * 0.18, 14)

        if !isArmed {
            if horizontal >= outwardThreshold, horizontal > vertical * 1.15 {
                isArmed = true
            }
            return false
        }

        guard hypot(horizontal, vertical) <= returnThreshold else { return false }
        isArmed = false
        deletedWord = true
        return true
    }
}

/// Holding backspace deletes again and again, like the system keyboard:
/// one character at a time at first, whole words once the hold goes on.
/// A reference type so the timer outlives the view value that started it.
final class BackspaceRepeater {
    /// Hold this long before the first repeat.
    static let initialDelay: TimeInterval = 0.45
    static let characterInterval: TimeInterval = 0.09
    static let wordInterval: TimeInterval = 0.25
    /// Characters deleted one by one before switching to words.
    static let charactersBeforeWords = 20
    /// Points the finger may drift and still count as holding.
    static let stillnessRadius: CGFloat = 12

    private var timer: Timer?
    private var repeats = 0
    /// True once the hold has deleted anything.
    private(set) var didRepeat = false
    /// Where a hold after a scrub began, so stillness is measured from
    /// there rather than from the touchdown. Nil until a scrub deletes.
    private(set) var anchor: CGPoint?

    func start(deleteCharacter: @escaping () -> Void, deleteWord: @escaping () -> Void) {
        reset()
        schedule(after: Self.initialDelay, deleteCharacter, deleteWord)
    }

    /// A swipe out and back has just deleted a word. If the finger now
    /// stays put, keep deleting whole words, as a long hold does, starting
    /// after `initialDelay`. Each new scrub restarts the wait.
    func holdWords(at point: CGPoint, deleteWord: @escaping () -> Void) {
        stop()
        anchor = point
        repeats = Self.charactersBeforeWords
        schedule(after: Self.initialDelay, {}, deleteWord)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func reset() {
        stop()
        repeats = 0
        didRepeat = false
        anchor = nil
    }

    private func schedule(after delay: TimeInterval, _ deleteCharacter: @escaping () -> Void, _ deleteWord: @escaping () -> Void) {
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            guard let self else { return }
            self.didRepeat = true
            if self.repeats < Self.charactersBeforeWords {
                deleteCharacter()
                self.repeats += 1
                self.schedule(after: Self.characterInterval, deleteCharacter, deleteWord)
            } else {
                deleteWord()
                self.schedule(after: Self.wordInterval, deleteCharacter, deleteWord)
            }
        }
        // Common modes, so it keeps firing while touches are being tracked.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
}

/// What a tap on the tool column asks the controller to do. Paste and emoji
/// go through `onCharacter` like any other typing.
enum ToolColumnAction: Equatable {
    case undo, redo, copy
    /// Opens the keyboard's own selection at the cursor, then acts on it.
    case select, selectionCut, selectionCopy, selectionDelete, selectionCancel
    /// Hides the keyboard, as the system keyboard's dismiss key does.
    case dismiss
}

/// Extended bridge shape: covers the full keyboard width.
/// Top bridge (inverted U extended): full-width top strip + left/right margin panels reaching down to midY,
///   plus inner arm cut-in at the grid boundary.
/// Bottom bridge (U extended): full-width bottom strip + left/right margin panels reaching up from midY,
///   plus inner arm cut-in at the grid boundary.
/// midY is expressed in the view's local coordinate space (y=0 at the shape's top-left origin).
struct ExtendedBridgeShape: Shape {
    enum Side { case top, bottom }
    let side: Side
    let totalWidth: CGFloat
    let mainGridWidth: CGFloat
    let layoutOriginX: CGFloat
    let stripHeight: CGFloat
    let armWidth: CGFloat
    let rowHeight: CGFloat
    let midY: CGFloat
    let corner: CGFloat = 6

    func path(in rect: CGRect) -> Path {
        // The shape's frame is (totalWidth × (stripHeight + rowHeight)).
        // For .top  shape is positioned so y=0 is the top edge of the keyboard.
        // For .bottom shape is positioned so y=(stripHeight+rowHeight) is the bottom edge.
        //
        // Grid inner boundary in local coords:
        //   gridLeft  = layoutOriginX
        //   gridRight = layoutOriginX + mainGridWidth
        //
        // .top:  arm cut-in is at y=stripHeight.
        //        left margin panel: x in [0, gridLeft], y in [0, midY_local]
        //        right margin panel: x in [gridRight, totalWidth], y in [0, midY_local]
        //        midY_local = midY  (midY passed in = stripHeight + mainGridHeight/2 in keyboard coords,
        //                            which equals the same offset from the top of this view since the view
        //                            starts at y=0 of the keyboard)
        // .bottom: arm cut-in is at y=rowHeight (from the top of this view = gridBottom in keyboard coords).
        //          left/right margin panels from y=(rowHeight - (midY_local_offset)) to y=rowHeight
        //          midY_local = midY - (totalHeight - stripHeight - rowHeight)
        //          Actually easier: pass midY as keyboard-space; this view's y=0 maps to keyboard y=(gridBottom).
        //          So local y for midY = midY - (gridBottom), where gridBottom = stripHeight + mainGridHeight
        //          But we don't have mainGridHeight directly — however midY = stripHeight + mainGridHeight/2,
        //          and the bottom bridge view top is at keyboard y = stripHeight + mainGridHeight = 2*midY - stripHeight.
        //          local_midY = midY - (2*midY - stripHeight) = stripHeight - midY  [negative if midY > stripHeight]
        //          That's always <= 0, meaning midY is above this view — so the margin panels span the full arm height.
        //          Simpler: for .bottom just make the margin panels run the full arm height (rowHeight) since midY
        //          is always at or above the bottom bridge view's top edge.
        var p = Path()
        let gridLeft = layoutOriginX
        let gridRight = layoutOriginX + mainGridWidth

        switch side {
        case .top:
            // midY in local coords (view starts at keyboard y=0, so local == keyboard for this view)
            let panelBottom = midY  // left/right margin panels run from y=0 down to midY

            // Outer contour, clockwise from top-left:
            // Top-left → top-right (full width strip)
            p.move(to: CGPoint(x: 0, y: 0))
            p.addLine(to: CGPoint(x: totalWidth, y: 0))

            // Right edge down to bottom of right margin panel
            p.addLine(to: CGPoint(x: totalWidth, y: panelBottom))

            // Right margin panel inner edge (left side of right margin, going up to the arm cut-in)
            p.addLine(to: CGPoint(x: gridRight, y: panelBottom))
            p.addLine(to: CGPoint(x: gridRight, y: stripHeight + rowHeight))
            // Arm inner-corner cut-in (right arm)
            p.addLine(to: CGPoint(x: gridRight - armWidth, y: stripHeight + rowHeight))
            p.addLine(to: CGPoint(x: gridRight - armWidth, y: stripHeight + corner))
            p.addQuadCurve(
                to: CGPoint(x: gridRight - armWidth - corner, y: stripHeight),
                control: CGPoint(x: gridRight - armWidth, y: stripHeight)
            )
            // Inner bottom of the strip, right portion → left portion
            p.addLine(to: CGPoint(x: gridLeft + armWidth + corner, y: stripHeight))
            // Arm inner-corner cut-in (left arm)
            p.addQuadCurve(
                to: CGPoint(x: gridLeft + armWidth, y: stripHeight + corner),
                control: CGPoint(x: gridLeft + armWidth, y: stripHeight)
            )
            p.addLine(to: CGPoint(x: gridLeft + armWidth, y: stripHeight + rowHeight))
            p.addLine(to: CGPoint(x: gridLeft, y: stripHeight + rowHeight))
            // Left margin panel inner edge (right side of left margin, going up from arm bottom to panelBottom)
            p.addLine(to: CGPoint(x: gridLeft, y: panelBottom))
            // Left edge back to top-left
            p.addLine(to: CGPoint(x: 0, y: panelBottom))
            p.addLine(to: CGPoint(x: 0, y: 0))
            p.closeSubpath()

        case .bottom:
            // For the bottom bridge, this view's local y=0 corresponds to keyboard y=gridBottom,
            // and local y=(rowHeight+stripHeight) is the keyboard bottom edge.
            // midY (keyboard space) is above this view's top, so margin panels always span the full arm height.
            // We draw the full left/right margin panels (full rowHeight tall) as side extensions.

            // Outer contour, clockwise from top-left:
            // Left outer edge top-left corner of left margin panel
            p.move(to: CGPoint(x: 0, y: 0))
            // Left margin panel top-right corner → arm inner corner
            p.addLine(to: CGPoint(x: gridLeft, y: 0))
            p.addLine(to: CGPoint(x: gridLeft, y: rowHeight))
            p.addLine(to: CGPoint(x: gridLeft + armWidth, y: rowHeight))
            // Left arm inner corner (bottom of arm meets grid)
            p.addLine(to: CGPoint(x: gridLeft + armWidth, y: corner))
            p.addQuadCurve(
                to: CGPoint(x: gridLeft + armWidth + corner, y: 0),
                control: CGPoint(x: gridLeft + armWidth, y: 0)
            )
            // Inner top of the strip, left portion → right portion (below grid)
            p.addLine(to: CGPoint(x: gridRight - armWidth - corner, y: 0))
            // Right arm inner corner
            p.addQuadCurve(
                to: CGPoint(x: gridRight - armWidth, y: corner),
                control: CGPoint(x: gridRight - armWidth, y: 0)
            )
            p.addLine(to: CGPoint(x: gridRight - armWidth, y: rowHeight))
            p.addLine(to: CGPoint(x: gridRight, y: rowHeight))
            // Right margin panel inner edge going back up
            p.addLine(to: CGPoint(x: gridRight, y: 0))
            // Right outer edge top → bottom
            p.addLine(to: CGPoint(x: totalWidth, y: 0))
            p.addLine(to: CGPoint(x: totalWidth, y: rowHeight + stripHeight))
            // Bottom edge right → left
            p.addLine(to: CGPoint(x: 0, y: rowHeight + stripHeight))
            p.closeSubpath()
        }
        return p
    }
}

<<<<<<< HEAD
// MARK: - Landscape Split Keyboard

/// Root keyboard view. Portrait shows the single keyboard; landscape shows a
/// copy of the 3x3 grid at each screen edge so each thumb has its own,
/// with the backspace/return rails facing the empty middle.
struct KeyboardContainerView: View {
    @ObservedObject var state: KeyboardState
    let onCharacter: (String) -> Void
    let onBackspace: () -> Void
    let onDeleteWord: () -> Void
    let onDeleteLine: () -> Void
    let onEnter: () -> Void
    let onMoveCursor: (Int) -> Void
    let onNextKeyboard: (() -> Void)?

    /// Neither half may take more than this share of the width, so a
    /// narrow landscape window still leaves a gap between them.
    private let maxHalfShare: CGFloat = 0.45

    var body: some View {
        if state.isSplitLayout {
            GeometryReader { geo in
                let height = state.effectiveKeyboardHeight
                let halfWidth = min(
                    KeyboardView.splitHalfWidth(forHeight: height),
                    geo.size.width * maxHalfShare
                )

                HStack(spacing: 0) {
                    keyboard(railOnRight: true)
                        .frame(width: halfWidth)
                    Spacer(minLength: 0)
                    keyboard(railOnRight: false)
                        .frame(width: halfWidth)
                }
                .frame(width: geo.size.width, height: height)
            }
            .frame(height: state.effectiveKeyboardHeight)
            .background(state.theme.keyboardBackground)
        } else {
            keyboard(railOnRight: nil)
        }
    }

    private func keyboard(railOnRight: Bool?) -> KeyboardView {
        KeyboardView(
            state: state,
            onCharacter: onCharacter,
            onBackspace: onBackspace,
            onDeleteWord: onDeleteWord,
            onDeleteLine: onDeleteLine,
            onEnter: onEnter,
            onMoveCursor: onMoveCursor,
            onNextKeyboard: onNextKeyboard,
            commandBarSideOverride: railOnRight
        )
    }
}
=======
// MARK: - Hold Picker

/// The strip of a held letter's number and accents, drawn above the finger.
/// The first choice opens under the finger; sliding sideways moves along it.
// MARK: - Space-Bar Joystick

/// Drives the ring shown while the space-bar joystick is open, and the
/// clock that opens it and repeats lines while the thumb rests. Observed
/// only by the ring, so it moving doesn't redraw the keys.
final class SpaceJoystickModel: ObservableObject {
    /// Where the joystick opened, nil while it is closed.
    @Published private(set) var center: CGPoint?
    /// How far the thumb leans from `center`.
    @Published private(set) var lean: CGSize = .zero
    /// -1 while moving lines up, 1 down, 0 otherwise.
    @Published private(set) var lineDirection = 0

    private var timer: Timer?
    private let opening = UIImpactFeedbackGenerator(style: .light)
    private let line = UISelectionFeedbackGenerator()

    /// `tick` advances the tracker and returns its move and new state;
    /// `apply` carries the move out.
    func start(
        tick: @escaping () -> (SpaceCursorTracker.Move?, SpaceCursorTracker),
        apply: @escaping (SpaceCursorTracker.Move) -> Void
    ) {
        stop()
        opening.prepare()
        let timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            let (move, tracker) = tick()
            self?.show(tracker)
            if let move { apply(move) }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func show(_ tracker: SpaceCursorTracker) {
        guard let open = tracker.joystickLean else {
            if center != nil { center = nil }
            return
        }
        if center != open.center {
            center = open.center
            opening.impactOccurred(intensity: 0.7)
            line.prepare()
        }
        if lean != open.lean { lean = open.lean }
        if lineDirection != tracker.lineDirection {
            lineDirection = tracker.lineDirection
            if lineDirection != 0 { line.selectionChanged() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        if center != nil { center = nil }
        lean = .zero
        lineDirection = 0
    }
}

/// A ring floating above the thumb while the space-bar joystick is open:
/// four arrows, the one in use lit, and a knob that follows the lean.
struct SpaceJoystickView: View {
    @ObservedObject var model: SpaceJoystickModel
    let offsetX: CGFloat
    let totalWidth: CGFloat
    let theme: KeyboardTheme

    static let radius: CGFloat = 46
    /// Gap between the ring and the thumb's contact point, so the thumb
    /// doesn't hide it.
    private let fingerClearance: CGFloat = 30

    var body: some View {
        if let center = model.center {
            let r = Self.radius
            let x = min(max(center.x + offsetX, r + 4), totalWidth - r - 4)
            let y = max(center.y - fingerClearance - r, r + 4)
            let lean = model.lean
            let sideways = model.lineDirection == 0 && abs(lean.width) >= SpaceCursorTracker.trackpadDeadZone
            let reach = r * 0.45
            let knob = CGSize(
                width: min(max(lean.width * 0.6, -reach), reach),
                height: min(max(lean.height * 1.2, -reach), reach)
            )
            ZStack {
                Circle()
                    .fill(theme.keyBackground)
                    .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
                Circle()
                    .stroke(theme.tapColor.opacity(0.75), lineWidth: 2)
                arrow("arrowtriangle.up.fill", lit: model.lineDirection < 0)
                    .offset(y: -r * 0.66)
                arrow("arrowtriangle.down.fill", lit: model.lineDirection > 0)
                    .offset(y: r * 0.66)
                arrow("arrowtriangle.left.fill", lit: sideways && lean.width < 0)
                    .offset(x: -r * 0.66)
                arrow("arrowtriangle.right.fill", lit: sideways && lean.width > 0)
                    .offset(x: r * 0.66)
                Circle()
                    .fill(theme.tapColor.opacity(0.85))
                    .frame(width: r * 0.5, height: r * 0.5)
                    .offset(knob)
            }
            .frame(width: r * 2, height: r * 2)
            .offset(x: x - r, y: y - r)
            .transition(.opacity)
        }
    }

    private func arrow(_ name: String, lit: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(lit ? theme.tapColor : theme.swipeColor.opacity(0.7))
            .scaleEffect(lit ? 1.35 : 1)
    }
}

struct HoldPickerView: View {
    let picker: HoldPicker
    let fingerX: CGFloat
    let totalWidth: CGFloat
    let totalHeight: CGFloat
    let theme: KeyboardTheme

    static let cellWidth: CGFloat = 36
    static let cellGap: CGFloat = 2
    static var cellStride: CGFloat { cellWidth + cellGap }
    private let cellHeight: CGFloat = 46
    private let padding: CGFloat = 4
    /// Clearance between the strip and the finger's contact point, so the
    /// thumb does not hide the choice it is on.
    private let fingerClearance: CGFloat = 34

    var body: some View {
        let count = CGFloat(picker.choices.count)
        let width = count * Self.cellWidth + (count - 1) * Self.cellGap + padding * 2
        let height = cellHeight + padding * 2
        let preferredX = fingerX - padding - CGFloat(picker.initialIndex) * Self.cellStride - Self.cellWidth / 2
        let x = min(max(preferredX, 2), max(totalWidth - width - 2, 2))
        let above = picker.anchor.y - fingerClearance - height
        let y = above >= 2 ? above : min(picker.anchor.y + fingerClearance, totalHeight - height - 2)

        HStack(spacing: Self.cellGap) {
            ForEach(Array(picker.choices.enumerated()), id: \.offset) { index, choice in
                let isSelected = index == picker.selectedIndex
                Text(choice)
                    .keyFont(size: 24, weight: .medium, scales: false)
                    .foregroundColor(isSelected ? theme.keyboardBackground : theme.tapColor)
                    .frame(width: Self.cellWidth, height: cellHeight)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? theme.tapColor : Color.clear)
                    )
            }
        }
        .padding(padding)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(theme.keyBackground)
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(theme.keyBorder, lineWidth: 1)
        )
        .offset(x: x, y: y)
    }
}

// MARK: - Tool Column View

/// Scroll state for the tool column, observed only by the column itself.
final class ToolWheelModel: ObservableObject {
    /// How far the wheel is scrolled, in points.
    @Published var offset: CGFloat = 0
    /// True while the column is being dragged or is settling; its scroll
    /// bar brightens then.
    @Published var isScrolling = false
    /// Row the finger is on, drawn pressed while it stays a tap.
    @Published var pressedIndex: Int?
    /// True while a finger rests on the hide bar.
    @Published var hidePressed = false
    /// True while a finger rests on the settings bar.
    @Published var settingsPressed = false
    /// True while a resting finger counts up to opening the tool settings.
    @Published var isHolding = false
    let holdHaptics = HoldHaptics()
}

/// The scrolling column beside the keys: equal, full-size rows that slide
/// under the finger. Touches are handled by the keyboard's touch surface.
private struct ToolColumnView: View {
    let items: [ToolColumnItem]
    @ObservedObject var wheel: ToolWheelModel
    /// One key row plus the gap below it.
    let rowHeight: CGFloat
    let gap: CGFloat
    /// Cells side by side in each row: two when the column has room.
    let columns: Int
    /// The hide-keyboard bar pinned above the wheel, gap included; 0 hides it.
    var hideBarHeight: CGFloat = 0
    /// The settings bar pinned below the wheel, gap included; 0 hides it.
    var settingsBarHeight: CGFloat = 0
    let theme: KeyboardTheme

    var body: some View {
        VStack(spacing: 0) {
            if hideBarHeight > 0 {
                hideBar
                    .frame(height: hideBarHeight)
            }
            wheelBody
            if settingsBarHeight > 0 {
                settingsBar
                    .frame(height: settingsBarHeight)
            }
        }
        .background(theme.emptyColumnBackground)
    }

    /// The hide bar's mirror at the foot of the column: same size and
    /// strength, with a gear, the gap above it instead of below.
    private var settingsBar: some View {
        let pressed = wheel.settingsPressed
        return VStack(spacing: 0) {
            Color.clear.frame(height: gap)
            Image(systemName: "gearshape")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(theme.swipeColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(pressed ? theme.activeKeyBackground : theme.keyBackground.opacity(0.55))
                )
                .padding(.horizontal, 3)
        }
        .accessibilityLabel("Tapeze settings")
    }

    /// A short, full-width strip with the system's dismiss-keyboard glyph.
    /// Quieter than the cells below it, so it doesn't read as another tool.
    private var hideBar: some View {
        let pressed = wheel.hidePressed
        return VStack(spacing: 0) {
            Image(systemName: "keyboard.chevron.compact.down")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(theme.swipeColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(pressed ? theme.activeKeyBackground : theme.keyBackground.opacity(0.55))
                )
                // The cells below sit 3pt in from each side, beside the scroll bar.
                .padding(.horizontal, 3)
            Color.clear.frame(height: gap)
        }
        .accessibilityLabel("Hide keyboard")
    }

    private var wheelBody: some View {
        let offset = wheel.offset
        let isScrolling = wheel.isScrolling
        let pressedIndex = wheel.pressedIndex
        let isHolding = wheel.isHolding
        return GeometryReader { geo in
            let height = geo.size.height
            let width = geo.size.width
            let columnCount = max(columns, 1)
            let rows = ToolColumnLayout.rowCount(itemCount: items.count, columns: columnCount)
            let cellWidth = (width - 6 - gap * CGFloat(columnCount - 1)) / CGFloat(columnCount)
            let cellHeight = rowHeight - gap
            let maxOffset = ToolColumnMetrics.maxOffset(
                itemCount: rows, rowHeight: rowHeight, gap: gap, height: height
            )

            ZStack(alignment: .topLeading) {
                theme.emptyColumnBackground

                // Every cell the same size and strength, wherever it is, and
                // the whole stack moves as one layer so scrolling is a single
                // cheap translation rather than relaying out every row.
                VStack(spacing: gap) {
                    ForEach(0..<rows, id: \.self) { row in
                        HStack(spacing: gap) {
                            ForEach(0..<columnCount, id: \.self) { column in
                                let index = row * columnCount + column
                                if index < items.count {
                                    toolCell(items[index], width: cellWidth, height: cellHeight, pressed: index == pressedIndex)
                                        .modifier(ToolHoldEffect(isHeld: isHolding && index == pressedIndex, theme: theme))
                                } else {
                                    Color.clear.frame(width: cellWidth, height: cellHeight)
                                }
                            }
                        }
                    }
                }
                .frame(width: width, height: height, alignment: .top)
                .offset(y: -offset)

                // Always shown, faintly at rest, so it is clear there is more.
                if maxOffset > 0 {
                        let track = height - 16
                        let content = ToolColumnMetrics.contentHeight(itemCount: rows, rowHeight: rowHeight, gap: gap)
                        let thumb = max(track * height / content, 16)
                        let progress = min(max(offset / maxOffset, 0), 1)
                        Capsule()
                            .fill(theme.tapColor.opacity(isScrolling ? 0.6 : 0.3))
                            .frame(width: 3, height: thumb)
                            .position(x: width - 2.5, y: 8 + thumb / 2 + (track - thumb) * progress)
                }
            }
            .clipped()
        }
    }

    @ViewBuilder
    private func toolCell(_ item: ToolColumnItem, width: CGFloat, height: CGFloat, pressed: Bool) -> some View {
        let size = min(width, height)
        VStack(spacing: 2) {
            if case .emoji(let emoji) = item {
                Text(emoji).font(.system(size: size * 0.5))
            } else if let symbol = item.symbol {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.32, weight: .medium))
                    .foregroundColor(theme.specialTextColor)
                if let caption = item.caption {
                    Text(caption)
                        .keyFont(size: 9.5, weight: .medium, scales: false)
                        .foregroundColor(theme.swipeColor)
                }
            }
        }
        .frame(width: width, height: height)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(pressed ? theme.activeKeyBackground : theme.keyBackground)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(theme.keyBorder, lineWidth: 1)
        )
    }
}

/// A tool cell under a resting finger: it sinks, and a ring runs round its
/// edge while the hold counts up to opening the tool settings, shrinking
/// back if the finger lifts or scrolls first. Drawn inside the cell, since
/// the column clips anything past its edges.
private struct ToolHoldEffect: ViewModifier {
    let isHeld: Bool
    let theme: KeyboardTheme
    @State private var progress: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHeld ? 0.94 : 1)
            .brightness(isHeld ? -0.05 : 0)
            .animation(.easeOut(duration: 0.08), value: isHeld)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .trim(from: 0, to: progress)
                    .stroke(theme.tapColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .shadow(color: theme.tapColor.opacity(0.6 * progress), radius: 4)
                    .scaleEffect(isHeld ? 0.94 : 1)
                    .allowsHitTesting(false)
            )
            .onAppear { if isHeld { start() } }
            .onChange(of: isHeld) { held in
                if held {
                    start()
                } else {
                    withAnimation(.easeOut(duration: 0.15)) { progress = 0 }
                }
            }
    }

    private func start() {
        progress = 0
        withAnimation(.linear(duration: 0.8)) { progress = 1 }
    }
}

// MARK: - Emoji Picker View

/// Scroll position, open tab and pressed emoji of the full emoji picker,
/// observed only by the picker so scrolling doesn't redraw the keys.
final class EmojiPickerModel: ObservableObject {
    @Published var offset: CGFloat = 0
    @Published var section: Int = 0
    @Published var pressed: String?
    /// Search's own scroll position and pressed part.
    @Published var searchOffset: CGFloat = 0
    @Published var searchPressed: EmojiSearchLayout.Target?

    private var lastQuery: String?
    private var lastPoolCount = -1
    private var lastResults: [String] = []

    /// Matches for `query`, worked out once per query rather than per touch.
    func searchResults(for query: String, recents: [String]) -> [String] {
        if query == lastQuery, recents.count == lastPoolCount { return lastResults }
        lastQuery = query
        lastPoolCount = recents.count
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            lastResults = recents
        } else {
            lastResults = EmojiSearch.results(
                for: query, in: recents + EmojiCatalog.categories.flatMap(\.emoji)
            )
        }
        return lastResults
    }
}

/// The full emoji grid that covers the keys. Touches are handled by the
/// keyboard's touch surface through `EmojiPickerLayout`.
private struct EmojiPickerView: View {
    @ObservedObject var model: EmojiPickerModel
    let layout: EmojiPickerLayout
    let theme: KeyboardTheme

    private var tabIcons: [String] {
        ["🕘"] + EmojiCatalog.categories.map(\.icon)
    }

    var body: some View {
        let gridHeight = layout.gridHeight
        // Only the rows on screen, so a long catalog stays cheap to draw.
        let firstRow = max(Int(model.offset / layout.cellHeight) - 1, 0)
        let lastRow = min(Int((model.offset + gridHeight) / layout.cellHeight) + 1, layout.rowCount - 1)

        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Color.clear
                if lastRow >= firstRow {
                    ForEach(firstRow...lastRow, id: \.self) { row in
                        rowView(row)
                            .frame(width: layout.size.width, height: layout.cellHeight, alignment: .leading)
                            .offset(y: CGFloat(row) * layout.cellHeight - model.offset)
                    }
                }
            }
            .frame(width: layout.size.width, height: gridHeight, alignment: .topLeading)
            .clipped()

            HStack(spacing: 0) {
                Text("ABC")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(theme.specialTextColor)
                    .frame(width: EmojiPickerLayout.abcWidth - 8, height: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(theme.keyBackground))
                    .frame(width: EmojiPickerLayout.abcWidth)
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(theme.specialTextColor)
                    .frame(width: EmojiPickerLayout.searchWidth)
                    .accessibilityLabel("Search emoji")
                ForEach(Array(tabIcons.enumerated()), id: \.offset) { index, icon in
                    Text(icon)
                        .font(.system(size: 17))
                        .opacity(index == model.section ? 1 : 0.45)
                        .frame(maxWidth: .infinity)
                }
                Image(systemName: "delete.left")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(theme.specialTextColor)
                    .frame(width: EmojiPickerLayout.backspaceWidth)
            }
            .frame(width: layout.size.width, height: EmojiPickerLayout.barHeight)
        }
        .background(theme.emptyColumnBackground)
    }

    @ViewBuilder
    private func rowView(_ row: Int) -> some View {
        let section = layout.sectionStartRows.lastIndex { $0 <= row } ?? 0
        let start = (row - layout.sectionStartRows[section]) * layout.columns
        let emoji = layout.sections[section]
        HStack(spacing: 0) {
            ForEach(0..<layout.columns, id: \.self) { column in
                let index = start + column
                if index < emoji.count {
                    Text(emoji[index])
                        .font(.system(size: layout.cellHeight * 0.62))
                        .frame(width: layout.cellWidth, height: layout.cellHeight)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(model.pressed == emoji[index] ? theme.activeKeyBackground : Color.clear)
                        )
                } else {
                    Color.clear.frame(width: layout.cellWidth, height: layout.cellHeight)
                }
            }
        }
    }
}

/// Emoji search in the tool column's place: the query at the top, the
/// matches below, Done at the foot. Touches come through
/// `EmojiSearchLayout`, like the picker's.
private struct EmojiSearchView: View {
    @ObservedObject var model: EmojiPickerModel
    let query: String
    let layout: EmojiSearchLayout
    let theme: KeyboardTheme

    var body: some View {
        let firstRow = max(Int(model.searchOffset / layout.cellHeight) - 1, 0)
        let lastRow = min(Int((model.searchOffset + layout.gridHeight) / layout.cellHeight) + 1, layout.rowCount - 1)

        VStack(spacing: 0) {
            field
                .frame(height: EmojiSearchLayout.fieldHeight)

            ZStack(alignment: .topLeading) {
                Color.clear
                if layout.results.isEmpty {
                    Text(query.isEmpty ? "Type a word" : "No emoji")
                        .font(.system(size: 13))
                        .foregroundColor(theme.swipeColor)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)
                } else if lastRow >= firstRow {
                    ForEach(firstRow...lastRow, id: \.self) { row in
                        rowView(row)
                            .frame(width: layout.size.width, height: layout.cellHeight, alignment: .leading)
                            .offset(y: CGFloat(row) * layout.cellHeight - model.searchOffset)
                    }
                }
            }
            .frame(width: layout.size.width, height: layout.gridHeight, alignment: .topLeading)
            .clipped()

            Text("Done")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(theme.specialTextColor)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(model.searchPressed == .done ? theme.activeKeyBackground : theme.keyBackground)
                )
                .padding(.horizontal, 3)
                .padding(.vertical, 2)
                .frame(height: EmojiSearchLayout.doneHeight)
        }
        .background(theme.emptyColumnBackground)
        // New matches start from the top.
        .onChange(of: query) { _ in model.searchOffset = 0 }
    }

    private var field: some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(theme.swipeColor)
            if query.isEmpty {
                Text("Search")
                    .font(.system(size: 14))
                    .foregroundColor(theme.swipeColor)
                    .lineLimit(1)
                Spacer(minLength: 0)
            } else {
                // The end of a long query stays in view, as in a text field.
                Text(query + "|")
                    .font(.system(size: 14))
                    .foregroundColor(theme.specialTextColor)
                    .lineLimit(1)
                    .truncationMode(.head)
                Spacer(minLength: 0)
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundColor(theme.swipeColor)
            }
        }
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(model.searchPressed == .field ? theme.activeKeyBackground : theme.keyBackground)
        )
        .padding(.horizontal, 3)
        .padding(.vertical, 3)
        .accessibilityLabel(query.isEmpty ? "Emoji search" : "Emoji search: \(query). Tap to clear")
    }

    @ViewBuilder
    private func rowView(_ row: Int) -> some View {
        let start = row * layout.columns
        HStack(spacing: 0) {
            ForEach(0..<layout.columns, id: \.self) { column in
                let index = start + column
                if index < layout.results.count {
                    let emoji = layout.results[index]
                    Text(emoji)
                        .font(.system(size: layout.cellHeight * 0.62))
                        .frame(width: layout.cellWidth, height: layout.cellHeight)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(model.searchPressed == .emoji(emoji) ? theme.activeKeyBackground : Color.clear)
                        )
                } else {
                    Color.clear.frame(width: layout.cellWidth, height: layout.cellHeight)
                }
            }
        }
    }
}

extension ClipboardPaste {
    static func resolveGeneral(hasFullAccess: Bool) -> ClipboardPaste {
        let board = UIPasteboard.general
        // Only read what the board says it holds, so we don't ask iOS for
        // text that isn't there.
        return resolve(
            hasFullAccess: hasFullAccess,
            string: board.hasStrings ? board.string : nil,
            url: board.hasURLs ? board.url : nil,
            hasImages: board.hasImages,
            itemCount: board.numberOfItems
        )
    }
}

/// Since iOS 26 the system draws the keyboard tray as a rounded panel and
/// places the input view inside it with a small margin. Square corners on our
/// opaque background then read as a card slapped on top of the tray. Rounding
/// them concentric with the tray (its corner radius minus the margin) makes
/// the keyboard sit in it the way the system keyboard does. Earlier systems
/// run the keyboard flush to the screen edges, so they keep square corners.
///
/// When the split halves reach out to the tray's edges, the bottom corners
/// sit near the screen's own rounded corners, so they curve more to stay
/// clear of them, like the tray's.
struct TrayCornerClip: ViewModifier {
    static let radius: CGFloat = 16
    /// Bottom corners when the keys run out to the tray's edges.
    static let screenCornerRadius: CGFloat = 40

    var reachesTrayEdges = false

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            let bottom = reachesTrayEdges ? Self.screenCornerRadius : Self.radius
            content.clipShape(UnevenRoundedRectangle(
                topLeadingRadius: Self.radius,
                bottomLeadingRadius: bottom,
                bottomTrailingRadius: bottom,
                topTrailingRadius: Self.radius,
                style: .continuous
            ))
        } else {
            content
        }
    }
}
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
