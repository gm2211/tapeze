# developer-tools Specification

## Purpose

Tools that are not shipped: the rail repro harness and the App Store and README media scripts.

## Requirements

### Requirement: Developer tools stay offline

The rail repro harness and the App Store screenshot and README demo tooling SHALL work only on local files, the simulator and local captures, and SHALL NOT import network client libraries. Each tool SHALL load and parse without a simulator, captures or network. Besides the AEL forbid, Ruff banned-api (pyproject.toml) and ESLint no-restricted-syntax (eslint.config.mjs) report a network import on the line, with fixtures in lint/fixtures.

- Implementation: Tests/RailRepro/rail.py
- Implementation: Tests/RailRepro/make-hosts.sh
- Implementation: Tests/RailRepro/Sources/Driver.swift
- Implementation: Tests/RailRepro/Sources/Synth.h
- Implementation: Tests/RailRepro/Sources/Synth.m
- Implementation: Tests/RailRepro/Host/HostApp.swift
- Implementation: Tests/RailRepro/LegacyHost/main.swift
- Implementation: tapezeKeyboard/TouchProbe.swift
- Implementation: scripts/store-shots/make.js
- Implementation: scripts/compose-store-screenshots.sh
- Implementation: scripts/export-readme-demo.sh
- Implementation: scripts/demo/readme-harness.patch
- Implementation: scripts/demo/store-shot-harness.patch
- Implementation: scripts/demo/store-shot-harness-v3.patch
- Implementation: eslint.config.mjs
- Test-source: Tests/Tools/test-tools.sh
- Formal: ael .ael
- Verify: test rail.py prints its usage without a simulator
- Verify: test store-shots make.js parses
- Verify: test compose-store-screenshots.sh parses
- Verify: test export-readme-demo.sh parses
- Verify: test make-hosts.sh parses

#### Scenario: Network import

- **WHEN** Tests/RailRepro/rail.py imports urllib.request
- **THEN** the AEL check reports arch/forbidden-dep from rail_repro to network
