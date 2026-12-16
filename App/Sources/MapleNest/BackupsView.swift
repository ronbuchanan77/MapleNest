import MapleNestStore
import SwiftUI

/// The Settings window: the Backup folder and the history of Backups, each with Restore (ADR 0004).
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
        .frame(width: 560)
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
