import AppKit
import ColorKeeperCore
import ColorSync
import ServiceManagement

/// One online display, as the menu and the keeper see it.
struct Display {
    let id: CGDirectDisplayID
    let uuid: CFUUID
    let key: String
    let name: String
    let builtIn: Bool
    /// Built-in, Sidecar and AirPlay screens: the default profile is not applied.
    /// ponytail: matched by name; a flag from CoreGraphics would be better if one appears.
    var leftAlone: Bool { builtIn || name.contains("Sidecar") || name.contains("AirPlay") }
}

/// Keeps the color profile each display must have. macOS sometimes replaces
/// a display's profile on its own (after an update, a reconnect or a wake),
/// and the colors change. Color Keeper puts the chosen profile back.
@MainActor
final class ColorKeeper: NSObject, NSApplicationDelegate {
    static var shared: ColorKeeper?
    static let repository = URL(string: "https://github.com/MaurizioJJ/ColorKeeper")!
    static let srgb = "/System/Library/ColorSync/Profiles/sRGB Profile.icc"
    /// The download build asks for the default profile. The private build starts with sRGB.
    static let isPublic = Bundle.main.object(forInfoDictionaryKey: "CKEdition") as? String == "public"
    private static let rulesKey = "rules"
    private static let displayClass = kColorSyncDisplayDeviceClass.takeUnretainedValue()

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var rules = Rules()
    private var lastFix: String?
    /// Display UUID -> profile sets in a row that did not stick.
    private var attempts: [String: Int] = [:]
    private var timer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        Updater.shared.start()
        Self.shared = self
        item.autosaveName = "ColorKeeper"
        let image = NSImage(systemSymbolName: "paintpalette", accessibilityDescription: "Color Keeper")!
        image.isTemplate = true
        item.button?.image = image
        item.button?.target = self
        item.button?.action = #selector(showMenu)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])

        if let data = UserDefaults.standard.data(forKey: Self.rulesKey),
           let saved = try? JSONDecoder().decode(Rules.self, from: data) {
            rules = saved
        } else {
            rules.defaultProfile = Self.isPublic ? askDefault() : Self.srgb
            save()
        }

