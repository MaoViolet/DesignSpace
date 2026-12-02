#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
bin="$(swift build -c release --show-bin-path)"
apps="$HOME/Applications"
mkdir -p "$apps"
dest="$apps/DesignSpec.app"
id="local.designspec.DesignSpec"
if [[ -e "$dest" ]]; then
    previous_id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$dest/Contents/Info.plist")"
    [[ "$previous_id" == "$id" && ! -L "$dest" ]] || { echo "安装位置已有其他应用：$dest" >&2; exit 1; }
fi
stage="$(mktemp -d "$apps/.designspec-install.XXXXXX")"
trap 'rmdir "$stage" 2>/dev/null || true' EXIT
app="$stage/DesignSpec.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/DesignSpec" "$bin/designspec-mcp" "$app/Contents/MacOS/"
ditto "$bin/DesignSpec_DesignLibrary.bundle/Seed" "$app/Contents/Resources/Seed"
ditto BrowserExtension "$app/Contents/Resources/BrowserExtension"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>$id</string>
<key>CFBundleName</key><string>DesignSpec</string>
<key>CFBundleExecutable</key><string>DesignSpec</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.2.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app/Contents/MacOS/designspec-mcp"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
if [[ -d "$dest" ]]; then mv "$dest" "$stage/previous.app"; fi
if ! mv "$app" "$dest"; then
    if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$dest"; fi
    exit 1
fi
if [[ -d "$stage/previous.app" ]]; then rm -rf "$stage/previous.app"; fi
echo "$dest"
