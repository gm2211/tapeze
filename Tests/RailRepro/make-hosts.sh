#!/usr/bin/env bash
# Makes copies of ProbeHost.app that iOS treats as built with an older SDK,
# or as full screen only. Usage: make-hosts.sh <ProbeHost.app> <out dir> <udid>
set -euo pipefail
app="$1"; out="$2"; udid="$3"; mkdir -p "$out"
variant() { # name sdk fullscreen
  local dir="$out/$1.app"; rm -rf "$dir"; cp -Rf "$app" "$dir"
  plutil -replace CFBundleIdentifier -string "com.gm2211.probehost.$1" "$dir/Info.plist"
  plutil -replace CFBundleDisplayName -string "$1" "$dir/Info.plist"
  if [ -n "$2" ]; then
    xcrun vtool -set-build-version iossim 17.0 "$2" -replace -output "$dir/ProbeHost.new" "$dir/ProbeHost"
    mv -f "$dir/ProbeHost.new" "$dir/ProbeHost"; chmod +x "$dir/ProbeHost"
    plutil -replace DTSDKName -string "iphonesimulator$2" "$dir/Info.plist"
    plutil -replace DTPlatformVersion -string "$2" "$dir/Info.plist"
  fi
  [ "$3" = 1 ] && plutil -replace UIRequiresFullScreen -bool true "$dir/Info.plist"
  codesign -f -s - "$dir" 2>/dev/null
  xcrun simctl install "$udid" "$dir" && echo "installed $1"
}
variant current "" 0
variant full "" 1
variant sdk26 26.0 0
variant sdk18 18.0 0
variant sdk26full 26.0 1
