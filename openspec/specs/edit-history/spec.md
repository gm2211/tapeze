# edit-history Specification

## Purpose

The keyboard's own undo and redo of the text it typed or deleted.

## Requirements

### Requirement: Undo and redo are inverses

While the text before the cursor is what the keyboard left there, undoing a step SHALL restore the text from before that step, and redoing it SHALL return the same text and the same undo history. The model bounds this with a limit of 3 steps (50 in the app), a two-symbol alphabet (a letter and whitespace), a text of at most 3 characters and a cursor that stays at the end of the text.

- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/KeyboardViewController.swift
- Invariant: yes
- Formal: quint formal/EditHistory.qnt undoThenRedoKeepsText main=EditHistory
- Formal: quint formal/EditHistory.qnt undoThenRedoKeepsText main=ReverseOneChar expect=fails
- Formal: quint formal/EditHistory.qnt undoRestoresEarlierText main=EditHistory
- Formal: quint formal/EditHistory.qnt undoRestoresEarlierText main=DeleteJoinsBackwards expect=fails
- Verify: test undo takes the last step
- Verify: test and offers it to redo

#### Scenario: Undo then redo

- **WHEN** a word is typed, undone and redone
- **THEN** the text is as it was before the undo

### Requirement: Undo history is limited

The undo history SHALL never hold more steps than its limit, dropping the oldest first. The limit is 50 in the app. The model uses 3.

- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/KeyboardViewController.swift
- Invariant: yes
- Formal: quint formal/EditHistory.qnt undoStackWithinLimit main=EditHistory
- Formal: quint formal/EditHistory.qnt undoStackWithinLimit main=NoTrim expect=fails
- Verify: test undo history keeps only the last 50 steps
- Verify: test the oldest steps are dropped first

#### Scenario: Past the limit

- **WHEN** one more step than the limit is recorded
- **THEN** the oldest step is dropped

### Requirement: A new edit clears redo

Recording a new insertion or deletion SHALL discard every step that could be redone. The model bounds this with a limit of 3 steps (50 in the app), a two-symbol alphabet (a letter and whitespace), a text of at most 3 characters and a cursor that stays at the end of the text.

- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/KeyboardViewController.swift
- Invariant: yes
- Formal: quint formal/EditHistory.qnt newEditClearsRedo main=EditHistory
- Formal: quint formal/EditHistory.qnt newEditClearsRedo main=KeepsRedo expect=fails
- Verify: test new typing clears redo

#### Scenario: Type after undo

- **WHEN** a step is undone and a character is typed
- **THEN** there is nothing to redo

### Requirement: Undo steps follow words

Characters typed one at a time SHALL join one step until a whitespace character ends it, and a paste SHALL be a step of its own. A backspaced whitespace character SHALL NOT join a deletion run that currently starts with a non-whitespace character. The model bounds this with a limit of 3 steps (50 in the app), a two-symbol alphabet (a letter and whitespace), a text of at most 3 characters and a cursor that stays at the end of the text.

- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/KeyboardViewController.swift
- Formal: quint formal/EditHistory.qnt typedWordIsOneStep main=EditHistory
- Formal: quint formal/EditHistory.qnt typedWordIsOneStep main=NeverJoins expect=fails
- Formal: quint formal/EditHistory.qnt whitespaceEndsInsertRun main=EditHistory
- Formal: quint formal/EditHistory.qnt whitespaceEndsInsertRun main=InsertIgnoresSpace expect=fails
- Formal: quint formal/EditHistory.qnt whitespaceStartsNewDeleteRun main=EditHistory
- Formal: quint formal/EditHistory.qnt whitespaceStartsNewDeleteRun main=DeleteIgnoresSpace expect=fails
- Verify: test a word and its space are one step
- Verify: test a paste is its own step
- Verify: test backspace runs group by word

#### Scenario: Typing two words

- **WHEN** "hello " and then "wor" are typed one character at a time
- **THEN** there are two undo steps
