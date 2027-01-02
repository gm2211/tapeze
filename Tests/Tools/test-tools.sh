#!/usr/bin/env bash
# Smoke tests for the developer tools: each one loads and parses without a
# simulator, captures or network. Writes a JUnit report to $JUNIT_XML when set.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
passed=0
failed=0
cases=""

check() { # name, command...
	local name="$1"
	shift
	if "$@" >/dev/null 2>&1; then
		passed=$((passed + 1))
		echo "  ok   $name"
		cases+="    <testcase classname=\"Tools\" name=\"$name\"/>"$'\n'
	else
		failed=$((failed + 1))
		echo "  FAIL $name"
		cases+="    <testcase classname=\"Tools\" name=\"$name\"><failure message=\"command failed\"/></testcase>"$'\n'
	fi
}

check "rail.py prints its usage without a simulator" python3 -I Tests/RailRepro/rail.py -h
check "store-shots make.js parses" node --check scripts/store-shots/make.js
check "compose-store-screenshots.sh parses" bash -n scripts/compose-store-screenshots.sh
check "export-readme-demo.sh parses" bash -n scripts/export-readme-demo.sh
check "make-hosts.sh parses" bash -n Tests/RailRepro/make-hosts.sh
check "install-tools.sh parses" bash -n formal/install-tools.sh

echo
echo "$passed passed, $failed failed"
if [[ -n "${JUNIT_XML:-}" ]]; then
	mkdir -p "$(dirname "$JUNIT_XML")"
	{
		echo '<?xml version="1.0" encoding="UTF-8"?>'
		echo '<testsuites>'
		echo "  <testsuite name=\"Tools\" tests=\"$((passed + failed))\" failures=\"$failed\">"
		printf '%s' "$cases"
		echo '  </testsuite>'
		echo '</testsuites>'
	} >"$JUNIT_XML"
fi
[[ "$failed" == "0" ]]
