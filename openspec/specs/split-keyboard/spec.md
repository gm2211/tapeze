# split-keyboard Specification

## Purpose

When and how the keyboard splits into two halves on wide screens, and which half a touch belongs to.

## Requirements

### Requirement: Split only where it fits

The keyboard SHALL stay a single keyboard on an iPhone in portrait and whenever the split setting is off, and with the setting on Always it SHALL narrow the keys so two halves fit.

- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/KeyboardState.swift
- Test-source: Tests/GestureEngine/main.swift
- Formal: none (layout arithmetic over screen widths; covered by native layout tests)
- Verify: test iPhone portrait (393pt) stays single
- Verify: test setting off keeps one keyboard
- Verify: test Always narrows keys to fit two halves

#### Scenario: Narrow phone

- **WHEN** the screen is 393pt wide in portrait
- **THEN** the keyboard is not split

### Requirement: Touches belong to the half they land on

A touch on a split keyboard SHALL be assigned to the half under it, and a touch outside both halves SHALL belong to neither.

- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Test-source: Tests/GestureEngine/main.swift
- Formal: none (geometric hit testing; covered by native layout tests)
- Verify: test a finger on the left half
- Verify: test a finger outside the halves
- Verify: test a finger on the right half belongs to the right half

#### Scenario: Between the halves

- **WHEN** a finger lands at x = 980 on a split keyboard whose halves end before it
- **THEN** it belongs to no half
