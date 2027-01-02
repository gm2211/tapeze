#!/usr/bin/env bash
# Checks that every app and app extension bundle in an IPA is signed with the
# app group entitlement. Sourced by scripts/upload-testflight.sh and tested by
# Tests/Release/test-app-group-check.sh.
#
# The app and the keyboard share settings (color, edge softness, trail, layout)
# through an app group. If the archive was built unsigned (for example with
# CODE_SIGNING_ALLOWED=NO) the export still succeeds and the provisioning
# profiles still list the group, but the signed binaries lack the entitlement,
# so each side silently gets a private store. Build 47 shipped that way: the
# keyboard never saw the chosen color and the app kept its Full Access warning.

# verify_app_group_entitlements <ipa> <app group>
# Returns 0 when every bundle carries the group, 1 otherwise.
verify_app_group_entitlements() {
	local ipa="$1" group="$2" tmp bundle entitlements missing=0 found=0
	tmp="$(mktemp -d)"
	/usr/bin/ditto -x -k "$ipa" "$tmp"
	while IFS= read -r bundle; do
		found=1
		entitlements="$(/usr/bin/codesign -d --entitlements - --xml "$bundle" 2>/dev/null || true)"
		if [[ "$entitlements" != *"$group"* ]]; then
			echo "Signed bundle is missing the $group app group entitlement: ${bundle#"$tmp"/}" >&2
			missing=1
		fi
	done < <(/usr/bin/find "$tmp/Payload" \( -name '*.app' -o -name '*.appex' \) -type d 2>/dev/null)
	rm -rf "$tmp"
	if [[ "$found" == "0" ]]; then
		echo "No app bundles found in $ipa" >&2
		return 1
	fi
	[[ "$missing" == "0" ]]
}
