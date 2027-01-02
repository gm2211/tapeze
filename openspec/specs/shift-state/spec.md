# shift-state Specification

## Purpose

How shift, caps lock and automatic capitalization interact on the keyboard.

## Requirements

### Requirement: Caps lock implies shift

While caps lock is on, the keyboard SHALL be shifted.

- Implementation: tapezeKeyboard/KeyboardState.swift
- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Test-source: Tests/GestureEngine/main.swift
- Invariant: yes
- Formal: quint formal/ShiftState.qnt capsImpliesShifted main=ShiftState
- Formal: quint formal/ShiftState.qnt capsImpliesShifted main=TypingDropsShiftUnderCaps expect=fails
- Verify: test caps lock is always shifted
- Verify: test two taps from off lock caps

#### Scenario: Lock and type

- **WHEN** shift is tapped twice and a character is typed
- **THEN** caps lock is on and the keyboard is shifted

### Requirement: Automatic shift is dismissed by one tap

A shift raised by autocapitalization SHALL be lowered, not turned into caps lock, by one tap of shift. After that tap the keyboard SHALL be neither shifted nor caps locked, and the shift SHALL NOT count as automatic.

- Implementation: tapezeKeyboard/KeyboardState.swift
- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Test-source: Tests/GestureEngine/main.swift
- Formal: quint formal/ShiftState.qnt automaticShiftDismissesOnTap main=ShiftState
- Formal: quint formal/ShiftState.qnt automaticShiftDismissesOnTap main=NoAutomaticBranch expect=fails
- Verify: test one tap dismisses an automatic shift instead of locking caps

#### Scenario: Lowercase at the start of a sentence

- **WHEN** autocapitalization has raised shift and shift is tapped once
- **THEN** shift is off and caps lock is off

### Requirement: Automatic shift is a shift

A shift marked as automatic SHALL be a raised shift without caps lock.

- Implementation: tapezeKeyboard/KeyboardState.swift
- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Test-source: Tests/GestureEngine/main.swift
- Invariant: yes
- Formal: quint formal/ShiftState.qnt automaticImpliesShifted main=ShiftState
- Formal: quint formal/ShiftState.qnt automaticImpliesShifted main=ToggleKeepsAutomatic expect=fails
- Verify: test an automatic shift is a shift without caps lock

#### Scenario: Dismissed automatic shift

- **WHEN** an automatic shift is dismissed by a tap
- **THEN** the shift is no longer marked automatic

### Requirement: Typing keeps caps lock

Inserting a character SHALL NOT clear caps lock or lower shift while caps lock is on.

- Implementation: tapezeKeyboard/KeyboardState.swift
- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Test-source: Tests/GestureEngine/main.swift
- Invariant: yes
- Formal: quint formal/ShiftState.qnt typingKeepsCapsLock main=ShiftState
- Formal: quint formal/ShiftState.qnt typingKeepsCapsLock main=TypingClearsCaps expect=fails
- Verify: test typing keeps caps lock
- Verify: test typing ends a one-shot shift

#### Scenario: Typing in capitals

- **WHEN** caps lock is on and a character is inserted
- **THEN** caps lock and shift stay on

### Requirement: Autocapitalization keeps a manual shift

Autocapitalization SHALL NOT change a shift the user raised (shifted and not automatic), including caps lock. That shift SHALL last until the keyboard reports an inserted character, shift is tapped or the learning preview is reset. It does not cover a dismissed automatic shift: a later autocapitalization pass may raise shift again.

- Implementation: tapezeKeyboard/KeyboardState.swift
- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Test-source: Tests/GestureEngine/main.swift
- Formal: quint formal/ShiftState.qnt autocapKeepsManualShift main=ShiftState
- Formal: quint formal/ShiftState.qnt autocapKeepsManualShift main=AutocapOverridesManual expect=fails
- Verify: test autocapitalization keeps a manual shift
- Verify: test autocapitalization keeps caps lock

#### Scenario: Manual capital mid-sentence

- **WHEN** shift is tapped and autocapitalization then finds no capital is due
- **THEN** the keyboard stays shifted
