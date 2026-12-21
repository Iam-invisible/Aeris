import Foundation

/// Saved layout choices. Existing profiles keep their preferred Space, page and wallpaper.
public struct WindowPolish: Codable, Equatable, Sendable {
    /// Sections of the full sidebar. The navigation row stays beside the window controls.
    public enum Section: String, Codable, Sendable, CaseIterable {
        case address = "Address", extensions = "Extensions", favorites = "Favorites", tabs = "Tabs"
        case player = "Mini player", study = "Study timer", countdown = "Due dates", memory = "Memory", controls = "Controls"
    }
    /// Individual tools can move independently within the controls row.
    public enum Control: String, Codable, Sendable, CaseIterable {
        case spaces = "Spaces", audio = "Sound", downloads = "Downloads", vpn = "VPN", tools = "Tools"
    }
    /// Additional start-page panels, laid out in reading order.
    public enum Widget: String, Codable, Sendable, CaseIterable {
        case calendar = "Calendar", tasks = "Daily tasks", recent = "Recent pages", weather = "Weather"
    }
    public var startOnNewTab = false
    public var expandsSidebar = false
    public var islands = true
    public var previews = true
    public var adaptiveTint = false
    public var transitions = true
    public var sections = Section.allCases
    public var controls = Control.allCases
    public var hiddenSections: Set<Section> = []
    public var hiddenControls: Set<Control> = []
    public var widgets: [Widget] = []
    public var city = ""
    public var wallpaper: UUID?
    public init() {}

    public mutating func moveWidget(_ item: Widget, to target: Widget) {
        guard let i = widgets.firstIndex(of: item), let j = widgets.firstIndex(of: target), i != j else { return }
        widgets.insert(widgets.remove(at: i), at: j)
    }

    public static func expandedWidth(saved: Double, window: Double) -> Double {
        max(saved, min(saved + 108, BrowserSettings.sidebarWidthRange.upperBound, window * 0.38))
    }
}

/// Same-site runs are visual only. Pins, folders and split pairs keep their original positions.
public struct TabIsland: Identifiable, Sendable {
    public let id: UUID
    public private(set) var items: [TabListItem]

    public static func group(_ items: [TabListItem], urls: [UUID: URL]) -> [TabIsland] {
        var groups = [TabIsland]()
        var previous: String?
        for item in items {
            var site: String?
            if case .entry(.single(let id)) = item, let url = urls[id], let host = LoginSite.host(of: url) {
                site = LoginSite.site(forHost: host)
            }
            if site != nil, site == previous {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append(TabIsland(id: item.id, items: [item]))
            }
            previous = site
        }
        return groups
    }
}

/// Daily checklist entries repeat locally, resetting completion at the next calendar day.
public struct DailyCheck: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var completed: Date?

    public init(_ title: String) { id = UUID(); self.title = title }

    public func isDone(on date: Date, calendar: Calendar = .current) -> Bool {
        completed.map { calendar.isDate($0, inSameDayAs: date) } ?? false
    }
}
