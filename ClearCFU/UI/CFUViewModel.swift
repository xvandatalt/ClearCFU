import Foundation
import SwiftUI

struct FollowUpItem: Identifiable {
    let id: String
    let raw: CFUItemModel

    var title: String {
        if !raw.title.isEmpty { return raw.title }
        if !raw.uniqueIdentifier.isEmpty { return raw.uniqueIdentifier }
        return NSLocalizedString("item.untitled", comment: "")
    }

    var informativeText: String { raw.informativeText }
    var clientIdentifier: String { raw.clientIdentifier }
    var uniqueIdentifier: String { raw.uniqueIdentifier }
    var source: String { raw.source }

    var categoryIcon: String {
        let lower = (clientIdentifier + " " + uniqueIdentifier + " " + title).lowercased()
        if lower.contains("softwareupdate") || lower.contains("ota") || lower.contains("update") {
            return "arrow.down.circle.fill"
        } else if lower.contains("icloud") || lower.contains("quota") || lower.contains("storage") {
            return "icloud.fill"
        } else if lower.contains("cdp") || lower.contains("passcode") || lower.contains("auth") || lower.contains("appleid") {
            return "lock.shield.fill"
        } else {
            return "bell.badge.fill"
        }
    }

    var categoryColor: Color {
        let lower = (clientIdentifier + " " + uniqueIdentifier + " " + title).lowercased()
        if lower.contains("softwareupdate") || lower.contains("ota") {
            return .red
        } else if lower.contains("icloud") || lower.contains("quota") {
            return .blue
        } else if lower.contains("cdp") || lower.contains("passcode") || lower.contains("auth") {
            return .orange
        } else {
            return .purple
        }
    }
}

final class CFUViewModel: ObservableObject {
    @Published var items: [FollowUpItem] = []
    @Published var isLoading: Bool = false
    @Published var otaBadged: Bool = false
    @Published var statusBanner: String? = nil
    @Published var logs: [String] = []

    private let manager = CFUManager.shared()

    init() {
        refresh()
    }

    private func appendLog(_ message: String) {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss"
        let line = "[\(df.string(from: Date()))] \(message)"
        DispatchQueue.main.async {
            self.logs.append(line)
            if self.logs.count > 250 {
                self.logs.removeFirst()
            }
        }
    }

    private func syncManagerLogs() {
        let mgrLogs = manager.logs
        DispatchQueue.main.async {
            for line in mgrLogs where !self.logs.contains(line) {
                self.logs.append(line)
            }
        }
    }

