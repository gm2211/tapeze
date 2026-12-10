import Foundation

/// The text side of dictation, kept free of UIKit and Speech so it can be
/// tested on its own (scripts/test-dictation.sh).
enum DictationText {
    /// A failure from the speech engine, said in words. The engine's own
    /// text ("speech: kLSRErrorDomain 300 …") meant nothing to anyone and
    /// was cut off in the bar.
    static func friendlyFailure(_ raw: String) -> String {
        let code = raw.split(whereSeparator: { $0 == " " || $0 == ":" })
            .compactMap { Int($0) }
            .first
        let fallback = "Couldn't dictate here. Tap the arrow to dictate in the Tapeze app."
        if raw.contains("kLSRErrorDomain") {
            switch code {
            case 201:
                return "Dictation is off. Turn it on in Settings › General › Keyboard, or dictate in the app."
            case 300, 301:
                return "Speech recognition isn't ready on this iPhone yet. Try again in a moment, or dictate in the app."
            default:
                return fallback
            }
        }
        if raw.contains("kAFAssistantErrorDomain"), code == 1110 || code == 203 {
            return "Didn't catch anything. Tap the mic to try again."
        }
        return fallback
    }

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

    // MARK: Safe edits

    /// How to change the field from `typed` (what this dictation put there)
    /// to `target`, or nil when that isn't safe.
    ///
    /// Deleting is only safe when the text right before the cursor is still
    /// what we typed. Hosts can change it under us (smart punctuation turns
    /// "..." into "…", the person moves the cursor or edits), and then
    /// backspacing a counted number of characters eats their own words.
    /// That's how discarding a dictation garbled hand-typed text. Appending
    /// never deletes, so it's always allowed.
    static func safeEdit(typed: String, target: String, contextBefore: String?) -> (delete: Int, insert: String)? {
        let plan = edit(from: typed, to: target)
        if plan.delete == 0 { return plan }
        guard let context = contextBefore else { return nil }
        if context.hasSuffix(typed) { return plan }
        // iOS hands keyboards only part of the text before the cursor, which
        // can be shorter than a long dictation.
        if !context.isEmpty, context.count < typed.count, typed.hasSuffix(context) { return plan }
        return nil
    }

    /// Recognizer text as it should go into the field: written the way host
    /// apps' smart punctuation would leave it, so the field keeps exactly
    /// what we typed, and with a pause's lone "..." dropped.
    static func normalized(_ text: String) -> String {
        var text = text
            .replacingOccurrences(of: "...", with: "…")
            .replacingOccurrences(of: "--", with: "—")
        // A long pause can come back as just "…"; it isn't something said.
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.allSatisfy({ $0 == "…" || $0 == "." }) { return "" }
        // Ellipses the recognizer puts between phrases for a pause.
        while let range = text.range(of: " … ") { text.replaceSubrange(range, with: " ") }
        if text.hasSuffix(" …") { text.removeLast(2) }
        if text.hasSuffix("…"), text.count > 1 { text.removeLast() }
        return text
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

/// The dictated phrase while it's being edited in the dictation bar: its
/// text and a cursor, changed by the keyboard's keys instead of the app's
/// field. Positions count `Character`s.
struct DictationEditBuffer: Equatable {
    private(set) var text: String
    private(set) var cursor: Int

    init(text: String, cursor: Int? = nil) {
        self.text = text
        self.cursor = min(max(cursor ?? text.count, 0), text.count)
    }

    var beforeCursor: String { String(text.prefix(cursor)) }
    var afterCursor: String { String(text.dropFirst(cursor)) }

    mutating func insert(_ string: String) {
        let index = text.index(text.startIndex, offsetBy: cursor)
        text.insert(contentsOf: string, at: index)
        cursor += string.count
    }

    mutating func deleteBackward(_ count: Int = 1) {
        let count = min(count, cursor)
        guard count > 0 else { return }
        let end = text.index(text.startIndex, offsetBy: cursor)
        let start = text.index(end, offsetBy: -count)
        text.removeSubrange(start..<end)
        cursor -= count
    }

    /// Deletes everything before the cursor.
    mutating func deleteToStart() {
        deleteBackward(cursor)
    }

    /// Deletes back to the start of the word before the cursor, and the
    /// spaces after it.
    mutating func deleteWordBackward() {
        deleteBackward(Self.wordSpan(Array(beforeCursor.reversed())))
    }

    mutating func moveCursor(by offset: Int) {
        cursor = min(max(cursor + offset, 0), text.count)
    }

    /// Moves to the start of the previous word (negative) or the end of the
    /// next one (positive), skipping the spaces in between.
    mutating func moveCursor(byWords words: Int) {
        guard words != 0 else { return }
        for _ in 0..<abs(words) {
            let span = words < 0
                ? -Self.wordSpan(Array(beforeCursor.reversed()))
                : Self.wordSpan(Array(afterCursor))
            moveCursor(by: span)
        }
    }

    /// Characters in the whitespace, then the word, at the front.
    private static func wordSpan(_ characters: [Character]) -> Int {
        var index = 0
        while index < characters.count, characters[index].isWhitespace { index += 1 }
        while index < characters.count, !characters[index].isWhitespace { index += 1 }
        return index
    }
}

/// The words of the dictation caption and when each first showed up.
///
/// A word that stays the same keeps its time, so only new or revised words
/// fade in; the recognizer changing "there" to "their" fades in "their".
struct WordFades {
    struct Word {
        let text: String
        let appeared: Date

        /// How long a new word takes to fade in.
        static let fadeDuration: TimeInterval = 0.35

        func opacity(at date: Date) -> Double {
            let progress = min(max(date.timeIntervalSince(appeared) / Self.fadeDuration, 0), 1)
            // Ease out: quick to show, gentle at the end.
            let eased = 1 - (1 - progress) * (1 - progress)
            return 0.15 + 0.85 * eased
        }
    }

    private(set) var words: [Word] = []

    mutating func update(to transcript: String, now: Date) {
        let texts = transcript.split(separator: " ").map(String.init)
        var kept = 0
        while kept < min(words.count, texts.count), Self.sameWord(words[kept].text, texts[kept]) { kept += 1 }
        // Keep the original time, but show the new spelling ("hello" →
        // "Hello," shouldn't flash).
        let unchanged = (0..<kept).map { Word(text: texts[$0], appeared: words[$0].appeared) }
        words = unchanged + texts.dropFirst(kept).map { Word(text: $0, appeared: now) }
    }

    /// Same word, ignoring case and punctuation.
    static func sameWord(_ a: String, _ b: String) -> Bool {
        func bare(_ word: String) -> String {
            word.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.symbols))
        }
        return bare(a) == bare(b)
    }
}
