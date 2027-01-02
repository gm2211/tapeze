import SwiftUI
import UIKit
import Combine

// MARK: - Autocapitalization

/// Mirrors `UITextAutocapitalizationType` without importing UIKit here, so the
/// containing app can exercise the same rules in previews and tests.
enum AutocapitalizationMode {
    case none
    case words
    case sentences
    case allCharacters
}

// MARK: - Glitch Recorder

/// The glitch recorder: `GlitchLog` plus where it is kept. Off unless the
/// app's "Record typing glitches" setting is on.
///
/// It replaced the touch debug overlay, which drew every hit region and a
/// panel of numbers over the keys and so was never left on. This draws
/// nothing while typing; a saved glitch shows a small dot for a moment.
/// It is never told which key or character a touch produced.
final class GlitchRecorder: ObservableObject {
    static let enabledDefaultsKey = "recordTypingGlitches"
    static let glitchesDefaultsKey = "typingGlitches"
    /// Written by build 115 only, which kept the last touches before the
    /// keyboard was put away. Removed when found.
    static let legacyLatestDefaultsKey = "typingGlitchesLatest"

    /// True for a moment after a glitch is saved.
    @Published private(set) var justSaved = false
    private(set) var isEnabled = false
    private var log = GlitchLog()
    private let defaults: UserDefaults
    private var flashToken = 0
    /// Size, split and strips of the keyboard as last laid out, written
    /// with each glitch.
    var layoutSummary = ""
    /// `GlitchLog.screenContext` as of now, written with each glitch.
    var screenContext: () -> String = { "" }
    /// Whether the field being typed into is a secure one. iOS puts its own
    /// keyboard up for those; should this one ever be there, it records
    /// nothing.
    var isSecureField: () -> Bool = { false }
    private var records: Bool { isEnabled && !isSecureField() }

    init(defaults: UserDefaults = KeyboardState.settingsDefaults) {
        self.defaults = defaults
    }

    func setEnabled(_ enabled: Bool) {
        if defaults.object(forKey: Self.legacyLatestDefaultsKey) != nil {
            defaults.removeObject(forKey: Self.legacyLatestDefaultsKey)
        }
        guard enabled != isEnabled else { return }
        isEnabled = enabled
        log = GlitchLog(glitches: enabled ? Self.storedGlitches(in: defaults) : [])
    }

    static func storedGlitches(in defaults: UserDefaults = KeyboardState.settingsDefaults) -> [String] {
        defaults.stringArray(forKey: glitchesDefaultsKey) ?? []
    }

    /// Everything to share: the saved glitches, as readable text.
    static func report(in defaults: UserDefaults = KeyboardState.settingsDefaults) -> String {
        let glitches = storedGlitches(in: defaults)
        var parts = ["Tapeze typing glitches: \(glitches.count)"]
        for (index, glitch) in glitches.enumerated() {
            parts.append("\(index + 1). \(glitch)")
        }
        return parts.joined(separator: "\n\n")
    }

    static func clearStored(in defaults: UserDefaults = KeyboardState.settingsDefaults) {
        defaults.removeObject(forKey: glitchesDefaultsKey)
        defaults.removeObject(forKey: legacyLatestDefaultsKey)
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    private var header: String {
        let stamp = ISO8601DateFormatter().string(from: Date())
        return "\(stamp) \(layoutSummary) \(screenContext())\n  \(GlitchLog.rawTrail(rawSamples, now: now))"
    }

    private var rawSamples: [GlitchLog.RawSample] = []
    private var rawFingers: [ObjectIdentifier: Int] = [:]
    private var nextRawFinger = 1

    /// A touch as UIKit delivered it, with the samples it coalesced, for the
    /// trail written with each entry. Kept only while recording.
    func noteRaw(
        finger: ObjectIdentifier,
        phase: Character,
        time: TimeInterval,
        window: CGPoint?,
        coalesced: [(time: TimeInterval, point: CGPoint)]
    ) {
        guard records else { return }
        let number: Int
        if let known = rawFingers[finger], phase != "b" {
            number = known
        } else {
            number = nextRawFinger
            nextRawFinger += 1
            rawFingers[finger] = number
        }
        for c in coalesced {
            rawSamples.append(.init(finger: number, phase: phase, time: c.time, x: c.point.x, y: c.point.y, coalesced: true))
        }
        if let window {
            rawSamples.append(.init(finger: number, phase: phase, time: time, x: window.x, y: window.y, coalesced: false))
        }
        if rawSamples.count > 200 { rawSamples.removeFirst(rawSamples.count - 200) }
        if phase == "e" || phase == "c" { rawFingers[finger] = nil }
    }

    func suspect(_ reason: @autoclosure () -> String, kind: String) {
        guard records else { return }
        log.suspect(reason(), kind: kind, at: now)
    }

    /// A character was typed. Which one is deliberately not a parameter.
    func typed() {
        guard records else { return }
        if log.typed(at: now, header: header) { didSave() }
    }

    func deleted() {
        guard records else { return }
        if log.deleted(at: now, header: header) { didSave() }
    }

    func unsplitRailLanded(radius: CGFloat, sinceKeyLift: TimeInterval?) {
        guard records else { return }
        log.unsplitRailLanded(radius: radius, sinceKeyLift: sinceKeyLift)
    }

    func unsplitRailReleased() {
        log.unsplitRailReleased()
    }

    func save(
        _ reason: @autoclosure () -> String,
        kind: String,
        every interval: TimeInterval = GlitchLog.repeatInterval
    ) {
        guard records else { return }
        if log.save(reason(), kind: kind, at: now, header: header, every: interval) { didSave() }
    }

    /// How the character or delete being handled right now was made, in a
    /// few words of shape ("a tap", "a tap on the rail, ..."), for
    /// `RunawayWatch`. Never the key or the character. Nil outside
    /// `describing(_:_:)`, and always while the recorder is off.
    private(set) var how: String?

    /// Runs `body` with `how` describing what it types or deletes.
    func describing(_ how: @autoclosure () -> String, _ body: () -> Void) {
        guard isEnabled else { return body() }
        let outer = self.how
        self.how = how()
        defer { self.how = outer }
        body()
    }

    /// How the finger now on a backspace rail landed, kept until it lifts so
    /// the delete it makes can say so.
    var railLanding: String?

    private func didSave() {
        if let newest = log.glitches.last {
            defaults.set(
                GlitchLog.appending(newest, to: Self.storedGlitches(in: defaults)),
                forKey: Self.glitchesDefaultsKey
            )
        }
        flashToken += 1
        let token = flashToken
        justSaved = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            guard let self, self.flashToken == token else { return }
            self.justSaved = false
        }
    }
}

