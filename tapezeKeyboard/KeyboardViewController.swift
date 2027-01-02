import UIKit
import SwiftUI
import Combine

class KeyboardViewController: UIInputViewController {

    private var keyboardState = KeyboardState()
    private var hostingController: UIHostingController<KeyboardContainerView>?
    private var heightConstraint: NSLayoutConstraint?
    private var heightCancellable: AnyCancellable?
    /// True between viewDidAppear and viewWillDisappear. Height corrections
    /// only run while we are settled on screen, never while iOS is bringing
    /// the keyboard in or switching it out.
    private var isOnScreen = false
    /// True from the moment the keyboard starts leaving (the globe key, or
    /// viewWillDisappear) until it is brought back in viewWillAppear. While
    /// iOS swaps keyboards, any change to our constraint or
    /// preferredContentSize reaches the host's keyboard container mid-swap,
    /// which can crash the host app. Nothing about our size changes then.
    private var isLeaving = false
    private var disappearCount = 0
    private var heightCorrectionScheduled = false
    private var heightCorrectionsThisAppearance = 0
    private static let maxHeightCorrectionsPerAppearance = 3
    /// What this keyboard typed and deleted, for the tool column's undo/redo.
    private var editHistory = EditHistory()

    override func viewDidLoad() {
        super.viewDidLoad()
        startLaunchDiary()
        // Tapeze has its own mic key, but iOS's dictation button in the strip
        // under the keyboard (portrait only) stays too: hasDictationKey is
        // left false so both are offered.
        configureTransparentBackgrounds()

<<<<<<< HEAD
        updateLandscapeState()
=======
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        let heightConstraint = view.heightAnchor.constraint(equalToConstant: keyboardState.effectiveKeyboardHeight)
        // The system installs its own default-height constraint on the input
        // view. At `.defaultHigh` ours lost the first layout pass, so the
        // keyboard came up at the system height and only grew afterwards - by
        // which point the host had already scrolled the focused field to sit
        // just above a much shorter keyboard, leaving it covered.
        heightConstraint.priority = UILayoutPriority(999)
        heightConstraint.isActive = true
        self.heightConstraint = heightConstraint

        // Publish the height before the first appearance so the very first
        // keyboard frame the host is notified about already carries our size.
        preferredContentSize = CGSize(width: 0, height: keyboardState.effectiveKeyboardHeight)

        let keyboardView = KeyboardContainerView(
            state: keyboardState,
            onCharacter: { [weak self] char in
                #if DEBUG
                TouchProbe.log("action", ["do": "type", "char": char])
                #endif
                self?.noteKeystroke()
                if self?.keyboardState.editEmojiSearch(.insert(char)) == true { return }
                if self?.editDictation({ $0.insert(char) }) == true { return }
                self?.dictationWillType()
                self?.endKeyboardSelection()
                self?.keyboardState.glitches.typed()
                self?.noteTypedForRunawayWatch(char)
                self?.textDocumentProxy.insertText(char)
                self?.editHistory.recordInsert(char)
                self?.scheduleInputContextUpdate()
            },
            onBackspace: { [weak self] in
                #if DEBUG
                TouchProbe.log("action", ["do": "deleteChar"])
                #endif
                self?.noteKeystroke()
                if self?.keyboardState.editEmojiSearch(.deleteBackward) == true { return }
                if self?.editDictation({ $0.deleteBackward() }) == true { return }
                self?.dictationWillType()
                // Backspace with a selection open deletes the selection.
                if self?.removeKeyboardSelection(copying: false) == true {
                    self?.scheduleInputContextUpdate()
                    return
                }
                self?.keyboardState.glitches.deleted()
                self?.noteDeleteForRunawayWatch()
                self?.recordBackspace()
                self?.textDocumentProxy.deleteBackward()
                self?.scheduleInputContextUpdate()
            },
            onDeleteWord: { [weak self] in
                #if DEBUG
                TouchProbe.log("action", ["do": "deleteWord"])
                #endif
                self?.noteKeystroke()
                if self?.keyboardState.editEmojiSearch(.deleteWord) == true { return }
                if self?.editDictation({ $0.deleteWordBackward() }) == true { return }
                self?.dictationWillType()
                self?.endKeyboardSelection()
                self?.keyboardState.glitches.deleted()
                self?.deletePreviousWord()
                self?.scheduleInputContextUpdate()
            },
            onDeleteWordPart: { [weak self] in
                #if DEBUG
                TouchProbe.log("action", ["do": "deleteWordPart"])
                #endif
                self?.noteKeystroke()
                if self?.keyboardState.editEmojiSearch(.deleteWord) == true { return }
                if self?.editDictation({ $0.deleteWordPartBackward() }) == true { return }
                self?.dictationWillType()
                self?.endKeyboardSelection()
                self?.keyboardState.glitches.deleted()
                self?.deletePreviousWordPart()
                self?.scheduleInputContextUpdate()
            },
            onDeleteLine: { [weak self] in
                self?.noteKeystroke()
                if self?.keyboardState.editEmojiSearch(.clear) == true { return }
                if self?.editDictation({ $0.deleteToStart() }) == true { return }
                self?.dictationWillType()
                self?.endKeyboardSelection()
                self?.deleteCurrentLineBeforeCursor()
                self?.scheduleInputContextUpdate()
            },
            onEnter: { [weak self] in
                #if DEBUG
                TouchProbe.log("action", ["do": "enter"])
                #endif
                self?.noteKeystroke()
                if self?.keyboardState.editEmojiSearch(.finish) == true { return }
                // Return in the bar's editor means "done fixing": listen again.
                if self?.dictationModel.edit != nil {
                    self?.resumeDictation()
                    return
                }
                self?.dictationWillType()
                self?.endKeyboardSelection()
                self?.keyboardState.glitches.typed()
                self?.textDocumentProxy.insertText("\n")
                self?.editHistory.recordInsert("\n")
                self?.scheduleInputContextUpdate()
            },
            onMoveCursor: { [weak self] offset in
                self?.noteKeystroke()
                // The query has no cursor to move.
                if self?.keyboardState.emojiSearchQuery != nil { return }
                if self?.editDictation({ $0.moveCursor(by: offset) }) == true { return }
                self?.dictationWillType()
                self?.adjustCursor(by: offset)
                // Steps are replayed at the cursor, so they no longer line up.
                self?.editHistory.reset()
                self?.scheduleInputContextUpdate()
            },
            onMoveCursorByWord: { [weak self] words in
                self?.noteKeystroke()
                if self?.keyboardState.emojiSearchQuery != nil { return }
                if self?.editDictation({ $0.moveCursor(byWords: words) }) == true { return }
                self?.dictationWillType()
                self?.moveCursor(byWords: words)
                self?.scheduleInputContextUpdate()
            },
            onMoveCursorByLine: { [weak self] lines in
                self?.noteKeystroke()
                if self?.keyboardState.emojiSearchQuery != nil { return }
                // The dictation editor is one line.
                if self?.dictationModel.edit != nil { return }
                self?.dictationWillType()
                self?.moveCursor(byLine: lines)
                self?.scheduleInputContextUpdate()
            },
            onNextKeyboard: { [weak self] in
                guard let self else { return }
                // A globe "tap" in the middle of a typing burst is a misread
                // keystroke, not a request to leave. Switching is costly on
                // the unfolded Duo (see handleGlobeTap), so never switch by
                // accident.
                guard CACurrentMediaTime() - self.lastKeystrokeTime > Self.globeTypingGuard else { return }
                self.handleGlobeTap()
            },
            onToolAction: { [weak self] action in
                self?.performToolAction(action)
            },
            onDictation: { [weak self] in
                self?.startDictation()
            },
            onOpenToolSettings: { [weak self] in
                self?.openContainingApp(ToolColumnConfig.settingsURL)
            },
            onOpenSettings: { [weak self] in
                self?.openContainingApp(ToolColumnConfig.appSettingsURL)
            },
            usesHostTouchSurface: true
        )

        let hc = UIHostingController(rootView: keyboardView)
        hc.view.translatesAutoresizingMaskIntoConstraints = false
        hc.view.backgroundColor = .clear
        hc.view.isOpaque = false
        // The hosting controller otherwise shrinks the SwiftUI layout by the
        // window's safe area. In landscape that is a home-indicator inset at
        // the bottom, which offset the keyboard and clipped its top row. The
        // input view is already placed clear of the screen edges by the system.
        if #available(iOS 16.4, *) {
            hc.safeAreaRegions = []
        }

        addChild(hc)
        view.addSubview(hc.view)
        hc.didMove(toParent: self)

