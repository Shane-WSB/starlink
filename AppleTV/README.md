# Starlink Monitor for Apple TV

This is a read-only tvOS client for the local dish. Sky View also uses public orbit data. It runs independently of the NAS, Grafana and Home Assistant. No account or access token is embedded. It uses no third-party software libraries.

## Use the remote

Move Left or Right between the six tabs along the bottom. Press Up to reach the current screen’s controls, including the time range on Traffic, paging on Outages and Refresh orbits on Sky View. Press Select to activate a control. Press Down to return to the tabs.

On Overview, the green Dish Connection indicator shows a healthy link with uptime below it. An outage shows an amber warning with the cause when available. Overview shows up to four recent outages and measured traffic without running a speed test. The app requests status every 3 seconds and history every 10 seconds while active. Data comes from the local gRPC-Web endpoint on 192.168.100.1 port 9201, using plain HTTP. Allow Local Network access if tvOS asks. The Apple TV must have a route to the dish. Failed reads show as unavailable and retry automatically.

Traffic displays up to 900 seconds of samples. The Outages tab uses the events retained by the dish, including startup, with local timestamps and durations. It excludes packet-loss warnings and incomplete events. The NAS keeps a separate history that may contain older events, especially after a dish reboot.

## Dish health

Hardware and firmware come from the local status message. GPS satellites are used for positioning. The dish does not provide a connected Starlink satellite count. Sky View estimates are excluded from this field. Average power uses up to 900 recent one-second samples of power_consumption_w, skips invalid or missing samples, and shows a shorter window just after startup. An unavailable reading does not count as zero.

## Settings

Move Right from Sky View to the Settings tab. Settings opens as soon as the gear has focus. Press Up or Select to enter the controls. Press Back in any editor to return to its row in Settings. Press Back again to return focus to the tab bar. Move Left to go back to Sky View. Changes save locally on this Apple TV. The version and build appear at the bottom left of the main Settings screen.

- **Startup tab** opens the selected screen on a fresh launch. Switching apps and coming back keeps your current screen.
- **Default chart range** applies to Overview and Traffic. The Traffic tab also has temporary time range controls for the current session.
- **Clock format** follows the Apple TV by default. Choose 12-hour or 24-hour for the clock and local timestamps. This leaves the time zone unchanged.

## Dashboard

Open **Settings > Dashboard > Edit metrics**. Select one of the four positions, then choose a reading. Choosing a reading already on Overview swaps the two positions. The live preview updates immediately. **Reset dashboard** restores Download, Upload, Latency and Packet loss. Additional choices include signal quality, obstructed sky, average power and GPS satellite count. Picture in Picture keeps the original four readings.

## Outage alerts

Open **Settings > Outage alerts > Edit alerts**. Choose Off, Immediately or a delay of 5, 15, 30 or 60 seconds. The default is 5 seconds. The timer starts at the first observed outage and checks the threshold on each status reading, about every 3 seconds. Very short interruptions can appear in the history without triggering a live alert. Startup events and missing readings reset the timer.

While Starlink is open, a banner shows the reported cause. The floating window uses an orange border during an alert. By default, a brief recovery banner and green border follow a confirmed return to service. Choose **Hide** to suppress recovery notices. **Test alert** previews these banners using simulated readings without affecting service or history. The preview also works with alerts off.

Alerts use the existing local feed. There is no push service, audio interruption or background monitoring after Starlink and its floating window close.

## Picture in Picture

Move Right from Settings to **Picture in Picture** at the end of the bottom bar. Press Select to start the floating window. Moving focus onto the button leaves Settings open. Once the floating window appears, open YouTube or another app. To close it, use the system Picture in Picture controls via the TV button, or select **Stop PiP** on the same bar.

In Settings, select **Customize** beside Picture in Picture to open the live preview. Choose Vertical (default), Slim, Grid or Wide. Wide uses the same broad video frame as Grid and stacks the readings in four rows. This leaves more horizontal space for the tvOS controls. tvOS determines menu labels and scrolling. Select Small, Standard or Large text and choose colored or white labels. Choose Gray glass (default), Blue glass or Solid black. Both glass styles use the full effect with an opaque background. Press Down from Appearance to reach Text size. Press Back from any row to return to Customize in Settings. If the floating window is running, allow a few seconds for the next video segment.

