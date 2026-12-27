// Keyboard undo/redo, mirroring `struct EditHistory` in
// tapezeKeyboard/KeyboardLayout.swift and reverse/replay in
// tapezeKeyboard/KeyboardViewController.swift.
//
//   recordInsert / recordDelete  -> recordedInsert / recordedDelete
//   takeUndo + reverse           -> undone
//   takeRedo + replay            -> redone
//   reset()                      -> reset
//   undoStack, redoStack         -> undo, redo (last element is the top)
//   stepIsOpen                   -> open
//
// Scope and assumptions:
// - The alphabet is {"a", " "}. " " stands for any whitespace.
// - The cursor stays at the end of the text and there is no selection. Cursor
//   moves made by the host app are NOT modeled.
// - LIMIT is 3 here, 50 in Swift. The text holds at most MAXLEN characters.
// - Multi-character edits (paste, word delete) are two characters long.
// `snaps` and `redoSnaps` are not in the Swift code. They record the text as it
// was before each step, so a property can say what undo should restore.
//
// EditHistory is the real design. The other modules each carry one deliberate
// mutation, to show that the matching property can fail.
module EditHistoryCore {
  // "none", "keepsRedo", "noTrim", "reverseOneChar", "deleteJoinsBackwards",
  // "insertIgnoresSpace", "deleteIgnoresSpace", "neverJoins"
  const MUTATION: str

  pure val LIMIT = 3
  pure val MAXLEN = 3
  pure val CHARS = Set("a", " ")
  pure val PASTES = Set(["a", " "], [" ", "a"])

  type Step = { inserted: bool, text: List[str] }
  type History = {
    buf: List[str],
    undo: List[Step],
    redo: List[Step],
    open: bool,
    snaps: List[List[str]],
    redoSnaps: List[List[str]],
  }

  pure val EMPTY: History =
    { buf: [], undo: [], redo: [], open: false, snaps: [], redoSnaps: [] }

  pure def top(l) = l[l.length() - 1]
  pure def pop(l) = l.slice(0, l.length() - 1)

  pure def endsWith(buf: List[str], text: List[str]): bool =
    buf.length() >= text.length() and
      buf.slice(buf.length() - text.length(), buf.length()) == text

  pure def dropEnd(buf: List[str], n: int): List[str] = buf.slice(0, buf.length() - n)

  pure def pushed(h: History, s: Step): History = {
    val undo = h.undo.append(s)
    val snaps = h.snaps.append(h.buf)
    if (undo.length() > LIMIT and MUTATION != "noTrim")
      { ...h, undo: undo.slice(undo.length() - LIMIT, undo.length()),
              snaps: snaps.slice(snaps.length() - LIMIT, snaps.length()) }
    else { ...h, undo: undo, snaps: snaps }
  }

  pure def cleared(h: History): History =
    if (MUTATION == "keepsRedo") h else { ...h, redo: [], redoSnaps: [] }

  // Whether a typed character extends the top step.
  pure def joinsInsert(h: History, text: List[str]): bool = and {
    MUTATION != "neverJoins",
    text.length() == 1,
    h.open,
    h.undo.length() > 0,
    if (h.undo.length() == 0) false
    else and {
      top(h.undo).inserted,
      top(h.undo).text.length() > 0,
      MUTATION == "insertIgnoresSpace" or top(top(h.undo).text) != " ",
    },
  }

  // Whether a backspaced character extends the top step.
  pure def joinsDelete(h: History, text: List[str]): bool = and {
    MUTATION != "neverJoins",
    text.length() == 1,
    h.open,
    h.undo.length() > 0,
    if (h.undo.length() == 0) false
    else and {
      not(top(h.undo).inserted),
      top(h.undo).text.length() > 0,
      MUTATION == "deleteIgnoresSpace" or
        not(text[0] == " " and top(h.undo).text[0] != " "),
    },
  }

  // The keyboard records the edit and applies it to the text.
  pure def recordedInsert(h: History, text: List[str]): History = {
    val c = cleared(h)
    val recorded =
      if (joinsInsert(h, text))
        { ...c, undo: pop(c.undo).append({ inserted: true, text: top(c.undo).text.concat(text) }) }
      else pushed(c, { inserted: true, text: text })
    { ...recorded, buf: h.buf.concat(text), open: text.length() == 1 }
  }

  pure def recordedDelete(h: History, n: int): History = {
    val text = h.buf.slice(h.buf.length() - n, h.buf.length())
    val c = cleared(h)
    val recorded =
      if (joinsDelete(h, text)) {
        val joined =
          if (MUTATION == "deleteJoinsBackwards") top(c.undo).text.concat(text)
          else text.concat(top(c.undo).text)
        { ...c, undo: pop(c.undo).append({ inserted: false, text: joined }) }
      } else pushed(c, { inserted: false, text: text })
    { ...recorded, buf: dropEnd(h.buf, n), open: text.length() == 1 }
  }