        let hostTopConstraint = hc.view.topAnchor.constraint(equalTo: view.topAnchor)
        self.hostTopConstraint = hostTopConstraint
        NSLayoutConstraint.activate([
            hc.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hc.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostTopConstraint,
            hc.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        hostingController = hc
        installSizeReadout()
        installTouchSurface()
        bindSplitOffsets()
        installDictationOverlay()
        bindKeyboardHeight()
        updateInputContext()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        inKeyboardDictation.releaseIdleResources()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Dictation

    private let dictationModel = DictationOverlayModel()
    /// The dictation strip sits above the keys, which move down by this much
    /// and stay usable.
    private static let dictationStripHeight: CGFloat = 60
    private var hostTopConstraint: NSLayoutConstraint?
    private var touchSurfaceTopConstraint: NSLayoutConstraint?
    /// Something was dictated this session (even if typing since committed it).
    private var dictatedAnything = false
    /// The next phrase starts mid-sentence, so its capital letter goes.
    private var dictationLowercasesFirst = false
    private var dictationOverlay: UIHostingController<DictationOverlayView>?
    /// What this keyboard has typed for the current session, so live updates
    /// can replace it.
    private var dictationTyped = ""
    private var dictationLeadingSpace = ""
    /// Records and transcribes right here in the keyboard. The app only asks
    /// for permissions; it never records.
    private let inKeyboardDictation = InKeyboardDictation()
    /// True while `inKeyboardDictation` is listening.
    private var isDictatingInKeyboard = false

    private func installDictationOverlay() {
        let overlay = UIHostingController(rootView: DictationOverlayView(
            model: dictationModel,
            state: keyboardState,
            onDone: { [weak self] in self?.finishDictation() },
            onCancel: { [weak self] in self?.cancelDictation() },
            onOpenApp: { [weak self] in self?.dictateInApp() },
            onBeginEdit: { [weak self] in self?.beginEditingDictation() },
            onResume: { [weak self] in self?.resumeDictation() },
            onMoveEditCursor: { [weak self] offset in
                _ = self?.editDictation { $0.moveCursor(by: offset) }
            },
            onSend: { [weak self] in self?.sendDictation() }
        ))
        overlay.view.translatesAutoresizingMaskIntoConstraints = false
        overlay.view.backgroundColor = .clear
        overlay.view.isHidden = true
        if #available(iOS 16.4, *) {
            overlay.safeAreaRegions = []
        }
        addChild(overlay)
        view.addSubview(overlay.view)
        overlay.didMove(toParent: self)
        NSLayoutConstraint.activate([
            overlay.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            overlay.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            overlay.view.topAnchor.constraint(equalTo: view.topAnchor),
            overlay.view.heightAnchor.constraint(equalToConstant: Self.dictationStripHeight),
        ])
        dictationOverlay = overlay

        inKeyboardDictation.attach(to: view)
        inKeyboardDictation.onStarted = { [weak self] in
            self?.dictationModel.isWaitingForMic = false
        }
        inKeyboardDictation.onLevel = { [weak self] level in
            guard let self, self.isDictatingInKeyboard else { return }
            self.dictationModel.isWaitingForMic = false
            self.dictationModel.push(level: level)
        }
        inKeyboardDictation.onTranscript = { [weak self] text in
            // While the phrase is being edited in the bar, speech waits.
            guard let self, self.isDictatingInKeyboard, self.dictationModel.edit == nil else { return }
            self.dictationModel.transcript = DictationText.normalized(text)
            self.replaceDictatedText(with: text)
        }
        inKeyboardDictation.onEnded = { [weak self] failure in
            self?.inKeyboardDictationEnded(failure: failure)
        }
    }

    /// The mic key. Record right here in the keyboard. If that isn't allowed
    /// yet (no Full Access, permissions not granted), say why, with the app as
    /// the way to grant them.
    private func startDictation() {
        guard !isDictatingInKeyboard else { return }
        if inKeyboardDictation.unavailableReason(hasFullAccess: hasFullAccess) == nil {
            startDictationInKeyboard()
        } else {
            // Say why in the keyboard, with the app as the way out, instead
            // of jumping to the app without warning.
            showDictationOverlay(waitingForMic: false)
            dictationModel.errorMessage = hasFullAccess
                ? "Tapeze needs the microphone and Speech Recognition to dictate here (\(InKeyboardDictation.permissionSummary)). Open the app to allow them."
                : "Turn on Allow Full Access for Tapeze (Settings › General › Keyboard › Keyboards › Tapeze) to dictate without leaving the keyboard."
        }
    }

    private func startDictationInKeyboard() {
        isDictatingInKeyboard = true
        dictatedAnything = false
        dictationTyped = ""
        dictationLeadingSpace = DictationText.leadingSpace(after: textDocumentProxy.documentContextBeforeInput)
        showDictationOverlay(waitingForMic: true)
        inKeyboardDictation.start()
    }

    private func inKeyboardDictationEnded(failure: String?) {
        // Done or discard already tidied up; this is for endings we didn't ask
        // for (an interruption, the recognizer giving up).
        guard isDictatingInKeyboard else { return }
        isDictatingInKeyboard = false
        let typedNothing = dictationTyped.isEmpty && !dictatedAnything
        endDictationSession()
        if let failure, typedNothing {
            // Stay in the keyboard and say why, rather than jump to the app
            // without asking. The overlay offers the app as a way out.
            // The raw failure stays in the log for debugging; the bar says
            // it in words.
            NSLog("Tapeze dictation failed: %@ (%@)", failure, InKeyboardDictation.permissionSummary)
            dictationModel.errorMessage = DictationText.friendlyFailure(failure)
            dictationModel.isWaitingForMic = false
            return
        }
        hideDictationOverlay()
    }

    // MARK: Editing in the dictation bar

    /// Tapping the words: hold the current phrase in the bar's editor. The
    /// mic stays on so resuming is instant, but its words are set aside.
    private func beginEditingDictation() {
        guard isDictatingInKeyboard, dictationModel.edit == nil,
              !dictationTyped.isEmpty, dictationTyped.hasPrefix(dictationLeadingSpace) else { return }
        inKeyboardDictation.commitAndContinue()
        dictationModel.edit = DictationEditBuffer(text: String(dictationTyped.dropFirst(dictationLeadingSpace.count)))
    }

    /// Applies a key to the bar's editor and mirrors the result into the
    /// field. Returns false when not editing, so the key acts as usual.
    private func editDictation(_ change: (inout DictationEditBuffer) -> Void) -> Bool {
        guard var buffer = dictationModel.edit else { return false }
        change(&buffer)
        guard buffer != dictationModel.edit else { return true }
        dictationModel.edit = buffer
        let target = buffer.text.isEmpty ? "" : dictationLeadingSpace + buffer.text
        guard let edit = DictationText.safeEdit(
            typed: dictationTyped,
            target: target,
            contextBefore: textDocumentProxy.documentContextBeforeInput
        ) else {
            // The field changed under us; never backspace blind.
            resumeDictation()
            return true
        }
        for _ in 0..<edit.delete { textDocumentProxy.deleteBackward() }
        if !edit.insert.isEmpty { textDocumentProxy.insertText(edit.insert) }
        dictationTyped = target
        editHistory.reset()
        scheduleInputContextUpdate()
        return true
    }

    /// Leave the editor: the edited phrase stays, and new speech follows it.
    private func resumeDictation() {
        guard dictationModel.edit != nil else { return }
        dictationModel.edit = nil
        if !dictationTyped.isEmpty { dictatedAnything = true }
        dictationTyped = ""
        dictationModel.transcript = ""
        inKeyboardDictation.commitAndContinue()
    }

    /// Keep the text and press return, for fields where return sends.
    private func sendDictation() {
        finishDictation()
        textDocumentProxy.insertText("\n")
        editHistory.reset()
        scheduleInputContextUpdate()
    }

    /// A send button only where the field's return key sends something, so
    /// it never just adds a line break (Messages, notes).
    private static func sendSymbol(for returnKey: UIReturnKeyType?) -> String? {
        switch returnKey {
        case .send?: return "arrow.up"
        case .go?, .join?, .route?: return "arrow.right"
        case .search?, .google?, .yahoo?: return "magnifyingglass"
        default: return nil
        }
    }

    private func dictateInApp() {
        hideDictationOverlay()
        openContainingApp(DictationBridge.dictateURL)
    }

    private func finishDictation() {
        hideDictationOverlay()
        endDictationSession()
        guard isDictatingInKeyboard else { return }
        isDictatingInKeyboard = false
        inKeyboardDictation.stop()
    }

    private func cancelDictation() {
        hideDictationOverlay()
        if isDictatingInKeyboard {
            replaceDictatedText(with: "")
        }
        endDictationSession()
        guard isDictatingInKeyboard else { return }
        isDictatingInKeyboard = false
        inKeyboardDictation.cancel()
    }

    private func replaceDictatedText(with transcript: String) {
        var transcript = DictationText.normalized(transcript)
        if dictationTyped.isEmpty, !transcript.isEmpty {
            // A new phrase: fit it to what's in the field now, which may
            // include text typed since the last phrase.
            let before = textDocumentProxy.documentContextBeforeInput
            dictationLeadingSpace = DictationText.leadingSpace(after: before)
            dictationLowercasesFirst = DictationText.continuesSentence(after: before)
        }
        if dictationLowercasesFirst {
            transcript = DictationText.lowercasingFirstWord(transcript)
        }
        let target = transcript.isEmpty ? "" : dictationLeadingSpace + transcript
        guard let edit = DictationText.safeEdit(
            typed: dictationTyped,
            target: target,
            contextBefore: textDocumentProxy.documentContextBeforeInput
        ) else {
            // The field no longer ends with what we typed (the cursor moved,
            // or the app rewrote it). Never backspace blind: leave the text
            // as it is, and if still listening, carry on with a new phrase.
            dictationTyped = ""
            if isDictatingInKeyboard, !target.isEmpty {
                dictatedAnything = true
                inKeyboardDictation.commitAndContinue()
            }
            return
        }
        guard edit.delete > 0 || !edit.insert.isEmpty else { return }
        for _ in 0..<edit.delete { textDocumentProxy.deleteBackward() }
        if !edit.insert.isEmpty { textDocumentProxy.insertText(edit.insert) }
        dictationTyped = target
        scheduleInputContextUpdate()
    }

    private func endDictationSession() {
        dictationTyped = ""
    }

    private func showDictationOverlay(waitingForMic: Bool) {
        dictationModel.reset()
        dictationModel.sendSymbol = Self.sendSymbol(for: textDocumentProxy.returnKeyType)
        dictationModel.isWaitingForMic = waitingForMic
        dictationModel.isVisible = true
        dictationOverlay?.view.isHidden = false
        setKeysMadeRoomForStrip(true)
    }

    /// Extra height the keyboard has grown by to fit the dictation strip, so
    /// the keys under it keep their full size. Zero when not dictating.
    private var dictationGrowth: CGFloat = 0

    /// The input view's height: the keys' height plus any dictation growth.
    private var viewHeight: CGFloat {
        keyboardState.effectiveKeyboardHeight + dictationGrowth
    }

    /// Never let the grown keyboard cover more than this share of the screen,
    /// so the field being dictated into stays in view on a sideways phone.
    private static let maxGrownShareOfScreen: CGFloat = 0.7

    /// How much taller the keyboard may grow for the dictation strip. Past the
    /// fold in laptop mode, or past `maxGrownShareOfScreen`, the keys give up
    /// the rest of the strip's room instead.
    private func dictationGrowthAllowance() -> CGFloat {
        guard KeyboardState.dictationGrowsKeyboard else { return 0 }
        let keys = keyboardState.effectiveKeyboardHeight
        var ceiling = keys + Self.dictationStripHeight
        if let limit = keyboardState.displayHeightLimit {
            ceiling = min(ceiling, limit)
        }
        if let screen = view.window?.windowScene?.screen {
            ceiling = min(ceiling, (screen.bounds.height * Self.maxGrownShareOfScreen).rounded(.down))
        }
        return max(ceiling - keys, 0)
    }

    private func setKeysMadeRoomForStrip(_ makeRoom: Bool) {
        let inset = makeRoom ? Self.dictationStripHeight : 0
        let growth = makeRoom ? dictationGrowthAllowance() : 0
        guard hostTopConstraint?.constant != inset || dictationGrowth != growth else { return }
        hostTopConstraint?.constant = inset
        touchSurfaceTopConstraint?.constant = inset
        hostingController?.view.alpha = makeRoom ? 0.8 : 1
        if dictationGrowth != growth {
            dictationGrowth = growth
            applyKeyboardHeight(viewHeight, animated: true)
        }
    }

    /// A key is about to type. Mid-dictation, keep the mic on: what was said
    /// stays put, the key types after it, and the next words follow that.
    /// With the app's mic (or an error showing), just finish.
    /// When the user last typed, deleted or moved the cursor.
    private var lastKeystrokeTime: CFTimeInterval = 0
    /// A globe tap this soon after a keystroke is ignored as a misfire.
    private static let globeTypingGuard: CFTimeInterval = 0.4

    private func noteKeystroke() {
        lastKeystrokeTime = CACurrentMediaTime()
    }

    private func dictationWillType() {
        if isDictatingInKeyboard {
            if !dictationTyped.isEmpty { dictatedAnything = true }
            dictationTyped = ""
            dictationModel.transcript = ""
            inKeyboardDictation.commitAndContinue()
        } else if dictationModel.isVisible {
            finishDictation()
        }
    }

    private func hideDictationOverlay() {
        dictationModel.isVisible = false
        dictationModel.edit = nil
        dictationOverlay?.view.isHidden = true
        setKeysMadeRoomForStrip(false)
    }

    /// `UIApplication.open` is marked unavailable to extensions at compile
    /// time, so find the extension's UIApplication on the responder chain and
    /// call it through the runtime, the way Apple's DTS sample does.
    private func openContainingApp(_ url: URL) {
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication, application.responds(to: selector) {
                typealias OpenURL = @convention(c) (
                    NSObject, Selector, NSURL, NSDictionary, (@convention(block) (Bool) -> Void)?
                ) -> Void
                let open = unsafeBitCast(application.method(for: selector), to: OpenURL.self)
                open(application, selector, url as NSURL, NSDictionary(), nil)
                return
            }
            responder = current.next
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isLeaving = false
        appearedAt = ProcessInfo.processInfo.systemUptime
        connectGlitchContext()
        pinnedTouchdowns.reset()
        heldTouchdowns.removeAll()
        freshTouchdowns.removeAll()
        bleedChurn.reset()
        heightChurn.reset()
        churnLogged.removeAll()
        configureTransparentBackgrounds()
        keyboardState.reloadPersistedAppearanceSettings()
<<<<<<< HEAD
        updateLandscapeState()
        applyKeyboardHeight(keyboardState.effectiveKeyboardHeight, animated: false, force: true)
=======
        keyboardState.reloadToolEmoji()
        keyboardState.isEmojiPickerOpen = false
        keyboardState.emojiSearchQuery = nil
        // A new field, or the same one edited elsewhere: old steps no longer apply.
        editHistory.reset()
        keyboardState.hasFullAccess = hasFullAccess
        if hasFullAccess {
            KeyboardState.settingsDefaults.set(true, forKey: KeyboardState.keyboardReadsSettingsDefaultsKey)
        }
        // The app may have saved a new layout while we were off screen.
        KeyboardLayoutData.invalidateLayoutCache()
        keyboardState.refreshLayout()
        updateDisplayHeightLimit()
        applyKeyboardHeight(viewHeight, animated: false, force: true)
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        updateInputContext()
        noteLaunchStage(.willAppear)
    }

    /// When the keyboard last came on screen, for the glitch report.
    private var appearedAt: TimeInterval?

    /// Gives the glitch recorder what only the controller knows.
    private func connectGlitchContext() {
        keyboardState.glitches.isSecureField = { [weak self] in
            self?.textDocumentProxy.isSecureTextEntry ?? false
        }
        keyboardState.glitches.screenContext = { [weak self] in
            guard let self else { return "" }
            let scene = self.view.window?.windowScene
            let orientation: String
            switch scene?.interfaceOrientation {
            case .portrait: orientation = "portrait"
            case .portraitUpsideDown: orientation = "upside down"
            case .landscapeLeft: orientation = "landscape left"
            case .landscapeRight: orientation = "landscape right"
            default: orientation = "unknown"
            }
            return GlitchLog.screenContext(
                sceneScreen: scene?.screen.bounds.size,
                mainScreen: UIScreen.main.bounds.size,
                orientation: orientation,
                heightCap: self.keyboardState.displayHeightLimit,
                sinceAppeared: self.appearedAt.map { ProcessInfo.processInfo.systemUptime - $0 }
            )
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        #if DEBUG
        TouchProbe.watchMainThread()
        TouchProbe.log("appeared", ["view": TouchProbe.rect(view.convert(view.bounds, to: nil)),
                                    "host": hostBundleIdentifierForProbe])
        #endif
        isOnScreen = true
        heightCorrectionsThisAppearance = 0
        layoutHealsThisAppearance = 0
        startWatchingWhatIsShown()
        // The window, and with it the real screen, may only be known now.
        updateDisplayHeightLimit()
        reassertKeyboardHeightIfNeeded()
        stopSystemGesturesDelayingTouches()
        // The system can resize the input view once more after it appears.
        scheduleHeightCorrectionIfNeeded()
        // Only once the keys are up and answering: never at launch.
        inKeyboardDictation.checkSpeechModelSoon()
        noteLaunchStage(.didAppear)
        reportUnfinishedPreviousLaunch()
        noteKeysDrawnIfShown()
        watchForKeysNeverDrawing()
    }

    #if DEBUG
    /// The app being typed into, where iOS still lets an extension see it.
    private var hostBundleIdentifierForProbe: String {
        let key = "_hostApplicationBundleIdentifier"
        guard let parent, parent.responds(to: NSSelectorFromString(key)) else { return "unavailable" }
        return parent.value(forKey: key) as? String ?? "unknown"
    }
    #endif

    override func viewWillDisappear(_ animated: Bool) {
        #if DEBUG
        TouchProbe.log("disappear")
        #endif
        isLeaving = true
        shownTimer?.invalidate()
        shownTimer = nil
        removeBleedSurfaces()
        fingersDown.removeAll()
        heldTouchdowns.removeAll()
        freshTouchdowns.removeAll()
        // A finger down now never lifts as far as we hear: stop a held
        // backspace repeating into whatever has focus next.
        keyboardState.cancelTouches?()
        endKeyboardSelection()
        disappearCount += 1
        if isDictatingInKeyboard || dictationModel.isVisible {
            finishDictation()
        }
        inKeyboardDictation.releaseIdleResources()
        isOnScreen = false
        keysDrawnCheck?.cancel()
        keysDrawnCheck = nil
        noteLaunchStage(.left)
        super.viewWillDisappear(animated)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        // On the way out the system shrinks or slides the input view; don't
        // redraw the keys for that, and never answer it with a correction.
        guard !isLeaving else { return }
        updateSizeReadout()
        publishMeasuredHeight()
        updateHorizontalBleed()
        scheduleHeightCorrectionIfNeeded()
    }

    // MARK: - Leaving for the next keyboard

    /// Where the latest finger came down, in the main touch surface's space:
    /// the globe that was just tapped, for anchoring the keyboard menu.
    private var lastTouchDownPoint: CGPoint?
    /// An invisible view over the tapped globe. iOS opens its keyboard menu
    /// above the top centre of the view handed to it.
    private lazy var inputModeMenuAnchor: UIView = {
        let anchor = UIView(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        anchor.isUserInteractionEnabled = false
        anchor.backgroundColor = .clear
        view.addSubview(anchor)
        return anchor
    }()

    /// The globe's tap. On a large screen (the Duo unfolded, an iPad) it
    /// opens iOS's keyboard menu instead of switching straight away.
    ///
    /// iOS 27.2 crashes the host app when a keyboard extension switches to
    /// the next keyboard and that keyboard is Apple's, in its split layout:
    /// after `advanceToNextInputMode`, -[UIKeyboardLayoutStar
    /// activationIndicatorView] draws the language label, and on a split
    /// keyplane it can read one key past the end of its list ("index 43
    /// beyond bounds [0 .. 42]"). Apple's keyboard is only split on large
    /// screens. Picking a keyboard from the menu switches without drawing
    /// that label (`updateIndicator:NO`), so it can't crash.
    private func handleGlobeTap() {
        if keyboardState.screenConfiguration?.isLarge == true {
            showInputModeMenu()
        } else {
            leaveForNextKeyboard()
        }
    }

    /// Opens the system keyboard menu over the tapped globe, where it stays
    /// for the next tap to pick a keyboard.
    ///
    /// `handleInputModeList` is built for a globe's own touches: a touch
    /// beginning arms a 200 ms timer that opens the menu, and a quick lift
    /// inside the view calls `advanceToNextInputMode`, the crashing path.
    /// The real finger is already up and belongs to the touch surface, so
    /// hand it a stand-in touch that has just begun on the anchor. It needs
    /// a real timestamp: the host ignores a menu request stamped 0, which
    /// is what an event with no touch gives.
    private func showInputModeMenu() {
        let anchor = inputModeMenuAnchor
        let side: CGFloat = 44
        var center = CGPoint(x: view.bounds.midX, y: view.bounds.maxY - side)
        if let point = lastTouchDownPoint, let surface = mainTouchSurface {
            center = surface.convert(point, to: view)
        }
        anchor.frame = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
        handleInputModeList(from: anchor, with: MenuTouchEvent(anchor: anchor))
    }

    /// Hands over to the next keyboard, freezing our size first.
    private func leaveForNextKeyboard() {
        // Freeze our size before iOS starts the swap, not only once
        // viewWillDisappear arrives: the swap begins inside this call.
        isLeaving = true
        isOnScreen = false
        let disappearances = disappearCount
        advanceToNextInputMode()
        // With no other keyboard to go to, iOS keeps us on screen and
        // never calls viewWillDisappear: unfreeze after a moment.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            guard let self,
                  self.isLeaving,
                  self.disappearCount == disappearances,
                  self.view.window != nil else { return }
            self.isLeaving = false
            self.isOnScreen = true
            self.scheduleHeightCorrectionIfNeeded()
        }
    }

    // MARK: - Size readout

    /// Shown only while the keyboard is drawn clearly smaller than the height
    /// the user picked, so a squashed keyboard can be screenshotted with the
    /// numbers that explain it. Leaving the keyboard to turn on a debug
    /// setting would redraw it at the right size and lose the evidence.
    private let sizeReadout = UILabel()
    /// Points under the asked-for height that count as squashed.
    private static let squashedThreshold: CGFloat = 30

    private func installSizeReadout() {
        sizeReadout.translatesAutoresizingMaskIntoConstraints = false
        sizeReadout.font = .monospacedSystemFont(ofSize: 9, weight: .regular)
        sizeReadout.textColor = .secondaryLabel
        sizeReadout.numberOfLines = 1
        sizeReadout.isUserInteractionEnabled = false
        sizeReadout.isHidden = true
        view.addSubview(sizeReadout)
        NSLayoutConstraint.activate([
            sizeReadout.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            sizeReadout.topAnchor.constraint(equalTo: view.topAnchor, constant: 1),
        ])
    }

    private func updateSizeReadout(screen: UIScreen? = nil, limit: CGFloat?? = nil) {
        let wanted = keyboardState.keyboardHeight
        let effective = keyboardState.effectiveKeyboardHeight
        let drawn = min(view.bounds.height, effective)
        // Squashed: the system gave us less than we asked for, or the fold
        // cap pinned us at the minimum. A cap that only trims a tall chosen
        // height in laptop mode is expected and stays quiet.
        let squashed = view.bounds.height > 1
            && wanted - drawn > Self.squashedThreshold
            && (effective - view.bounds.height > Self.squashedThreshold
                || effective <= keyboardState.minHeight + 0.5)
        if sizeReadout.isHidden == squashed { sizeReadout.isHidden = !squashed }
        guard squashed else { return }

        func f(_ v: CGFloat) -> String { String(format: "%.0f", v) }
        func sc(_ c: UIUserInterfaceSizeClass) -> String { c == .regular ? "R" : c == .compact ? "C" : "?" }
        let screenSize = (screen ?? view.window?.windowScene?.screen)?.bounds.size
        let cap = (limit ?? keyboardState.displayHeightLimit).map(f) ?? "-"
        let screenText = screenSize.map { f($0.width) + "x" + f($0.height) } ?? "?"
        sizeReadout.text = [
            "screen \(screenText)",
            "traits \(sc(traitCollection.horizontalSizeClass))\(sc(traitCollection.verticalSizeClass))",
            "want \(f(wanted)) cap \(cap) view \(f(view.bounds.height))x\(f(view.bounds.width))",
            "fixes \(heightCorrectionsThisAppearance)",
        ].joined(separator: "  ")
    }

    /// Touches are read by a plain UIKit view pinned over the whole input
    /// view, so its frame always matches what is on screen. A view placed by
    /// SwiftUI could keep an old frame and touch handler after a resize while
    /// the keys were redrawn at the new size.
    // MARK: - Screen beside the input view

    /// Touch views over the strips of window beside the input view (left,
    /// right), so a split half dragged out there still types.
    private var bleedSurfaces: [MultiTouchSurface.TouchView] = []
    private weak var mainTouchSurface: MultiTouchSurface.TouchView?
    /// Never reach further out than this, whatever the window reports.
    private static let maxBleed: CGFloat = 160

    /// On a wide landscape screen iOS gives the keyboard an input view
    /// narrower than its window, leaving strips at both sides. Measure them,
    /// let the split halves be dragged into them, and stop anything between
    /// here and the window from clipping what is drawn there.
    private func updateHorizontalBleed() {
        guard let window = view.window, view.bounds.width > 1 else { return }
        // Never move the keys or the strip touch views under a finger: wait
        // for every finger to lift. A strip view removed mid-touch also loses
        // that finger's lift.
        guard !hasFingersDown else {
            bleedUpdateDeferred = true
            return
        }
        let frame = view.convert(view.bounds, to: window)
        let windowWidth = window.bounds.width
        func clean(_ v: CGFloat) -> CGFloat { min(max(v, 0), Self.maxBleed).rounded(.down) }
        let bleed = SplitHalfOffsets(
            left: clean(frame.minX),
            right: clean(windowWidth - frame.maxX)
        )
        if keyboardState.horizontalBleed != bleed {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.keyboardState.horizontalBleed != bleed else { return }
                // A reading that keeps flipping would re-lay out the keys
                // forever: hold it where it is until the next appearance.
                guard self.bleedChurn.allowChange(at: CACurrentMediaTime()) else {
                    self.noteChurnTripped("bleed", self.bleedChurn)
                    return
                }
                self.keyboardState.horizontalBleed = bleed
            }
        }
        let hasBleed = bleed.left > 0 || bleed.right > 0
        if hasBleed {
            var v: UIView? = view
            while let current = v, current !== window {
                if current.clipsToBounds { current.clipsToBounds = false }
                v = current.superview
            }
            hostingController?.view.clipsToBounds = false
        }
        layoutBleedSurfaces(bleed: bleed, in: window)
    }

    private func layoutBleedSurfaces(bleed: SplitHalfOffsets, in window: UIWindow) {
        if bleedSurfaces.isEmpty {
            bleedSurfaces = (0..<2).map { _ in
                let surface = MultiTouchSurface.TouchView()
                // The main touch surface's space, not the input view's: the
                // surface moves down under the dictation strip, and a finger
                // in a strip was read 60pt too low while dictating.
                surface.reportingSpace = mainTouchSurface ?? view
                surface.onTouch = { [weak self] touch, phase, sample in
                    self?.deliverTouch(touch, phase, sample)
                }
                return surface
            }
        }
        // Same rows as the main touch surface, which moves down while the
        // dictation strip is up.
        let source: UIView = mainTouchSurface ?? view
        let rows = source.convert(source.bounds, to: window)
        // Only over a strip the keys reach into or a split half has been
        // dragged into, so nothing else iOS puts there loses its touches.
        let moved = keyboardState.splitHalfOffsets
        let reaches = keyboardState.keysReachTrayEdges
        let widths = [
            reaches || moved.left < 0 ? bleed.left : 0,
            reaches || moved.right < 0 ? bleed.right : 0,
        ]
        let xs = [rows.minX - bleed.left, rows.maxX]
        for (i, surface) in bleedSurfaces.enumerated() {
            guard widths[i] > 0 else {
                surface.removeFromSuperview()
                continue
            }
            if surface.superview !== window { window.addSubview(surface) }
            surface.frame = CGRect(x: xs[i], y: rows.minY, width: widths[i], height: rows.height)
        }
    }

    /// Fingers on the keys now, with when each landed.
    private var fingersDown: [ObjectIdentifier: CFTimeInterval] = [:]
    private var bleedUpdateDeferred = false
    /// A finger whose lift never arrived (its view went away) stops counting
    /// after this long, so the strips are never frozen for good.
    private static let fingerDownExpiry: CFTimeInterval = 4

    private var hasFingersDown: Bool {
        let now = CACurrentMediaTime()
        fingersDown = fingersDown.filter { now - $0.value < Self.fingerDownExpiry }
        return !fingersDown.isEmpty
    }

    private func deliverTouch(
        _ touch: ObjectIdentifier,
        _ phase: MultiTouchSurface.Phase,
        _ sample: MultiTouchSurface.Sample
    ) {
        if let live = sample.liveTouches, fingersDown.keys.contains(where: { $0 != touch && !live.contains($0) }) {
            // Lifts that never arrived: UIKit no longer tracks these.
            fingersDown = fingersDown.filter { $0.key == touch || live.contains($0.key) }
        }
        switch phase {
        case .began:
            fingersDown[touch] = CACurrentMediaTime()
            lastTouchDownPoint = sample.local
        case .moved: break
        case .ended, .cancelled: fingersDown[touch] = nil
        }
        guard let sample = readPastPinnedTouchdown(touch, phase, sample) else { return }
        keyboardState.touchHandler?(touch, phase, sample)
        if bleedUpdateDeferred, !hasFingersDown {
            bleedUpdateDeferred = false
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.isLeaving else { return }
                self.updateHorizontalBleed()
            }
        }
    }