The settings controls use native Liquid Glass on supported hardware. The floating video uses a rendered glass-style background. The app has no access to other apps’ pictures and cannot show them through the video. tvOS controls the floating window’s final size. To change corners while watching a video, press the TV button. Choose Move repeatedly until the window reaches the desired corner. Press Back to confirm. [Apple’s Picture in Picture controls](https://support.apple.com/guide/tv/control-video-playback-atvb7944597f/tvos) handle positioning.

The silent window shows only download and upload traffic in Mbps, latency in milliseconds and packet loss as a percentage. These are measured throughput values. A dash indicates unavailable data. The app continues polling local dish status every three seconds while the window is running. History and sky requests pause when the full app goes into the background.

The Apple TV renders the cells into short, silent H.264 clips and queues them in AVQueuePlayer. Live values can trail the main display by a few seconds. The clips are temporary local files, with at most three completed clips retained by the running queue between updates. A normal stop removes the session directory. No video is uploaded. The audio background mode enables tvOS Picture in Picture. No microphone, recording of other apps or audio track is used.

Test playback on a physical Apple TV. The simulator can exercise navigation and show the unsupported-device alert.

## Controls

On tvOS 26 and later, grouped controls use SwiftUI’s native glass button style and focus effects. tvOS controls appearance and accessibility adaptations. The data panels retain dark backgrounds for legibility. Older tvOS versions use bordered buttons.

## Sky View

The map is read directly from the dish every 15 seconds while the tab is visible. On a north-up map, the center is overhead and the outer edge is the dish’s minimum measured elevation. Cyan shows good reception, amber shows a weaker signal and red shows blockage. Gray cells have no measurement. The green ring is the physical dish direction. With a dish-relative map the app omits the compass and overlay.

The white dots estimate positions of Starlink satellites at least 25° above the horizon. Purple marks the highest one. The table lists the four highest, with clockwise azimuth from north and elevation from the horizon. No marker identifies the serving satellite. The estimates recalculate every two seconds using short-term Kepler propagation and secular J2 corrections. The displayed catalog date is the median orbital epoch, so individual records can differ. Records and catalogs expire after 72 hours. Maneuvers and approximate observer coordinates can affect accuracy.

The local installer reads a single line of decimal latitude,longitude from `~/Library/Application Support/StarlinkTV/observer`. Use approximate coordinates rounded to a tenth of a degree. The build embeds that line in its Info.plist. Keep the signed app private. The observer file is outside the source tree. For Xcode builds, set the SKY_OBSERVER build setting locally. The map and dish measurements work without a location.

### Automatic orbit updates

On a configured Apple TV, the app downloads the [worldwide CelesTrak Starlink catalog](https://celestrak.org/NORAD/elements/gp.php?GROUP=starlink&FORMAT=csv) when due and requests a background refresh 24 hours after each successful download. The included catalog counts as the first download if its original download timestamp is present. tvOS controls background timing. An overdue update runs on activation or while the app is open on any tab. **Daily refresh** indicates the system accepted the schedule. **Daily when open** indicates that the app is relying on foreground checks. The date in Sky View is the orbit data epoch, which can precede the download time.

CelesTrak sees your public IP address and standard request headers. The fixed HTTPS request sends no location or dish readings. Downloads are cached locally. The app keeps valid data if a download fails and waits at least two hours between attempts. You can also choose **Refresh orbits** and confirm **Download once** after that interval. A successful manual download restarts the 24-hour timer.

For offline estimates, optionally include a current catalog at `SkyData/starlink.csv` before building. Save the original download time in Unix seconds as `SkyData/starlink.downloaded` alongside it. Replace both files together. To disable public requests on startup for a local build, use the launch arguments `-DisableDailyOrbits YES`. Without a configured observer, no automatic updates run.

## Build

Open StarlinkTV.xcodeproj in Xcode. Use the StarlinkTV scheme and a tvOS 17 or newer destination. Choose your signing team for a physical device. The included project builds without XcodeGen. If you change project.yml, run `xcodegen generate` from this directory.

For a local simulator build, double-click Launch Starlink TV.command on a Mac with Xcode and a tvOS runtime. Select the booted Apple TV in Device Hub if the preview is not automatically visible.

## Checks

Run the remote navigation test in the StarlinkTV scheme. For the standalone checks from this directory, run the following commands. The decoder and orbital checks work offline. The live test requires the dish.

```sh
work=$(mktemp -d)
swiftc Sources/Preferences.swift Tests/PreferenceChecks.swift -o "$work/preferences" && "$work/preferences"
swiftc Sources/Dish.swift Tests/Decoder.swift -o "$work/checks" && "$work/checks"
swiftc Sources/Orbits.swift Tests/OrbitChecks.swift -o "$work/orbits" && "$work/orbits"
swiftc Sources/RefreshSchedule.swift Tests/RefreshChecks.swift -o "$work/schedule" && "$work/schedule"
swiftc Sources/Dish.swift Tests/Live.swift -o "$work/live" && "$work/live"
```

Tools/Artwork.swift regenerates the included procedural horizon and app icon layers locally on macOS.

## Living Room Apple TV

The included Install on Living Room.command selects one paired, available third-generation Apple TV 4K named Living Room. Run with an unlocked Mac on the same network. It uses the personal development team set in the script, registers the device with Apple if needed, builds and verifies the signed app, then installs and launches it. It does not submit a build to TestFlight or the App Store. Allow local network access on the TV if requested. Development profiles expire. Run the installer again to refresh the profile.

## Logo

The header and tvOS artwork use the [white Starlink wordmark](https://www.starlink.com/assets/images/logo/logo_white.png) bundled in the asset catalog. The app loads it locally. This independent monitor is unaffiliated with Starlink.
