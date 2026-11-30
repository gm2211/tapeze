import Foundation
import Speech

/// What the Tapeze app's microphone is doing, shared with the keyboard through
/// the app group.
struct DictationStatus: Codable, Equatable {
    enum Phase: String, Codable {
        /// The mic is warm (or off) and nothing is being transcribed.
        case idle
        /// Transcribing `session` right now.
        case listening
        /// `session` ended; `transcript` is its final text.
        case finished
        /// `session` was thrown away.
        case cancelled
        /// The app can't listen (permissions, recognizer); see `message`.
        case unavailable
    }

    var session: Int = 0
    var phase: Phase = .idle
    var transcript: String = ""
    /// Input loudness, 0...1, for the keyboard's waveform.
    var level: Float = 0
    /// When the app last confirmed its mic is running. Zero when it's off.
    var heartbeat: TimeInterval = 0
    var message: String?
}

/// Lets the keyboard dictate without leaving the host app.
///
/// iOS doesn't let a keyboard extension record audio, and an app can only
/// switch the microphone on while it's on screen. So the first mic tap opens
/// Tapeze, which starts the mic and keeps it running in the background for a
/// few minutes. While it's warm, the keyboard starts and stops dictation with
/// Darwin notifications, and the app streams the transcript back through a
/// file in the app group.
enum DictationBridge {
    static let urlScheme = "tapeze"
    static let dictateHost = "dictate"
    static let dictateURL = URL(string: "\(urlScheme)://\(dictateHost)")!

    /// How long the app keeps the mic warm after the last dictation.
    static let warmIdleTimeout: TimeInterval = 5 * 60
    /// The app refreshes its heartbeat at least this often while warm.
    static let heartbeatInterval: TimeInterval = 0.5
    /// A heartbeat older than this means the app's mic is no longer running.
    static let heartbeatTimeout: TimeInterval = 2.5

    // Keyboard → app.
    static let startNotification = "com.gm2211.tapeze.dictation.start"
    static let stopNotification = "com.gm2211.tapeze.dictation.stop"
    static let cancelNotification = "com.gm2211.tapeze.dictation.cancel"
    // App → keyboard.
    static let updateNotification = "com.gm2211.tapeze.dictation.update"

    static func isDictateURL(_ url: URL) -> Bool {
        url.scheme == urlScheme && url.host == dictateHost
    }

    // MARK: Status file

    private static var statusURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: KeyboardState.appGroupSuiteName)?
            .appendingPathComponent("dictation-status.json")
    }

    static func readStatus() -> DictationStatus {
        guard let url = statusURL,
              let data = try? Data(contentsOf: url),
              let status = try? JSONDecoder().decode(DictationStatus.self, from: data)
        else { return DictationStatus() }
        return status
    }

    static func writeStatus(_ status: DictationStatus) {
        guard let url = statusURL,
              let data = try? JSONEncoder().encode(status) else { return }
        try? data.write(to: url, options: .atomic)
        post(updateNotification)
    }

    static func isWarm(_ status: DictationStatus, now: Date = Date()) -> Bool {
        status.phase != .unavailable
            && status.heartbeat > 0
            && now.timeIntervalSince1970 - status.heartbeat < heartbeatTimeout
    }

    // MARK: Darwin notifications

    private static var handlers: [String: () -> Void] = [:]

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name as CFString),
            nil, nil, true
        )
    }

    /// Calls `handler` on the main queue whenever `name` is posted by any
    /// process. One handler per name.
    static func observe(_ name: String, handler: @escaping () -> Void) {
        let isNew = handlers[name] == nil
        handlers[name] = handler
        guard isNew else { return }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            nil,
            { _, _, cfName, _, _ in
                guard let raw = cfName?.rawValue as String? else { return }
                DispatchQueue.main.async { DictationBridge.handlers[raw]?() }
            },
            name as CFString,
            nil,
            .deliverImmediately
        )
    }

    // MARK: Text

    /// The leading text to put before dictation that follows `before`, so it
    /// doesn't run into the previous word.
    static func leadingSpace(after before: String?) -> String {
        guard let last = before?.last, !last.isWhitespace else { return "" }
        return " "
    }

    /// True when text dictated after `before` lands mid-sentence: there's
    /// text, and it doesn't end a sentence or a line.
    static func continuesSentence(after before: String?) -> Bool {
        guard let trimmed = before?.trimmingCharacters(in: .whitespaces), let last = trimmed.last else { return false }
        return !".!?\n:;".contains(last)
    }

    /// "Hello there" → "hello there", leaving "I", "I'm" and acronyms alone.
    static func lowercasingFirstWord(_ text: String) -> String {
        guard let first = text.first, first.isUppercase else { return text }
        let word = text.prefix { !$0.isWhitespace }
        let rest = word.dropFirst()
        if word == "I" || word.hasPrefix("I'") || word.hasPrefix("I’") { return text }
        if let second = rest.first, second.isUppercase { return text }
        return first.lowercased() + text.dropFirst()
    }

    /// How to turn `old` into `new` in a text field with only backspace and
    /// insert: how many characters to delete, then what to type.
    static func edit(from old: String, to new: String) -> (delete: Int, insert: String) {
        let common = zip(old, new).prefix { $0 == $1 }.count
        return (old.count - common, String(new.dropFirst(common)))
    }
}