    // MARK: - Touchdowns iOS reports in the wrong place

    /// Lines on which touchdowns can't be trusted; see `PinnedTouchdowns`.
    private var pinnedTouchdowns = PinnedTouchdowns()
    /// Touchdowns held back until the finger's next sample.
    private var heldTouchdowns: [ObjectIdentifier: MultiTouchSurface.Sample] = [:]
    /// How long a touchdown on a pinning line waits for the finger's next
    /// sample before it is taken as it came.
    private static let pinnedHoldTime: TimeInterval = 0.04
    /// Each finger's touchdown until its next sample, to notice a jump.
    private var freshTouchdowns: [ObjectIdentifier: MultiTouchSurface.Sample] = [:]

    /// Holds back a touchdown reported on a pinning line and starts the
    /// finger at its next sample instead, where it really is. Returns the
    /// sample to hand on, nil when there is nothing to hand on yet (the
    /// held touchdown itself, or the sample that has just stood in for it).
    private func readPastPinnedTouchdown(
        _ touch: ObjectIdentifier,
        _ phase: MultiTouchSurface.Phase,
        _ sample: MultiTouchSurface.Sample
    ) -> MultiTouchSurface.Sample? {
        if let live = sample.liveTouches {
            heldTouchdowns = heldTouchdowns.filter { $0.key == touch || live.contains($0.key) }
            freshTouchdowns = freshTouchdowns.filter { $0.key == touch || live.contains($0.key) }
        }
        guard let at = sample.window else { return sample }
        switch phase {
        case .began:
            if let origin = sample.windowOriginOnScreen, let size = sample.windowSize, let screen = sample.screenSize {
                pinnedTouchdowns.noteWindow(origin: origin, size: size, screen: screen)
            }
            if pinnedTouchdowns.isPinned(at) {
                heldTouchdowns[touch] = sample
                // A finger that really is on the line and stays still sends
                // nothing more until it lifts: after a moment take the
                // touchdown as it came, so a hold still repeats or opens its
                // picker. A pinned touchdown is corrected within 8-17ms.
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.pinnedHoldTime) { [weak self] in
                    guard let self, let down = self.heldTouchdowns[touch], down.time == sample.time else { return }
                    self.heldTouchdowns[touch] = nil
                    self.keyboardState.touchHandler?(touch, .began, down)
                }
                return nil
            }
            freshTouchdowns[touch] = sample
            return sample
        case .moved, .ended, .cancelled:
            if let down = heldTouchdowns.removeValue(forKey: touch) {
                guard phase != .cancelled else { return nil }
                // The finger begins here. It keeps what was learned at its
                // touchdown, for the glitch report.
                var began = sample
                began.beganLatency = down.beganLatency
                began.coalescedCount = down.coalescedCount
                began.coalescedShift = down.coalescedShift
                began.windowSize = down.windowSize
                began.screenSize = down.screenSize
                began.windowOriginOnScreen = down.windowOriginOnScreen
                began.pinnedFrom = down.window
                keyboardState.touchHandler?(touch, .began, began)
                if let from = down.window, hypot(from.x - at.x, from.y - at.y) > 2 {
                    keyboardState.glitches.save(
                        String(
                            format: "A touchdown on a line known to pin touchdowns was held back; the finger was read from its next sample, %.0fpt across and %.0fpt down from there (%@). Window %.0fx%.0f at %.0f,%.0f on a screen %.0fx%.0f",
                            at.x - from.x, at.y - from.y, phase == .moved ? "a move" : "the lift",
                            down.windowSize?.width ?? 0, down.windowSize?.height ?? 0,
                            down.windowOriginOnScreen?.x ?? 0, down.windowOriginOnScreen?.y ?? 0,
                            down.screenSize?.width ?? 0, down.screenSize?.height ?? 0
                        ),
                        kind: "touchdown pinned"
                    )
                }
                // A move has been taken as the touchdown; a lift still lifts.
                return phase == .ended ? sample : nil
            }
            if let down = freshTouchdowns.removeValue(forKey: touch), let from = down.window,
               TouchSequencer<ObjectIdentifier>.touchdownWasMisplaced(
                   jump: hypot(at.x - from.x, at.y - from.y), after: sample.time - down.time
               ) {
                pinnedTouchdowns.learn(touchdown: from, next: at)
                guard phase != .cancelled else { return sample }
                // Start the finger over from here: dropping it and landing
                // it again redoes everything decided at the touchdown,
                // which half it is on included.
                keyboardState.touchHandler?(touch, .cancelled, down)
                var began = sample
                began.beganLatency = down.beganLatency
                began.coalescedCount = down.coalescedCount
                began.coalescedShift = down.coalescedShift
                began.windowSize = down.windowSize
                began.screenSize = down.screenSize
                began.windowOriginOnScreen = down.windowOriginOnScreen
                began.pinnedFrom = from
                keyboardState.touchHandler?(touch, .began, began)
                keyboardState.glitches.save(
                    String(
                        // Only the line it was pinned to: its place along the
                        // other axis too would say which key was touched.
                        format: "A touchdown was reported away from the finger; the finger was read from its next sample, %.0fpt across and %.0fpt down from there, %.0fms later. Touchdown on the line %@ of a window %.0fx%.0f at %.0f,%.0f on a screen %.0fx%.0f",
                        at.x - from.x, at.y - from.y, (sample.time - down.time) * 1000,
                        abs(at.x - from.x) >= abs(at.y - from.y)
                            ? String(format: "%.0fpt across", from.x) : String(format: "%.0fpt down", from.y),
                        down.windowSize?.width ?? 0, down.windowSize?.height ?? 0,
                        down.windowOriginOnScreen?.x ?? 0, down.windowOriginOnScreen?.y ?? 0,
                        down.screenSize?.width ?? 0, down.screenSize?.height ?? 0
                    ),
                    kind: "touchdown misplaced"
                )
                return phase == .ended ? sample : nil
            }
            return sample
        }
    }

    /// Guards the two readings that feed layout back into SwiftUI; see
    /// `ChurnGuard`. Reset on every appearance.
    private var bleedChurn = ChurnGuard()
    private var heightChurn = ChurnGuard()
    private var churnLogged: Set<String> = []

    private func noteChurnTripped(_ name: String, _ guardrail: ChurnGuard) {
        guard guardrail.isTripped, churnLogged.insert(name).inserted else { return }
        NSLog("Tapeze: %@ kept changing on every layout pass; holding it until the keyboard reappears", name)
    }

    private func removeBleedSurfaces() {
        bleedSurfaces.forEach { $0.removeFromSuperview() }
    }

    /// Dragging a half into a strip (or back) adds or removes its touch view.
    private func bindSplitOffsets() {
        offsetsCancellable = keyboardState.$splitHalfOffsetsByScreen.map { _ in () }
            .merge(with: keyboardState.$keysReachTrayEdges.removeDuplicates().map { _ in () })
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.isLeaving else { return }
                self.updateHorizontalBleed()
            }
    }
    private var offsetsCancellable: AnyCancellable?

    private func installTouchSurface() {
        let surface = MultiTouchSurface.TouchView()
        mainTouchSurface = surface
        keyboardState.layoutProbes.touchSpace = surface
        keyboardState.onLayoutDrift = { [weak self] in self?.healLayoutDrift() }
        surface.translatesAutoresizingMaskIntoConstraints = false
        surface.onTouch = { [weak self] touch, phase, sample in
            self?.deliverTouch(touch, phase, sample)
        }
        view.addSubview(surface)
        // Moves down with the keys while the dictation strip is up, so
        // touch points still line up with the keys SwiftUI draws.
        let surfaceTop = surface.topAnchor.constraint(equalTo: view.topAnchor)
        touchSurfaceTopConstraint = surfaceTop
        NSLayoutConstraint.activate([
            surface.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            surfaceTop,
            surface.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
    }

    /// Hands the height UIKit really gave us to SwiftUI. Published on the next
    /// run loop turn so no SwiftUI update starts inside this layout pass.
    private func publishMeasuredHeight() {
        let height = view.bounds.height
        guard height > 1 else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let current = self.keyboardState.measuredHostHeight ?? -1
            if abs(current - height) > 0.5 {
                guard self.heightChurn.allowChange(at: CACurrentMediaTime()) else {
                    self.noteChurnTripped("height", self.heightChurn)
                    return
                }
                self.keyboardState.measuredHostHeight = height
            }
        }
    }

    /// On the iPhone Duo's inner display the keyboard sometimes came up at a
    /// much smaller height than asked for and stayed there until reopened:
    /// the system laid the input view out at its own height after our one
    /// check in viewDidAppear, and every later pass skipped the update
    /// because our constraint and preferred size already held the right
    /// value. Watch the height we actually got and push back, on the next
    /// run loop turn so we never change layout from inside a layout pass, a
    /// few times at most per appearance so we never fight the system.
    private func scheduleHeightCorrectionIfNeeded() {
        guard isOnScreen,
              !heightCorrectionScheduled,
              heightCorrectionsThisAppearance < Self.maxHeightCorrectionsPerAppearance,
              view.window != nil,
              abs(view.bounds.height - viewHeight) > 0.5
        else { return }

        heightCorrectionScheduled = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.heightCorrectionScheduled = false
            guard self.isOnScreen, self.view.window != nil else { return }
            self.heightCorrectionsThisAppearance += 1
            self.updateDisplayHeightLimit()
            self.reassertKeyboardHeightIfNeeded()
        }
    }

    /// The system's screen-edge gesture recognizers on the keyboard's window
    /// hold back `touchesBegan` near the bottom edge until they rule out a
    /// home-indicator swipe, so the space row and lower keys registered late,
    /// and a delayed touch could even land after the next key's. Keys must
    /// see every touch the moment it starts.
    private func stopSystemGesturesDelayingTouches() {
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    private func configureTransparentBackgrounds() {
        view.backgroundColor = .clear
        view.isOpaque = false
        inputView?.backgroundColor = .clear
        inputView?.isOpaque = false
        // Without self-sizing the input view keeps the system height and our
        // constraint never reaches the host as a keyboard frame change.
        inputView?.allowsSelfSizing = true
    }

    /// The system can still lay us out at its own height on the first
    /// presentation, and the host sizes its insets from that frame. Re-assert
    /// once we are on screen so a corrective frame change reaches the host
    /// while the field is still focused, instead of only on the next focus.
    private func reassertKeyboardHeightIfNeeded() {
<<<<<<< HEAD
        let desired = keyboardState.effectiveKeyboardHeight
=======
        let desired = viewHeight
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        guard abs(view.bounds.height - desired) > 0.5 else { return }

        heightConstraint?.constant = desired
        preferredContentSize = CGSize(width: 0, height: desired)
        view.superview?.setNeedsLayout()
        view.setNeedsLayout()
        view.superview?.layoutIfNeeded()
        view.layoutIfNeeded()
    }

    /// Turning the phone (or unfolding it) resizes the input view while we
    /// stay on screen. The corrections budget is per appearance, so a few
    /// fights with the system earlier could leave nothing for the new size,
    /// and the keyboard stayed squashed until the app was reopened.
    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: nil) { [weak self] _ in
            guard let self, self.isOnScreen, !self.isLeaving else { return }
            self.heightCorrectionsThisAppearance = 0
            self.updateDisplayHeightLimit()
            self.scheduleHeightCorrectionIfNeeded()
        }
    }

    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
