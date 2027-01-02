import Foundation

// Dictation text regression tests. Run with scripts/test-dictation.sh.

var passed = 0
var failed = 0

func check(_ condition: Bool, _ name: String, _ detail: @autoclosure () -> String = "") {
    if condition {
        passed += 1
        JUnit.record(name)
    } else {
        failed += 1
        JUnit.record(name, failure: detail())
        print("FAIL \(name) \(detail())")
    }
}

func equal<T: Equatable>(_ actual: T, _ expected: T, _ name: String) {
    check(actual == expected, name, "expected \(expected), got \(actual)")
}

/// A text field the way a keyboard sees it: text before the cursor, text
/// after, and only backspace and insert to change it.
struct Field {
    var before: String
    var after: String = ""
    mutating func deleteBackward() { if !before.isEmpty { before.removeLast() } }
    mutating func insert(_ text: String) { before += text }
    var text: String { before + after }
}

/// Applies a dictation update the way KeyboardViewController does.
func apply(_ field: inout Field, typed: inout String, target: String) -> Bool {
    guard let plan = DictationText.safeEdit(typed: typed, target: target, contextBefore: field.before) else {
        typed = ""
        return false
    }
    for _ in 0..<plan.delete { field.deleteBackward() }
    field.insert(plan.insert)
    typed = target
    return true
}

// MARK: Discard leaves hand-typed text alone

do {
    // Type by hand, dictate, discard: back to exactly what was typed.
    var field = Field(before: "Dear Sam,", after: " thanks")
    var typed = ""
    _ = apply(&field, typed: &typed, target: " I think")
    _ = apply(&field, typed: &typed, target: " I think we should")
    equal(field.text, "Dear Sam, I think we should thanks", "dictation lands at the cursor")
    _ = apply(&field, typed: &typed, target: "")
    equal(field.text, "Dear Sam, thanks", "discard restores the hand-typed text")
}

do {
    // The host's smart punctuation turned "..." into "…": the field is now
    // two characters shorter than what we typed. Discarding must not
    // backspace into the person's own text.
    var field = Field(before: "Hand typed. Wait...")
    var typed = " Wait..."
    field.before = "Hand typed. Wait…"
    let ok = apply(&field, typed: &typed, target: "")
    check(!ok, "mismatch refuses to delete")
    equal(field.text, "Hand typed. Wait…", "mismatch leaves the field untouched")
}

do {
    // The person moved the cursor into their own text mid-dictation.
    var field = Field(before: "My own words", after: " more dictated text")
    var typed = " more dictated text"
    let ok = apply(&field, typed: &typed, target: "")
    check(!ok, "moved cursor refuses to delete")
    equal(field.text, "My own words more dictated text", "moved cursor leaves the field untouched")
}

do {
    // Appending is always safe, even when the field can't be checked.
    let plan = DictationText.safeEdit(typed: "hello", target: "hello there", contextBefore: nil)
    check(plan?.delete == 0 && plan?.insert == " there", "append without context is allowed")
    check(DictationText.safeEdit(typed: "hello", target: "help", contextBefore: nil) == nil,
          "delete without context is refused")
}

do {
    // iOS gives keyboards only the end of a long text before the cursor.
    let typed = " this is a long dictation that goes on and on"
    let plan = DictationText.safeEdit(typed: typed, target: " this is a long dictation that goes on and off",
                                      contextBefore: "goes on and on")
    check(plan != nil, "truncated context that matches the end is trusted")
}

do {
    // A revision rewrites the end of the phrase in place.
    var field = Field(before: "Note:")
    var typed = ""
    _ = apply(&field, typed: &typed, target: " ice cream")
    _ = apply(&field, typed: &typed, target: " I scream")
    equal(field.text, "Note: I scream", "revisions replace only dictated text")
}

// MARK: Normalizing what we type

equal(DictationText.normalized("Wait... what"), "Wait… what", "three dots become an ellipsis")
equal(DictationText.normalized("..."), "", "a lone pause ellipsis is dropped")
equal(DictationText.normalized("…"), "", "a lone ellipsis character is dropped")
equal(DictationText.normalized("so … then"), "so then", "a pause ellipsis between phrases is dropped")
equal(DictationText.normalized("and then..."), "and then", "a trailing pause ellipsis is dropped")
equal(DictationText.normalized("well -- ok"), "well — ok", "double hyphen becomes an em dash")
equal(DictationText.normalized("Hello there."), "Hello there.", "ordinary text is unchanged")