    func refresh() {
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            var merged: [FollowUpItem] = []
            var seenKeys = Set<String>()

            // 1. Primary: CoreFollowUp XPC
            let xpcModels = self.manager.fetchPendingItems()
            for model in xpcModels {
                let key = model.uniqueIdentifier.isEmpty ? "\(model.clientIdentifier)::\(model.title)" : model.uniqueIdentifier
                if seenKeys.insert(key).inserted {
                    merged.append(FollowUpItem(id: key, raw: model))
                }
            }

            // 2. Secondary: SQLite read-only scan to catch anything XPC hid
            var sqlLog: NSString? = nil
            let sqlModels = CFUSQLiteCleaner.readItems(withLog: &sqlLog)
            if let sqlLog = sqlLog {
                self.appendLog(sqlLog as String)
            }
            for model in sqlModels {
                let key = model.uniqueIdentifier.isEmpty ? "\(model.clientIdentifier)::\(model.title)" : model.uniqueIdentifier
                if seenKeys.insert(key).inserted {
                    merged.append(FollowUpItem(id: key, raw: model))
                }
            }

            let badged = OTABadgeCleaner.isSoftwareUpdateBadged()
            self.syncManagerLogs()

            DispatchQueue.main.async {
                self.items = merged
                self.otaBadged = badged
                self.isLoading = false
            }
        }
    }

    func deleteItems(at offsets: IndexSet) {
        let targets = offsets.map { items[$0] }
        items.remove(atOffsets: offsets)

        DispatchQueue.global(qos: .userInitiated).async {
            var cleared = 0
            for item in targets {
                do {
                    try self.manager.clearItem(item.raw)
                    cleared += 1
                } catch {
                    // Fallback to direct SQLite row removal for stubborn items
                    var sqlLog: NSString? = nil
                    if CFUSQLiteCleaner.deleteItem(withUniqueIdentifier: item.uniqueIdentifier, log: &sqlLog) {
                        cleared += 1
                    }
                    if let sqlLog = sqlLog {
                        self.appendLog(sqlLog as String)
                    }
                }
            }

            self.restartFollowUpSilently()
            self.syncManagerLogs()

            DispatchQueue.main.async {
                self.statusBanner = String(format: NSLocalizedString("status.cleared_count", comment: ""), Int32(cleared))
                self.refresh()
            }
        }
    }

    func clearAllViaXPC() {
        let snapshot = items.map { $0.raw }
        isLoading = true

        DispatchQueue.global(qos: .userInitiated).async {
            var failed: Int = 0
            let cleared = self.manager.clearAllItems(snapshot, failedCount: &failed)
            self.restartFollowUpSilently()
            self.syncManagerLogs()

            DispatchQueue.main.async {
                if failed == 0 {
                    self.statusBanner = String(format: NSLocalizedString("status.cleared_count", comment: ""), Int32(cleared))
                } else {
                    self.statusBanner = String(format: NSLocalizedString("status.cleared_partial", comment: ""), Int32(cleared), Int32(failed))
                }
                self.refresh()
            }
        }
    }

    func forceClearSQLite() {
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            var sqlLog: NSString? = nil
            let ok = CFUSQLiteCleaner.clearAllItems(withBackup: true, log: &sqlLog)
            if let sqlLog = sqlLog {
                self.appendLog(sqlLog as String)
            }
            self.restartFollowUpSilently()

            DispatchQueue.main.async {
                self.statusBanner = ok
                    ? NSLocalizedString("status.sqlite_cleared", comment: "")
                    : NSLocalizedString("status.sqlite_failed", comment: "")
                self.refresh()
            }
        }
    }

    func clearOTABadge() {
        DispatchQueue.global(qos: .userInitiated).async {
            var log: NSString? = nil
            let ok = OTABadgeCleaner.clearSoftwareUpdateBadge(withLog: &log)
            if let log = log {
                self.appendLog(log as String)
            }

            var helperOut: NSString? = nil
            let rc = RootHelperBridge.runAction("restart-prefs", output: &helperOut)
            if let helperOut = helperOut, helperOut.length > 0 {
                self.appendLog("RootHelper(restart-prefs) [\(rc)]: \(helperOut)")
            }

            DispatchQueue.main.async {
                self.otaBadged = OTABadgeCleaner.isSoftwareUpdateBadged()
                self.statusBanner = ok
                    ? NSLocalizedString("status.ota_cleared", comment: "")
                    : NSLocalizedString("status.ota_failed", comment: "")
            }
        }
    }

    func restartSettings() {
        DispatchQueue.global(qos: .userInitiated).async {
            self.restartFollowUpSilently()
            DispatchQueue.main.async {
                self.statusBanner = NSLocalizedString("status.settings_restarted", comment: "")
            }
        }
    }

    func respring() {
        DispatchQueue.global(qos: .userInitiated).async {
            var helperOut: NSString? = nil
            let rc = RootHelperBridge.runAction("respring", output: &helperOut)
            if let helperOut = helperOut, helperOut.length > 0 {
                self.appendLog("RootHelper(respring) [\(rc)]: \(helperOut)")
            }
        }
    }

    func clearLogs() {
        manager.clearLogs()
        logs.removeAll()
    }

    private func restartFollowUpSilently() {
        var helperOut: NSString? = nil
        let rc = RootHelperBridge.runAction("restart-followup", output: &helperOut)
        if let helperOut = helperOut, helperOut.length > 0 {
            self.appendLog("RootHelper(restart-followup) [\(rc)]: \(helperOut)")
        }
    }
}
