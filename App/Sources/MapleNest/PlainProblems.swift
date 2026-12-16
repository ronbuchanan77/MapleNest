import Foundation

/// Plain sentences for the problem strings the workspace and tracker produce (A10). Each says what
/// happened and what to do next; the raw technical text goes in a `.help(...)` tooltip only.
enum PlainProblem {
    /// A problem reading InvestmentTracker's ledger. `canChooseFile` is true when picking another
    /// file could fix it.
    static func tracker(_ raw: String) -> (text: String, canChooseFile: Bool) {
        if raw.contains("not found") {
            return ("MapleNest couldn't find the InvestmentTracker file. Your plan still works; balances stay as you typed them.", true)
        }
        return ("MapleNest couldn't open the InvestmentTracker file you picked. Your plan still works; balances stay as you typed them.", true)
    }

    /// A problem with the plan file, shown in the sidebar.
    static func planFile(_ raw: String) -> String {
        if raw.hasPrefix("Plan file could not be opened") {
            return "MapleNest couldn't open your plan file. Check that it is still in its folder, then reopen the app."
        }
        if raw.hasPrefix("Scenarios could not be read") {
            return "MapleNest couldn't read your saved scenarios, so changes aren't being saved. Quit and reopen the app, or restore a backup."
        }
        if raw.hasPrefix("Plan not saved") || raw.hasPrefix("Scenarios not saved") {
            return "MapleNest couldn't save your latest changes. Check that the disk isn't full or locked, then make a change to try again."
        }
        return "Something went wrong with your plan file. Your changes may not be saved."
    }

    /// A problem writing or reading backups.
    static func backup(_ raw: String) -> String {
        if raw.hasPrefix("Backup folder could not be read") {
            return "MapleNest couldn't read your backup folder. Choose the folder again, or check that Google Drive is running."
        }
        if raw.hasPrefix("Backup failed") {
            return "MapleNest couldn't make a backup copy. Check that the backup folder is available, then try Back Up Now."
        }
        return "Something went wrong with your backups. Try Back Up Now, or choose the folder again."
    }
}
