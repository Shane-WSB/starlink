import BackgroundTasks
import Foundation

actor SkyFeed {
    static let taskID = "com.shaneallen.StarlinkMonitor.orbits"
    static let shared = SkyFeed()
    private var catalog: OrbitCatalog?
    private var loaded = false
    private var bundledDownload: TimeInterval = 0
    private let observer = Observer(Bundle.main.object(forInfoDictionaryKey: "SkyObserver") as? String ?? "")
    private let cache = URL.cachesDirectory.appendingPathComponent("orbits.csv")
    private let lastRequest = "orbitDownloadTime"
    private let attemptKey = "orbitAttemptTime"
    private var downloading = false
    private var scheduled: TimeInterval?
    private var automaticEnabled: Bool {
        observer != nil && !UserDefaults.standard.bool(forKey: "DisableDailyOrbits")
    }

    private func schedule(at now: Date) -> RefreshSchedule {
        RefreshSchedule(
            lastSuccess: max(bundledDownload, UserDefaults.standard.double(forKey: lastRequest)),
            lastAttempt: UserDefaults.standard.double(forKey: attemptKey),
            hasCatalog: catalog?.usable(at: now) == true)
    }

    private func requestBackgroundRefresh(_ due: TimeInterval) {
        guard automaticEnabled, scheduled != due else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.taskID)
        request.earliestBeginDate = Date(timeIntervalSince1970: due)
        do {
            try BGTaskScheduler.shared.submit(request)
            scheduled = due
        } catch {
            // Foreground checks still run when background refresh is disabled.
            scheduled = nil
        }
    }

    func refreshIfDue() async {
        guard automaticEnabled, !downloading, !Task.isCancelled else { return }
        loadCatalog()
        let now = Date()
        let due = schedule(at: now).automatic
        if now.timeIntervalSince1970 >= due {
            try? await download()
        } else {
            requestBackgroundRefresh(due)
        }
    }

    struct Reading {
        let passes: [Pass]
        let status: String?
        let epoch: Date?
        let canRefresh: Bool
        var activity: String? = nil
        var problem: Bool = false
    }

    private func loadCatalog() {
        if !loaded {
            loaded = true
            for url in [
                cache, Bundle.main.url(forResource: "starlink", withExtension: "csv", subdirectory: "SkyData"),
            ].compactMap({ $0 }) {
                if let data = try? Data(contentsOf: url), let candidate = OrbitCatalog(data),
                    candidate.epoch > (catalog?.epoch ?? .distantPast), candidate.usable(at: Date())
                {
                    catalog = candidate
                    // Use the original fetch time, never the installation time.
                    if automaticEnabled, url != cache,
                        let stamp = Bundle.main.url(
                            forResource: "starlink", withExtension: "downloaded", subdirectory: "SkyData"),
                        let text = try? String(contentsOf: stamp, encoding: .utf8),
                        let timestamp = TimeInterval(text.trimmingCharacters(in: .whitespacesAndNewlines)),
                        timestamp <= Date().timeIntervalSince1970,
                        abs(timestamp - candidate.epoch.timeIntervalSince1970) < 86400
                    {
                        bundledDownload = timestamp
                    }
                }
            }
        }
    }

    func read() -> Reading {
        loadCatalog()
        let now = Date()
        let timing = schedule(at: now)
        let available = !downloading && now.timeIntervalSince1970 >= timing.manual
        guard let observer else {
            return Reading(
                passes: [], status: "Set an approximate location in the installer.", epoch: nil, canRefresh: false)
        }
        let retry = timing.needsRetry
        let activity: String?
        if downloading {
            activity = "Updating…"
        } else if !automaticEnabled {
            activity = nil
        } else if retry {
            activity = "Will retry"
        } else if scheduled != nil {
            activity = "Daily refresh"
        } else {
            activity = "Daily when open"
        }
        guard let catalog, catalog.usable(at: now) else {
            return Reading(
                passes: [], status: downloading ? "Downloading orbit data…" : "Waiting for fresh orbit data.",
                epoch: nil,
                canRefresh: available, activity: activity, problem: retry && !downloading)
        }
        return Reading(
            passes: catalog.passes(over: observer, at: now), status: nil, epoch: catalog.epoch,
            canRefresh: available, activity: activity, problem: retry && !downloading)
    }

    private final class NoRedirect: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
        ) { completionHandler(nil) }
    }
    // Manual and automatic requests share one in-flight guard and a fixed global URL.
    func download() async throws {
        loadCatalog()
        let now = Date()
        guard observer != nil, !downloading, now.timeIntervalSince1970 >= schedule(at: now).manual
        else { throw DishError.unavailable }
        try Task.checkCancellation()
        downloading = true
        UserDefaults.standard.set(now.timeIntervalSince1970, forKey: attemptKey)
        // Queue a retry before the transfer in case tvOS suspends this task.
        requestBackgroundRefresh(schedule(at: now).automatic)
        defer {
            downloading = false
            requestBackgroundRefresh(schedule(at: Date()).automatic)
        }
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 25
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let url = URL(string: "https://celestrak.org/NORAD/elements/gp.php?GROUP=starlink&FORMAT=csv")!
        let (file, response) = try await session.download(from: url)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
            let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 8_000_000
        else { throw DishError.unavailable }
        let data = try Data(contentsOf: file)
        guard let next = OrbitCatalog(data), next.usable(at: Date()),
            next.epoch >= (catalog?.epoch ?? .distantPast)
        else { throw DishError.invalid }
        try data.write(to: cache, options: .atomic)
        catalog = next
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastRequest)
    }
}