/// Builds one session's text from a recognizer that starts over after a
/// pause. `SFSpeechRecognizer`'s on-device model does that: after you stop
/// and start talking again, its partial results hold only the new phrase,
/// which used to replace the sentence before it.
struct TranscriptAccumulator {
    /// Phrases that are done.
    private(set) var committed = ""
    /// The phrase being recognized now.
    private(set) var current = ""

    var text: String { Self.join(committed, current) }

    /// `partial` is the recognizer's latest text. `utteranceEnded` is true
    /// when the recognizer says this phrase is complete.
    mutating func update(partial: String, utteranceEnded: Bool) {
        if Self.isRestart(from: current, to: partial) {
            committed = Self.join(committed, current)
        }
        current = partial
        if utteranceEnded {
            committed = Self.join(committed, current)
            current = ""
        }
    }

    /// True when `new` is a fresh phrase rather than a revision of `old`.
    /// Revisions keep how the phrase began; a restart doesn't.
    static func isRestart(from old: String, to new: String) -> Bool {
        let oldWords = words(old), newWords = words(new)
        guard !oldWords.isEmpty, !newWords.isEmpty else { return false }
        let checked = min(3, oldWords.count, newWords.count)
        let sameStart = oldWords.prefix(checked) == newWords.prefix(checked)
        if !sameStart {
            // A short phrase whose first word changed is usually the
            // recognizer revising itself ("Ice cream" → "I scream"), unless
            // it had already ended the sentence.
            let oldEndedSentence = old.trimmingCharacters(in: .whitespaces).last.map { ".?!".contains($0) } ?? false
            return oldWords.count >= 3 || oldEndedSentence
        }
        // Same opening words, but far shorter: a new phrase that happens to
        // start the same way ("I think … I think").
        return newWords.count <= checked && oldWords.count >= checked + 4
    }

    static func join(_ a: String, _ b: String) -> String {
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + " " + b
    }

    private static func words(_ text: String) -> [String] {
        text.lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map { $0.trimmingCharacters(in: .punctuationCharacters) }
            .filter { !$0.isEmpty }
    }
}


/// iOS 26's `SpeechTranscriber` model for the device's language, which the
/// keyboard prefers over `SFSpeechRecognizer` for accuracy.
enum SpeechModel {
    @available(iOS 26.0, *)
    static func locale() async -> Locale? {
        guard SpeechTranscriber.isAvailable else { return nil }
        return await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
    }

    @available(iOS 26.0, *)
    static func makeTranscriber(locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [.volatileResults],
            attributeOptions: []
        )
    }

    /// True when the model for the current language is on the phone.
    @available(iOS 26.0, *)
    static func isInstalled() async -> Bool {
        guard let locale = await locale() else { return false }
        let id = locale.identifier(.bcp47)
        return await SpeechTranscriber.installedLocales.contains { $0.identifier(.bcp47) == id }
    }

    /// Asks iOS to download the model if it's supported but missing. Returns
    /// whether it's installed afterwards.
    @discardableResult
    static func installIfNeeded() async -> Bool {
        guard #available(iOS 26.0, *) else { return false }
        guard let locale = await locale() else { return false }
        if await isInstalled() { return true }
        let transcriber = makeTranscriber(locale: locale)
        guard let request = try? await AssetInventory.assetInstallationRequest(supporting: [transcriber]) else {
            return await isInstalled()
        }
        try? await request.downloadAndInstall()
        return await isInstalled()
    }
}
