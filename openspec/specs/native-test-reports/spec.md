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
- Formal: none (test harness plumbing; the reports it writes are what the gate reads)
- Verify: test plain tap types i
- Verify: test mismatch refuses to delete
- Verify: test an IPA with no app bundles is refused
- Verify: test make-hosts.sh parses

#### Scenario: Report written

- **WHEN** scripts/test-gestures.sh runs with JUNIT_XML=reports/gestures.xml
- **THEN** reports/gestures.xml lists each check as a testcase and the script exits 0 only if none failed

### Requirement: Verification tools are pinned

The tools the gate needs (AEL, Quint) SHALL be installed by formal/install-tools.sh at pinned versions whose checksums are verified before use, into .specify/tools, and OpenSpec SHALL read its project settings from openspec/config.yaml.

- Implementation: formal/install-tools.sh
- Implementation: openspec/config.yaml
- Formal: none (managed by Specify, which records the script's digest in formal/specify.install.json and checks it with doctor)
- Verify: test install-tools.sh parses

#### Scenario: Checksum mismatch

- **WHEN** a downloaded tool archive does not match its pinned checksum
- **THEN** install-tools.sh stops without installing it
