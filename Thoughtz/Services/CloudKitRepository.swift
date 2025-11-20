import CloudKit
import Foundation

final class CloudKitRepository {
    private enum RecordType: String {
        case patient = "Patient"
        case thought = "Thought"
        case subthought = "Subthought"
    }

    private enum PatientField: String {
        case name
        case emoji
        case createdAt
        case sortIndex
    }

    private enum ThoughtField: String {
        case text
        case createdAt
        case isCompleted
        case completedAt
        case sortIndex
        case patient
    }

    private enum SubthoughtField: String {
        case text
        case createdAt
        case isCompleted
        case completedAt
        case sortIndex
        case kind
        case thought
    }

    private let database: CKDatabase

    init(containerIdentifier: String = "iCloud.com.franciscocasillas.thoughtz") {
        let container = CKContainer(identifier: containerIdentifier)
        self.database = container.privateCloudDatabase
    }

    func fetchAllData() async throws -> [Patient] {
        async let patientRecords = fetchRecords(ofType: .patient)
        async let thoughtRecords = fetchRecords(ofType: .thought)
        async let subthoughtRecords = fetchRecords(ofType: .subthought)

        let (patientsRaw, thoughtsRaw, subthoughtsRaw) = try await (
            patientRecords,
            thoughtRecords,
            subthoughtRecords
        )

        var patientsByID: [UUID: Patient] = [:]
        for record in patientsRaw {
            guard let patient = makePatient(from: record) else { continue }
            patientsByID[patient.id] = patient
        }

        var thoughtsByPatient: [UUID: [Thought]] = [:]
        var thoughtsByID: [UUID: Thought] = [:]
        for record in thoughtsRaw {
            guard let (thought, patientID) = makeThought(from: record) else { continue }
            thoughtsByPatient[patientID, default: []].append(thought)
            thoughtsByID[thought.id] = thought
        }

        var subthoughtsByThought: [UUID: [Subthought]] = [:]
        for record in subthoughtsRaw {
            guard let (subthought, thoughtID) = makeSubthought(from: record) else { continue }
            subthoughtsByThought[thoughtID, default: []].append(subthought)
        }

        var hydratedPatients: [Patient] = []
        for (_, var patient) in patientsByID {
            var thoughts = thoughtsByPatient[patient.id] ?? []
            thoughts = thoughts.map { thought in
                var enrichedThought = thought
                enrichedThought.subthoughts = (subthoughtsByThought[thought.id] ?? [])
                    .sorted { $0.sortIndex > $1.sortIndex }
                return enrichedThought
            }
            thoughts.sort { $0.sortIndex > $1.sortIndex }
            patient.thoughts = thoughts
            hydratedPatients.append(patient)
        }

        return hydratedPatients.sorted { $0.sortIndex > $1.sortIndex }
    }

    func upsertPatient(_ patient: Patient) async throws {
        let recordID = makeRecordID(for: patient.id)
        let record = try await fetchRecordOrCreate(type: .patient, recordID: recordID)
        record[PatientField.name.rawValue] = patient.name as CKRecordValue
        record[PatientField.emoji.rawValue] = patient.emoji as CKRecordValue
        record[PatientField.createdAt.rawValue] = patient.createdAt as CKRecordValue
        record[PatientField.sortIndex.rawValue] = NSNumber(value: patient.sortIndex)
        _ = try await database.save(record)
    }

    func upsertPatients(_ patients: [Patient]) async throws {
        for patient in patients {
            try await upsertPatient(patient)
        }
    }

    func deletePatient(id: Patient.ID) async throws {
        let recordID = makeRecordID(for: id)
        _ = try? await database.deleteRecord(withID: recordID)
    }

    func upsertThought(_ thought: Thought, patientID: Patient.ID) async throws {
        let recordID = makeRecordID(for: thought.id)
        let record = try await fetchRecordOrCreate(type: .thought, recordID: recordID)
        record[ThoughtField.text.rawValue] = thought.text as CKRecordValue
        record[ThoughtField.createdAt.rawValue] = thought.createdAt as CKRecordValue
        record[ThoughtField.isCompleted.rawValue] = NSNumber(value: thought.isCompleted)
        if let completedAt = thought.completedAt {
            record[ThoughtField.completedAt.rawValue] = completedAt as CKRecordValue
        } else {
            record[ThoughtField.completedAt.rawValue] = nil
        }
        record[ThoughtField.sortIndex.rawValue] = NSNumber(value: thought.sortIndex)
        record[ThoughtField.patient.rawValue] = CKRecord.Reference(
            recordID: makeRecordID(for: patientID),
            action: .deleteSelf
        )
        _ = try await database.save(record)
    }

    func deleteThought(id: Thought.ID) async throws {
        let recordID = makeRecordID(for: id)
        _ = try? await database.deleteRecord(withID: recordID)
    }

    func upsertThoughts(_ thoughts: [Thought], patientID: Patient.ID) async throws {
        for thought in thoughts {
            try await upsertThought(thought, patientID: patientID)
        }
    }