// MARK: Spacing and case

equal(DictationText.leadingSpace(after: "word"), " ", "space after a word")
equal(DictationText.leadingSpace(after: "word "), "", "no double space")
equal(DictationText.leadingSpace(after: nil), "", "no space at the start")
check(DictationText.continuesSentence(after: "and then"), "mid-sentence continues")
check(!DictationText.continuesSentence(after: "Done."), "after a full stop starts fresh")
equal(DictationText.lowercasingFirstWord("Hello there"), "hello there", "lowercases the first word")
equal(DictationText.lowercasingFirstWord("I think"), "I think", "keeps I")
equal(DictationText.lowercasingFirstWord("NASA said"), "NASA said", "keeps acronyms")

// MARK: Pauses keep earlier sentences

do {
    var accumulator = TranscriptAccumulator()
    for partial in ["Hello", "Hello there", "Hello there how are you", "Second", "Second sentence here"] {
        accumulator.update(partial: partial, utteranceEnded: false)
    }
    equal(accumulator.text, "Hello there how are you Second sentence here", "restart after a pause appends")
}

do {
    var accumulator = TranscriptAccumulator()
    for partial in ["Ice cream", "I scream for ice cream"] {
        accumulator.update(partial: partial, utteranceEnded: false)
    }
    equal(accumulator.text, "I scream for ice cream", "a short revision is not a restart")
}

do {
    var accumulator = TranscriptAccumulator()
    accumulator.update(partial: "First part.", utteranceEnded: true)
    accumulator.update(partial: "Second", utteranceEnded: false)
    equal(accumulator.text, "First part. Second", "an ended utterance is kept")
}


do {
    var buffer = DictationEditBuffer(text: "around six, can")
    equal(buffer.cursor, 15, "edit buffer starts at the end")
    buffer.moveCursor(byWords: -2)
    equal(buffer.beforeCursor, "around ", "moving back two words lands before six")
    buffer.moveCursor(byWords: 1)
    equal(buffer.beforeCursor, "around six,", "moving forward a word lands after six,")
    buffer.deleteBackward(4)
    buffer.insert("seven,")
    equal(buffer.text, "around seven, can", "editing mid-phrase keeps the rest")
    buffer.moveCursor(by: 100)
    buffer.deleteWordBackward()
    equal(buffer.text, "around seven, ", "delete word takes the last word only")
    buffer.moveCursor(by: -100)
    buffer.deleteBackward()
    equal(buffer.text, "around seven, ", "backspace at the start does nothing")
}

do {
    // The bar's edits reach the field through the same safe edit as speech.
    var field = Field(before: "Hi I'll be there around six")
    var typed = " I'll be there around six"
    var buffer = DictationEditBuffer(text: "I'll be there around six")
    buffer.deleteBackward(3)
    buffer.insert("seven")
    check(apply(&field, typed: &typed, target: " " + buffer.text), "edit applies to the field")
    equal(field.text, "Hi I'll be there around seven", "field matches the edited phrase")
}

do {
    // Engine failures are said in words, never as a raw domain and code.
    let ready = DictationText.friendlyFailure("speech: kLSRErrorDomain 300 Failed to initialize recognizer")
    check(!ready.contains("kLSR") && !ready.contains("300"), "no raw error code in the bar", ready)
    check(ready.contains("isn't ready"), "error 300 says recognition isn't ready", ready)
    check(DictationText.friendlyFailure("speech: kLSRErrorDomain 201 Siri and Dictation are disabled").contains("Dictation is off"),
          "error 201 says dictation is off")
    check(DictationText.friendlyFailure("speech: kAFAssistantErrorDomain 1110 No speech detected").contains("Didn't catch"),
          "no speech says it heard nothing")
    check(DictationText.friendlyFailure("start failed: NotAllowedError").contains("Tapeze app"),
          "a blocked mic points to the app for permission")
    check(DictationText.friendlyFailure("capture ended: something odd").contains("Tap the mic"),
          "anything else says to try again")
}