/// The views that mark where each key grid is really on screen, so a touch
/// can be checked against the keys as drawn (see `LayoutDrift`) and as they
/// were when the finger was aimed (see `AimHistory`).
final class LayoutProbeStore {
    weak var primary: UIView?
    weak var mirror: UIView?
    /// The view touches are reported in: the controller's touch surface.
    weak var touchSpace: UIView?

    /// Where the touch surface and the key grids are, in window coordinates.
    struct Shown: Equatable {
        var surface: CGRect
        var primary: CGRect?
        var mirror: CGRect?
    }

    private var history = AimHistory<Shown>()

    /// What is there right now. Nil when the surface is not on screen.
    func live() -> Shown? {
        guard let touchSpace, let window = touchSpace.window else { return nil }
        // To half a point, so rounding never reads as a change.
        func rounded(_ r: CGRect) -> CGRect {
            func h(_ v: CGFloat) -> CGFloat { (v * 2).rounded() / 2 }
            return CGRect(x: h(r.minX), y: h(r.minY), width: h(r.width), height: h(r.height))
        }
        func frame(_ probe: UIView?) -> CGRect? {
            guard let probe, probe.window === window else { return nil }
            return rounded(probe.convert(probe.bounds, to: nil))
        }
        return Shown(
            surface: rounded(touchSpace.convert(touchSpace.bounds, to: nil)),
            primary: frame(primary),
            mirror: frame(mirror)
        )
    }

    /// Notes what is on screen. The controller calls this a few times a
    /// second while the keyboard is up.
    func observe(at time: TimeInterval) {
        guard let shown = live() else { return }
        history.observe(shown, at: time)
    }

    /// For a finger landing at `time`: what is there now, and what it was
    /// aimed at. The two differ when the keyboard changed in the moment
    /// before it landed.
    func aim(at time: TimeInterval) -> (live: Shown, aimed: Shown)? {
        guard let shown = live() else { return nil }
        return (shown, history.aimed(live: shown, at: time))
    }
}

// MARK: - Gesture Trail

final class GestureTrailModel: ObservableObject {
    @Published var points: [CGPoint] = []
}

// MARK: - Key Highlight

/// The mic key being held down to start dictation, and on which split half.
struct MicHoldTarget: Equatable {
    let position: GridPosition
    let isMirror: Bool
}

/// The mic starts only after a hold (a casual tap used to start it by
/// accident). While the finger rests on it, the mic sinks and an aura grows
/// around it; when the hold goes through, the mic pops back up.
final class MicHoldModel: ObservableObject {
    /// How long the mic key must be held to start dictation.
    static let duration: TimeInterval = 0.8
    /// How far the finger may wander from where it landed and still hold the
    /// mic. Pressing harder rolls the thumb, and 15pt cancelled real holds;
    /// a resize drag on the same diamond needs half a key (~38pt).
    static let driftAllowance: CGFloat = 22
    @Published var target: MicHoldTarget? = nil
    /// The mic whose hold just went through, popping back up for a moment.
    @Published var committed: MicHoldTarget? = nil
    let haptics = HoldHaptics()
}

/// The feel of a press-and-hold, like pushing through the glass: a soft tick
/// when the finger lands on the key, ticks that grow firmer while it is held,
/// and a firm, rigid one when the hold goes through.
final class HoldHaptics {
    private let landing = UIImpactFeedbackGenerator(style: .soft)
    private let tick = UIImpactFeedbackGenerator(style: .light)
    private let commitment = UIImpactFeedbackGenerator(style: .rigid)
    private var pending: [DispatchWorkItem] = []

    /// When the ramp starts, and the gap between its ticks.
    static let rampStart: TimeInterval = 0.2
    static let rampStep: TimeInterval = 0.1

    /// The strength of each ramp tick for a hold of `duration`, softest
    /// first, stopping one step short of the commit.
    static func rampIntensities(duration: TimeInterval) -> [CGFloat] {
        let count = max(Int(((duration - rampStep - rampStart) / rampStep).rounded()) + 1, 0)
        guard count > 0 else { return [] }
        return (0..<count).map { i in
            count == 1 ? 0.6 : 0.35 + 0.5 * CGFloat(i) / CGFloat(count - 1)
        }
    }

    func begin(duration: TimeInterval) {
        cancel()
        landing.prepare()
        tick.prepare()
        commitment.prepare()
        landing.impactOccurred(intensity: 0.6)
        for (i, intensity) in Self.rampIntensities(duration: duration).enumerated() {
            let item = DispatchWorkItem { [weak self] in
                self?.tick.impactOccurred(intensity: intensity)
                self?.tick.prepare()
            }
            pending.append(item)
            DispatchQueue.main.asyncAfter(
                deadline: .now() + Self.rampStart + Self.rampStep * Double(i), execute: item
            )
        }
    }

