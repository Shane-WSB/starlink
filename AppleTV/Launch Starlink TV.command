#!/bin/zsh
set -eu
cd "$(dirname "$0")"
device=$(xcrun simctl list devices available -j | /usr/bin/python3 -c '
import json,sys
devices = [d for k,ds in json.load(sys.stdin)["devices"].items() if "tvOS" in k for d in ds if d["isAvailable"]]
devices.sort(key=lambda d: ("1080p" not in d["name"], d["state"] != "Booted"))
if devices: print(devices[0]["udid"])
')
if [[ -z "$device" ]]; then
  echo 'No tvOS simulator is installed. Install a tvOS runtime in Xcode and try again.'
  exit 1
fi
build="$HOME/Library/Developer/Xcode/DerivedData/StarlinkTV-Preview"
xcrun simctl bootstatus "$device" -b
dev=$(xcode-select -p)
if [[ -d "$dev/../Applications/DeviceHub.app" ]]; then
  open "$dev/../Applications/DeviceHub.app"
elif [[ -d "$dev/Applications/Simulator.app" ]]; then
  open "$dev/Applications/Simulator.app" --args -CurrentDeviceUDID "$device"
fi
xcodebuild -quiet -project StarlinkTV.xcodeproj -scheme StarlinkTV \
  -destination "platform=tvOS Simulator,id=$device" -derivedDataPath "$build" build
xcrun simctl install "$device" "$build/Build/Products/Debug-appletvsimulator/StarlinkTV.app"
xcrun simctl launch --terminate-running-process "$device" com.shaneallen.StarlinkMonitor
