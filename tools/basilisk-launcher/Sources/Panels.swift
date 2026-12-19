// Panels.swift - one settings page per sidebar entry, Amiberry style.
//
// Every control maps to a key from BasiliskII/src/prefs_items.cpp,
// Unix/prefs_unix.cpp or SDL/prefs_sdl.cpp in macemu.

import SwiftUI

enum Panel: String, CaseIterable, Identifiable {
    case configurations = "Configurations"
    case emulator = "Emulator"
    case rom = "ROM & Model"
    case cpu = "CPU & FPU"
    case memory = "Memory"
    case display = "Display"
    case sound = "Sound"
    case hardDisks = "Hard Disks"
    case cdrom = "CD-ROM"
    case floppies = "Floppies"
    case shared = "Shared Folder"
    case network = "Network"
    case input = "Keyboard & Mouse"
    case serial = "Serial Ports"
    case jit = "JIT"
    case misc = "Miscellaneous"
    case raw = "Prefs File"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .configurations: return "list.bullet.rectangle"
        case .emulator: return "app.badge"
        case .rom: return "memorychip"
        case .cpu: return "cpu"
        case .memory: return "square.stack.3d.up"
        case .display: return "display"
        case .sound: return "speaker.wave.2"
        case .hardDisks: return "internaldrive"
        case .cdrom: return "opticaldisc"
        case .floppies: return "externaldrive"
        case .shared: return "folder"
        case .network: return "network"
        case .input: return "keyboard"
        case .serial: return "cable.connector"
        case .jit: return "bolt"
        case .misc: return "slider.horizontal.3"
        case .raw: return "doc.plaintext"
        }
    }
}

// MARK: - Small building blocks

struct PathField: View {
    let label: String
    @Binding var path: String
    var placeholder = "Not set"
    let choose: () -> String?

    var body: some View {
        LabeledContent(label) {
            HStack(spacing: 6) {
                Text(path.isEmpty ? placeholder : path)
                    .foregroundColor(path.isEmpty ? .secondary : .primary)
                    .lineLimit(1).truncationMode(.head)
                    .help(path)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Button("Choose…") { if let p = choose() { path = p } }
                if !path.isEmpty {
                    Button { path = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.borderless).foregroundColor(.secondary).help("Clear")
                }
            }
        }
    }
}

struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.caption).foregroundColor(.secondary).fixedSize(horizontal: false, vertical: true) }
}

/// Integer text field that writes back on every edit.
struct IntField: View {
    let label: String
    @Binding var value: Int
    var body: some View {
        LabeledContent(label) {
            TextField("", value: $value, format: .number.grouping(.never))
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
        }
    }
}

/// Editor for repeatable image keys ("disk", "floppy", "cdrom"). A leading "*" means read-only.
struct ImageList: View {
    @ObservedObject var p: Prefs
    let key: String
    let icon: String
    let allowReadOnly: Bool

    private var items: [String] { p.all(key) }

    var body: some View {
        if items.isEmpty {
            Text("None").foregroundColor(.secondary)
        }
        ForEach(Array(items.enumerated()), id: \.offset) { i, raw in
            let ro = raw.hasPrefix("*")
            let path = ro ? String(raw.dropFirst()) : raw
            HStack {
                Image(systemName: icon).foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 1) {
                    Text((path as NSString).lastPathComponent).lineLimit(1)
                    Text((path as NSString).deletingLastPathComponent)
                        .font(.caption).foregroundColor(.secondary).lineLimit(1).truncationMode(.head)
                }
                .help(path)
                if !FileManager.default.fileExists(atPath: path) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.red).help("File not found")
                } else if key == "disk" && isCDImage(path) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                        .help("This looks like a CD image. Put it in the CD-ROM panel instead.")
                }
                Spacer()
                if allowReadOnly {
                    Toggle("Read-only", isOn: Binding<Bool>(
                        get: { ro },
                        set: { (on: Bool) in
                            var l = items
                            l[i] = (on ? "*" : "") + path
                            p.setAll(key, l)
                        }))
                    .toggleStyle(.checkbox)
                }
                Button { move(i, -1) } label: { Image(systemName: "arrow.up") }
                    .buttonStyle(.borderless).disabled(i == 0).help("Move up (order = drive number)")
                Button { move(i, 1) } label: { Image(systemName: "arrow.down") }
                    .buttonStyle(.borderless).disabled(i == items.count - 1)
                Button { var l = items; l.remove(at: i); p.setAll(key, l) } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless).help("Remove from list (the file is kept)")
            }
        }
    }

    private func move(_ i: Int, _ d: Int) {
        var l = items
        l.swapAt(i, i + d)
        p.setAll(key, l)
    }
}

