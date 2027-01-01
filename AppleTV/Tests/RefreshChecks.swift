import Foundation

@main enum RefreshChecks {
    static func main() {
        let t = 1_800_000_000.0
        let fresh = RefreshSchedule(lastSuccess: t, lastAttempt: t - 3, hasCatalog: true)
        precondition(fresh.automatic == t + 86400)
        precondition(fresh.manual == t + 7200)
        let retry = RefreshSchedule(lastSuccess: t, lastAttempt: t + 86400, hasCatalog: true)
        precondition(retry.automatic == t + 86400 + 7200)
        precondition(retry.needsRetry)
        let bundled = RefreshSchedule(lastSuccess: t, lastAttempt: t + 480, hasCatalog: true)
        precondition(!bundled.needsRetry && bundled.automatic == t + 86400)
        let empty = RefreshSchedule(lastSuccess: t, lastAttempt: t - 3, hasCatalog: false)
        precondition(empty.automatic == t + 7200)
        let firstRun = RefreshSchedule(lastSuccess: 0, lastAttempt: 0, hasCatalog: true)
        precondition(firstRun.automatic < t)
        let offline = RefreshSchedule(lastSuccess: 0, lastAttempt: t, hasCatalog: false)
        precondition(offline.automatic == t + 7200)
        print("First run, daily update, retry delay, manual refresh and missing data checks passed.")
    }
}
