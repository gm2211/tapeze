// Revising dictated text, mirroring DictationText.edit(from:to:) and
// DictationText.safeEdit(typed:target:contextBefore:) in
// tapezeKeyboard/DictationText.swift, which KeyboardViewController applies with
// one deleteBackward per deleted character, then insertText.
//
//   typed                    -> what dictation inserted last
//   target                   -> what the field should hold in its place
//   before                   -> the real text before the cursor ("field" below)
//   contextBefore            -> Missing (nil), or the last WINDOW characters
//                               of field
//
// Scope and assumptions:
// - The alphabet is {"a", "b"}. Texts hold at most MAXLEN = 3 characters.
// - A character is one deleteBackward. Grapheme clusters are not modeled.
// - field, typed and target are unrelated, so the model covers every way the
//   person or the host app can change the field or move the cursor.
// - WINDOW stands for how much text iOS hands the keyboard. WINDOW = MAXLEN
//   never truncates.
// - deleteBackward at the start of the field removes nothing.
// - "Matches" compares text. No check can tell equal text apart by who typed it.
//
// KNOWN GAP: a context shorter than typed that matches its end is trusted, so
// a truncating host can make the keyboard delete text it never saw.
// DictationEditTruncated shows it: field "baa", typed "aaa", target "",
// WINDOW 2 removes the "b".
//
// DictationEdit and DictationEditTruncated are the real design. The NoSuffixCheck
// modules deliberately delete whatever the context says.
module DictationEditCore {
  // "none", "noSuffixCheck"
  const MUTATION: str
  const WINDOW: int

  pure val MAXLEN = 3
  pure val CHARS = Set("a", "b")

  pure val ONE: Set[List[str]] = CHARS.map(c => [c])
  pure val TWO: Set[List[str]] = tuples(CHARS, CHARS).map(t => [t._1, t._2])
  pure val THREE: Set[List[str]] =
    tuples(CHARS, CHARS, CHARS).map(t => [t._1, t._2, t._3])
  pure val TEXTS: Set[List[str]] = Set([]).union(ONE).union(TWO).union(THREE)

  pure def min(a: int, b: int): int = if (a < b) a else b

  pure def lastOf(l: List[str], n: int): List[str] = l.slice(l.length() - n, l.length())

  pure def endsWith(l: List[str], suffix: List[str]): bool =
    l.length() >= suffix.length() and lastOf(l, suffix.length()) == suffix

  // Length of the common prefix of the two texts.
  pure def common(a: List[str], b: List[str]): int =
    1.to(min(a.length(), b.length())).filter(n => a.slice(0, n) == b.slice(0, n)).size()

  // How many characters edit(from: typed, to: target) deletes.
  pure def deletes(typed: List[str], target: List[str]): int =
    typed.length() - common(typed, target)

  // Whether safeEdit returns a plan.
  pure def accepts(typed: List[str], target: List[str], seen: bool, context: List[str]): bool =
    if (deletes(typed, target) == 0) true
    else if (not(seen)) false
    else if (MUTATION == "noSuffixCheck") true
    else or {
      endsWith(context, typed),
      and {
        context.length() > 0,
        context.length() < typed.length(),
        endsWith(typed, context),
      },
    }

  var before: List[str]
  var typed: List[str]
  var target: List[str]
  // False when iOS hands over no context at all (nil).
  var seen: bool

  // Each state is one independent revision: any field, any texts.
  action init = {
    nondet f = TEXTS.oneOf()
    nondet y = TEXTS.oneOf()
    nondet t = TEXTS.oneOf()
    nondet s = Set(true, false).oneOf()
    all { before' = f, typed' = y, target' = t, seen' = s }
  }
  action step = {
    nondet f = TEXTS.oneOf()
    nondet y = TEXTS.oneOf()
    nondet t = TEXTS.oneOf()
    nondet s = Set(true, false).oneOf()
    all { before' = f, typed' = y, target' = t, seen' = s }
  }

  val context = lastOf(before, min(WINDOW, before.length()))

  val deleted =
    if (accepts(typed, target, seen, context)) deletes(typed, target) else 0

  // How many characters of the field the backspaces really remove.
  val removed = min(deleted, before.length())

  val removedTextMatchesTyped = lastOf(before, removed) == lastOf(typed, removed)

  // What still holds under truncation: a deletion that stays inside the text
  // the keyboard was shown removes only matching text.
  val visibleDeletionMatchesTyped =
    (seen and deleted <= context.length()) implies removedTextMatchesTyped
}

module DictationEdit {
  import DictationEditCore(MUTATION = "none", WINDOW = 3).*
}

module DictationEditTruncated {
  import DictationEditCore(MUTATION = "none", WINDOW = 2).*
}

module DictationEditNoSuffixCheck {
  import DictationEditCore(MUTATION = "noSuffixCheck", WINDOW = 3).*
}

module DictationEditNoSuffixCheckTruncated {
  import DictationEditCore(MUTATION = "noSuffixCheck", WINDOW = 2).*
}