        // A display is plugged in, woken or changes mode: check it once it settles.
        CGDisplayRegisterReconfigurationCallback({ _, flags, _ in
            guard !flags.contains(.beginConfigurationFlag) else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
                MainActor.assumeIsolated {
                    ColorKeeper.shared?.attempts.removeAll()
                    ColorKeeper.shared?.enforce()
                }
            }
        }, nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { ColorKeeper.shared?.enforce() }
        }
        // macOS can also replace a profile while nothing else happens.
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            MainActor.assumeIsolated { ColorKeeper.shared?.enforce() }
        }
        enforce()
    }

    // MARK: Displays and profiles

    private var displays: [Display] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(16, &ids, &count) == .success else { return [] }
        let names = Dictionary(NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, String)? in
            guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
            else { return nil }
            return (id, screen.localizedName)
        }, uniquingKeysWith: { first, _ in first })
        return ids.prefix(Int(count)).compactMap { id in
            // Mirrored copies share the profile of the main display.
            guard CGDisplayMirrorsDisplay(id) == kCGNullDirectDisplay,
                  let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
            let builtIn = CGDisplayIsBuiltin(id) != 0
            return Display(id: id, uuid: uuid, key: CFUUIDCreateString(nil, uuid) as String,
                           name: names[id] ?? (builtIn ? "Built-in Display" : "Display \(id)"), builtIn: builtIn)
        }
    }

    /// The profile each display uses now, by display UUID, as ColorSync reports it.
    /// ColorSync stores custom profiles under keys that differ per display
    /// ("1", "HDMI HD"…), so only the entry flagged current is reliable.
    private func currentProfiles() -> [String: String] {
        final class Box { var found: [String: String] = [:] }
        let box = Box()
        ColorSyncIterateDeviceProfiles({ entry, info in
            guard let entry = entry as? [String: Any], let info else { return true }
            let box = Unmanaged<Box>.fromOpaque(info).takeUnretainedValue()
            guard entry[kColorSyncDeviceClass.takeUnretainedValue() as String] as? String
                    == kColorSyncDisplayDeviceClass.takeUnretainedValue() as String,
                  entry[kColorSyncDeviceProfileIsCurrent.takeUnretainedValue() as String] as? Bool == true,
                  let id = entry[kColorSyncDeviceID.takeUnretainedValue() as String],
                  let url = entry[kColorSyncDeviceProfileURL.takeUnretainedValue() as String] as? URL
            else { return true }
            box.found[CFUUIDCreateString(nil, (id as! CFUUID)) as String] = url.standardizedFileURL.path
            return true
        }, Unmanaged.passUnretained(box).toOpaque())
        return box.found
    }

    private func apply(_ path: String, to display: Display) -> Bool {
        let key = kColorSyncDeviceDefaultProfileID.takeUnretainedValue()
        return ColorSyncDeviceSetCustomProfiles(Self.displayClass, display.uuid,
                                                [key: URL(fileURLWithPath: path)] as CFDictionary)
    }

    /// Every installed display (RGB monitor) profile. Same names get their file name added.
    private var profiles: [(name: String, path: String)] {
        let folders = ["/System/Library/ColorSync/Profiles", "/Library/ColorSync/Profiles",
                       "/Library/ColorSync/Profiles/Displays", NSHomeDirectory() + "/Library/ColorSync/Profiles"]
        var found: [(name: String, path: String)] = []
        for folder in folders {
            for file in (try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []
            where file.hasSuffix(".icc") || file.hasSuffix(".icm") {
                let path = folder + "/" + file
                // ICC file header, big-endian: bytes 12-15 device class, 16-19 color space.
                // (ColorSyncProfileCopyHeader returns it byte-swapped, so read the file.)
                guard let file = FileHandle(forReadingAtPath: path),
                      let header = try? file.read(upToCount: 20), header.count == 20,
                      String(decoding: header.subdata(in: 12..<20), as: UTF8.self) == "mntrRGB " else { continue }
                found.append((Self.name(of: path), path))
            }
        }
        let counts = Dictionary(found.map { ($0.name, 1) }, uniquingKeysWith: +)
        return found.map { counts[$0.name]! > 1 ? ("\($0.name) (…\(((($0.path as NSString).lastPathComponent as NSString).deletingPathExtension).suffix(4)))", $0.path) : $0 }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func name(of path: String) -> String {
        if let profile = ColorSyncProfileCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil)?.takeRetainedValue(),
           let text = ColorSyncProfileCopyDescriptionString(profile)?.takeRetainedValue() as String?, !text.isEmpty {
            return text
        }
        return ((path as NSString).lastPathComponent as NSString).deletingPathExtension
    }

    // MARK: Keeping

    func enforce() {
        let current = currentProfiles()
        for display in displays {
            let now = current[display.key]
            guard rules.needsFix(display: display.key, builtIn: display.leftAlone, current: now) else {
                attempts[display.key] = 0
                continue
            }
            guard let want = rules.wanted(display: display.key, builtIn: display.leftAlone),
                  FileManager.default.fileExists(atPath: want) else { continue }
            // A profile that does not stick is not set again every minute.
            let tries = attempts[display.key, default: 0]
            guard tries < 3 else { continue }
            attempts[display.key] = tries + 1
            guard apply(want, to: display) else {
                NSLog("Color Keeper: could not set %@ on %@", want, display.name)
                continue
            }
            if tries == 2 { NSLog("Color Keeper: %@ does not keep %@; stopped trying", display.name, want) }
            let time = Date().formatted(date: .omitted, time: .shortened)
            lastFix = "Last fix: \(display.name) back to \(Self.name(of: want)) at \(time)"
            NSLog("Color Keeper: %@ was %@, set %@", display.name, now ?? "unknown", want)
        }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(rules) { UserDefaults.standard.set(data, forKey: Self.rulesKey) }
    }

    /// First start of the download build: the user picks the default profile.
    private func askDefault() -> String? {
        let list = profiles
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 300, height: 26), pullsDown: false)
        popup.addItem(withTitle: "No default: only displays I choose")
        for profile in list { popup.addItem(withTitle: profile.name) }
        if let index = list.firstIndex(where: { $0.path == Self.srgb }) { popup.selectItem(at: index + 1) }
        let alert = NSAlert()
        alert.messageText = "Which color profile should external displays keep?"
        alert.informativeText = "Color Keeper puts this profile back on every external display when macOS changes it. You can change it later, also per display, from the menu-bar icon. sRGB suits most monitors."
        alert.accessoryView = popup
        alert.addButton(withTitle: "Keep This Profile")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
        let index = popup.indexOfSelectedItem
        return index > 0 ? list[index - 1].path : nil
    }

    // MARK: Menu

    @objc private func showMenu() {
        let menu = NSMenu()
        let list = profiles
        let current = currentProfiles()
        for display in displays {
            let shown = current[display.key].map(Self.name(of:)) ?? "Unknown profile"
            menu.addItem(withTitle: "\(display.name): \(shown)", action: nil, keyEquivalent: "")
            let keep = menu.addItem(withTitle: "Keep", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            let own = rules.displays[display.key]
            addChoice(to: sub, title: "Don't Manage This Display", on: own == "" || (own == nil && display.leftAlone),
                      value: ["display": display.key, "path": ""])
            if !display.leftAlone {
                let fallback = rules.defaultProfile.map(Self.name(of:)) ?? "None"
                addChoice(to: sub, title: "Default (\(fallback))", on: own == nil,
                          value: ["display": display.key])
            }
            sub.addItem(.separator())
            for profile in list {
                addChoice(to: sub, title: profile.name, on: own == profile.path,
                          value: ["display": display.key, "path": profile.path])
            }
            keep.submenu = sub
        }
        menu.addItem(.separator())
        let fallback = menu.addItem(withTitle: "Default for External Displays", action: nil, keyEquivalent: "")
        let sub = NSMenu()
        addChoice(to: sub, title: "None", on: rules.defaultProfile == nil, value: ["default": ""])
        sub.addItem(.separator())
        for profile in list {
            addChoice(to: sub, title: profile.name, on: rules.defaultProfile == profile.path, value: ["default": profile.path])
        }
        fallback.submenu = sub
        if let lastFix { menu.addItem(withTitle: lastFix, action: nil, keyEquivalent: "") }
        menu.addItem(.separator())
        let login = menu.addItem(withTitle: "Open at Login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(withTitle: "Open Displays Settings…", action: #selector(openDisplays), keyEquivalent: "").target = self
        Updater.shared.addMenuItems(to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: "About Color Keeper", action: #selector(showAbout), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Help and Source Code…", action: #selector(openRepository), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Color Keeper", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func addChoice(to menu: NSMenu, title: String, on: Bool, value: [String: String]) {
        let choice = menu.addItem(withTitle: title, action: #selector(choose(_:)), keyEquivalent: "")
        choice.target = self
        choice.state = on ? .on : .off
        choice.representedObject = value
    }

    @objc private func choose(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? [String: String] else { return }
        if let path = value["default"] {
            rules.defaultProfile = path.isEmpty ? nil : path
            attempts.removeAll()
        } else if let display = value["display"] {
            rules.displays[display] = value["path"]
            attempts[display] = 0
        }
        save()
        enforce()
    }

    @objc private func openDisplays() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Displays-Settings.extension")!)
    }

    @objc private func showAbout() {
        let credits = NSMutableAttributedString(
            string: "Free and open source under the MIT License.\nNot affiliated with Apple.\n\n",
            attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
        credits.append(NSAttributedString(string: Self.repository.absoluteString,
                                          attributes: [.font: NSFont.systemFont(ofSize: 11), .link: Self.repository]))
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }

    @objc private func openRepository() { NSWorkspace.shared.open(Self.repository) }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do { try service.status == .enabled ? service.unregister() : service.register() }
        catch { NSLog("Color Keeper: Open at Login failed: %@", error.localizedDescription) }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = ColorKeeper()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
