import Foundation
import SwiftData

// V1 freezes the entity and property definitions shipped before schema versioning.
nonisolated enum FinanceSchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] {
        [StoredCategory.self, StoredMovement.self, StoredBudgetRule.self,
         FinanceInitialization.self, StoredExchangeRate.self]
    }
}

nonisolated enum FinanceMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [FinanceSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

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
        let schema = Schema(versionedSchema: FinanceSchemaV1.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true,
                                               allowsSave: allowsSave, cloudKitDatabase: .none)
        } else {
            let storageURL = try url ?? directory().appendingPathComponent("finanzas.store")
            configuration = ModelConfiguration(schema: schema, url: storageURL,
                                               allowsSave: allowsSave, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: FinanceMigrationPlan.self, configurations: [configuration])
    }
}
