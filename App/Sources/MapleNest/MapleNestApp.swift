import AppKit
import SwiftUI

@main
struct MapleNestApp: App {
    @State private var workspace = Workspace()

    init() {
        // Lets `swift run` show a normal app with a Dock icon and menu bar, not only the .app bundle.
        NSApplication.shared.setActivationPolicy(.regular)
        // The look is light only (ADR 0005). Without this, a Mac in Dark mode draws the system
        // controls, such as each Account's owner and Account Type pickers, white on the white cards.
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
    }

    var body: some Scene {
        WindowGroup("MapleNest") {
            WorkspaceView()
                .environment(workspace)
                .frame(minWidth: 1100, minHeight: 720)
                .onAppear { NSApp.activate() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1400, height: 900)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About MapleNest") { AboutPanel.show() }
            }
            CommandGroup(after: .saveItem) {
                Button("Export Plan as JSON…") { workspace.exportJSON() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                Button("Export Projection as CSV…") { workspace.exportProjectionCSV() }
                Button("Export Cross-check Files…") { workspace.exportCrossCheckFiles() }
                Button("Export Plan-vs-Actual as CSV…") { workspace.exportPlanVsActualCSV() }
                    .disabled(workspace.planVsActual?.latest == nil)
                Divider()
                Button("Back Up Now") { workspace.backUpNow() }
                    .disabled(workspace.backupFolder == nil)
            }
        }

        Settings {
            SettingsView()
                .environment(workspace)
        }
    }
}
