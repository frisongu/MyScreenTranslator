import Foundation
import UIKit

/// Bridges completed AppIntent results (or pending images) to the SwiftUI root UI.
@MainActor
final class DeepLinkBridge: ObservableObject {
    static let shared = DeepLinkBridge()

    @Published var pendingRecordID: UUID?
    @Published var pendingRawImage: UIImage?
    @Published var activeTab: Int = 0

    private static let pendingIDKey = "mst_pending_record_id"

    private init() {}

    nonisolated static func queueRecordToOpen(_ id: UUID) {
        UserDefaults.standard.set(id.uuidString, forKey: pendingIDKey)
        NotificationCenter.default.post(name: .mstOpenTranslatedRecord, object: id)
    }

    nonisolated static func consumeQueuedRecordID() -> UUID? {
        guard let str = UserDefaults.standard.string(forKey: pendingIDKey),
              let id = UUID(uuidString: str) else {
            return nil
        }
        UserDefaults.standard.removeObject(forKey: pendingIDKey)
        return id
    }

    func checkPending() {
        if let id = Self.consumeQueuedRecordID() {
            HistoryStore.shared.reload()
            self.pendingRecordID = id
            self.activeTab = 0
        }
    }
}

extension Notification.Name {
    static let mstOpenTranslatedRecord = Notification.Name("mstOpenTranslatedRecord")
}
