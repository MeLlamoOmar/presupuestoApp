import Foundation

enum LegacyFinanceImporter {
    // A missing legacy file means a new installation; malformed data must propagate an error.
    static func read(from url: URL?) throws -> FinanceData? {
        guard let url, FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(FinanceData.self, from: Data(contentsOf: url))
    }
}
