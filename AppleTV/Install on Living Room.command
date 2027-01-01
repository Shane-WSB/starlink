#!/bin/zsh
# Build a development-signed release and install only on the paired Living Room TV.
set -euo pipefail
cd "$(dirname "$0")"
device=$(xcrun xcdevice list --timeout 5 | /usr/bin/python3 -c '
import json, sys
tv = [d for d in json.load(sys.stdin) if d.get("name") == "Living Room"
      and d.get("platform") == "com.apple.platform.appletvos" and not d.get("simulator")
      and d.get("modelCode") == "AppleTV14,1" and d.get("available")]
if len(tv)!=1:
    sys.exit("Expected one paired, available Living Room Apple TV 4K (3rd generation).")
print(tv[0]["identifier"])
')
team=${DEVELOPMENT_TEAM:-7P5UYWY4SK}
build="$HOME/Library/Developer/Xcode/DerivedData/StarlinkTV-LivingRoom"
app="$build/Build/Products/Release-appletvos/StarlinkTV.app"
bundle=com.shaneallen.StarlinkMonitor
observer="$HOME/Library/Application Support/StarlinkTV/observer"
site=""
if [[ -f "$observer" ]]; then site=$(<"$observer"); fi
xcodebuild -quiet SKY_OBSERVER="$site" -project StarlinkTV.xcodeproj -scheme StarlinkTV -configuration Release \
  -destination "platform=tvOS,id=$device" -derivedDataPath "$build" \
  -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
  DEVELOPMENT_TEAM="$team" CODE_SIGN_STYLE=Automatic build
codesign --verify --strict "$app"
xcrun devicectl device install app --timeout 90 --device "$device" "$app"
xcrun devicectl device info apps --device "$device" --bundle-id "$bundle"
xcrun devicectl device process launch --device "$device" "$bundle"