    func commit() {
        cancel()
        commitment.impactOccurred(intensity: 1.0)
    }

    func cancel() {
        pending.forEach { $0.cancel() }
        pending.removeAll()
    }
}

final class KeyHighlightModel: ObservableObject {
    @Published var position: GridPosition? = nil
    /// True while the pressed key is on the split keyboard's mirror half, so
    /// only the half under the finger lights up.
    @Published var isOnMirror: Bool = false
}

// MARK: - Keyboard State

class KeyboardState: ObservableObject {
    static let appGroupSuiteName = "group.com.gm2211.tapeze"
    static let settingsDefaults = UserDefaults(suiteName: appGroupSuiteName) ?? .standard
    static let showGestureTrailDefaultsKey = "showGestureTrail"
    /// While dictating, the keyboard grows taller to fit the dictation bar
    /// (true, the default) instead of shrinking the keys under it.
    static let dictationGrowsKeyboardDefaultsKey = "dictationGrowsKeyboard"
    static var dictationGrowsKeyboard: Bool {
        settingsDefaults.object(forKey: dictationGrowsKeyboardDefaultsKey) as? Bool ?? true
    }
    static let keyCornerRadiusDefaultsKey = "keyCornerRadius"
    static let commandBarOnRightDefaultsKey = "commandBarOnRight"
    static let showCenterLabelsDefaultsKey = "showCenterLabels"
    static let keyboardHeightDefaultsKey = "keyboardHeight"
    /// An iPhone held sideways keeps its own height: the portrait one left
    /// about one line of text visible above the keys.
    static let phoneLandscapeHeightDefaultsKey = "keyboardHeightPhoneLandscape"
    static let themeDefaultsKey = "keyboardTheme"
    static let keyTypefaceDefaultsKey = "keyLabelTypeface"
    static let keyWeightShiftDefaultsKey = "keyLabelWeightShift"
    static let keyFontScaleDefaultsKey = "keyLabelFontScale"
    static let splitModeDefaultsKey = "splitKeyboardMode"
    /// Split or single, saved per ScreenConfiguration by the globe toggle.
    static let splitChoicesDefaultsKey = "splitChoiceByScreen"
    /// Earlier on/off switch for the split; read once so "off" carries over.
    static let legacySplitOnWideScreensDefaultsKey = "splitOnWideScreens"
    /// Where the split halves were dragged to, saved per ScreenConfiguration
    /// as [left, right] inward offsets in points.
    static let splitHalfOffsetsDefaultsKey = "splitHalfOffsetsByScreen"
    static let splitKeyAspectDefaultsKey = "splitKeyAspectByScreen"
    /// Which side of the split keyboard's right half its backspace and
    /// return sit on. The left half uses `commandBarOnRight`.
    static let splitRightRailOnRightDefaultsKey = "splitRightHalfRailOnRight"
    /// Written by the keyboard whenever it appears with Full Access. Without
    /// Full Access iOS hides the shared app group from the keyboard, so it
    /// cannot read the app's settings (color, edge softness, trail) and this
    /// is never written. The app uses its absence to warn the user.
    static let keyboardReadsSettingsDefaultsKey = "keyboardReadsSettings"
    static let defaultKeyCornerRadius: CGFloat = 5
    /// MessagEase's keyboard is four 72pt rows with 2pt gaps. 294pt gives the
    /// same 78x72pt keys and a space row as tall as a key row.
    static let defaultKeyboardHeight: CGFloat = 294
    private let persistsSettings: Bool

    /// The layer of the single keyboard, or of the split keyboard's left
    /// (primary) half.
    @Published var primaryLayer: KeyboardLayer = .letters
    /// The layer of the split keyboard's right (mirror) half. Each half has
    /// its own 123 key, so one side can show numbers while the other keeps
    /// letters.
    @Published var mirrorLayer: KeyboardLayer = .letters
    /// Which half the gesture being handled was typed on. Set by the view as
    /// each gesture starts, so actions and lookups read that half's layer.
    /// Not published: drawing names each half's layer explicitly.
    var activeHalfIsMirror = false

    /// The layer of the half being typed on.
    var currentLayer: KeyboardLayer {
        get { activeHalfIsMirror ? mirrorLayer : primaryLayer }
        set {
            if activeHalfIsMirror {
                mirrorLayer = newValue
            } else {
                primaryLayer = newValue
            }
        }
    }

    func layer(onMirror: Bool) -> KeyboardLayer {
        onMirror ? mirrorLayer : primaryLayer
    }
    @Published var isShifted: Bool = false
    @Published var isCapsLocked: Bool = false
    /// What the field being edited asks for. Driven by the text document proxy.
    var autocapitalizationMode: AutocapitalizationMode = .sentences
    /// True while `isShifted` was raised by autocapitalization rather than by
    /// the user. Auto shift yields to a manual one and can be dismissed with a
    /// single shift tap; a manual shift is never overwritten.
    private(set) var isShiftAutomatic: Bool = false
    @Published var keyboardHeight: CGFloat = KeyboardState.defaultKeyboardHeight {
        didSet {
            if persistsSettings {
                Self.settingsDefaults.set(Double(keyboardHeight), forKey: heightDefaultsKey)
            }
        }
    }
    /// The screen's short side while an iPhone (not an iPad or an unfolded
    /// inner display) is sideways; nil otherwise. Landscape then uses its
    /// own saved height and limits, so resizing there leaves portrait alone.
    private(set) var phoneLandscapeShortSide: CGFloat? = nil

    private var heightDefaultsKey: String {
        phoneLandscapeShortSide == nil ? Self.keyboardHeightDefaultsKey : Self.phoneLandscapeHeightDefaultsKey
    }

