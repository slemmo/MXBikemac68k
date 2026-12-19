// App.swift - window layout: configuration sidebar, settings page, Start bar.

import SwiftUI
import AppKit

@main
struct BasiliskLauncherApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var lib = Library()

    var body: some Scene {
        WindowGroup("Basilisk Launcher") {
            MainView(lib: lib, prefs: lib.prefs)
        }
        .defaultSize(width: 860, height: 640)
        .commands {
            CommandGroup(replacing: .saveItem) {
                Button("Save Configuration") { lib.save() }.keyboardShortcut("s")
            }
            CommandMenu("Emulator") {
                Button("Start") { lib.start() }.keyboardShortcut("r")
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Needed when started as a bare binary (swift run) rather than an .app bundle.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct MainView: View {
    @ObservedObject var lib: Library
    @ObservedObject var prefs: Prefs
    @State private var panel: Panel? = .configurations

    var body: some View {
        VStack(spacing: 0) {
            NavigationSplitView {
                List(selection: $panel) {
                    Section {
                        Label(Panel.configurations.rawValue, systemImage: Panel.configurations.icon)
                            .tag(Panel.configurations)
                    }
                    Section("Settings") {
                        ForEach(Panel.allCases.filter { $0 != .configurations }) { p in
                            Label(p.rawValue, systemImage: p.icon).tag(p)
                        }
                    }
                }
                .navigationSplitViewColumnWidth(min: 190, ideal: 210)
            } detail: {
                page
                    .formStyle(.grouped)
                    .navigationTitle(panel?.rawValue ?? "")
                    .navigationSubtitle(lib.current + (prefs.dirty ? " — edited" : ""))
                    .id(lib.current)   // reload pages when switching configuration
            }
            StartBar(lib: lib, prefs: prefs)
        }
    }

    @ViewBuilder private var page: some View {
        switch panel ?? .configurations {
        case .configurations: ConfigurationsPanel(lib: lib)
        case .emulator: EmulatorPanel(lib: lib)
        case .rom: ROMPanel(p: prefs)
        case .cpu: CPUPanel(p: prefs)
        case .memory: MemoryPanel(p: prefs)
        case .display: DisplayPanel(p: prefs)
        case .sound: SoundPanel(p: prefs)
        case .hardDisks: HardDisksPanel(p: prefs)
        case .cdrom: CDROMPanel(p: prefs)
        case .floppies: FloppiesPanel(p: prefs)
        case .shared: SharedPanel(p: prefs)
        case .network: NetworkPanel(p: prefs)
        case .input: InputPanel(p: prefs)
        case .serial: SerialPanel(p: prefs)
        case .jit: JITPanel(p: prefs)
        case .misc: MiscPanel(p: prefs)
        case .raw: RawPanel(p: prefs)
        }
    }
}

/// Bottom bar, like Amiberry's: what's wrong, then Save / Quit / Start.
struct StartBar: View {
    @ObservedObject var lib: Library
    @ObservedObject var prefs: Prefs

    var body: some View {
        let problems = lib.problems
        let warnings = lib.warnings
        VStack(alignment: .leading, spacing: 4) {
            Divider()
            ForEach(problems, id: \.self) { Label($0, systemImage: "xmark.octagon").foregroundColor(.red) }
            ForEach(warnings, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundColor(.orange) }
            HStack {
                Text(lib.status).font(.caption).foregroundColor(.secondary).lineLimit(1)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                Button("Save") { lib.save() }
                Button {
                    lib.start()
                } label: {
                    Label("Start", systemImage: "play.fill").frame(minWidth: 70)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!problems.isEmpty)
                .help(problems.isEmpty ? "Save and start Basilisk II" : problems.joined(separator: "\n"))
            }
            .padding(.top, 2)
        }
        .font(.callout)
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
    }
}