<<<<<<< HEAD
        updateLandscapeState()
        applyKeyboardHeight(keyboardState.effectiveKeyboardHeight, animated: false)
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in
            self.updateLandscapeState()
            self.applyKeyboardHeight(self.keyboardState.effectiveKeyboardHeight, animated: false)
        })
    }

    /// Share of the screen's short side the keyboard may use in landscape.
    /// The saved height (default 360pt) is tuned for portrait; on a ~390pt
    /// landscape screen it would leave almost nothing of the text visible.
    private static let landscapeHeightShare: CGFloat = 0.58

    /// Switches the split layout on in landscape and caps its height.
    private func updateLandscapeState() {
        let screenBounds = view.window?.windowScene?.screen.bounds ?? UIScreen.main.bounds
        let isLandscape = screenBounds.width > screenBounds.height
            || traitCollection.verticalSizeClass == .compact
        let cap: CGFloat? = isLandscape
            ? (min(screenBounds.width, screenBounds.height) * Self.landscapeHeightShare).rounded()
            : nil
        if keyboardState.landscapeMaxHeight != cap {
            keyboardState.landscapeMaxHeight = cap
=======
        guard !isLeaving else { return }
        updateDisplayHeightLimit()
        // Never force a layout of the system's container from inside a layout
        // pass: the constraint change is picked up by this pass anyway.
        applyKeyboardHeight(viewHeight, animated: false, layoutNow: false)
    }

    // MARK: - Foldable displays

    /// Gap kept between the keyboard's top edge and the middle of the screen,
    /// so the top key row never sits on the crease. Apple has not published
    /// the fold's width, so this leans generous.
    static let foldClearance: CGFloat = 14

    static let innerDisplayMinimumShortSide: CGFloat = 600

    /// Keyboard extensions get no hinge updates on iPhone Duo, so laptop mode
    /// is recognised from the shape of the display instead: on an iPhone,
    /// only the unfolded inner display is regular in both size classes, and
    /// when it is wider than tall the fold runs horizontally across it. The
    /// system keyboard moves to the lower half there, and so do we. The same
    /// limit applies when the phone lies flat in that orientation, where
    /// half a 669pt-tall screen is still more than enough keyboard.
    static func displayHeightLimit(
        screenSize: CGSize,
        horizontalSizeClass: UIUserInterfaceSizeClass,
        verticalSizeClass: UIUserInterfaceSizeClass,
        bottomInset: CGFloat,
        minimumHeight: CGFloat
    ) -> CGFloat? {
        // Extensions can be handed the host's traits late or not at all, so
        // the screen's short side backs up the size classes: every other
        // iPhone is under 450pt across in landscape, the inner display 669pt.
        let isInnerDisplay = (horizontalSizeClass == .regular && verticalSizeClass == .regular)
            || screenSize.height >= innerDisplayMinimumShortSide
        guard isInnerDisplay, screenSize.width > screenSize.height else { return nil }
        // Regular traits with a phone-sized screen means one of the two is
        // stale (seen while the phone unfolds or rotates). Halving a 393pt
        // screen pinned the keyboard at its 200pt minimum, both split halves
        // tiny, until the app was relaunched. Don't cap on a guess.
        guard screenSize.height >= innerDisplayMinimumShortSide else { return nil }

        let lowerHalf = screenSize.height / 2 - foldClearance - bottomInset
        return max(minimumHeight, lowerHalf.rounded(.down))
    }

    private func updateDisplayHeightLimit() {
        // Without a window there is no screen to measure; keep the last value
        // rather than falling back to the deprecated main screen, which is
        // the wrong display on a two-screen phone.
        guard let window = view.window,
              let screen = window.windowScene?.screen else { return }

        // A sideways iPhone gets its own height before anything is measured
        // against the limits, which change with it.
        let configuration = ScreenConfiguration.classify(
            screenSize: screen.bounds.size,
            bothSizeClassesRegular: traitCollection.horizontalSizeClass == .regular
                && traitCollection.verticalSizeClass == .regular
        )
        let size = screen.bounds.size
        keyboardState.setPhoneLandscape(
            shortSide: configuration == .smallLandscape ? min(size.width, size.height) : nil
        )

        let limit = Self.displayHeightLimit(
            screenSize: screen.bounds.size,
            horizontalSizeClass: traitCollection.horizontalSizeClass,
            verticalSizeClass: traitCollection.verticalSizeClass,
            bottomInset: window.safeAreaInsets.bottom,
            minimumHeight: keyboardState.minHeight
        )
        if keyboardState.displayHeightLimit != limit {
            keyboardState.displayHeightLimit = limit
        }
        #if DEBUG
        TouchProbe.logIfChanged("screen", [
            "screen": TouchProbe.rect(screen.bounds),
            "native": TouchProbe.rect(screen.nativeBounds),
            "isMain": screen === UIScreen.main,
            "scene": String(describing: type(of: window.windowScene!)),
            "orientation": window.windowScene?.interfaceOrientation.rawValue ?? -1,
            "window": TouchProbe.rect(window.bounds),
            "view": TouchProbe.rect(view.convert(view.bounds, to: nil)),
            "cap": limit.map { Double($0) } ?? -1,
            "config": configuration.rawValue,
            "traits": "\(traitCollection.horizontalSizeClass.rawValue)\(traitCollection.verticalSizeClass.rawValue)",
        ])
        #endif
        updateSizeReadout(screen: screen, limit: limit)

        if keyboardState.screenConfiguration != configuration {
            keyboardState.screenConfiguration = configuration
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
        }
    }

    private func bindKeyboardHeight() {
<<<<<<< HEAD
        heightCancellable = keyboardState.$keyboardHeight
            .combineLatest(keyboardState.$landscapeMaxHeight)
            .map { height, cap in cap.map { min(height, $0) } ?? height }
=======
        heightCancellable = Publishers.CombineLatest(
            keyboardState.$keyboardHeight,
            keyboardState.$displayHeightLimit
        )
            .map { height, limit in limit.map { min(height, $0) } ?? height }
>>>>>>> 37e33fb1aa79f6fc1596959a2a23b5cf7d211fda
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] height in
                guard let self else { return }
                self.applyKeyboardHeight(height + self.dictationGrowth, animated: true)
            }
    }

    private func applyKeyboardHeight(
        _ height: CGFloat,
        animated: Bool,
        force: Bool = false,
        layoutNow: Bool = true
    ) {
        // The constraint constant already matches on a fresh launch because it is
        // created from the persisted height, so it cannot be the only thing we
        // check: preferredContentSize is what actually sizes the input view, and
        // skipping it here left every reopened keyboard at the system height.
        // `force` covers a controller that is reused across appearances: the
        // stored values already match, but the input view still needs the
        // layout pass that makes the height stick for this presentation.
        guard force || heightConstraint?.constant != height || preferredContentSize.height != height else { return }
        // Mid-swap: keep the size we left with. viewWillAppear re-applies the
        // current height (forced) the next time the keyboard comes in.
        guard force || !isLeaving else { return }

        heightConstraint?.constant = height
        preferredContentSize = CGSize(width: 0, height: height)

        // While iOS brings the keyboard in or switches it out, laying out or
        // animating the system's input container can crash the host app.
        // That happened mostly in landscape, where the fold cap changes the
        // height right as the keyboard appears. Outside viewWillAppear's
        // forced pass, only touch layout once we are settled on screen; the
        // stored values above are applied on the next pass either way, and
        // viewDidAppear re-asserts the height.
        guard layoutNow, force || isOnScreen else {
            if layoutNow { view.setNeedsLayout() }
            return
        }

        let updates = {
            self.view.superview?.layoutIfNeeded()
            self.view.layoutIfNeeded()
        }

        if animated {
            UIView.animate(withDuration: 0.18, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut], animations: updates)
        } else {
            updates()
        }
    }

    // MARK: - Layout drift

    private var shownTimer: Timer?

    /// Notes where the keyboard is on screen a few times a second, so a
    /// finger landing right after it moved can be read against where it was
    /// (see `AimHistory`). Three frame conversions per tick.
    private func startWatchingWhatIsShown() {
        shownTimer?.invalidate()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.keyboardState.layoutProbes.observe(at: ProcessInfo.processInfo.systemUptime)
            self?.noteKeysDrawnIfShown()
        }
        timer.tolerance = 0.03
        RunLoop.main.add(timer, forMode: .common)
        shownTimer = timer
    }

    // MARK: - Launch diary

    /// How far this launch has got, written to the shared defaults at each
    /// step so the next launch can tell when this one never drew its keys.
    private var launchDiary: LaunchDiary?
    /// The launch before this process, as it was left.
    private var previousLaunch: LaunchDiary?
    private var reportedPreviousLaunch = false
    private var hasDrawnThisProcess = false
    private var keysDrawnCheck: DispatchWorkItem?

    private func startLaunchDiary() {
        let defaults = KeyboardState.settingsDefaults
        previousLaunch = LaunchDiary(defaults.dictionary(forKey: LaunchDiary.defaultsKey))
        launchDiary = .started(pid: ProcessInfo.processInfo.processIdentifier, at: Date().timeIntervalSince1970)
        saveLaunchDiary()
    }

    private func noteLaunchStage(_ stage: LaunchDiary.Stage) {
        guard launchDiary?.stage != stage else { return }
        launchDiary?.reach(stage, at: Date().timeIntervalSince1970)
        saveLaunchDiary()
    }

    private func saveLaunchDiary() {
        guard let launchDiary else { return }
        KeyboardState.settingsDefaults.set(launchDiary.encoded, forKey: LaunchDiary.defaultsKey)
    }

    /// Once per process, and only once the glitch recorder has read its
    /// setting (in viewWillAppear).
    private func reportUnfinishedPreviousLaunch() {
        guard !reportedPreviousLaunch else { return }
        reportedPreviousLaunch = true
        if let sentence = LaunchDiary.unfinished(previousLaunch, currentPID: ProcessInfo.processInfo.processIdentifier) {
            NSLog("Tapeze: %@", sentence)
            keyboardState.glitches.save(sentence, kind: "launch never drew", every: 0)
        }
    }

    /// The keys' grid is in a window with a real size: SwiftUI has laid the
    /// keyboard out.
    private var keysAreShown: Bool {
        guard let grid = keyboardState.layoutProbes.primary,
              grid.window != nil,
              hostingController?.view.window != nil else { return false }
        return grid.bounds.width > 1 && grid.bounds.height > 1
    }

    private func noteKeysDrawnIfShown() {
        guard launchDiary?.stage == .didAppear, keysAreShown else { return }
        noteLaunchStage(.drawn)
        guard !hasDrawnThisProcess else { return }
        hasDrawnThisProcess = true
        if let sentence = launchDiary?.slowFirstDraw() {
            NSLog("Tapeze: %@", sentence)
            keyboardState.glitches.save(sentence, kind: "slow launch", every: 0)
        }
    }

    /// If the keys still haven't drawn a moment after appearing, say so in
    /// the glitch report with the sizes involved, and lay the keyboard out
    /// again once: an empty keyboard area otherwise stays empty until the
    /// user cycles keyboards.
    private func watchForKeysNeverDrawing() {
        keysDrawnCheck?.cancel()
        guard launchDiary?.stage == .didAppear else { return }
        let check = DispatchWorkItem { [weak self] in
            guard let self, self.isOnScreen, !self.isLeaving else { return }
            self.keysDrawnCheck = nil
            self.noteKeysDrawnIfShown()
            guard self.launchDiary?.stage == .didAppear else { return }
            func size(_ v: UIView?) -> String {
                guard let v else { return "none" }
                return String(format: "%.0fx%.0f%@", v.bounds.width, v.bounds.height, v.window == nil ? " (no window)" : "")
            }
            let sentence = String(
                format: "The keys had not drawn %.1fs after the keyboard appeared: view %@, keys host %@, key grid %@; laying out again",
                LaunchDiary.drawDeadline, size(self.view), size(self.hostingController?.view),
                size(self.keyboardState.layoutProbes.primary)
            )
            NSLog("Tapeze: %@", sentence)
            self.keyboardState.glitches.save(sentence, kind: "keys not drawn", every: 0)
            self.heightChurn.reset()
            self.bleedChurn.reset()
            self.keyboardState.objectWillChange.send()
            self.hostingController?.view.setNeedsLayout()
            self.view.setNeedsLayout()
        }
        keysDrawnCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + LaunchDiary.drawDeadline, execute: check)
    }

    private var runawayWatch = RunawayWatch()
    /// The character typed last, only to tell whether the next repeats it.
    /// Never stored or reported.
    private var lastTypedForRunaway: String?

    /// The same character typed over and over, quickly: what a stuck or
    /// misread gesture types (")))))))" while pressing backspace). Saved
    /// with how each was made, never the character.
    private func noteTypedForRunawayWatch(_ char: String) {
        guard keyboardState.glitches.isEnabled else { return }
        let isBlank = char.allSatisfy(\.isWhitespace)
        let repeats = !isBlank && char == lastTypedForRunaway
        lastTypedForRunaway = isBlank ? nil : char
        guard let hows = runawayWatch.typed(
            at: CACurrentMediaTime(),
            repeatsLast: repeats,
            how: keyboardState.glitches.how ?? "typed some other way (a held key, paste)"
        ) else { return }
        keyboardState.glitches.save(RunawayWatch.describe(hows), kind: "runaway", every: 30)
    }

    private func noteDeleteForRunawayWatch() {
        runawayWatch.deleted()
        lastTypedForRunaway = nil
    }

    private var lastLayoutHeal: CFTimeInterval = 0
    private var layoutHealsThisAppearance = 0
    private static let maxLayoutHealsPerAppearance = 6

    /// A touch found the keys drawn somewhere other than where it was about
    /// to be read (it was read where they are drawn). Measure everything
    /// again and lay out afresh so drawing and touches agree from the next
    /// touch on. A reading held by a tripped churn guard is the likeliest
    /// cause, so both guards start over. Spaced out and capped per
    /// appearance, so a drift that won't heal can't become a layout loop.
    private func healLayoutDrift() {
        let now = CACurrentMediaTime()
        guard now - lastLayoutHeal > 1,
              layoutHealsThisAppearance < Self.maxLayoutHealsPerAppearance else { return }
        lastLayoutHeal = now
        layoutHealsThisAppearance += 1
        NSLog("Tapeze: keys and touches disagree, or typing looks off; laying out again")
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isOnScreen, !self.isLeaving else { return }
            self.bleedChurn.reset()
            self.heightChurn.reset()
            self.keyboardState.objectWillChange.send()
            self.hostingController?.view.setNeedsLayout()
            self.view.setNeedsLayout()
        }
    }

    private func deletePreviousWord() {
        guard let context = textDocumentProxy.documentContextBeforeInput,
              !context.isEmpty else {
            textDocumentProxy.deleteBackward()
            return
        }

        let characters = Array(context)
        var index = characters.count
        var deleteCount = 0

        while index > 0, characters[index - 1].isWhitespace, characters[index - 1] != "\n" {
            index -= 1
            deleteCount += 1
        }

        while index > 0, !characters[index - 1].isWhitespace {
            index -= 1
            deleteCount += 1
        }

        deleteBackward(times: max(deleteCount, 1))
    }

    /// A short swipe on backspace: back to the nearest symbol, not the
    /// whole word, so "me@x.com" loses "com" first.
    private func deletePreviousWordPart() {
        let context = textDocumentProxy.documentContextBeforeInput ?? ""
        deleteBackward(times: max(WordPart.lengthBeforeCursor(context), 1))
    }

    /// Moves the insertion point to the start of the previous word (left) or
    /// the end of the next one (right), skipping the spaces in between.
    private func moveCursor(byWords words: Int) {
        guard words != 0 else { return }
        let offset = words < 0
            ? -Self.wordSpan(Array((textDocumentProxy.documentContextBeforeInput ?? "").reversed()))
            : Self.wordSpan(Array(textDocumentProxy.documentContextAfterInput ?? ""))
        guard offset != 0 else { return }
        adjustCursor(by: offset)
        editHistory.reset()
    }

    /// One line up (negative) or down, keeping the column (see
    /// `LineMotion`). When the line it lands on may run past the text iOS
    /// handed over, the column is found once iOS has handed over the text
    /// around the new spot; if that text is late, the cursor stays at the
    /// line's end or start, never somewhere else.
    private func moveCursor(byLine direction: Int) {
        guard direction != 0 else { return }
        let plan = LineMotion.plan(
            direction: direction,
            before: textDocumentProxy.documentContextBeforeInput ?? "",
            after: textDocumentProxy.documentContextAfterInput ?? ""
        )
        if plan.offset != 0 { adjustCursor(by: plan.offset) }
        editHistory.reset()
        guard let column = plan.column else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let offset = LineMotion.columnOffset(
                direction: direction, column: column,
                before: self.textDocumentProxy.documentContextBeforeInput ?? "",
                after: self.textDocumentProxy.documentContextAfterInput ?? ""
            )
            if offset != 0 { self.adjustCursor(by: offset) }
        }
    }

    // MARK: - Keyboard selection

    /// The selection the keyboard keeps while select is on (see
    /// `KeyboardSelection`); nil otherwise.
    private var keyboardSelection: KeyboardSelection?
    /// When the keyboard last moved the cursor itself. A cursor change long
    /// after that is the user tapping in the text, which ends the selection.
    private var lastOwnCursorMove: CFTimeInterval = 0
    private static let ownMoveWindow: CFTimeInterval = 0.6
    private static let selectionOutOfSight = "That selection reaches past what the keyboard can see. Select less."

    /// Every cursor move the keyboard makes goes through here, so an open
    /// selection follows it.
    private func adjustCursor(by offset: Int) {
        textDocumentProxy.adjustTextPosition(byCharacterOffset: offset)
        lastOwnCursorMove = CACurrentMediaTime()
        guard keyboardSelection != nil else { return }
        keyboardSelection?.cursorMoved(by: offset)
        // The proxy's text catches up with the move on the next turn.
        DispatchQueue.main.async { [weak self] in self?.refreshSelectionPreview() }
    }

    private func beginKeyboardSelection() {
        keyboardSelection = KeyboardSelection()
        lastOwnCursorMove = CACurrentMediaTime()
        refreshSelectionPreview()
    }

    private func endKeyboardSelection() {
        guard keyboardSelection != nil || keyboardState.selectionPreview != nil else { return }
        keyboardSelection = nil
        keyboardState.selectionPreview = nil
    }

    private var keyboardSelectedText: String? {
        keyboardSelection?.text(
            before: textDocumentProxy.documentContextBeforeInput ?? "",
            after: textDocumentProxy.documentContextAfterInput ?? ""
        )
    }

    private func refreshSelectionPreview() {
        guard keyboardSelection != nil else { return }
        let preview = KeyboardState.SelectionPreview(text: keyboardSelectedText)
        if keyboardState.selectionPreview != preview {
            keyboardState.selectionPreview = preview
        }
    }

    /// Copies the selection. Returns false when there is nothing to copy or
    /// the keyboard can't reach the clipboard.
    @discardableResult
    private func copyKeyboardSelection() -> Bool {
        guard keyboardSelection != nil else { return false }
        guard let text = keyboardSelectedText else {
            keyboardState.showNotice(Self.selectionOutOfSight)
            return false
        }
        guard !text.isEmpty else { return false }
        guard hasFullAccess else {
            keyboardState.showNotice("Turn on Full Access for Tapeze to copy.")
            return false
        }
        UIPasteboard.general.string = text
        return true
    }

    /// Deletes the selection, copying it first if asked, and ends it.
    /// Returns false when no selection is open, so backspace deletes as
    /// usual.
    @discardableResult
    private func removeKeyboardSelection(copying: Bool) -> Bool {
        guard let selection = keyboardSelection else { return false }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let after = textDocumentProxy.documentContextAfterInput ?? ""
        guard let text = selection.text(before: before, after: after) else {
            // The keyboard can't see all of it, so it can't say what to delete.
            keyboardState.showNotice(Self.selectionOutOfSight)
            return true
        }
        guard let removal = selection.removal(before: before, after: after) else {
            // Nothing selected yet: select ends and backspace deletes as usual.
            endKeyboardSelection()
            return false
        }
        if copying, !copyKeyboardSelection() { return true }
        endKeyboardSelection()
        if removal.offset != 0 {
            textDocumentProxy.adjustTextPosition(byCharacterOffset: removal.offset)
        }
        for _ in 0..<removal.deletes {
            textDocumentProxy.deleteBackward()
        }
        editHistory.recordDelete(text)
        lastOwnCursorMove = CACurrentMediaTime()
        return true
    }

    /// The user moved the cursor in the text, or the app changed it: the
    /// selection no longer starts where the keyboard thinks, so end it.
    private func watchSelectionForOutsideChange() {
        guard keyboardSelection != nil,
              CACurrentMediaTime() - lastOwnCursorMove > Self.ownMoveWindow else { return }
        endKeyboardSelection()
    }

    /// UTF-16 length of the whitespace, then the word, at the front of
    /// `characters`. The text proxy counts its offsets in UTF-16 units, so an
    /// emoji in the word must count twice.
    private static func wordSpan(_ characters: [Character]) -> Int {
        var index = 0
        var length = 0
        while index < characters.count, characters[index].isWhitespace {
            length += characters[index].utf16.count
            index += 1
        }
        while index < characters.count, !characters[index].isWhitespace {
            length += characters[index].utf16.count
            index += 1
        }
        return length
    }

    private func deleteCurrentLineBeforeCursor() {
        guard let context = textDocumentProxy.documentContextBeforeInput,
              !context.isEmpty else {
            textDocumentProxy.deleteBackward()
            return
        }

        var deleteCount = 0
        for character in context.reversed() {
            if character == "\n" { break }
            deleteCount += 1
        }

        deleteBackward(times: max(deleteCount, 1))
    }

    private func deleteBackward(times count: Int) {
        if let context = textDocumentProxy.documentContextBeforeInput, context.count >= count {
            editHistory.recordDelete(String(context.suffix(count)))
        } else {
            editHistory.reset()
        }
        for _ in 0..<count {
            textDocumentProxy.deleteBackward()
        }
    }

    /// Records what a single backspace is about to remove: the selection if
    /// there is one, otherwise the character before the cursor.
    private func recordBackspace() {
        if let selected = textDocumentProxy.selectedText, !selected.isEmpty {
            editHistory.recordDelete(selected)
        } else if let last = textDocumentProxy.documentContextBeforeInput?.last {
            editHistory.recordDelete(String(last))
        } else {
            editHistory.reset()
        }
    }

    // MARK: - Tool column

    private func performToolAction(_ action: ToolColumnAction) {
        switch action {
        case .undo:
            endKeyboardSelection()
            guard let edit = editHistory.takeUndo() else { return }
            if !reverse(edit) { editHistory.reset() }
        case .redo:
            endKeyboardSelection()
            guard let edit = editHistory.takeRedo() else { return }
            if !replay(edit) { editHistory.reset() }
        case .copy:
            guard let selected = textDocumentProxy.selectedText, !selected.isEmpty else { return }
            UIPasteboard.general.string = selected
        case .select:
            beginKeyboardSelection()
            return
        case .selectionCopy:
            if copyKeyboardSelection() {
                endKeyboardSelection()
                keyboardState.showNotice("Copied", for: 1.5)
            }
            return
        case .selectionCut:
            removeKeyboardSelection(copying: true)
        case .selectionDelete:
            removeKeyboardSelection(copying: false)
        case .selectionCancel:
            endKeyboardSelection()
            return
        case .dismiss:
            dismissKeyboard()
            return
        }
        scheduleInputContextUpdate()
    }

    /// Undoes `edit` at the cursor. Returns false when the text before the
    /// cursor is no longer what the step left there (the user tapped
    /// elsewhere or the app changed it), so nothing is touched.
    private func reverse(_ edit: EditHistory.Edit) -> Bool {
        switch edit {
        case .inserted(let text):
            return removeBeforeCursor(text)
        case .deleted(let text):
            textDocumentProxy.insertText(text)
            return true
        }
    }

    private func replay(_ edit: EditHistory.Edit) -> Bool {
        switch edit {
        case .inserted(let text):
            textDocumentProxy.insertText(text)
            return true
        case .deleted(let text):
            return removeBeforeCursor(text)
        }
    }

    private func removeBeforeCursor(_ text: String) -> Bool {
        guard let context = textDocumentProxy.documentContextBeforeInput,
              context.hasSuffix(text) else { return false }
        for _ in 0..<text.count {
            textDocumentProxy.deleteBackward()
        }
        return true
    }

    override func textWillChange(_ textInput: UITextInput?) {
        updateInputContext()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        updateInputContext()
        watchSelectionForOutsideChange()
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        watchSelectionForOutsideChange()
    }

    private func updateInputContext() {
        let isURLField: Bool
        switch textDocumentProxy.keyboardType {
        case .URL, .webSearch:
            isURLField = true
        default:
            isURLField = false
        }
        // Every @Published write re-renders the whole keyboard even when the
        // value is unchanged, and this runs after every inserted character.
        if keyboardState.isURLField != isURLField {
            keyboardState.isURLField = isURLField
        }

        keyboardState.autocapitalizationMode = Self.autocapitalizationMode(
            for: textDocumentProxy.autocapitalizationType
        )
        keyboardState.updateAutocapitalization(before: textDocumentProxy.documentContextBeforeInput)
    }

    /// Re-reads the document after our own edit. The keyboard clears shift
    /// synchronously once a character is inserted, which would otherwise wipe
    /// the capital `textDidChange` had just raised for the next sentence.
    private func scheduleInputContextUpdate() {
        DispatchQueue.main.async { [weak self] in
            self?.updateInputContext()
        }
    }

    private static func autocapitalizationMode(
        for type: UITextAutocapitalizationType?
    ) -> AutocapitalizationMode {
        // A nil trait means the host never expressed a preference, which for a
        // plain text field behaves as sentence capitalization.
        guard let type else { return .sentences }

        switch type {
        case .none:
            return .none
        case .words:
            return .words
        case .allCharacters:
            return .allCharacters
        case .sentences:
            return .sentences
        @unknown default:
            return .sentences
        }
    }
}

