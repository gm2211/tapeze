# native-test-reports Specification

## Purpose

The native regression suites and the JUnit reports the Specify gate reads.

## Requirements

### Requirement: Native suites write JUnit reports

Each native suite (gestures, dictation, release, tools) SHALL record every check by name, exit nonzero when any check fails, and, when JUNIT_XML names a file, write a JUnit report with one testcase per check.

- Implementation: Tests/Support/JUnit.swift
- Implementation: Tests/GestureEngine/main.swift
- Implementation: Tests/GestureEngine/Stubs.swift
- Implementation: Tests/Dictation/main.swift
- Implementation: Tests/Release/test-app-group-check.sh
- Implementation: Tests/Tools/test-tools.sh
- Implementation: scripts/test-gestures.sh
- Implementation: scripts/test-dictation.sh
- Verify: test plain tap types i
- Verify: test mismatch refuses to delete
- Verify: test an IPA with no app bundles is refused
- Verify: test make-hosts.sh parses

#### Scenario: Report written

- **WHEN** scripts/test-gestures.sh runs with JUNIT_XML=reports/gestures.xml
- **THEN** reports/gestures.xml lists each check as a testcase and the script exits 0 only if none failed