// MARK: - Panels

struct ConfigurationsPanel: View {
    @ObservedObject var lib: Library
    @State private var newName = ""
    @State private var renameTo = ""

    var body: some View {
        Form {
            Section("Saved configurations") {
                ForEach(lib.names, id: \.self) { name in
                    HStack {
                        Image(systemName: name == lib.current ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(name == lib.current ? .accentColor : .secondary)
                        Text(name).fontWeight(name == lib.current ? .semibold : .regular)
                        Spacer()
                        if name != lib.current {
                            Button("Load") { if lib.prefs.dirty { lib.save() }; lib.load(name) }
                        }
                        Button(role: .destructive) { lib.delete(name) } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).help("Move to Trash")
                    }
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { if lib.prefs.dirty { lib.save() }; lib.load(name) }
                }
            }
            Section("New") {
                HStack {
                    TextField("Name", text: $newName)
                    Button("New Quadra 900") { if lib.create(named: newName, from: Prefs.freshQuadra()) { newName = "" } }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    Button("Duplicate current") {
                        if lib.create(named: newName, from: Prefs(text: lib.prefs.text)) { newName = "" }
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                HStack {
                    TextField("Rename \"\(lib.current)\" to", text: $renameTo)
                    Button("Rename") { lib.rename(to: renameTo); renameTo = "" }
                        .disabled(renameTo.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                HStack {
                    Button("Import prefs file…") { if let p = Pick.file("Import a Basilisk II prefs file") { lib.importFile(p) } }
                    Button("Import ~/.basilisk_ii_prefs") { lib.importFile(homePrefsURL.path) }
                    Button("Show in Finder") { lib.revealInFinder() }
                }
            }
            Section {
                Toggle("Also write ~/.basilisk_ii_prefs when saving", isOn: $lib.alsoWriteHomePrefs)
                Note("Basilisk Launcher starts Basilisk II with --config pointing at the selected configuration, so each one keeps its own PRAM. With this on, opening Basilisk II directly also uses the last saved configuration. Your original file is backed up once as ~/.basilisk_ii_prefs.before-launcher.")
            }
        }
    }
}

struct EmulatorPanel: View {
    @ObservedObject var lib: Library
    var body: some View {
        Form {
            Section("Basilisk II") {
                PathField(label: "Application", path: $lib.appPath, choose: Pick.app)
                Button("Look in /Applications") { if let p = Library.guessAppPath() { lib.appPath = p } }
                Note("Use a current build, for example the one from the E-Maculation forum (kanjitalk755's macemu). It runs natively on Apple Silicon and Intel.")
            }
        }
    }
}

struct ROMPanel: View {
    @ObservedObject var p: Prefs

    var body: some View {
        let romPath = p.first("rom") ?? ""
        let info = romPath.isEmpty ? nil : ROMInfo.read(romPath)
        Form {
            Section("ROM") {
                PathField(label: "ROM file", path: p.string("rom"), choose: { Pick.file("Choose a Mac ROM") })
                if let info {
                    LabeledContent("Checksum", value: String(format: "%08X", info.checksum))
                    LabeledContent("Size", value: "\(info.size / 1024) KB")
                    LabeledContent("Identified as", value: info.name ?? "Unknown ROM")
                    if info.size < 512 * 1024 {
                        Note("Basilisk II needs a 512 KB or 1 MB ROM from a 68020/030/040 Mac (Mac II family, LC, Quadra).")
                    }
                } else if !romPath.isEmpty {
                    Text("Can't read the file.").foregroundColor(.red)
                }
                Note("The Quadra 650 (F1ACAD13) and Quadra 700/900 (420DBFF3) ROMs are the most compatible for System 7.5 to Mac OS 8.1.")
            }
            Section("Model reported to Mac OS") {
                Picker("Model", selection: p.int("modelid", 5)) {
                    ForEach(macModels) { Text("\($0.name)  (modelid \($0.modelID))").tag($0.modelID) }
                    let cur = p.first("modelid").flatMap { Int($0) } ?? 5
                    if !macModels.contains(where: { $0.modelID == cur }) {
                        Text("Custom (modelid \(cur))").tag(cur)
                    }
                }
                IntField(label: "modelid (Gestalt ID − 6)", value: p.int("modelid", 5))
                Note("Mac OS installers check the model. Quadra 900 works with System 7.1 to 8.1. Match it to your ROM where you can.")
            }
        }
    }
}

struct CPUPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        Form {
            Section("CPU") {
                Picker("CPU type", selection: p.int("cpu", 3)) {
                    Text("68020").tag(2)
                    Text("68030").tag(3)
                    Text("68040").tag(4)
                }
                .pickerStyle(.segmented)
                Toggle("FPU (68881/68882 or 68040 FPU)", isOn: p.bool("fpu", false))
                Note("68040 with FPU matches a Quadra. Some games and apps need the FPU.")
            }
            Section("Speed") {
                Toggle("Sleep when idle (saves battery)", isOn: p.bool("idlewait", true))
                IntField(label: "Extra delay (µs per 64k instr.)", value: p.int("delay", 0))
                Note("Leave delay at 0 for full speed. Raise it to slow down old games that run too fast.")
            }
        }
    }
}

struct MemoryPanel: View {
    @ObservedObject var p: Prefs
    private let choices = [4, 8, 16, 24, 32, 64, 128, 256, 512, 1024]

    var body: some View {
        let mb = Binding<Int>(
            get: { (p.first("ramsize").flatMap { Int($0) } ?? 8 * 1024 * 1024) / (1024 * 1024) },
            set: { p.set("ramsize", String($0 * 1024 * 1024)) })
        Form {
            Section("RAM") {
                Picker("Mac RAM", selection: mb) {
                    ForEach(choices, id: \.self) { Text("\($0) MB").tag($0) }
                    if !choices.contains(mb.wrappedValue) { Text("\(mb.wrappedValue) MB").tag(mb.wrappedValue) }
                }
                IntField(label: "Custom (MB)", value: mb)
                Note("System 7.5 is happy with 32 to 64 MB, Mac OS 8.1 with 64 to 256 MB. Above 1 GB the Mac OS cannot use it.")
            }
        }
    }
}

struct DisplayPanel: View {
    @ObservedObject var p: Prefs
    private let sizes = ["512x342", "512x384", "640x480", "800x600", "832x624", "1024x768", "1152x870", "1280x960", "1280x1024", "1600x1200", "0x0"]

    private var parts: (mode: String, w: Int, h: Int) {
        let s = (p.first("screen") ?? "win/640/480").split(separator: "/").map(String.init)
        guard s.count == 3, let w = Int(s[1]), let h = Int(s[2]) else { return ("win", 640, 480) }
        return (s[0], w, h)
    }
    private func setScreen(mode: String? = nil, w: Int? = nil, h: Int? = nil) {
        let c = parts
        p.set("screen", "\(mode ?? c.mode)/\(w ?? c.w)/\(h ?? c.h)")
    }

    var body: some View {
        let c = parts
        Form {
            Section("Screen") {
                Picker("Mode", selection: Binding<String>(get: { c.mode == "dga" ? "dga" : "win" }, set: { setScreen(mode: $0) })) {
                    Text("Window").tag("win")
                    Text("Full screen").tag("dga")
                }
                .pickerStyle(.segmented)
                Picker("Resolution", selection: Binding<String>(get: { "\(c.w)x\(c.h)" }, set: { (v: String) in
                    let a = v.split(separator: "x").compactMap { Int($0) }
                    if a.count == 2 { setScreen(w: a[0], h: a[1]) }
                })) {
                    ForEach(sizes, id: \.self) { s in
                        Text(s == "0x0" ? "Whole display" : s.replacingOccurrences(of: "x", with: " × ")).tag(s)
                    }
                    if !sizes.contains("\(c.w)x\(c.h)") { Text("\(c.w) × \(c.h)").tag("\(c.w)x\(c.h)") }
                }
                IntField(label: "Width", value: Binding(get: { c.w }, set: { setScreen(w: $0) }))
                IntField(label: "Height", value: Binding(get: { c.h }, set: { setScreen(h: $0) }))
                Note("Full screen with 0 × 0 uses the whole display. Basilisk toggles full screen with Ctrl+Return.")
            }
            Section("Colours") {
                Picker("Colour depth at startup", selection: p.int("displaycolordepth", 0)) {
                    Text("Default (often black and white)").tag(0)
                    Text("256 colours (8-bit)").tag(8)
                    Text("Thousands (16-bit)").tag(16)
                    Text("Millions (32-bit)").tag(32)
                }
                Note("Fixes the black and white boot. Mac OS can still switch depth in the Monitors control panel.")
                Picker("Gamma ramp", selection: p.string("gammaramp", "off")) {
                    Text("Off").tag("off"); Text("On").tag("on"); Text("Full screen only").tag("fullscreen")
                }
            }
            Section("Scaling and refresh") {
                Picker("Window scale", selection: p.string("mag_rate", "1")) {
                    Text("1×").tag("1"); Text("1.5×").tag("1.5"); Text("2×").tag("2"); Text("3×").tag("3"); Text("4×").tag("4")
                }
                Toggle("Sharp pixels (nearest neighbour)", isOn: p.bool("scale_nearest", false))
                Toggle("Integer scaling only", isOn: p.bool("scale_integer", false))
                Picker("Renderer", selection: p.string("sdlrender", "")) {
                    Text("Automatic").tag(""); Text("Metal").tag("metal"); Text("OpenGL").tag("opengl"); Text("Software").tag("software")
                }
                Toggle("VSync", isOn: p.bool("sdl_vsync", false))
                Picker("Frame skip", selection: p.int("frameskip", 6)) {
                    Text("None (smoothest)").tag(0)
                    ForEach(1...8, id: \.self) { Text("Every \($0 + 1) frames").tag($0) }
                }
            }
        }
    }
}

struct SoundPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        Form {
            Section("Sound") {
                Toggle("Enable sound", isOn: Binding(get: { !(p.first("nosound") == "true") }, set: { p.set("nosound", $0 ? "false" : "true") }))
                Picker("Buffer", selection: p.int("sound_buffer", 0)) {
                    Text("4096 samples (safe)").tag(0)
                    Text("2048 samples").tag(1)
                    Text("1024 samples").tag(2)
                    Text("512 samples (low latency)").tag(3)
                }
                Note("Smaller buffers cut delay but can crackle.")
            }
        }
    }
}

