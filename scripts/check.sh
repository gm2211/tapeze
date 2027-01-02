#!/usr/bin/env bash
# The whole check a merge waits for: Argos runs it on every pull request (argos/validate) and agents
# run it before they push. Needs a Mac with Xcode, and uv for the pinned linters. Runs the linters,
# every test suite and a build of the app with its keyboard, then the formal gate where the
# repository has one.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
reports="$PWD/reports"
mkdir -p "$reports" build

# Every step runs even when one fails, so one run shows everything there is to fix.
failed=()
step() { # name command...
	local name="$1" began=$SECONDS
	shift
	echo "== $name"
	"$@" || failed+=("$name")
	echo "[$name: $((SECONDS - began)) s]"
}

lint_shell() {
	git ls-files -z '*.sh' ':!formal' | xargs -0 uvx --quiet --from shellcheck-py==0.11.0.1 shellcheck
}
# The target platform is the simulator, so nothing is signed. Never archive this way: an unsigned
# archive loses the keyboard's app group (AGENTS.md, "Shipping to TestFlight").
build_app() {
	"$DEVELOPER_DIR/usr/bin/xcodebuild" -quiet -project Tapeze.xcodeproj -scheme tapeze \
		-destination 'generic/platform=iOS Simulator' -derivedDataPath build/check \
		build CODE_SIGNING_ALLOWED=NO
}

step "shell lint" lint_shell
step "gesture tests" env JUNIT_XML="$reports/gestures.xml" bash scripts/test-gestures.sh
step "dictation tests" env JUNIT_XML="$reports/dictation.xml" bash scripts/test-dictation.sh
if [ -f Tests/Release/test-app-group-check.sh ]; then
	step "release tests" env JUNIT_XML="$reports/release.xml" bash Tests/Release/test-app-group-check.sh
fi
if [ -f Tests/Tools/test-tools.sh ]; then
	step "tool tests" env JUNIT_XML="$reports/tools.xml" bash Tests/Tools/test-tools.sh
fi
step "app build" build_app
if [ -x formal/specify ]; then
	bash formal/install-tools.sh
	git fetch --quiet origin main
	step "formal gate" ./formal/specify gate --base "${SPECIFY_BASE:-origin/main}" --no-cache
fi

if [ "${#failed[@]}" -gt 0 ]; then
	printf 'check.sh: failed: %s\n' "${failed[@]}" >&2
	exit 1
fi
echo "check.sh: everything passed"