    /// Share of a sideways iPhone's height the keyboard starts at, and the
    /// most it may take. The system keyboard takes about half.
    static let phoneLandscapeDefaultShare: CGFloat = 0.5
    static let phoneLandscapeMaximumShare: CGFloat = 0.65

    /// Called by the controller as the screen turns. Switches to the height
    /// saved for this orientation.
    func setPhoneLandscape(shortSide: CGFloat?) {
        let rounded = shortSide.map { $0.rounded() }
        guard rounded != phoneLandscapeShortSide else { return }
        phoneLandscapeShortSide = rounded
        loadKeyboardHeight(isPreview: !persistsSettings)
    }

    private var defaultHeightForOrientation: CGFloat {
        guard let side = phoneLandscapeShortSide else { return Self.defaultKeyboardHeight }
        return min(maxHeight, max(minHeight, (side * Self.phoneLandscapeDefaultShare).rounded()))
    }

    private func loadKeyboardHeight(isPreview: Bool) {
        let key = heightDefaultsKey
        if isPreview || Self.settingsDefaults.object(forKey: key) == nil {
            keyboardHeight = defaultHeightForOrientation
        } else {
            keyboardHeight = min(maxHeight, max(minHeight, CGFloat(Self.settingsDefaults.double(forKey: key))))
        }
    }
    /// Ceiling the current display puts on the keyboard, independent of the
    /// height the user picked. Set while laptop mode on a foldable makes only
    /// the half below the fold usable; nil everywhere else.
    @Published var displayHeightLimit: CGFloat? = nil
    /// The input view's height as UIKit last laid it out. SwiftUI is driven
    /// from this, so its layout can never lag behind a resize.
    @Published var measuredHostHeight: CGFloat? = nil
    /// Set by the keyboard view; the extension's controller sends every touch
    /// from its own touch view here.
    var touchHandler: ((ObjectIdentifier, MultiTouchSurface.Phase, MultiTouchSurface.Sample) -> Void)?
    /// Drops every gesture in progress without acting on it.
    var cancelTouches: (() -> Void)?

    /// The height the keys are laid out in: the chosen height, or less when
    /// the system gave the keyboard less room.
    var layoutHeight: CGFloat {
        guard let measuredHostHeight, measuredHostHeight > 1 else { return effectiveKeyboardHeight }
        return min(effectiveKeyboardHeight, measuredHostHeight)
    }
    @Published var commandBarOnRight: Bool = true {
        didSet {
            if persistsSettings {
                Self.settingsDefaults.set(commandBarOnRight, forKey: Self.commandBarOnRightDefaultsKey)
            }
        }
    }
    @Published var isFullWidth: Bool = true
    /// On screens wide enough for two keyboards side by side (iPad, landscape,
    /// unfolded foldables), draw a second copy on the far side so each thumb
    /// has its own grid instead of one grid pinned to an edge.
    @Published var splitMode: SplitKeyboardMode = .wideScreens {
        didSet {
            if persistsSettings {
                Self.settingsDefaults.set(splitMode.rawValue, forKey: Self.splitModeDefaultsKey)
            }
        }
    }
    /// Choices saved by the globe toggle, keyed by ScreenConfiguration.
    @Published private(set) var splitChoices: [String: Bool] = [:]
    /// Set by the controller once it knows which screen it is on.
    @Published var screenConfiguration: ScreenConfiguration? = nil

    /// Dragged split-half positions, keyed by ScreenConfiguration.
    @Published private(set) var splitHalfOffsetsByScreen: [String: SplitHalfOffsets] = [:]
    /// Split key shapes (width:height) picked with the resize handle while
    /// moving the halves, keyed by ScreenConfiguration. None saved: the
    /// keys keep MessagEase's 78:72 and widen into any spare room.
    @Published private(set) var splitKeyAspectByScreen: [String: CGFloat] = [:]
    /// Backspace/return side of the split keyboard's right half; a circle
    /// on that half's globe flips it. Defaults to the right, like the left half.
    @Published var splitRightRailOnRight: Bool = true {
        didSet {
            if persistsSettings {
                Self.settingsDefaults.set(splitRightRailOnRight, forKey: Self.splitRightRailOnRightDefaultsKey)
            }
        }
    }
    /// Screen the keyboard's window has beyond each side of the input view
    /// (the strips iOS leaves beside a landscape keyboard), measured by the
    /// controller. Split halves may be dragged into it.
    @Published var horizontalBleed: SplitHalfOffsets = .zero
    /// The split halves are drawn out into those strips (iOS 26), so the
    /// controller puts touch views over them.
    @Published var keysReachTrayEdges = false
    /// True while holding the globe has the split halves following the finger.
    @Published var isRepositioningSplit = false

    /// Where the split halves sit on the screen the keyboard is on right now.
    var splitHalfOffsets: SplitHalfOffsets {
        splitHalfOffsetsByScreen[screenConfiguration?.rawValue ?? ""] ?? .zero
    }

    /// Moves the halves on this screen. `persist` writes it to the shared
    /// settings; a drag only does that when the finger lifts.
    func setSplitHalfOffsets(_ offsets: SplitHalfOffsets, persist: Bool) {
        let key = screenConfiguration?.rawValue ?? ""
        if splitHalfOffsetsByScreen[key] != offsets {
            splitHalfOffsetsByScreen[key] = offsets
        }
        guard persist, persistsSettings else { return }
        Self.settingsDefaults.set(
            splitHalfOffsetsByScreen.mapValues { [Double($0.left), Double($0.right)] },
            forKey: Self.splitHalfOffsetsDefaultsKey
        )
    }

