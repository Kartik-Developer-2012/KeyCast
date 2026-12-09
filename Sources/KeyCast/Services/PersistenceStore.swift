import Foundation

/// Thread-safe local persistence in ~/Library/Application Support/KeyCast/
public final class PersistenceStore {
    public static let shared = PersistenceStore()

    public let baseDirectory: URL
    public let clipboardImagesDirectory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let queue = DispatchQueue(label: "com.keycast.persistence", qos: .utility)

    public init(baseDirectory: URL? = nil) {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.baseDirectory = baseDirectory ?? appSupport.appendingPathComponent("KeyCast", isDirectory: true)
        self.clipboardImagesDirectory = self.baseDirectory.appendingPathComponent("clipboard_images", isDirectory: true)

        self.encoder = JSONEncoder()
        self.encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        self.encoder.dateEncodingStrategy = .iso8601

        self.decoder = JSONDecoder()
        self.decoder.dateDecodingStrategy = .iso8601

        try? FileManager.default.createDirectory(at: self.baseDirectory, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: self.clipboardImagesDirectory, withIntermediateDirectories: true)
    }

    public func load<T: Decodable>(_ type: T.Type, from fileName: String, defaultValue: T) -> T {
        let url = baseDirectory.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return defaultValue
        }
        do {
            let data = try Data(contentsOf: url)
            return try decoder.decode(T.self, from: data)
        } catch {
            return defaultValue
        }
    }

    public func save<T: Encodable>(_ value: T, to fileName: String) {
        let url = baseDirectory.appendingPathComponent(fileName)
        do {
            let data = try encoder.encode(value)
            try data.write(to: url, options: .atomic)
        } catch {
            NSLog("KeyCast PersistenceStore save error (%@): %@", fileName, error.localizedDescription)
        }
    }

    public func saveAsync<T: Encodable>(_ value: T, to fileName: String) {
        queue.async { [weak self] in
            self?.save(value, to: fileName)
        }
    }

    public func saveClipboardImage(_ data: Data, fileName: String) -> Bool {
        let url = clipboardImagesDirectory.appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    public func loadClipboardImageURL(fileName: String) -> URL {
        clipboardImagesDirectory.appendingPathComponent(fileName)
    }

    public func deleteClipboardImage(fileName: String) {
        let url = clipboardImagesDirectory.appendingPathComponent(fileName)
        try? FileManager.default.removeItem(at: url)
    }
}
