/// The mini player's three looks. Saved in settings, so each window shows the one you picked last.
public enum MiniPlayerStyle: String, Codable, CaseIterable, Sendable {
    /// A small row: cover, title, controls and a thin progress line. Takes the least room.
    case mini
    /// A turntable: the record spins while the song plays, the cover is its label, the arm lifts on pause.
    case vinyl
    /// The cover's colors drift behind the song, with the wind lines over them.
    case aura

    public var displayName: String {
        switch self {
        case .mini: "Simple"
        case .vinyl: "Vinyl"
        case .aura: "Aura"
        }
    }

    public var systemImage: String {
        switch self {
        case .mini: "rectangle.compress.vertical"
        case .vinyl: "record.circle"
        case .aura: "sparkles"
        }
    }

    /// The look after this one, for the cycle button.
    public var next: MiniPlayerStyle {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }
}
