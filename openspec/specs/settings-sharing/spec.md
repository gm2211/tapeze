# settings-sharing Specification

## Purpose

The app and the keyboard extension share settings (color, edge softness, gesture trail, custom layout) through one app group.

## Requirements

### Requirement: Shared settings use the app group

Settings the app writes and the keyboard reads SHALL be stored in the app group suite named by KeyboardState.appGroupSuiteName, which both targets are entitled to, and code SHALL NOT open the suite by a string literal.

- Implementation: tapezeKeyboard/KeyboardState.swift
- Implementation: tapezeKeyboard/KeyboardLayout.swift
- Implementation: tapeze/ContentView.swift
- Implementation: tapeze/tapezeApp.swift
- Implementation: tapeze/tapeze.entitlements
- Implementation: tapezeKeyboard/tapezeKeyboard.entitlements
- Implementation: tapeze/Info.plist
- Implementation: tapezeKeyboard/Info.plist
- Implementation: tapeze/PrivacyInfo.xcprivacy
- Implementation: tapezeKeyboard/PrivacyInfo.xcprivacy
- Test-source: Tests/GestureEngine/main.swift
- Formal: none (persistence through UserDefaults; the suite-name rule is the ast-grep rule app-group-suite-constant in lint/rules)
- Verify: test a saved layout is written to the app-group store
- Verify: test the keyboard reads the saved layout back from the app-group store
- Verify: test restoring the default layout clears the app-group store

#### Scenario: Custom layout round trip

- **WHEN** the app saves a custom layout
- **THEN** the keyboard reads the same layout from the app group suite, and restoring the default removes it

#### Scenario: Literal suite name

- **WHEN** code calls UserDefaults(suiteName: "group.com.gm2211.tapez")
- **THEN** the app-group-suite-constant lint rule fails the lint job
