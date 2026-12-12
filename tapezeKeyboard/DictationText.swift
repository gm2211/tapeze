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
        let fallback = "Couldn't dictate here. Tap the mic to try again."
        if raw.contains("kLSRErrorDomain") {
            switch code {
            case 201:
                return "Dictation is off. Turn it on in Settings › General › Keyboard."
            case 300, 301:
                return "Speech recognition isn't ready on this iPhone yet. Try again in a moment."
            default:
                return fallback
            }
        }
        if raw.contains("NotAllowedError") {
            return "Tapeze can't use the microphone yet. Tap the arrow to allow it in the Tapeze app."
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

    /// Deletes the last piece of the word before the cursor, stopping at
    /// symbols: see `WordPart`.
    mutating func deleteWordPartBackward() {
        deleteBackward(WordPart.lengthBeforeCursor(beforeCursor))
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

/// What a short swipe on backspace deletes: the last run of letters and
/// digits, or the last run of symbols, so "me@x.com" goes "me@x." then
/// "me@x" then "me@" then "me". Spaces after it go with it, as with a whole
/// word ("one two " goes to "one "). An apostrophe between letters stays in
/// the word, so "don't" goes in one swipe. A line break is deleted on its
/// own. Lives here because this file builds into both the app and the
/// keyboard, and into the text tests.
enum WordPart {
    /// Characters to delete from the end of `text`; at least 1 unless
    /// `text` is empty.
    static func lengthBeforeCursor(_ text: String) -> Int {
        let characters = Array(text)
        guard !characters.isEmpty else { return 0 }
        var index = characters.count
        while index > 0, characters[index - 1].isWhitespace, characters[index - 1] != "\n" {
            index -= 1
        }
        guard index > 0, !characters[index - 1].isWhitespace else {
            return max(characters.count - index, 1)
        }
        let inWord = isWordCharacter(characters, index - 1)
        while index > 0,
              !characters[index - 1].isWhitespace,
              isWordCharacter(characters, index - 1) == inWord {
            index -= 1
        }
        return characters.count - index
    }

    private static func isWordCharacter(_ characters: [Character], _ index: Int) -> Bool {
        let character = characters[index]
        if character.isLetter || character.isNumber { return true }
        guard character == "'" || character == "\u{2019}",
              index > 0, index + 1 < characters.count else { return false }
        return characters[index - 1].isLetter && characters[index + 1].isLetter
    }
}

/// The words of the dictation caption and when each of their letters fades in.
///
/// New text sweeps in left to right a letter at a time, like a soft cursor:
/// each letter starts a little after the one before it and takes a while to
/// reach full strength, so a handful of letters are mid-fade at once and the
/// edge of the text is a gradient rather than a hard line.
///
/// A word that stays the same keeps its timing, so only new or revised words
/// fade in, and a revised word retypes only from its first changed letter:
/// the recognizer changing "there" to "their" types out "ir".
struct WordFades {
    struct Word {
        let text: String
        /// When the first fading letter starts to fade in.
        let appeared: Date
        /// Delay between one letter starting and the next.
        let stagger: TimeInterval
        /// Letters before this are already solid: a revised word keeps the
        /// part that didn't change ("office" → "offices." types only "s.").
        var solidPrefix: Int = 0

        /// How long one letter takes to go from clear to solid. Several
        /// letters' fades overlap, which is what makes the edge soft.
        static let fadeDuration: TimeInterval = 0.28

        /// When the letter at `index` starts to fade in.
        func start(ofLetter index: Int) -> Date {
            appeared.addingTimeInterval(Double(max(index - solidPrefix, 0)) * stagger)
        }

        /// When every letter, and the space after the word, has started.
        var sweepEnd: Date { start(ofLetter: text.count + 1) }

        /// When the last letter is solid.
        var settled: Date {
            if solidPrefix >= text.count { return appeared }
            return start(ofLetter: text.count - 1).addingTimeInterval(Self.fadeDuration)
        }

        func opacity(ofLetter index: Int, at date: Date) -> Double {
            if index < solidPrefix { return 1 }
            let progress = min(max(date.timeIntervalSince(start(ofLetter: index)) / Self.fadeDuration, 0), 1)
            // Smoothstep: eases in and out, so neither end of the sweep has
            // a visible edge.
            return progress * progress * (3 - 2 * progress)
        }

        /// The whole word's opacity, as its first letter sees it.
        func opacity(at date: Date) -> Double { opacity(ofLetter: 0, at: date) }
    }

    /// Time between letters when text arrives slowly: a calm typing pace.
    static let letterInterval: TimeInterval = 0.03
    /// Text never trails the recognizer by more than this; a burst of words
    /// sweeps in faster so the caption keeps up.
    static let maxLag: TimeInterval = 0.5
    static let minLetterInterval: TimeInterval = 0.002

    private(set) var words: [Word] = []

    /// True once every letter is solid, so the caption can stop redrawing.
    func isSettled(at date: Date) -> Bool {
        words.allSatisfy { date >= $0.settled }
    }

    mutating func update(to transcript: String, now: Date) {
        let texts = transcript.split(separator: " ").map(String.init)
        let old = words
        // Each word either keeps its timing (same word in the same place,
        // shown with the latest spelling so "hello" → "Hello," doesn't
        // flash) or needs typing out, from its first changed letter.
        var result: [Word?] = []
        var pending: [(index: Int, solid: Int)] = []
        for (index, text) in texts.enumerated() {
            if index < old.count, Self.sameWord(old[index].text, text) {
                let kept = old[index]
                result.append(Word(text: text, appeared: kept.appeared, stagger: kept.stagger,
                                   solidPrefix: min(kept.solidPrefix, text.count)))
            } else {
                let solid = index < old.count ? Self.commonPrefix(old[index].text, text) : 0
                result.append(nil)
                pending.append((index, solid))
            }
        }
        guard !pending.isEmpty else {
            words = result.compactMap { $0 }
            return
        }
        // Typing follows on from where the sweep is (it may still be typing
        // out earlier words), at a pace that catches up within `maxLag`.
        var start = old.map(\.sweepEnd).max().map { max($0, now) } ?? now
        let letters = pending.reduce(0) { $0 + texts[$1.index].count - $1.solid + 1 }
        let available = now.addingTimeInterval(Self.maxLag).timeIntervalSince(start)
        let stagger = min(Self.letterInterval, max(Self.minLetterInterval, available / Double(letters)))
        for (index, solid) in pending {
            let word = Word(text: texts[index], appeared: start, stagger: stagger, solidPrefix: solid)
            result[index] = word
            start = word.sweepEnd
        }
        words = result.compactMap { $0 }
    }

    /// Letters two spellings share at the start.
    static func commonPrefix(_ a: String, _ b: String) -> Int {
        zip(a, b).prefix { $0 == $1 }.count
    }

    /// Same word, ignoring case and punctuation.
    static func sameWord(_ a: String, _ b: String) -> Bool {
        func bare(_ word: String) -> String {
            word.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.symbols))
        }
        return bare(a) == bare(b)
    }
}
