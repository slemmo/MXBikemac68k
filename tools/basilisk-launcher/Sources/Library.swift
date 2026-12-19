// Library.swift - named configurations, launching Basilisk II, disk images.

import AppKit
import SwiftUI
import UniformTypeIdentifiers

let homePrefsURL = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent(".basilisk_ii_prefs")

/// Each configuration is a folder holding a "prefs" file. Basilisk keeps the
/// machine's PRAM (.basilisk_ii_xpram) next to the prefs file it was given with
/// --config, so every configuration also gets its own PRAM.
let configsDir: URL = {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    let dir = base.appendingPathComponent("Basilisk Launcher/Configurations", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
}()

final class Library: ObservableObject {
    @AppStorage("basiliskAppPath") var appPath: String = ""
    @AppStorage("lastConfig") var lastConfig: String = ""
    @AppStorage("alsoWriteHomePrefs") var alsoWriteHomePrefs: Bool = true

    @Published var names: [String] = []
    @Published var current: String = ""
    @Published var prefs = Prefs()
    @Published var status = ""

    init() {
        if appPath.isEmpty { appPath = Library.guessAppPath() ?? "" }
        refresh()
        if names.isEmpty {
            // First run: start from the user's existing prefs if there are any.
            if let text = try? String(contentsOf: homePrefsURL, encoding: .utf8) {
                _ = create(named: "Default", from: Prefs(text: text))
                status = "Imported \(homePrefsURL.path) as \"Default\"."
            } else {
                _ = create(named: "Quadra 900", from: Prefs.freshQuadra())
            }
        }
        load(names.contains(lastConfig) ? lastConfig : names[0])
    }

    static func guessAppPath() -> String? {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        for p in ["/Applications/BasiliskII.app", "/Applications/Basilisk II.app",
                  "\(home)/Applications/BasiliskII.app", "/Applications/BasiliskII/BasiliskII.app"]
        where fm.fileExists(atPath: p) { return p }
        return nil
    }

    func url(for name: String) -> URL {
        configsDir.appendingPathComponent(name, isDirectory: true).appendingPathComponent("prefs")
    }

    func refresh() {
        let items = (try? FileManager.default.contentsOfDirectory(atPath: configsDir.path)) ?? []
        names = items.filter { FileManager.default.fileExists(atPath: url(for: $0).path) }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // MARK: Configurations

    func load(_ name: String) {
        let text = (try? String(contentsOf: url(for: name), encoding: .utf8)) ?? ""
        prefs = Prefs(text: text)
        current = name
        lastConfig = name
        status = "Loaded \"\(name)\"."
    }

    @discardableResult
    func save() -> Bool {
        guard !current.isEmpty else { return false }
        do {
            try write(prefs, to: url(for: current))
            if alsoWriteHomePrefs { try writeHomePrefs() }
            prefs.dirty = false
            status = "Saved \"\(current)\"."
            return true
        } catch {
            status = "Could not save: \(error.localizedDescription)"
            return false
        }
    }

    func create(named raw: String, from p: Prefs) -> Bool {
        let name = sanitize(raw)
        guard !name.isEmpty, !names.contains(name) else {
            status = "A configuration called \"\(name)\" already exists."
            return false
        }
        do {
            try write(p, to: url(for: name))
            refresh()
            load(name)
            return true
        } catch {
            status = "Could not create: \(error.localizedDescription)"
            return false
        }
    }

    func rename(to raw: String) {
        let name = sanitize(raw)
        guard !name.isEmpty, !names.contains(name) else { return }
        let from = configsDir.appendingPathComponent(current, isDirectory: true)
        let to = configsDir.appendingPathComponent(name, isDirectory: true)
        do {
            try FileManager.default.moveItem(at: from, to: to)
            refresh()
            current = name
            lastConfig = name
        } catch { status = "Could not rename: \(error.localizedDescription)" }
    }

    func delete(_ name: String) {
        let dir = configsDir.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.trashItem(at: dir, resultingItemURL: nil)
        refresh()
        if names.isEmpty { _ = create(named: "Quadra 900", from: Prefs.freshQuadra()) }
        else if name == current { load(names[0]) }
        status = "Moved \"\(name)\" to the Trash."
    }

    func importFile(_ path: String) {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { return }
        var name = (path as NSString).lastPathComponent
        if name.hasPrefix(".") { name = String(name.dropFirst()) }
        var candidate = name, n = 2
        while names.contains(candidate) { candidate = "\(name) \(n)"; n += 1 }
        _ = create(named: candidate, from: Prefs(text: text))
    }

    func revealInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([url(for: current)])
    }

    private func sanitize(_ s: String) -> String {
        s.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func write(_ p: Prefs, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try p.text.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Also put the config in ~/.basilisk_ii_prefs, so opening Basilisk II
    /// directly from the Dock uses the same settings. One backup is kept.
    private func writeHomePrefs() throws {
        let fm = FileManager.default
        let backup = homePrefsURL.deletingLastPathComponent().appendingPathComponent(".basilisk_ii_prefs.before-launcher")
        if fm.fileExists(atPath: homePrefsURL.path) && !fm.fileExists(atPath: backup.path) {
            try? fm.copyItem(at: homePrefsURL, to: backup)
        }
        try prefs.text.write(to: homePrefsURL, atomically: true, encoding: .utf8)
    }

    // MARK: Checks

    /// Things that would stop the Mac from starting. Empty means ready.
    var problems: [String] {
        var out: [String] = []
        let fm = FileManager.default
        if appPath.isEmpty || !fm.fileExists(atPath: appPath) { out.append("Choose the Basilisk II app (Emulator panel).") }
        let rom = prefs.first("rom") ?? ""
        if rom.isEmpty { out.append("Choose a ROM file (ROM panel).") }
        else if !fm.fileExists(atPath: rom) { out.append("ROM file not found: \(rom)") }
        let disks = prefs.all("disk").map { $0.hasPrefix("*") ? String($0.dropFirst()) : $0 }
        let cds = prefs.all("cdrom").filter { !$0.hasPrefix("/dev/") }
        for p in disks + cds + prefs.all("floppy").map({ $0.hasPrefix("*") ? String($0.dropFirst()) : $0 })
        where !fm.fileExists(atPath: p) { out.append("Missing image: \(p)") }
        if prefs.first("bootdriver") == "-62" && cds.isEmpty { out.append("Boot from CD-ROM is set, but no CD image is inserted.") }
        if disks.isEmpty && cds.isEmpty && prefs.all("floppy").isEmpty { out.append("Nothing to boot from: add a hard disk or CD image.") }
        return out
    }

    /// Advice that does not block starting.
    var warnings: [String] {
        var out: [String] = []
        if prefs.all("disk").contains(where: { isCDImage($0) }) {
            out.append("A CD image is listed as a hard disk. Install CDs refuse to run from a hard disk; move it to the CD-ROM panel.")
        }
        if (prefs.first("displaycolordepth") ?? "0") == "0" {
            out.append("Colour depth is \"Default\", which may start in black and white. Pick 256 colours or more in Display.")
        }
        return out
    }

    // MARK: Start

    func start() {
        guard problems.isEmpty, save() else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        // --config is handled in BasiliskII/src/Unix/main_unix.cpp.
        config.arguments = ["--config", url(for: current).path]
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: appPath), configuration: config) { _, err in
            DispatchQueue.main.async {
                self.status = err.map { "Could not start Basilisk II: \($0.localizedDescription)" }
                    ?? "Started \"\(self.current)\"."
            }
        }
    }
}

// MARK: - File pickers and disk creation

enum Pick {
    static func file(_ title: String, directories: Bool = false) -> String? {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseDirectories = directories
        panel.canChooseFiles = !directories
        panel.allowsMultipleSelection = false
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    static func files(_ title: String) -> [String] {
        let panel = NSOpenPanel()
        panel.title = title
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        return panel.runModal() == .OK ? panel.urls.map(\.path) : []
    }

    static func app() -> String? {
        let panel = NSOpenPanel()
        panel.title = "Choose Basilisk II"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        return panel.runModal() == .OK ? panel.url?.path : nil
    }

    /// Asks for a name and size, then makes a zero-filled (sparse) image.
    /// Mac OS offers to initialise it the first time it sees it.
    static func newDisk(defaultName: String = "Macintosh HD.dsk", sizes: [Int] = [500, 1000, 2000, 4000], defaultSize: Int = 1000) -> String? {
        let panel = NSSavePanel()
        panel.title = "New blank disk image"
        panel.nameFieldStringValue = defaultName
        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 140, height: 26))
        popup.addItems(withTitles: sizes.map { $0 >= 1000 ? "\(Double($0) / 1000) GB" : "\($0) MB" })
        popup.selectItem(at: sizes.firstIndex(of: defaultSize) ?? 0)
        let stack = NSStackView(views: [NSTextField(labelWithString: "Size:"), popup])
        stack.edgeInsets = NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10)
        panel.accessoryView = stack
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        let bytes = UInt64(sizes[popup.indexOfSelectedItem]) * 1_000_000 / 512 * 512
        FileManager.default.createFile(atPath: url.path, contents: nil)
        guard let h = try? FileHandle(forWritingTo: url) else { return nil }
        defer { try? h.close() }
        do { try h.truncate(atOffset: bytes) } catch { return nil }
        return url.path
    }
}