struct HardDisksPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        Form {
            Section("Hard disk images") {
                ImageList(p: p, key: "disk", icon: "internaldrive", allowReadOnly: true)
                HStack {
                    Button("New blank disk…") {
                        if let path = Pick.newDisk() { p.setAll("disk", p.all("disk") + [path]) }
                    }
                    Button("Add existing images…") { p.setAll("disk", p.all("disk") + Pick.files("Add hard disk images")) }
                }
                Note("A new blank disk shows up as unreadable at first. Mac OS (or Drive Setup during install) offers to initialise it.")
                Note("Formats: raw .dsk/.img/.hda, .dmg, sparsebundle. Don't add install CDs here: they refuse to run from a hard disk.")
            }
            Section("Startup disk") {
                Picker("Boot from", selection: p.int("bootdriver", 0)) {
                    Text("First bootable disk").tag(0)
                    Text("CD-ROM").tag(-62)
                }
                .pickerStyle(.segmented)
                Note("Choose CD-ROM to start the Mac OS installer, then set it back after installing.")
            }
        }
    }
}

struct CDROMPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        let images = p.all("cdrom").filter { !$0.hasPrefix("/dev/") }
        Form {
            Section("CD images") {
                ImageList(p: p, key: "cdrom", icon: "opticaldisc", allowReadOnly: false)
                HStack {
                    Button("Insert CD image…") {
                        let picked = Pick.files("Choose CD images (.iso, .toast, .cdr, .cue)")
                        if !picked.isEmpty { p.setAll("cdrom", images + picked) }
                    }
                    Button("Install Mac OS from this CD") {
                        p.set("bootdriver", "-62")
                        p.set("nocdrom", "false")
                    }
                    .disabled(images.isEmpty)
                }
                Note("This is the right place for a Mac OS install ISO. Basilisk then presents it as a real CD-ROM drive, which the installer requires.")
            }
            Section("Startup disk") {
                Picker("Boot from", selection: p.int("bootdriver", 0)) {
                    Text("First bootable disk").tag(0)
                    Text("CD-ROM").tag(-62)
                }
                .pickerStyle(.segmented)
            }
            Section("Driver") {
                Toggle("Disable the CD-ROM driver", isOn: p.bool("nocdrom", false))
            }
        }
    }
}