    /// The split key shape picked for the screen the keyboard is on, if any.
    var splitKeyAspect: CGFloat? {
        splitKeyAspectByScreen[screenConfiguration?.rawValue ?? ""]
    }

    /// Sets (or, with nil, clears) the split key shape on this screen.
    /// `persist` writes it to the shared settings when the finger lifts.
    func setSplitKeyAspect(_ aspect: CGFloat?, persist: Bool) {
        let key = screenConfiguration?.rawValue ?? ""
        if splitKeyAspectByScreen[key] != aspect {
            splitKeyAspectByScreen[key] = aspect
        }
        guard persist, persistsSettings else { return }
        Self.settingsDefaults.set(
            splitKeyAspectByScreen.mapValues { Double($0) },
            forKey: Self.splitKeyAspectDefaultsKey
        )
    }

    static func storedSplitKeyAspects() -> [String: CGFloat] {
        guard let raw = settingsDefaults.dictionary(forKey: splitKeyAspectDefaultsKey) else { return [:] }
        var result: [String: CGFloat] = [:]
        for (key, value) in raw {
            guard let aspect = value as? Double, aspect.isFinite else { continue }
            result[key] = SplitSizing.clampedAspect(CGFloat(aspect))
        }
        return result
    }

    /// The tallest the keyboard may be on this screen right now.
    var tallestAllowedHeight: CGFloat {
        min(maxHeight, displayHeightLimit ?? .greatestFiniteMagnitude)
    }

    static func storedSplitHalfOffsets() -> [String: SplitHalfOffsets] {
        guard let raw = settingsDefaults.dictionary(forKey: splitHalfOffsetsDefaultsKey) else { return [:] }
        var result: [String: SplitHalfOffsets] = [:]
        for (key, value) in raw {
            guard let pair = value as? [Double], pair.count == 2 else { continue }
            result[key] = SplitHalfOffsets(left: CGFloat(pair[0]), right: CGFloat(pair[1]))
        }
        return result
    }

    /// The split mode for the screen the keyboard is on right now.
    var effectiveSplitMode: SplitKeyboardMode {
        SplitPreference.effectiveMode(
            base: splitMode,
            configuration: screenConfiguration,
            savedChoices: splitChoices
        )
    }

    @Published var showCenterLabels: Bool = true {
        didSet {
            if persistsSettings {
                Self.settingsDefaults.set(showCenterLabels, forKey: Self.showCenterLabelsDefaultsKey)
            }
        }
    }
    @Published var isSymbolOverlayActive: Bool = false
    @Published var showSymbolLabels: Bool = true
    @Published var isURLField: Bool = false
    /// Records touches around keystrokes that look wrong; see `GlitchRecorder`.
    let glitches = GlitchRecorder()
    /// Where the key grids are really drawn; see `LayoutDrift`.
    let layoutProbes = LayoutProbeStore()
    /// Called when a touch found the keys drawn somewhere other than where
    /// it was about to be read. The controller lays everything out again.
    var onLayoutDrift: (() -> Void)?
    @Published var showGestureTrail: Bool {
        didSet {
            if persistsSettings {
                Self.settingsDefaults.set(showGestureTrail, forKey: Self.showGestureTrailDefaultsKey)
            }
        }
    }
    @Published var keyCornerRadius: CGFloat {
        didSet {
            if persistsSettings {
                Self.settingsDefaults.set(Double(keyCornerRadius), forKey: Self.keyCornerRadiusDefaultsKey)
            }
        }
    }
    @Published var selectedThemeID: String = KeyboardTheme.tapeze.id {
        didSet {
            if persistsSettings {
                Self.settingsDefaults.set(selectedThemeID, forKey: Self.themeDefaultsKey)
            }
        }
    }
    /// Typeface, weight and size of the key labels, chosen in the app.
    @Published var keyLabelFont = KeyLabelFont.standard

    static func storedKeyLabelFont() -> KeyLabelFont {
        var font = KeyLabelFont.standard
        if let raw = settingsDefaults.string(forKey: keyTypefaceDefaultsKey),
           let typeface = KeyTypeface(rawValue: raw) {
            font.typeface = typeface
        }
        font.weightShift = settingsDefaults.integer(forKey: keyWeightShiftDefaultsKey)
        if settingsDefaults.object(forKey: keyFontScaleDefaultsKey) != nil {
            let scale = settingsDefaults.double(forKey: keyFontScaleDefaultsKey)
            font.scale = CGFloat(min(max(scale, KeyLabelFont.scaleRange.lowerBound), KeyLabelFont.scaleRange.upperBound))
        }
        return font
    }

    // Gesture feedback
    /// The pressed key changes on every touchdown and lift. Publishing it from
    /// here re-rendered the entire keyboard twice per tap, which backed up the
    /// main thread when typing fast. Only each key's highlight observes it.
    let keyHighlight = KeyHighlightModel()
    let micHold = MicHoldModel()
    var activeKeyPosition: GridPosition? {
        get { keyHighlight.position }
        set {
            if keyHighlight.position != newValue {
                keyHighlight.position = newValue
            }
        }
    }
    @Published var swipeDirection: SwipeDirection? = nil
    /// The trail changes on every touch sample. Publishing it from here made
    /// each sample re-render all nine keys, which backed up the main thread
    /// and delayed the character inserted on lift. Only the trail overlay
    /// observes this model.
    let gestureTrail = GestureTrailModel()
    var gestureTrailPoints: [CGPoint] {
        get { gestureTrail.points }
        set { gestureTrail.points = newValue }
    }

    // Height constraints
    var minHeight: CGFloat { phoneLandscapeShortSide == nil ? 200 : 180 }
    var maxHeight: CGFloat {
        guard let side = phoneLandscapeShortSide else { return 400 }
        return max(minHeight, (side * Self.phoneLandscapeMaximumShare).rounded(.down))
    }
    let heightStep: CGFloat = 30

