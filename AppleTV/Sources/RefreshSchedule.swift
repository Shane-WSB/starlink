import Foundation

struct RefreshSchedule {
    let lastSuccess: TimeInterval
    let lastAttempt: TimeInterval
    let hasCatalog: Bool

    // Preserve the two-hour request limit across launches and failed downloads.
    var manual: TimeInterval { max(lastAttempt, lastSuccess) + 2 * 3600 }
    var needsRetry: Bool {
        lastAttempt > lastSuccess && (!hasCatalog || lastAttempt >= lastSuccess + 24 * 3600)
    }
    var automatic: TimeInterval {
        max(manual, hasCatalog ? lastSuccess + 24 * 3600 : 0)
    }
}