    func upsertSubthought(_ subthought: Subthought, thoughtID: Thought.ID) async throws {
        let recordID = makeRecordID(for: subthought.id)
        let record = try await fetchRecordOrCreate(type: .subthought, recordID: recordID)
        record[SubthoughtField.text.rawValue] = subthought.text as CKRecordValue
        record[SubthoughtField.createdAt.rawValue] = subthought.createdAt as CKRecordValue
        record[SubthoughtField.isCompleted.rawValue] = NSNumber(value: subthought.isCompleted)
        if let completedAt = subthought.completedAt {
            record[SubthoughtField.completedAt.rawValue] = completedAt as CKRecordValue
        } else {
            record[SubthoughtField.completedAt.rawValue] = nil
        }
        record[SubthoughtField.sortIndex.rawValue] = NSNumber(value: subthought.sortIndex)
        record[SubthoughtField.kind.rawValue] = subthought.kind.rawValue as CKRecordValue
        record[SubthoughtField.thought.rawValue] = CKRecord.Reference(
            recordID: makeRecordID(for: thoughtID),
            action: .deleteSelf
        )
        _ = try await database.save(record)
    }

    func deleteSubthought(id: Subthought.ID) async throws {
        let recordID = makeRecordID(for: id)
        _ = try? await database.deleteRecord(withID: recordID)
    }

    func upsertSubthoughts(_ subthoughts: [Subthought], thoughtID: Thought.ID) async throws {
        for subthought in subthoughts {
            try await upsertSubthought(subthought, thoughtID: thoughtID)
        }
    }

    private func makeRecordID(for id: UUID) -> CKRecord.ID {
        CKRecord.ID(recordName: id.uuidString)
    }

    private func fetchRecordOrCreate(type: RecordType, recordID: CKRecord.ID) async throws -> CKRecord {
        do {
            return try await database.record(for: recordID)
        } catch {
            if let ckError = error as? CKError, ckError.code == .unknownItem {
                return CKRecord(recordType: type.rawValue, recordID: recordID)
            }
            throw error
        }
    }

    private func fetchRecords(ofType type: RecordType) async throws -> [CKRecord] {
        var allRecords: [CKRecord] = []
        let query = CKQuery(recordType: type.rawValue, predicate: NSPredicate(value: true))
        var cursor: CKQueryOperation.Cursor?

        repeat {
            let result: (
                matchResults: [(CKRecord.ID, Result<CKRecord, Error>)],
                queryCursor: CKQueryOperation.Cursor?
            )

            if let existingCursor = cursor {
                result = try await database.records(continuingMatchFrom: existingCursor)
            } else {
                result = try await database.records(matching: query)
            }

            for (_, recordResult) in result.matchResults {
                if case let .success(record) = recordResult {
                    allRecords.append(record)
                }
            }

            cursor = result.queryCursor
        } while cursor != nil

        return allRecords
    }

    private func makePatient(from record: CKRecord) -> Patient? {
        guard
            let name = record[PatientField.name.rawValue] as? String,
            let emoji = record[PatientField.emoji.rawValue] as? String,
            let id = UUID(uuidString: record.recordID.recordName)
        else { return nil }

        let createdAt = record[PatientField.createdAt.rawValue] as? Date
            ?? record.creationDate
            ?? Date()
        let sortIndex = (record[PatientField.sortIndex.rawValue] as? NSNumber)?.doubleValue
            ?? createdAt.timeIntervalSinceReferenceDate

        return Patient(
            id: id,
            name: name,
            emoji: emoji,
            createdAt: createdAt,
            sortIndex: sortIndex,
            thoughts: []
        )
    }

    private func makeThought(from record: CKRecord) -> (Thought, UUID)? {
        guard
            let text = record[ThoughtField.text.rawValue] as? String,
            let patientReference = record[ThoughtField.patient.rawValue] as? CKRecord.Reference,
            let patientID = UUID(uuidString: patientReference.recordID.recordName),
            let id = UUID(uuidString: record.recordID.recordName)
        else { return nil }

        let createdAt = record[ThoughtField.createdAt.rawValue] as? Date
            ?? record.creationDate
            ?? Date()
        let isCompleted = (record[ThoughtField.isCompleted.rawValue] as? NSNumber)?.boolValue ?? false
        let completedAt = record[ThoughtField.completedAt.rawValue] as? Date
        let sortIndex = (record[ThoughtField.sortIndex.rawValue] as? NSNumber)?.doubleValue
            ?? createdAt.timeIntervalSinceReferenceDate

        let thought = Thought(
            id: id,
            text: text,
            createdAt: createdAt,
            isCompleted: isCompleted,
            completedAt: completedAt,
            subthoughts: [],
            sortIndex: sortIndex
        )
        return (thought, patientID)
    }

    private func makeSubthought(from record: CKRecord) -> (Subthought, UUID)? {
        guard
            let text = record[SubthoughtField.text.rawValue] as? String,
            let thoughtReference = record[SubthoughtField.thought.rawValue] as? CKRecord.Reference,
            let thoughtID = UUID(uuidString: thoughtReference.recordID.recordName),
            let id = UUID(uuidString: record.recordID.recordName)
        else { return nil }

        let createdAt = record[SubthoughtField.createdAt.rawValue] as? Date
            ?? record.creationDate
            ?? Date()
        let isCompleted = (record[SubthoughtField.isCompleted.rawValue] as? NSNumber)?.boolValue ?? false
        let completedAt = record[SubthoughtField.completedAt.rawValue] as? Date
        let sortIndex = (record[SubthoughtField.sortIndex.rawValue] as? NSNumber)?.doubleValue
            ?? createdAt.timeIntervalSinceReferenceDate
        let kindRaw = record[SubthoughtField.kind.rawValue] as? String
        let kind = ThoughtKind(rawValue: kindRaw ?? ThoughtKind.trigger.rawValue) ?? .trigger

        let subthought = Subthought(
            id: id,
            text: text,
            createdAt: createdAt,
            isCompleted: isCompleted,
            completedAt: completedAt,
            kind: kind,
            sortIndex: sortIndex
        )
        return (subthought, thoughtID)
    }
}
