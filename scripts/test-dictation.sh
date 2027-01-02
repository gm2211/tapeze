#!/usr/bin/env bash
# Compiles the dictation text logic with a small test driver and runs it.
# Needs a Mac with Xcode command line tools (or any Swift toolchain).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$ROOT_DIR/build/dictation-tests"
mkdir -p "$OUT_DIR"

SWIFTC="swiftc"
if command -v xcrun >/dev/null 2>&1; then SWIFTC="xcrun swiftc"; fi

$SWIFTC -O \
	-o "$OUT_DIR/dictation-tests" \
	"$ROOT_DIR/tapezeKeyboard/DictationText.swift" \
	"$ROOT_DIR/Tests/Support/JUnit.swift" \
	"$ROOT_DIR/Tests/Dictation/main.swift"

"$OUT_DIR/dictation-tests"
