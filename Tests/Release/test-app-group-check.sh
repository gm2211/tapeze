#!/usr/bin/env bash
# Tests scripts/app-group-check.sh against IPAs built here: bundles ad-hoc
# signed with and without the app group entitlement. Needs macOS (codesign,
# ditto). Writes a JUnit report to $JUNIT_XML when it is set.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
# shellcheck source=scripts/app-group-check.sh
source "$ROOT_DIR/scripts/app-group-check.sh"

GROUP="group.com.gm2211.tapeze"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
passed=0
failed=0
cases=""

record() { # name, failure message (empty on success)
	local name="$1" failure="$2"
	if [[ -z "$failure" ]]; then
		passed=$((passed + 1))
		echo "  ok   $name"
		cases+="    <testcase classname=\"Release\" name=\"$name\"/>"$'\n'
	else
		failed=$((failed + 1))
		echo "  FAIL $name: $failure"
		cases+="    <testcase classname=\"Release\" name=\"$name\"><failure message=\"$failure\"/></testcase>"$'\n'
	fi
}

# bundle <dir> <entitlements plist or empty>: a tiny signed bundle.
bundle() {
	local dir="$1" entitlements="$2"
	mkdir -p "$dir"
	cp /usr/bin/true "$dir/exe"
	cat >"$dir/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>exe</string>
<key>CFBundleIdentifier</key><string>com.example.$(basename "$dir" | tr -c 'A-Za-z0-9\n' '-')</string>
</dict></plist>
PLIST
	if [[ -n "$entitlements" ]]; then
		/usr/bin/codesign -f -s - --entitlements "$entitlements" "$dir" 2>/dev/null
	else
		/usr/bin/codesign -f -s - "$dir" 2>/dev/null
	fi
}

cat >"$WORK/group.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>com.apple.security.application-groups</key><array><string>$GROUP</string></array>
</dict></plist>
PLIST

# ipa <name> <app entitlements> <keyboard entitlements>
ipa() {
	local root="$WORK/$1"
	bundle "$root/Payload/tapeze.app/PlugIns/tapezeKeyboard.appex" "$3"
	bundle "$root/Payload/tapeze.app" "$2"
	(cd "$root" && /usr/bin/ditto -c -k --keepParent Payload "$WORK/$1.ipa")
	echo "$WORK/$1.ipa"
}

check() { # name, ipa, expected status (0 accept, 1 refuse)
	local status=0
	verify_app_group_entitlements "$2" "$GROUP" 2>/dev/null || status=$?
	if [[ "$status" == "$3" ]]; then record "$1" ""; else record "$1" "returned $status, expected $3"; fi
}

check "an IPA whose app and keyboard carry the app group ships" "$(ipa signed "$WORK/group.plist" "$WORK/group.plist")" 0
check "an IPA whose keyboard lacks the app group is refused" "$(ipa nokeyboard "$WORK/group.plist" "")" 1
check "an IPA whose app lacks the app group is refused" "$(ipa noapp "" "$WORK/group.plist")" 1
check "an unsigned-entitlement IPA (build 47) is refused" "$(ipa neither "" "")" 1
mkdir -p "$WORK/empty/Payload"
(cd "$WORK/empty" && /usr/bin/ditto -c -k --keepParent Payload "$WORK/empty.ipa")
check "an IPA with no app bundles is refused" "$WORK/empty.ipa" 1

echo
echo "$passed passed, $failed failed"
if [[ -n "${JUNIT_XML:-}" ]]; then
	mkdir -p "$(dirname "$JUNIT_XML")"
	{
		echo '<?xml version="1.0" encoding="UTF-8"?>'
		echo '<testsuites>'
		echo "  <testsuite name=\"Release\" tests=\"$((passed + failed))\" failures=\"$failed\">"
		printf '%s' "$cases"
		echo '  </testsuite>'
		echo '</testsuites>'
	} >"$JUNIT_XML"
fi
[[ "$failed" == "0" ]]