struct FloppiesPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        Form {
            Section("Floppy images") {
                ImageList(p: p, key: "floppy", icon: "externaldrive", allowReadOnly: true)
                HStack {
                    Button("Add floppy images…") { p.setAll("floppy", p.all("floppy") + Pick.files("Add floppy images")) }
                    Button("New blank 1.4 MB floppy…") {
                        if let path = Pick.newDisk(defaultName: "Floppy.img", sizes: [1474], defaultSize: 1474) {
                            p.setAll("floppy", p.all("floppy") + [path])
                        }
                    }
                }
                Note("Raw 400K, 800K and 1.4 MB images. DiskCopy 4.2 images with an 84-byte header are also accepted.")
            }
        }
    }
}

struct SharedPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        Form {
            Section("Shared folder") {
                PathField(label: "Folder", path: p.string("extfs"), placeholder: "None") {
                    Pick.file("Choose a folder to share with the Mac", directories: true)
                }
                Note("Appears on the Mac desktop as a disk called \"Unix\". Handy for copying builds into the emulator.")
                Picker("File name encoding", selection: p.int("name_encoding", 0)) {
                    Text("Default").tag(0)
                    Text("Mac Roman").tag(1)
                    Text("Japanese").tag(2)
                }
            }
        }
    }
}

struct NetworkPanel: View {
    @ObservedObject var p: Prefs
    @State private var newRedir = ""
    var body: some View {
        Form {
            Section("Ethernet") {
                Picker("Network", selection: p.string("ether", "")) {
                    Text("None").tag("")
                    Text("Built-in NAT (slirp)").tag("slirp")
                    Text("Ethernet helper (bridged)").tag("etherhelper")
                    Text("TAP device").tag("tap0")
                }
                Note("slirp needs no setup: in the Mac's TCP/IP control panel choose Ethernet and DHCP. Ethernet helper needs the bundled helper tool.")
            }
            Section("Port forwarding (slirp)") {
                ForEach(Array(p.all("redir").enumerated()), id: \.offset) { i, r in
                    HStack {
                        Text(r).font(.body.monospaced())
                        Spacer()
                        Button { var l = p.all("redir"); l.remove(at: i); p.setAll("redir", l) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                    }
                }
                HStack {
                    TextField("tcp:8080:10.0.2.15:80", text: $newRedir).font(.body.monospaced())
                    Button("Add") { p.setAll("redir", p.all("redir") + [newRedir]); newRedir = "" }
                        .disabled(newRedir.isEmpty)
                }
                Note("Format: protocol:host port:guest address:guest port.")
            }
            Section("AppleTalk over UDP") {
                Toggle("Tunnel network over UDP", isOn: p.bool("udptunnel", false))
                IntField(label: "UDP port", value: p.int("udpport", 6066))
                Toggle("Only tunnel AppleTalk", isOn: p.bool("udpappletalkonly", false))
            }
        }
    }
}

struct InputPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        let hot = p.int("hotkey", 0)
        func bit(_ b: Int) -> Binding<Bool> {
            Binding(get: { (hot.wrappedValue == 0 ? 1 : hot.wrappedValue) & b != 0 },
                    set: { on in
                        var v = hot.wrappedValue == 0 ? 1 : hot.wrappedValue
                        v = on ? (v | b) : (v & ~b)
                        hot.wrappedValue = v == 0 ? 1 : v
                    })
        }
        return Form {
            Section("Keyboard") {
                Toggle("Swap Option and Command", isOn: p.bool("swap_opt_cmd", false))
                Picker("Keyboard type", selection: p.int("keyboardtype", 5)) {
                    Text("Apple Extended (ADB)").tag(5)
                    Text("Apple Standard (ADB)").tag(2)
                    Text("Apple Keyboard II (ISO)").tag(13)
                    Text("Japanese JIS").tag(15)
                }
                Toggle("Use raw keycodes", isOn: p.bool("keycodes", false))
                PathField(label: "Keycode file", path: p.string("keycodefile"), placeholder: "Built-in") {
                    Pick.file("Choose a keycode file")
                }
            }
            Section("Emulator hotkey") {
                HStack {
                    Toggle("Control", isOn: bit(1))
                    Toggle("Option", isOn: bit(2))
                    Toggle("Command", isOn: bit(4))
                }
                .toggleStyle(.checkbox)
                Note("Hold these with Return for full screen, Tab to release the mouse, Esc to quit.")
            }
            Section("Mouse") {
                Toggle("Grab the mouse at startup", isOn: p.bool("init_grab", false))
                Picker("Scroll wheel", selection: p.int("mousewheelmode", 1)) {
                    Text("Page Up / Page Down").tag(0)
                    Text("Cursor Up / Down").tag(1)
                }
                IntField(label: "Lines per wheel step", value: p.int("mousewheellines", 3))
            }
        }
    }
}

