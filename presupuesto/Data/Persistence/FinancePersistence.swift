import Foundation
import SwiftData

enum FinancePersistence {
    static func directory() throws -> URL {
        let directory = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("MisFinanzas", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func makeContainer(url: URL? = nil, inMemory: Bool = false,
                              allowsSave: Bool = true) throws -> ModelContainer {
        let schema = Schema([StoredCategory.self, StoredMovement.self,
                             StoredBudgetRule.self, FinanceInitialization.self, StoredExchangeRate.self])
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true,
                                               allowsSave: allowsSave, cloudKitDatabase: .none)
        } else {
            let storageURL = try url ?? directory().appendingPathComponent("finanzas.store")
            configuration = ModelConfiguration(schema: schema, url: storageURL,
                                               allowsSave: allowsSave, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}