  // Whether the text before the cursor still allows removing what undo
  // (of an insert) or redo (of a delete) has to remove.
  pure def canReverse(h: History): bool =
    h.undo.length() == 0 or not(top(h.undo).inserted) or endsWith(h.buf, top(h.undo).text)

  pure def canReplay(h: History): bool =
    h.redo.length() == 0 or top(h.redo).inserted or endsWith(h.buf, top(h.redo).text)

  pure def undone(h: History): History =
    if (h.undo.length() == 0) { ...h, open: false }
    else if (not(canReverse(h))) { ...EMPTY, buf: h.buf }
    else {
      val s = top(h.undo)
      val removed = if (MUTATION == "reverseOneChar") 1 else s.text.length()
      { buf: if (s.inserted) dropEnd(h.buf, removed) else h.buf.concat(s.text),
        undo: pop(h.undo),
        redo: h.redo.append(s),
        open: false,
        snaps: pop(h.snaps),
        redoSnaps: h.redoSnaps.append(top(h.snaps)) }
    }

  pure def redone(h: History): History =
    if (h.redo.length() == 0) { ...h, open: false }
    else if (not(canReplay(h))) { ...EMPTY, buf: h.buf }
    else {
      val s = top(h.redo)
      { buf: if (s.inserted) h.buf.concat(s.text) else dropEnd(h.buf, s.text.length()),
        undo: h.undo.append(s),
        redo: pop(h.redo),
        open: false,
        snaps: h.snaps.append(h.buf),
        redoSnaps: pop(h.redoSnaps) }
    }

  var h: History

  action init = h' = EMPTY

  action typeCharacter = {
    nondet c = CHARS.oneOf()
    all { h.buf.length() < MAXLEN, h' = recordedInsert(h, [c]) }
  }
  action paste = {
    nondet text = PASTES.oneOf()
    all { h.buf.length() + text.length() <= MAXLEN, h' = recordedInsert(h, text) }
  }
  action backspace = all { h.buf.length() > 0, h' = recordedDelete(h, 1) }
  action deleteWord = all { h.buf.length() > 1, h' = recordedDelete(h, 2) }
  // The text never outgrows MAXLEN in the real design. The guards keep the
  // mutants finite.
  action undo = all { undone(h).buf.length() <= MAXLEN, h' = undone(h) }
  action redo = all { redone(h).buf.length() <= MAXLEN, h' = redone(h) }
  // Cursor moves through the keyboard, a new appearance, dictation edits.
  action reset = h' = { ...EMPTY, buf: h.buf }

  // Without this, "noTrim" grows its stack for ever.
  action step = all {
    h.undo.length() + h.redo.length() <= LIMIT,
    any { typeCharacter, paste, backspace, deleteWord, undo, redo, reset },
  }

  val undoThenRedoKeepsText = h.undo.length() > 0 implies and {
    canReverse(h),
    canReplay(undone(h)),
    redone(undone(h)).buf == h.buf,
    redone(undone(h)).undo == h.undo,
  }

  val undoRestoresEarlierText =
    h.undo.length() > 0 implies undone(h).buf == top(h.snaps)

  val undoStackWithinLimit = h.undo.length() <= LIMIT

  val newEditClearsRedo = and {
    h.buf.length() < MAXLEN implies
      CHARS.forall(c => recordedInsert(h, [c]).redo.length() == 0),
    h.buf.length() > 0 implies recordedDelete(h, 1).redo.length() == 0,
  }

  val whitespaceEndsInsertRun =
    (h.buf.length() < MAXLEN and h.undo.length() > 0) implies
      (top(h.undo).inserted and top(top(h.undo).text) == " " implies
        CHARS.forall(c => top(recordedInsert(h, [c]).undo).text == [c]))

  val whitespaceStartsNewDeleteRun =
    (h.buf.length() > 0 and h.undo.length() > 0) implies
      (not(top(h.undo).inserted) and top(h.undo).text[0] != " " and top(h.buf) == " " implies
        top(recordedDelete(h, 1).undo).text == [" "])

  // Right after one typed character that is not whitespace, the next joins it.
  val typedWordIsOneStep =
    (h.buf.length() < MAXLEN - 1) implies
      CHARS.forall(c => {
        val first = recordedInsert(h, ["a"])
        recordedInsert(first, [c]).undo.length() == first.undo.length()
      })
}

module EditHistory {
  import EditHistoryCore(MUTATION = "none").*
}

module KeepsRedo {
  import EditHistoryCore(MUTATION = "keepsRedo").*
}

module NoTrim {
  import EditHistoryCore(MUTATION = "noTrim").*
}

module ReverseOneChar {
  import EditHistoryCore(MUTATION = "reverseOneChar").*
}

module DeleteJoinsBackwards {
  import EditHistoryCore(MUTATION = "deleteJoinsBackwards").*
}

module InsertIgnoresSpace {
  import EditHistoryCore(MUTATION = "insertIgnoresSpace").*
}

module DeleteIgnoresSpace {
  import EditHistoryCore(MUTATION = "deleteIgnoresSpace").*
}

module NeverJoins {
  import EditHistoryCore(MUTATION = "neverJoins").*
}
