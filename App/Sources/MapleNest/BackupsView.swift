import MapleNestStore
import MapleNestTracker
import SwiftUI

/// The Settings window: a Backups tab and an InvestmentTracker file tab.
struct SettingsView: View {
    var body: some View {
        TabView {
            BackupsView()
                .tabItem { Label("Backups", systemImage: "externaldrive") }
            LedgerSettingsView()
                .tabItem { Label("InvestmentTracker file", systemImage: "doc.text") }
        }
        .frame(width: 608)
    }
}

/// The InvestmentTracker file tab: where the ledger is, when it was last read, and how to change it.
private struct LedgerSettingsView: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let tracker = workspace.tracker
        let path = TrackerLedgerLocation().ledgerURL?.path
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("InvestmentTracker file")
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.4)
                Text("MapleNest reads your monthly balances from InvestmentTracker's ledger for the Monthly check-in. It only reads the file and never changes it.")
                    .foregroundStyle(Theme.ink2)
            }

            Card {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ledger file").font(.system(size: 14, weight: .semibold))
                        if let path {
                            Text(path)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.ink2)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(path)
                        } else {
                            Text("Not found yet. Choose the ledger file so the check-in can read it.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.ink2)
                        }
                        if let readAt = tracker.readAt {
                            Text("Last read \(readAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))")
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.ink2)
                        } else {
                            Text("Not read yet")
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.ink3)
                        }
                    }
                    Spacer()
                    Button("Choose file…") { workspace.chooseLedger() }
                        .buttonStyle(OutlineButtonStyle())
                    Button("Read again") { workspace.refreshTracker() }
                        .buttonStyle(OutlineButtonStyle())
                }
            }

            if let problem = tracker.problem {
                Text(PlainProblem.tracker(problem).text).foregroundStyle(.red).help(problem)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Theme.background)
        .foregroundStyle(Theme.ink)
        .font(.system(size: 14))
    }
}

/// The Backups tab: the Backup folder and the history of Backups, each with Restore (ADR 0004).
struct BackupsView: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Backups")
                    .font(.system(size: 24, weight: .semibold))
                    .tracking(-0.4)
                Text("A copy of the plan file after each change and once a day. The last \(BackupFolder.defaultKeep) are kept.")
                    .foregroundStyle(Theme.ink2)
            }

            Card {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(workspace.backupFolder.map { "Backup folder: \($0.displayName)" } ?? "Backup folder")
                            .font(.system(size: 14, weight: .semibold))
                        if let folder = workspace.backupFolder {
                            Text(folder.url.path)
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.ink2)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .help(folder.url.path)
                        } else {
                            Text("Not chosen yet. Pick your Google Drive folder so the copies leave this Mac.")
                                .font(.system(size: 12.5))
                                .foregroundStyle(Theme.ink2)
                        }
                    }
                    Spacer()
                    Button(workspace.backupFolder == nil ? "Choose Folder…" : "Change…") {
                        workspace.chooseBackupFolder()
                    }
                    .buttonStyle(OutlineButtonStyle())
                    Button("Back Up Now") { workspace.backUpNow() }
                        .buttonStyle(OutlineButtonStyle())
                        .disabled(workspace.backupFolder == nil)
                }
            }

            if let problem = workspace.backupProblem {
                Text(PlainProblem.backup(problem)).foregroundStyle(.red).help(problem)
            }

            Card {
                Text("History").font(.system(size: 14, weight: .semibold))
                Text("Newest first").font(.system(size: 12.5)).foregroundStyle(Theme.ink2)
                    .padding(.bottom, 8)
                if workspace.backups.isEmpty {
                    Text("No Backups yet.")
                        .foregroundStyle(Theme.ink2)
                        .frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(workspace.backups, id: \.self) { backup in
                                BackupRow(backup: backup)
                            }
                        }
                    }
                    .frame(height: 300)
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Theme.background)
        .foregroundStyle(Theme.ink)
        .font(.system(size: 14))
    }
}

private struct BackupRow: View {
    @Environment(Workspace.self) private var workspace
    let backup: Backup

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: 12) {
                Text(backup.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year()))
                    .frame(width: 170, alignment: .leading)
                Text(backup.date.formatted(date: .omitted, time: .shortened))
                    .foregroundStyle(Theme.ink2)
                Spacer()
                Button("Restore") { workspace.restore(backup) }.buttonStyle(OutlineButtonStyle())
            }
            .monospacedDigit()
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
        }
    }
}