struct SerialPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        Form {
            Section("Serial ports") {
                LabeledContent("Modem port (A)") { TextField("e.g. /dev/cu.usbserial", text: p.string("seriala")) }
                LabeledContent("Printer port (B)") { TextField("e.g. /dev/cu.usbserial", text: p.string("serialb")) }
                Note("A host serial device, or empty for none.")
            }
        }
    }
}

struct JITPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        Form {
            Section("JIT compiler") {
                Toggle("Enable JIT", isOn: p.bool("jit", true))
                Toggle("JIT for FPU instructions", isOn: p.bool("jitfpu", true))
                Toggle("Lazy cache flush", isOn: p.bool("jitlazyflush", true))
                Toggle("Translate through constant jumps", isOn: p.bool("jitinline", true))
                Picker("Translation cache", selection: p.int("jitcachesize", 8192)) {
                    ForEach([1024, 2048, 4096, 8192, 16384, 32768], id: \.self) { Text("\($0 / 1024) MB").tag($0) }
                }
                LabeledContent("Opcode blacklist") { TextField("", text: p.string("jitblacklist")) }
                Note("JIT makes the 68040 much faster. Turn it off if something crashes that works without it. Builds without JIT ignore these.")
            }
        }
    }
}

struct MiscPanel: View {
    @ObservedObject var p: Prefs
    var body: some View {
        Form {
            Section("Window") {
                LabeledContent("Window title") { TextField("Basilisk II", text: p.string("title")) }
            }
            Section("Clock") {
                IntField(label: "Year offset", value: p.int("yearofs", 0))
                IntField(label: "Day offset", value: p.int("dayofs", 0))
                Note("Shift the Mac's clock, for old software that dislikes modern dates.")
            }
            Section("Other") {
                Toggle("Ignore illegal memory accesses", isOn: p.bool("ignoresegv", true))
                Toggle("Don't convert clipboard", isOn: p.bool("noclipconversion", false))
                Toggle("Disable built-in GUI dialogs (nogui)", isOn: p.bool("nogui", false))
                PathField(label: "PRAM file", path: p.string("xpram"), placeholder: "Next to the prefs file") {
                    Pick.file("Choose a PRAM file")
                }
            }
        }
    }
}

struct RawPanel: View {
    @ObservedObject var p: Prefs
    @State private var text = ""
    @State private var edited = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Note("Every setting in the configuration, as Basilisk II reads it. Edit directly for options without a control, then Apply.")
            TextEditor(text: $text)
                .font(.body.monospaced())
                .border(Color.secondary.opacity(0.3))
                .onChange(of: text) { _ in edited = true }
            HStack {
                Spacer()
                Button("Revert") { text = p.text; edited = false }.disabled(!edited)
                Button("Apply") { p.parse(text); p.dirty = true; edited = false }.disabled(!edited)
            }
        }
        .padding()
        .onAppear { text = p.text; edited = false }
    }
}
