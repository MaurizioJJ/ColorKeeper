import Foundation

/// Which color profile each display must keep. Profiles are file paths.
public struct Rules: Codable, Equatable {
    /// Applied to every external display that has no choice of its own. nil = none.
    public var defaultProfile: String?
    /// Display UUID -> profile path. An empty path means "do not manage this display".
    public var displays: [String: String]

    public init(defaultProfile: String? = nil, displays: [String: String] = [:]) {
        self.defaultProfile = defaultProfile
        self.displays = displays
    }

    /// The profile the display must have, or nil when Color Keeper leaves it alone.
    /// Built-in screens are left alone unless the user picked a profile for them.
    public func wanted(display uuid: String, builtIn: Bool) -> String? {
        if let path = displays[uuid] { return path.isEmpty ? nil : path }
        return builtIn ? nil : defaultProfile
    }

    /// True when the display drifted away from the profile it must keep.
    public func needsFix(display uuid: String, builtIn: Bool, current: String?) -> Bool {
        guard let want = wanted(display: uuid, builtIn: builtIn) else { return false }
        guard let current else { return true }
        return (want as NSString).standardizingPath != (current as NSString).standardizingPath
    }
}
