import Foundation

/// A rough memory figure for the Performance step of setup, so the tab-sleep choice has a visible cost.
///
/// Built from measurements in PERFORMANCE.md (Release, M1): an awake tab costs about 20 MB of WebKit memory,
/// a sleeping one about 0.2 MB (its snapshot), and the app itself about 30 MB. How many tabs stay awake
/// depends on how soon idle tabs sleep; the counts below assume tabs used at a steady pace.
public enum MemoryEstimate {
    static let appMB = 30.0
    static let awakeTabMB = 20.0
    static let sleepingTabMB = 0.2

    /// How many of `openTabs` are typically awake with this sleep setting.
    public static func awakeTabs(openTabs: Int, sleep: TabSleepTimeout) -> Int {
        let awake = switch sleep {
        case .never: openTabs
        case .twoHours: 10
        case .oneHour: 8
        case .thirtyMinutes: 6
        case .fifteenMinutes: 4
        case .fiveMinutes: 3
        }
        return min(openTabs, awake)
    }

    /// Estimated megabytes for Wisp with `openTabs` tabs, rounded to 10 MB.
    public static func megabytes(openTabs: Int, sleep: TabSleepTimeout) -> Int {
        let awake = awakeTabs(openTabs: openTabs, sleep: sleep)
        let total = appMB + Double(awake) * awakeTabMB + Double(openTabs - awake) * sleepingTabMB
        return Int((total / 10).rounded()) * 10
    }
}
