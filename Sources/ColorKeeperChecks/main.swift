import Foundation
import ColorKeeperCore

let srgb = "/System/Library/ColorSync/Profiles/sRGB Profile.icc"
let p3 = "/System/Library/ColorSync/Profiles/Display P3.icc"
var rules = Rules(defaultProfile: srgb)

// External display with no own choice gets the default; built-in is left alone.
assert(rules.wanted(display: "EXT", builtIn: false) == srgb)
assert(rules.wanted(display: "INT", builtIn: true) == nil)
assert(rules.needsFix(display: "EXT", builtIn: false, current: "/Library/ColorSync/Profiles/Displays/L27h.icc"))
assert(!rules.needsFix(display: "EXT", builtIn: false, current: srgb))
assert(!rules.needsFix(display: "INT", builtIn: true, current: "anything"))
assert(!rules.needsFix(display: "EXT", builtIn: false, current: "/System/Library/ColorSync/Profiles/../Profiles/sRGB Profile.icc"))
assert(rules.needsFix(display: "EXT", builtIn: false, current: nil))

// An own choice wins over the default, also on the built-in screen.
rules.displays["EXT"] = p3
rules.displays["INT"] = srgb
assert(rules.wanted(display: "EXT", builtIn: false) == p3)
assert(rules.needsFix(display: "INT", builtIn: true, current: nil))

// Empty path = not managed, even when a default exists.
rules.displays["EXT"] = ""
assert(rules.wanted(display: "EXT", builtIn: false) == nil)

// No default: unknown external displays are left alone.
assert(Rules().wanted(display: "NEW", builtIn: false) == nil)

// Rules survive a save and load.
let data = try JSONEncoder().encode(rules)
let loaded = try JSONDecoder().decode(Rules.self, from: data)
assert(loaded == rules)

print("ColorKeeperChecks: all checks passed")
