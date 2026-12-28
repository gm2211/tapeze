# gesture-typing Specification

## Purpose

How touches on the nine letter keys become characters: taps, flicks toward a surrounding letter, and drifting taps.

## Requirements

### Requirement: Tap types the centre letter, a flick types the surrounding letter

A tap on a letter key SHALL type that key's centre letter, and a flick toward one of the key's surrounding letters SHALL type that letter, including short flicks and swipes that cross into the neighbouring key.

- Implementation: tapezeKeyboard/GestureEngine.swift
- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/KeyboardView.swift
- Implementation: tapezeKeyboard/KeyView.swift
- Test-source: Tests/GestureEngine/main.swift
- Formal: none (geometric gesture classification over continuous touch paths; covered by the native gesture regression suite)
- Verify: test plain tap types i
- Verify: test o swipe up-left types q
- Verify: test short o flick right (0.65 half-sides) types b
- Verify: test o swipe right into r types b

#### Scenario: Tap

- **WHEN** a finger touches the i key and lifts without moving
- **THEN** the keyboard types "i"

#### Scenario: Flick

- **WHEN** a finger flicks up-left on the o key to its edge
- **THEN** the keyboard types "q", not "o"

### Requirement: Drifting taps stay taps

A tap whose contact point drifts up to 20pt while the finger is down, including drift from near a key edge into the neighbouring key, SHALL type the touched key's centre letter, not a swipe or the neighbour's letter.

- Implementation: tapezeKeyboard/GestureEngine.swift
- Test-source: Tests/GestureEngine/main.swift
- Formal: none (geometric threshold over continuous touch paths; covered by the native gesture regression suite)
- Verify: test o tap near right edge drifting 17pt into r types o
- Verify: test o tap near top edge drifting 17pt into n types o
- Verify: test e tap near left edge drifting 17pt into t types e

#### Scenario: Drift across the key edge

- **WHEN** a tap 5pt from the o key's right edge drifts 17pt into the r key
- **THEN** the keyboard types "o"

### Requirement: A finger keeps the layout it landed in

Each touch SHALL be read in the keyboard layout that was on screen when the finger landed, until it lifts, so a layout pass that re-measures the screen while the finger is down cannot turn a tap into a swipe or a capital. A lift with no recorded landing SHALL be ignored, and fingers that never report a lift SHALL be dropped past a fixed limit.

- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/KeyboardViewController.swift
- Test-source: Tests/GestureEngine/main.swift
- Formal: quint formal/TouchFrames.qnt storedFrameIsLanding main=TouchFrames
- Formal: quint formal/TouchFrames.qnt storedFrameIsLanding main=SampleOverwrites expect=fails
- Formal: quint formal/TouchFrames.qnt liftReadsLandingOrNothing main=TouchFrames
- Formal: quint formal/TouchFrames.qnt liftReadsLandingOrNothing main=LiftReadsCurrent expect=fails
- Formal: quint formal/TouchFrames.qnt tableWithinLimit main=TouchFrames
- Formal: quint formal/TouchFrames.qnt tableWithinLimit main=NoLimit expect=fails
- Verify: test read where it landed, the tap types s
- Verify: test read where it landed, a flapping reading still types s
- Verify: test a lift with no landing is not taken up
- Verify: test fingers that never lifted are dropped

#### Scenario: Strips re-measured mid-tap

- **WHEN** the strips beside the input view read 0pt, then 60pt, then 0pt while a finger taps "s"
- **THEN** the keyboard types "s", where reading per sample would have typed "S"

### Requirement: Platform-free typing core

The gesture engine, layout tables and dictation text logic SHALL import only Foundation and CoreGraphics, so the native suites can compile and run them on macOS without UIKit.

- Implementation: tapezeKeyboard/GestureEngine.swift
- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/DictationText.swift
- Formal: none (structural import rule enforced by the ast-grep rule platform-free-typing-core in lint/rules; the native suites compiling these files on macOS is the behavioral check)
- Verify: test plain tap types i
- Verify: test mismatch refuses to delete

#### Scenario: UIKit import

- **WHEN** tapezeKeyboard/GestureEngine.swift imports UIKit
- **THEN** the platform-free-typing-core lint rule fails the lint job