// MARK: - Opening the keyboard menu

/// A touch that has just begun at the centre of `anchor`, for
/// `handleInputModeList(from:with:)`, which reads only its phase, timestamp
/// and location.
private final class MenuTouch: UITouch {
    private weak var anchor: UIView?
    private let time = ProcessInfo.processInfo.systemUptime

    init(anchor: UIView) {
        self.anchor = anchor
        super.init()
    }

    override var phase: UITouch.Phase { .began }
    override var timestamp: TimeInterval { time }
    override var view: UIView? { anchor }
    override var window: UIWindow? { anchor?.window }
    override var tapCount: Int { 1 }

    override func location(in view: UIView?) -> CGPoint {
        guard let anchor else { return .zero }
        let center = CGPoint(x: anchor.bounds.midX, y: anchor.bounds.midY)
        return anchor.convert(center, to: view)
    }

    override func previousLocation(in view: UIView?) -> CGPoint {
        location(in: view)
    }
}

/// An event carrying one `MenuTouch` on the anchor view.
private final class MenuTouchEvent: UIEvent {
    private weak var anchor: UIView?
    private let touch: MenuTouch

    init(anchor: UIView) {
        self.anchor = anchor
        touch = MenuTouch(anchor: anchor)
        super.init()
    }

    override var type: UIEvent.EventType { .touches }
    override var timestamp: TimeInterval { touch.timestamp }
    override var allTouches: Set<UITouch>? { [touch] }

    override func touches(for view: UIView) -> Set<UITouch>? {
        view === anchor ? [touch] : nil
    }

    override func touches(for window: UIWindow) -> Set<UITouch>? {
        window === anchor?.window ? [touch] : nil
    }
}
