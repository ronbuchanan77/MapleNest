import MapleNestStore
import SwiftUI

/// Custom sidebar in place of the system source list (ADR 0005).
struct Sidebar: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandMark()
                .padding(EdgeInsets(top: 0, leading: 6, bottom: 8, trailing: 6))
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Screen.groups.indices, id: \.self) { i in
                        let group = Screen.groups[i]
                        if let title = group.title {
                            Text(title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.ink3)
                                .padding(EdgeInsets(top: 10, leading: 8, bottom: 4, trailing: 8))
                        }
                        ForEach(group.screens) { screen in
                            SidebarRow(screen: screen, selected: workspace.screen == screen) {
                                workspace.screen = screen
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.never)
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                Rectangle().fill(Theme.line2).frame(height: 1)
                Group {
                    if let problem = workspace.fileProblem {
                        Text(PlainProblem.planFile(problem)).foregroundStyle(.red).help(problem)
                    } else if let file = workspace.planFile {
                        Text("Saved in \(file.url.lastPathComponent)").help(file.url.path)
                    }
                }
                .padding(.top, 12)
                TrackerStatusLine()
                BackupStatus()
            }
            .font(.system(size: 12.5))
            .foregroundStyle(Theme.ink2)
            .padding(.horizontal, 8)
        }
        .padding(EdgeInsets(top: 52, leading: 12, bottom: 20, trailing: 12))
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Theme.sidebar)
    }
}

/// One line saying whether there is a recent Backup. Opens Settings, where Backups are configured.
private struct BackupStatus: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        SettingsLink {
            // Re-reads the clock so a Backup goes stale while the window stays open.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                label(BackupHealth(folder: workspace.backupFolder, newest: workspace.backups.first?.date,
                                   problem: workspace.backupProblem, now: context.date),
                      now: context.date)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(workspace.backupProblem ?? "Backup settings")
    }

    private func label(_ health: BackupHealth, now: Date) -> some View {
        let text: String
        var symbol = "exclamationmark.triangle.fill"
        var color = Theme.warn
        switch health {
        case .recent(let date):
            text = "Backed up \(Self.ago(date, now: now))"
            symbol = "checkmark.circle.fill"
            color = Color(hex: 0x0A7D33)
        case .stale(let date):
            text = "No recent backup. Last one \(Self.ago(date, now: now))."
        case .never:
            text = "Not backed up yet"
        case .notSetUp:
            text = "Backup not set up"
        case .failed(let last):
            text = "Backup failed. " + (last.map { "Last one \(Self.ago($0, now: now))." } ?? "No backup yet.")
            color = .red
        }
        return HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(text).foregroundStyle(symbol == "checkmark.circle.fill" ? Theme.ink2 : color)
        }
        .accessibilityElement(children: .combine)
    }

    /// "just now", "2 min ago", "3 hr ago", "2 days ago".
    static func ago(_ date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "just now"
        case ..<3600: return "\(Int(seconds / 60)) min ago"
        case ..<86_400: return "\(Int(seconds / 3600)) hr ago"
        default:
            let days = Int(seconds / 86_400)
            return days == 1 ? "1 day ago" : "\(days) days ago"
        }
    }
}

private struct SidebarRow: View {
    let screen: Screen
    let selected: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: screen.symbol)
                    .font(.system(size: 14))
                    .frame(width: 18)
                Text(screen.sidebarTitle)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(size: 13.5, weight: selected ? .semibold : .regular))
            .foregroundStyle(selected ? Theme.ink : Theme.ink2)
            .padding(.horizontal, 8)
            .frame(minHeight: 30)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(selected ? Theme.card : (hovering ? Theme.hover : .clear))
                    .overlay {
                        if selected { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line2) }
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private struct BrandMark: View {
    var body: some View {
        HStack(spacing: 10) {
            Canvas { context, size in
                context.withCGContext { cg in
                    // Canvas y points down; IconArt draws y up.
                    cg.translateBy(x: 0, y: size.height)
                    cg.scaleBy(x: 1, y: -1)
                    IconArt.draw(in: cg, rect: CGRect(origin: .zero, size: size))
                }
            }
            .frame(width: 26, height: 26)
            .accessibilityHidden(true)
            Text("MapleNest")
                .font(.system(size: 16, weight: .semibold))
                .tracking(-0.16)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Sidebar footer line: when InvestmentTracker was last read, or why the latest read failed.
private struct TrackerStatusLine: View {
    @Environment(Workspace.self) private var workspace

    var body: some View {
        let tracker = workspace.tracker
        if let readAt = tracker.readAt {
            Text("InvestmentTracker read \(readAt.formatted(.dateTime.month(.abbreviated).day().hour().minute()))")
                .foregroundStyle(tracker.problem == nil ? Theme.ink2 : Theme.warn)
                .help(tracker.problem ?? "")
        } else if tracker.problem != nil {
            Text("InvestmentTracker not read").foregroundStyle(Theme.warn).help(tracker.problem ?? "")
        } else {
            Text("InvestmentTracker not read yet").foregroundStyle(Theme.ink3)
        }
    }
}