do {
    // New words fade in; words that stay keep their time.
    let t0 = Date(timeIntervalSince1970: 0)
    let t1 = t0.addingTimeInterval(1)
    var fades = WordFades()
    fades.update(to: "hello there", now: t0)
    let firstTimes = fades.words.map(\.appeared)
    fades.update(to: "Hello, there my friend", now: t1)
    equal(fades.words.map(\.text), ["Hello,", "there", "my", "friend"], "caption shows the latest spelling")
    equal(Array(fades.words.map(\.appeared).prefix(3)), firstTimes + [t1], "only the new words restart their fade")
    check(fades.words[3].appeared > t1, "and each new word starts after the one before it")
    fades.update(to: "Hello, their my friend", now: t1.addingTimeInterval(1))
    equal(fades.words[0].appeared, t0, "an unchanged word keeps its time")
    equal(fades.words[1].appeared, t1.addingTimeInterval(1), "a revised word fades in again")
    equal(fades.words[1].solidPrefix, 3, "but only from its first changed letter")
    let revised = fades.words[1], during = t1.addingTimeInterval(1.05)
    check(revised.opacity(ofLetter: 2, at: during) == 1 && revised.opacity(ofLetter: 3, at: during) < 1,
          "so 'the' stays solid while 'ir' types out")
    equal(fades.words[2].appeared, t1, "words after it that didn't change keep their time")
    let word = fades.words[0]
    check(word.opacity(at: word.appeared) < 0.2, "a new word starts faint")
    check(word.opacity(at: word.appeared.addingTimeInterval(WordFades.Word.fadeDuration)) > 0.999, "and is solid once faded in")
}

do {
    // Letters sweep in left to right, softly, and words follow on.
    let t0 = Date(timeIntervalSince1970: 0)
    var fades = WordFades()
    fades.update(to: "hello", now: t0)
    let hello = fades.words[0]
    let mid = t0.addingTimeInterval(0.1)
    check(hello.opacity(ofLetter: 0, at: mid) > hello.opacity(ofLetter: 4, at: mid), "earlier letters are ahead of later ones")
    let fading = (0..<5).filter { (0.01...0.99).contains(hello.opacity(ofLetter: $0, at: mid)) }.count
    check(fading >= 3, "several letters are mid-fade at once, so the edge is soft (\(fading))")
    check(!fades.isSettled(at: mid), "still fading")
    check(fades.isSettled(at: hello.settled), "settles once the last letter is solid")

    fades.update(to: "hello world", now: t0.addingTimeInterval(0.01))
    check(fades.words[1].appeared >= hello.sweepEnd, "a word arriving mid-sweep waits for the one before it")

    // A burst of words still finishes sweeping in soon after it arrives.
    var burst = WordFades()
    let long = Array(repeating: "dictation", count: 20).joined(separator: " ")
    burst.update(to: long, now: t0)
    check(burst.words.last!.sweepEnd.timeIntervalSince(t0) <= WordFades.maxLag + 0.05, "a burst keeps up with the recognizer")
}

do {
    // A short backspace swipe deletes back to the nearest symbol.
    func swipes(_ start: String) -> [String] {
        var text = start
        var steps: [String] = []
        while !text.isEmpty {
            let count = WordPart.lengthBeforeCursor(text)
            guard count > 0 else { break }
            text.removeLast(count)
            steps.append(text)
        }
        return steps
    }
    equal(swipes("me@x.com"), ["me@x.", "me@x", "me@", "me", ""], "email goes a piece at a time")
    equal(swipes("well-known"), ["well-", "well", ""], "hyphen stops the swipe")
    equal(swipes("snake_case_name"), ["snake_case_", "snake_case", "snake_", "snake", ""], "underscore stops the swipe")
    equal(swipes("say hello "), ["say ", ""], "trailing spaces go with the word before them")
    equal(swipes("wait... "), ["wait", ""], "a run of symbols goes together, with its spaces")
    equal(swipes("I don't"), ["I ", ""], "an apostrophe inside a word keeps it whole")
    equal(swipes("'quoted'"), ["'quoted", "'", ""], "quotes around a word are symbols")
    equal(swipes("line\n"), ["line", ""], "a line break goes on its own")
    equal(swipes("a\n  "), ["a\n", "a", ""], "spaces after a line break go first, then the break")
    equal(swipes("v2.0"), ["v2.", "v2", ""], "digits count as word characters")
    equal(swipes("café"), [""], "accented letters stay in the word")
    equal(swipes("hi 👋👋"), ["hi ", ""], "emoji are symbols")
    equal(WordPart.lengthBeforeCursor(""), 0, "nothing to delete in an empty field")

    var buffer = DictationEditBuffer(text: "mail me@x.com")
    buffer.deleteWordPartBackward()
    equal(buffer.text, "mail me@x.", "dictation editor deletes a piece too")
}

print("\(passed) passed, \(failed) failed")
JUnit.write(suite: "Dictation")
exit(failed == 0 ? 0 : 1)