    init(isPreview: Bool = false) {
        persistsSettings = !isPreview

        if isPreview || Self.settingsDefaults.object(forKey: Self.commandBarOnRightDefaultsKey) == nil {
            commandBarOnRight = true
        } else {
            commandBarOnRight = Self.settingsDefaults.bool(forKey: Self.commandBarOnRightDefaultsKey)
        }

        if Self.settingsDefaults.object(forKey: Self.showGestureTrailDefaultsKey) == nil {
            showGestureTrail = true
        } else {
            showGestureTrail = Self.settingsDefaults.bool(forKey: Self.showGestureTrailDefaultsKey)
        }

        splitMode = Self.storedSplitMode()
        if !isPreview {
            splitChoices = Self.storedSplitChoices()
            splitHalfOffsetsByScreen = Self.storedSplitHalfOffsets()
            splitKeyAspectByScreen = Self.storedSplitKeyAspects()
            if Self.settingsDefaults.object(forKey: Self.splitRightRailOnRightDefaultsKey) != nil {
                splitRightRailOnRight = Self.settingsDefaults.bool(forKey: Self.splitRightRailOnRightDefaultsKey)
            }
        }

        if isPreview || Self.settingsDefaults.object(forKey: Self.showCenterLabelsDefaultsKey) == nil {
            showCenterLabels = true
        } else {
            showCenterLabels = Self.settingsDefaults.bool(forKey: Self.showCenterLabelsDefaultsKey)
        }

        if Self.settingsDefaults.object(forKey: Self.keyCornerRadiusDefaultsKey) == nil {
            keyCornerRadius = Self.defaultKeyCornerRadius
        } else {
            keyCornerRadius = CGFloat(Self.settingsDefaults.double(forKey: Self.keyCornerRadiusDefaultsKey))
        }

        selectedThemeID = Self.settingsDefaults.string(forKey: Self.themeDefaultsKey) ?? KeyboardTheme.tapeze.id
        let storedFont = Self.storedKeyLabelFont()
        if keyLabelFont != storedFont {
            keyLabelFont = storedFont
        }

        loadKeyboardHeight(isPreview: isPreview)
    }

    /// The height the keyboard is actually drawn at. The user's own height is
    /// kept untouched so it comes back as soon as the display limit lifts.
    var effectiveKeyboardHeight: CGFloat {
        guard let displayHeightLimit else { return keyboardHeight }
        return min(keyboardHeight, displayHeightLimit)
    }

    var theme: KeyboardTheme {
        KeyboardTheme.theme(for: selectedThemeID)
    }

    static func storedSplitMode() -> SplitKeyboardMode {
        if let raw = settingsDefaults.string(forKey: splitModeDefaultsKey),
           let mode = SplitKeyboardMode(rawValue: raw) {
            return mode
        }
        if settingsDefaults.object(forKey: legacySplitOnWideScreensDefaultsKey) != nil,
           !settingsDefaults.bool(forKey: legacySplitOnWideScreensDefaultsKey) {
            return .off
        }
        return .wideScreens
    }

    static func storedSplitChoices() -> [String: Bool] {
        settingsDefaults.dictionary(forKey: splitChoicesDefaultsKey) as? [String: Bool] ?? [:]
    }

    /// Changing the app's Split keyboard setting starts every screen over
    /// from that setting.
    static func clearStoredSplitChoices() {
        settingsDefaults.removeObject(forKey: splitChoicesDefaultsKey)
    }

    func reloadPersistedAppearanceSettings() {
        glitches.setEnabled(persistsSettings && Self.settingsDefaults.bool(forKey: GlitchRecorder.enabledDefaultsKey))

        splitMode = Self.storedSplitMode()
        let choices = Self.storedSplitChoices()
        if choices != splitChoices {
            splitChoices = choices
        }

        if Self.settingsDefaults.object(forKey: Self.showGestureTrailDefaultsKey) == nil {
            showGestureTrail = true
        } else {
            showGestureTrail = Self.settingsDefaults.bool(forKey: Self.showGestureTrailDefaultsKey)
        }

        if Self.settingsDefaults.object(forKey: Self.keyCornerRadiusDefaultsKey) == nil {
            keyCornerRadius = Self.defaultKeyCornerRadius
        } else {
            keyCornerRadius = CGFloat(Self.settingsDefaults.double(forKey: Self.keyCornerRadiusDefaultsKey))
        }

        selectedThemeID = Self.settingsDefaults.string(forKey: Self.themeDefaultsKey) ?? KeyboardTheme.tapeze.id
        let storedFont = Self.storedKeyLabelFont()
        if keyLabelFont != storedFont {
            keyLabelFont = storedFont
        }

        loadKeyboardHeight(isPreview: !persistsSettings)
    }

    func resetLearningPreview() {
        primaryLayer = .letters
        mirrorLayer = .letters
        activeHalfIsMirror = false
        isShifted = false
        isShiftAutomatic = false
        isCapsLocked = false
        isSymbolOverlayActive = false
        showSymbolLabels = true
        showCenterLabels = true
    }

    // MARK: - Actions

    func toggleLayer() {
        isSymbolOverlayActive = false

        switch currentLayer {
        case .letters:
            currentLayer = .numbers
        case .numbers:
            currentLayer = .letters
        case .symbolsOnly:
            currentLayer = .letters
        }
    }

    func toggleShift() {
        if isCapsLocked {
            isCapsLocked = false
            isShifted = false
        } else if isShifted && isShiftAutomatic {
            // Dismissing a capital the keyboard offered by itself. Turning it
            // into caps lock here would punish the common "no, lowercase"
            // correction at the start of a sentence.
            isShifted = false
        } else if isShifted {
            isCapsLocked = true
        } else {
            isShifted = true
        }
        isShiftAutomatic = false
    }

