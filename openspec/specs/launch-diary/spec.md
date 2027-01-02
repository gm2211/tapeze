# launch-diary Specification

## Purpose

How a keyboard launch that never drew its keys gets reported.

## Requirements

### Requirement: A launch that never drew is reported by the next one

The keyboard SHALL record how far each launch got. When the last launch ended before its keys drew, the next process SHALL report it. A launch that drew its keys or was put away SHALL NOT be reported as unfinished. A first draw more than 1.5 seconds after loading SHALL be reported as slow.

- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapezeKeyboard/KeyboardViewController.swift
- Test-source: Tests/GestureEngine/main.swift
- Verify: test a launch killed before its keys drew is reported by the next process
- Verify: test the same process never reports itself
- Verify: test a launch that drew its keys is not reported
- Verify: test a keyboard put away before drawing is not reported
- Verify: test a first draw 2.5s after loading is reported as slow

#### Scenario: Killed before drawing

- **WHEN** iOS kills the keyboard after it appears and before its keys draw
- **THEN** the next launch saves a report that says how far the last one got
