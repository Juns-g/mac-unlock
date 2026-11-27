#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
[ "$#" -le 1 ] || { echo 'Usage: sh build.sh [output-directory]' >&2; exit 64; }
output=${1:-"$root/build"}
mkdir -p "$output"
output=$(CDPATH= cd -- "$output" && pwd)
app="$output/MacUnlock.app"
# Optional stable signing keeps TCC and Keychain ACLs across rebuilds; default stays ad-hoc.
identity=${MAC_UNLOCK_SIGN_IDENTITY:--}
bundle_id=${MAC_UNLOCK_BUNDLE_ID:-com.example.MacUnlock}
case "$bundle_id" in *[!A-Za-z0-9.-]*|''|.*|*.) echo 'MAC_UNLOCK_BUNDLE_ID must be a reverse-DNS identifier.' >&2; exit 64 ;; esac
mkdir -p "$app/Contents/MacOS"
cd "$root"
gen=$(mktemp -d "${TMPDIR:-/tmp}/mac-unlock-build.XXXXXX")
trap 'rm -rf -- "$gen"' EXIT HUP INT TERM
# The Keychain service is derived from the bundle identifier at compile time.
printf 'let identity = "%s"\nlet service = "%s.password"\n' "$bundle_id" "$bundle_id" > "$gen/Identity.swift"
swiftc -O src/Policy.swift src/Native.swift src/main.swift "$gen/Identity.swift" -o "$app/Contents/MacOS/mac-unlock"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$bundle_id</string>
<key>CFBundleName</key><string>MacUnlock</string>
<key>CFBundleExecutable</key><string>mac-unlock</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign "$identity" --identifier "$bundle_id" --timestamp=none "$app"
codesign --verify --deep --strict "$app"