    // MARK: - Notices

    /// A short message shown over the keys, such as why a paste did nothing.
    @Published private(set) var notice: String? = nil
    private var noticeToken = 0

    /// Set by the controller: without Full Access a keyboard can't read the clipboard.
    var hasFullAccess = true

    func showNotice(_ text: String, for seconds: TimeInterval = 3.5) {
        noticeToken += 1
        let token = noticeToken
        notice = text
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            guard let self, self.noticeToken == token else { return }
            self.notice = nil
        }
    }

    // MARK: - Keyboard selection

    /// The text the keyboard's own selection holds (see `KeyboardSelection`):
    /// nil when none is open, empty right after select, and `nil` text when
    /// it reaches past what the keyboard can read. While it is open the tool
    /// column offers cut, copy, delete and cancel.
    struct SelectionPreview: Equatable {
        var text: String?
    }

    @Published var selectionPreview: SelectionPreview? = nil

    /// The preview's line over the keys.
    static func describe(_ preview: SelectionPreview) -> String {
        guard let text = preview.text else { return "Selected more than the keyboard can see" }
        if text.isEmpty { return "Move the cursor to select" }
        let flat = text.replacingOccurrences(of: "\n", with: " ")
        let shown = flat.count > 36 ? "\(flat.prefix(16))…\(flat.suffix(16))" : flat
        return "“\(shown)” · \(text.count) \(text.count == 1 ? "character" : "characters")"
    }

    // MARK: - Tool column

    /// Emoji the tool column shows, most-picked first. Re-ranked only when
    /// the keyboard appears, so nothing moves while it is in use.
    @Published var toolEmoji: [String] = EmojiUsage.defaults

    /// Where the tool column's wheel was left, restored next time.
    var toolColumnOffset: CGFloat {
        get { CGFloat(UserDefaults.standard.double(forKey: Self.toolColumnOffsetKey)) }
        set { UserDefaults.standard.set(Double(newValue), forKey: Self.toolColumnOffsetKey) }
    }
    private static let toolColumnOffsetKey = "toolColumnOffset"

    /// What the tool column shows and how it uses spare width, from the app.
    @Published var toolColumnConfig: ToolColumnConfig = .default
    /// Every emoji's use count, most-used first, for the picker's first tab.
    @Published var rankedEmoji: [String] = EmojiUsage.defaults
    /// True while the full emoji picker covers the keys.
    @Published var isEmojiPickerOpen = false
    /// What is typed into emoji search while it is open, nil when it is not.
    /// Search sits in the tool column so the keys type the query.
    @Published var emojiSearchQuery: String?
    /// Set while a picked emoji is typed, so it reaches the field and not
    /// the search query.
    var isTypingPickedEmoji = false

    enum EmojiSearchEdit {
        case insert(String), deleteBackward, deleteWord, clear, finish
    }

    /// Sends a keystroke to the open emoji search instead of the field.
    /// Returns false when search is closed and the field should get it.
    @discardableResult
    func editEmojiSearch(_ edit: EmojiSearchEdit) -> Bool {
        guard var query = emojiSearchQuery, !isTypingPickedEmoji else { return false }
        switch edit {
        case .insert(let text):
            if text == "\n" {
                emojiSearchQuery = nil
                return true
            }
            query += text.lowercased()
        case .deleteBackward:
            if !query.isEmpty { query.removeLast() }
        case .deleteWord:
            while query.last == " " { query.removeLast() }
            while let last = query.last, last != " " { query.removeLast() }
        case .clear:
            query = ""
        case .finish:
            emojiSearchQuery = nil
            return true
        }
        if query != emojiSearchQuery { emojiSearchQuery = query }
        return true
    }

    /// Emoji use counts live in the app group, so the app can clear them.
    /// Older builds kept them in the keyboard's own defaults.
    static func emojiCounts() -> [String: Int] {
        if let counts = settingsDefaults.dictionary(forKey: EmojiUsage.countsKey) as? [String: Int] {
            return counts
        }
        return UserDefaults.standard.dictionary(forKey: EmojiUsage.countsKey) as? [String: Int] ?? [:]
    }

    static func clearEmojiCounts() {
        settingsDefaults.set([String: Int](), forKey: EmojiUsage.countsKey)
        UserDefaults.standard.removeObject(forKey: EmojiUsage.countsKey)
    }

    func reloadToolEmoji() {
        let config = ToolColumnConfig.load(from: Self.settingsDefaults)
        if config != toolColumnConfig { toolColumnConfig = config }
        let counts = Self.emojiCounts()
        // Room for the pinned ones, which the column leaves out of this list.
        let limit = config.recentCount + config.pinnedEmoji.count
        let ranked = EmojiUsage.ranked(counts: counts, limit: limit)
        if ranked != toolEmoji { toolEmoji = ranked }
        let all = counts.filter { $0.value > 0 }
            .sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(40)
            .map(\.key)
        let recent = all.isEmpty ? EmojiUsage.defaults : Array(all)
        if recent != rankedEmoji { rankedEmoji = recent }
    }

    func recordEmojiUse(_ emoji: String) {
        var counts = Self.emojiCounts()
        counts[emoji, default: 0] += 1
        Self.settingsDefaults.set(counts, forKey: EmojiUsage.countsKey)
    }

    func afterCharacterInserted() {
        // Auto-unshift after typing (unless caps locked). The controller
        // re-evaluates autocapitalization right after this, so a capital that
        // is still due — the first letter of the next sentence — comes back.
        if isShifted && !isCapsLocked {
            isShifted = false
        }
        isShiftAutomatic = false
    }

    // MARK: - Autocapitalization

    /// Re-derives the automatic shift from the text before the cursor.
    /// `context` is the document context the input proxy reports; nil means the
    /// host gave us nothing, which for `.sentences` reads as an empty document.
    func updateAutocapitalization(before context: String?) {
        guard !isCapsLocked else { return }

        // A shift the user pressed is a deliberate choice for the next
        // character. Leave it alone until that character is typed.
        guard !(isShifted && !isShiftAutomatic) else { return }

        let shouldShift = Self.shouldAutocapitalize(context ?? "", mode: autocapitalizationMode)
        if isShifted != shouldShift {
            isShifted = shouldShift
        }
        isShiftAutomatic = shouldShift
    }

    static func shouldAutocapitalize(_ context: String, mode: AutocapitalizationMode) -> Bool {
        switch mode {
        case .none:
            return false
        case .allCharacters:
            return true
        case .words, .sentences:
            break
        }

        let characters = Array(context)
        var index = characters.count
        var sawSpace = false
        var sawNewline = false

        // Walk back over the whitespace the cursor is sitting after.
        while index > 0, characters[index - 1].isWhitespace {
            if characters[index - 1].isNewline {
                sawNewline = true
            } else {
                sawSpace = true
            }
            index -= 1
        }

        // Nothing but whitespace behind us: start of the document, or of a
        // paragraph the user opened with blank lines.
        if index == 0 {
            return true
        }

        // A newline always starts a fresh line, whatever ended the last one.
        if sawNewline {
            return true
        }

        if mode == .words {
            return sawSpace
        }

        // Sentences need the space too: "Hi." with the cursor tight against the
        // period is still mid-token, so a capital would be wrong there.
        guard sawSpace else { return false }

        // Step back over anything that closes a quotation or bracket, so
        // `He said "That's it." ` still reads as the end of a sentence.
        while index > 0, Self.sentenceClosingCharacters.contains(characters[index - 1]) {
            index -= 1
        }

        guard index > 0 else { return true }
        return Self.sentenceTerminators.contains(characters[index - 1])
    }

    private static let sentenceTerminators: Set<Character> = [
        ".", "!", "?", "\u{2026}", "\u{3002}", "\u{FF01}", "\u{FF1F}",
    ]

    private static let sentenceClosingCharacters: Set<Character> = [
        "\"", "'", ")", "]", "}", "\u{201D}", "\u{2019}", "\u{00BB}",
    ]

    func toggleSymbolsOnly() {
        if currentLayer == .letters {
            if isSymbolOverlayActive {
                isSymbolOverlayActive = false
                showSymbolLabels = false
            } else {
                isSymbolOverlayActive = true
                showSymbolLabels = true
            }
            return
        }

        currentLayer = .numbers
        showSymbolLabels.toggle()
    }

    func toggleCenterLabels() {
        showCenterLabels.toggle()
    }

    /// Steps start from the height on screen, not the saved one. On the
    /// Duo's inner display sideways the keyboard is capped to the lower half
    /// of the screen; with a saved height above the cap, swiping down only
    /// lowered the saved value, so nothing moved for several swipes, and
    /// swiping up could never show a change.
    func increaseHeight() {
        let current = effectiveKeyboardHeight
        if let cap = displayHeightLimit, current >= cap - 0.5 {
            showNotice("Tallest that fits below the fold")
            return
        }
        guard current < maxHeight else {
            showNotice("Tallest keyboard size")
            return
        }
        keyboardHeight = min(maxHeight, displayHeightLimit.map { min($0, current + heightStep) } ?? current + heightStep)
    }

    func decreaseHeight() {
        let current = effectiveKeyboardHeight
        guard current > minHeight else {
            showNotice("Smallest keyboard size")
            return
        }
        keyboardHeight = max(minHeight, current - heightStep)
    }

    func toggleFullWidth() {
        isFullWidth.toggle()
    }

    /// The globe's out-and-back swipe. Splits on demand wherever two halves
    /// fit (narrowing keys if needed), or goes back to one keyboard. The
    /// choice is remembered for this kind of screen only, so the outer and
    /// inner screens of a foldable, upright or sideways, each keep their own.
    func toggleSplit(currentlySplit: Bool) {
        guard let screenConfiguration else {
            splitMode = currentlySplit ? .off : .always
            return
        }
        splitChoices[screenConfiguration.rawValue] = !currentlySplit
        if persistsSettings {
            Self.settingsDefaults.set(splitChoices, forKey: Self.splitChoicesDefaultsKey)
        }
    }

    func toggleCommandBarSide() {
        commandBarOnRight.toggle()
    }

    // MARK: - Current Grid

    var currentGrid: [[KeyConfig]] {
        grid(for: currentLayer)
    }

    func grid(for layer: KeyboardLayer) -> [[KeyConfig]] {
        switch layer {
        case .letters:
            return KeyboardLayoutData.activeLetterGrid()
        case .numbers:
            return KeyboardLayoutData.activeNumberGrid()
        case .symbolsOnly:
            // Same as numbers but we'll hide center labels in the view
            return KeyboardLayoutData.activeNumberGrid()
        }
    }

    func refreshLayout() {
        objectWillChange.send()
    }

    var currentCommandBar: [KeyConfig] {
        KeyboardLayoutData.commandBar(for: currentLayer)
    }

    var currentBottomRow: [KeyConfig] {
        KeyboardLayoutData.bottomRow(for: currentLayer)
    }

    // MARK: - Apply Shift

    func applyCase(_ char: String) -> String {
        if isShifted || isCapsLocked {
            return char.uppercased()
        }
        return char
    }

    func applyUppercase(_ char: String) -> String {
        return char.uppercased()
    }
}
