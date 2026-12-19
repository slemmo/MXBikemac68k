// Prefs.swift - reading, editing and writing Basilisk II prefs files.
//
// Format (BasiliskII/src/prefs.cpp in macemu): one "key value" per line,
// a key may repeat (disk, floppy, cdrom, redir, ...). Every key the file
// holds is kept, including ones this app has no control for.

import Foundation
import SwiftUI

final class Prefs: ObservableObject {
    /// Values per key, in the order keys first appeared.
    @Published private(set) var values: [String: [String]] = [:]
    @Published private(set) var order: [String] = []
    @Published var dirty = false

    init() {}
    init(text: String) { parse(text) }

    // MARK: Text

    func parse(_ text: String) {
        var v: [String: [String]] = [:]
        var o: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let key: String, value: String
            if let sp = line.firstIndex(of: " ") {
                key = String(line[..<sp])
                value = String(line[line.index(after: sp)...]).trimmingCharacters(in: .whitespaces)
            } else {
                key = line; value = ""
            }
            if v[key] == nil { o.append(key) }
            v[key, default: []].append(value)
        }
        values = v
        order = o
    }

    var text: String {
        var out = ""
        for k in order {
            for val in values[k] ?? [] { out += val.isEmpty ? "\(k)\n" : "\(k) \(val)\n" }
        }
        return out
    }

    // MARK: Raw access

    func all(_ key: String) -> [String] { values[key] ?? [] }
    func first(_ key: String) -> String? { values[key]?.first }

    func setAll(_ key: String, _ list: [String]) {
        if list.isEmpty {
            values[key] = nil
            order.removeAll { $0 == key }
        } else {
            if values[key] == nil { order.append(key) }
            values[key] = list
        }
        dirty = true
    }

    func set(_ key: String, _ value: String?) {
        if let value { setAll(key, [value]) } else { setAll(key, []) }
    }

    // MARK: Typed bindings for SwiftUI

    func string(_ key: String, _ def: String = "") -> Binding<String> {
        Binding(get: { self.first(key) ?? def },
                set: { self.set(key, $0.isEmpty ? nil : $0) })
    }

    func int(_ key: String, _ def: Int) -> Binding<Int> {
        Binding(get: { self.first(key).flatMap { Int($0) } ?? def },
                set: { self.set(key, String($0)) })
    }

    func bool(_ key: String, _ def: Bool) -> Binding<Bool> {
        Binding(get: { self.first(key).map { $0 == "true" } ?? def },
                set: { self.set(key, $0 ? "true" : "false") })
    }

    func list(_ key: String) -> Binding<[String]> {
        Binding(get: { self.all(key) }, set: { self.setAll(key, $0) })
    }

    // MARK: Defaults for a fresh machine

    /// A Quadra 900 with 68040 + FPU, 64 MB, 256 colours. Good for System 7.x - Mac OS 8.1.
    static func freshQuadra() -> Prefs {
        Prefs(text: """
        modelid 14
        cpu 4
        fpu true
        ramsize 67108864
        screen win/640/480
        displaycolordepth 8
        frameskip 0
        bootdrive 0
        bootdriver 0
        nocdrom false
        nosound false
        idlewait true
        jit true
        jitfpu true
        swap_opt_cmd false
        keyboardtype 5
        ignoresegv true
        """)
    }
}

// MARK: - ROM identification

struct ROMInfo {
    let checksum: UInt32
    let size: Int
    var name: String? { ROMInfo.known[checksum] }

    /// First 4 bytes of a Mac ROM are its checksum, big endian.
    static let known: [UInt32: String] = [
        0x420DBFF3: "Quadra 700 / 900, PowerBook 140 / 170",
        0x3DC27823: "Quadra 950",
        0xF1ACAD13: "Quadra / Centris 610, 650, 800",
        0x5BF10FD1: "Quadra 660AV / 840AV",
        0xFF7439EE: "Quadra 605, LC 475 / 575",
        0x368CADFE: "Mac IIci",
        0x36B7FB6C: "Mac IIsi",
        0x4147DD77: "Mac IIfx",
        0x97851DB6: "Mac II",
        0x350EACF0: "Mac LC",
        0x35C28F5F: "Mac LC II",
        0xECBBC41C: "Mac LC III",
    ]

    static func read(_ path: String) -> ROMInfo? {
        guard let h = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? h.close() }
        guard let head = try? h.read(upToCount: 4), head.count == 4 else { return nil }
        let sum = head.reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
        let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int) ?? 0
        return ROMInfo(checksum: sum, size: size)
    }
}

// MARK: - Machine models

struct MacModel: Identifiable, Hashable {
    let modelID: Int      // Basilisk "modelid" is the Gestalt ID minus 6
    let name: String
    let cpu: Int
    var id: Int { modelID }
}

let macModels: [MacModel] = [
    MacModel(modelID: 14, name: "Quadra 900", cpu: 4),
    MacModel(modelID: 20, name: "Quadra 950", cpu: 4),
    MacModel(modelID: 16, name: "Quadra 700", cpu: 4),
    MacModel(modelID: 29, name: "Quadra 800", cpu: 4),
    MacModel(modelID: 30, name: "Quadra 650", cpu: 4),
    MacModel(modelID: 47, name: "Quadra 610", cpu: 4),
    MacModel(modelID: 72, name: "Quadra 840AV", cpu: 4),
    MacModel(modelID: 37, name: "Centris 650", cpu: 4),
    MacModel(modelID: 5, name: "Mac IIci", cpu: 3),
    MacModel(modelID: 7, name: "Mac IIfx", cpu: 3),
    MacModel(modelID: 12, name: "Mac IIsi", cpu: 3),
    MacModel(modelID: 2, name: "Mac IIcx", cpu: 3),
    MacModel(modelID: 0, name: "Mac II", cpu: 2),
]

func isCDImage(_ path: String) -> Bool {
    ["iso", "toast", "cdr", "cue", "bin"].contains((path as NSString).pathExtension.lowercased())
}
