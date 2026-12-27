# dictation Specification

## Purpose

Dictation in the keyboard and the app: applying recognized text to the field without destroying what the user typed.

## Requirements

### Requirement: Dictation never deletes text it did not type

When the recognizer revises its text, the keyboard SHALL delete only the dictated text it inserted, and only when the text before the cursor still ends with it. If the field changed or the cursor moved, the revision SHALL be refused and the field left untouched.

- Implementation: tapezeKeyboard/DictationText.swift
- Implementation: tapezeKeyboard/InKeyboardDictation.swift
- Implementation: tapezeKeyboard/DictationBridge.swift
- Implementation: tapezeKeyboard/DictationOverlayView.swift
- Implementation: tapeze/DictationView.swift
- Test-source: Tests/Dictation/main.swift
- Formal: none (string edit planning over the host's text context; covered by native dictation tests with refused counterexamples)
- Verify: test mismatch refuses to delete
- Verify: test mismatch leaves the field untouched
- Verify: test moved cursor refuses to delete
- Verify: test moved cursor leaves the field untouched
- Verify: test revisions replace only dictated text

#### Scenario: Field edited during dictation

- **WHEN** the text before the cursor no longer ends with what dictation typed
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
