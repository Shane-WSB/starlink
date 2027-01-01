# Starlink Monitor for Apple TV

This is a read-only tvOS client for the local dish. Sky View also uses public orbit data. It runs independently of the NAS, Grafana and Home Assistant. No account or access token is embedded. It uses no third-party software libraries.

## Use the remote

Move left or right between tabs. On Traffic, press Down to choose the time range, then press the center button. On Outages, press Down to page through older or newer events. Press Up to return to the tabs.

The overview shows measured traffic, not a speed test. The app requests status every 3 seconds and history every 10 seconds while active. Data comes from the local gRPC-Web endpoint on 192.168.100.1 port 9201, using plain HTTP. Allow Local Network access if tvOS asks. The Apple TV must have a route to the dish. Failed reads show as unavailable and retry automatically.

Traffic displays up to 900 seconds of samples. The Outages tab uses the events retained by the dish, including startup, with local timestamps and durations. It excludes packet-loss warnings and incomplete events. The NAS keeps a separate history that may contain older events, especially after a dish reboot.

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
