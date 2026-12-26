import Foundation
import UIKit

final class HistoryStore: ObservableObject {
    static let shared = HistoryStore()

    @Published private(set) var records: [TranslationRecord] = []

    private let fileManager = FileManager.default
    private let baseURL: URL
    private let indexURL: URL
    private let maxRecords = 60

    private init() {
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.baseURL = appSupport.appendingPathComponent("MyScreenTranslatorHistory", isDirectory: true)
        self.indexURL = baseURL.appendingPathComponent("history.json")
        try? fileManager.createDirectory(at: baseURL, withIntermediateDirectories: true)
        load()
    }

    func reload() {
        load()
    }

    func imageURL(for filename: String) -> URL {
        baseURL.appendingPathComponent(filename)
    }

    func loadImage(filename: String) -> UIImage? {
        let url = imageURL(for: filename)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    @discardableResult
    func save(
        originalImage: UIImage,
        translatedImage: UIImage,
        engine: TranslationEngine,
        bubbles: [TranslatedBubble],
        persistToHistory: Bool
    ) -> TranslationRecord {
        let id = UUID()
        let origName = "\(id.uuidString)_orig.jpg"
        let transName = "\(id.uuidString)_vi.jpg"

        let record = TranslationRecord(
            id: id,
            createdAt: Date(),
            engine: engine,
            imageWidth: Int(originalImage.size.width),
            imageHeight: Int(originalImage.size.height),
            originalFilename: origName,
            translatedFilename: transName,
            bubbles: bubbles
        )

        guard persistToHistory else { return record }

        if let origData = originalImage.jpegData(compressionQuality: 0.88) {
            try? origData.write(to: imageURL(for: origName), options: .atomic)
        }
        if let transData = translatedImage.jpegData(compressionQuality: 0.90) {
            try? transData.write(to: imageURL(for: transName), options: .atomic)
        }

        DispatchQueue.main.async {
            self.records.insert(record, at: 0)
            if self.records.count > self.maxRecords {
                let overflow = self.records.suffix(from: self.maxRecords)
                for item in overflow {
                    self.removeFiles(for: item)
                }
                self.records = Array(self.records.prefix(self.maxRecords))
            }
            self.persistIndex()
        }

        return record
    }

    /// Synchronous save variant safe to call from AppIntent background context before opening the app.
    func saveSynchronously(
        originalImage: UIImage,
        translatedImage: UIImage,
        engine: TranslationEngine,
        bubbles: [TranslatedBubble]
    ) -> TranslationRecord {
        let id = UUID()
        let origName = "\(id.uuidString)_orig.jpg"
        let transName = "\(id.uuidString)_vi.jpg"

        let record = TranslationRecord(
            id: id,
            createdAt: Date(),
            engine: engine,
            imageWidth: Int(originalImage.size.width),
            imageHeight: Int(originalImage.size.height),
            originalFilename: origName,
            translatedFilename: transName,
            bubbles: bubbles
        )

        if let origData = originalImage.jpegData(compressionQuality: 0.88) {
            try? origData.write(to: imageURL(for: origName), options: .atomic)
        }
        if let transData = translatedImage.jpegData(compressionQuality: 0.90) {
            try? transData.write(to: imageURL(for: transName), options: .atomic)
        }

        var current = readIndexFromDisk()
        current.insert(record, at: 0)
        if current.count > maxRecords {
            for item in current.suffix(from: maxRecords) {
                removeFiles(for: item)
            }
            current = Array(current.prefix(maxRecords))
        }
        writeIndexToDisk(current)

        DispatchQueue.main.async {
            self.records = current
        }
        return record
    }

    func update(record: TranslationRecord, newTranslatedImage: UIImage) {
        if let transData = newTranslatedImage.jpegData(compressionQuality: 0.90) {
            try? transData.write(to: imageURL(for: record.translatedFilename), options: .atomic)
        }
        DispatchQueue.main.async {
            if let idx = self.records.firstIndex(where: { $0.id == record.id }) {
                self.records[idx] = record
                self.persistIndex()
            }
        }
    }

    func delete(_ record: TranslationRecord) {
        removeFiles(for: record)
        DispatchQueue.main.async {
            self.records.removeAll { $0.id == record.id }
            self.persistIndex()
        }
    }

    func clearAll() {
        for rec in records {
            removeFiles(for: rec)
        }
        DispatchQueue.main.async {
            self.records.removeAll()
            self.persistIndex()
        }
    }

    private func removeFiles(for record: TranslationRecord) {
        try? fileManager.removeItem(at: imageURL(for: record.originalFilename))
        try? fileManager.removeItem(at: imageURL(for: record.translatedFilename))
    }

    private func load() {
        let loaded = readIndexFromDisk()
        DispatchQueue.main.async {
            self.records = loaded
        }
    }

    private func readIndexFromDisk() -> [TranslationRecord] {
        guard let data = try? Data(contentsOf: indexURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([TranslationRecord].self, from: data)) ?? []
    }

    private func persistIndex() {
        writeIndexToDisk(records)
    }

    private func writeIndexToDisk(_ list: [TranslationRecord]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(list) {
            try? data.write(to: indexURL, options: .atomic)
        }
    }
}
