# dictation Specification

## Purpose

Dictation in the keyboard and the app: applying recognized text to the field without destroying what the user typed.

## Requirements

### Requirement: Dictation never deletes text it did not type

When the recognizer revises its text, the keyboard SHALL delete only when the text the host shows before the cursor still ends with the dictated text, or is a non-empty, shorter ending of it, which is taken to be a truncated view. Otherwise a revision that would delete SHALL be refused and the field left untouched. Assuming the host shows all the text before the cursor, every character deleted SHALL match the dictated text at the same distance from the cursor.

Known gap (issue #164): iOS may show only the end of the text, and the keyboard cannot check what it is not shown. With dictated text "aaa", a field that now reads "baa" and a host that shows its last two characters "aa", discarding the dictation deletes three characters, including the "b". The same trust applies when the whole field really is shorter than the dictation: with dictated text "ab" and a field that holds only "b", the revision is accepted and removes the "b" rather than being refused.

- Implementation: tapezeKeyboard/DictationText.swift
- Implementation: tapezeKeyboard/InKeyboardDictation.swift
- Implementation: tapezeKeyboard/DictationBridge.swift
- Implementation: tapezeKeyboard/DictationOverlayView.swift
- Implementation: tapeze/DictationView.swift
- Test-source: Tests/Dictation/main.swift
- Formal: quint formal/DictationEdit.qnt removedTextMatchesTyped main=DictationEdit
- Formal: quint formal/DictationEdit.qnt removedTextMatchesTyped main=DictationEditNoSuffixCheck expect=fails
- Formal: quint formal/DictationEdit.qnt removedTextMatchesTyped main=DictationEditTruncated expect=fails
- Formal: quint formal/DictationEdit.qnt visibleDeletionMatchesTyped main=DictationEditTruncated
- Formal: quint formal/DictationEdit.qnt visibleDeletionMatchesTyped main=DictationEditNoSuffixCheckTruncated expect=fails
- Verify: test mismatch refuses to delete
- Verify: test mismatch leaves the field untouched
- Verify: test moved cursor refuses to delete
- Verify: test moved cursor leaves the field untouched
- Verify: test revisions replace only dictated text

#### Scenario: Field edited during dictation

- **WHEN** the text before the cursor neither ends with what dictation typed nor is a non-empty, shorter ending of it
- **THEN** the revision deletes nothing and the field keeps its text

### Requirement: Recognizer failures are said in words

A dictation failure SHALL be shown as a plain sentence, never as a raw error domain and code.

- Implementation: tapezeKeyboard/DictationText.swift
- Test-source: Tests/Dictation/main.swift
- Formal: none (message mapping; covered by native dictation tests)
- Verify: test no raw error code in the bar
- Verify: test error 201 says dictation is off
- Verify: test no speech says it heard nothing

#### Scenario: Dictation disabled

- **WHEN** the recognizer fails with kLSRErrorDomain 201
- **THEN** the message says dictation is off, without the domain or code
