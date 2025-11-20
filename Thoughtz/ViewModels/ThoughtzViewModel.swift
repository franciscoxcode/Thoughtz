import Foundation
import Combine
import SwiftUI

@MainActor
final class ThoughtzViewModel: ObservableObject {
    @Published var draft: String = ""
    @Published var subthoughtDraft: String = ""
    @Published var subthoughtComposerKind: ThoughtKind = .trigger
    @Published private(set) var patients: [Patient]
    @Published var selectedPatientID: Patient.ID?
    @Published var selectedThoughtID: Thought.ID?
    @Published var isPresentingNewPatient = false
    @Published var newPatientName: String = ""
    @Published var newPatientEmoji: String = "🙂"
    @Published private(set) var isLoading = false
    @Published var syncErrorMessage: String?

    let characterLimit = 140
    let emojiSuggestions: [String] = [
           "👽", "🦖", "🍌", "🧢", "👾", "🛸", "🐱", "👑", "🕶️", "🦊", "🐮", "🐦‍⬛",
           "🪿", "🦉", "🦄", "🐝", "🦩", "🍕", "🍟", "🍿", "🍫", "🍼", "⚽️", "☕️"
       ]

    private var previousSubthoughtDraft: String = ""
    private let repository: CloudKitRepository
    private var loadTask: Task<Void, Never>?

    init(patients: [Patient] = [], repository: CloudKitRepository? = nil) {
        self.patients = patients
        self.selectedPatientID = patients.first?.id
        self.repository = repository ?? CloudKitRepository()
        loadTask = Task { [weak self] in
            await self?.loadFromCloud()
        }
    }

    deinit {
        loadTask?.cancel()
    }

    var isAtCharacterLimit: Bool { draft.count >= characterLimit }

    var canSaveNewPatient: Bool {
        !newPatientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var selectedPatient: Patient? {
        guard let selectedPatientID else { return nil }
        return patients.first { $0.id == selectedPatientID }
    }

    func patient(with id: Patient.ID) -> Patient? {
        patients.first { $0.id == id }
    }

    private var selectedPatientIndex: Int? {
        guard let selectedPatientID else { return nil }
        return patients.firstIndex { $0.id == selectedPatientID }
    }

    var selectedThought: Thought? {
        guard let selectedThoughtID,
              let selectedPatientIndex,
              selectedPatientIndex < patients.count else { return nil }
        return patients[selectedPatientIndex].thoughts.first { $0.id == selectedThoughtID }
    }

    func refreshFromCloud() {
        loadTask?.cancel()
        loadTask = Task { [weak self] in
            await self?.loadFromCloud()
        }
    }

    private func loadFromCloud() async {
        isLoading = true
        defer { isLoading = false }

        do {
            let fetched = try await repository.fetchAllData()
            patients = fetched

            if !fetched.contains(where: { $0.id == selectedPatientID }) {
                selectedPatientID = fetched.first?.id
                selectedThoughtID = nil
            }

            if let currentPatientID = selectedPatientID,
               let currentPatient = fetched.first(where: { $0.id == currentPatientID }),
               let currentThoughtID = selectedThoughtID,
               !currentPatient.thoughts.contains(where: { $0.id == currentThoughtID }) {
                selectedThoughtID = nil
                subthoughtDraft = ""
            }

            syncErrorMessage = nil
        } catch {
            syncErrorMessage = error.localizedDescription
        }
    }

    private func sync(_ operation: @escaping () async throws -> Void) {
        Task {
            do {
                try await operation()
                await MainActor.run {
                    syncErrorMessage = nil
                }
            } catch {
                await MainActor.run {
                    syncErrorMessage = error.localizedDescription
                }
                print("CloudKit sync error: \(error)")
            }
        }
    }

    var sortedTimeline: [Thought] {
        guard let selectedPatient else { return [] }
        let pending = selectedPatient.thoughts.filter { !$0.isCompleted }
        let completed = selectedPatient.thoughts
            .filter { $0.isCompleted }
            .sorted { lhs, rhs in
                let lhsDate = lhs.completedAt ?? lhs.createdAt
                let rhsDate = rhs.completedAt ?? rhs.createdAt
                return lhsDate > rhsDate
            }
        return pending + completed
    }

    func timeline(for patientID: Patient.ID) -> [Thought] {
        guard let patient = patient(with: patientID) else { return [] }
        let pending = patient.thoughts.filter { !$0.isCompleted }
        let completed = patient.thoughts
            .filter { $0.isCompleted }
            .sorted { lhs, rhs in
                let lhsDate = lhs.completedAt ?? lhs.createdAt
                let rhsDate = rhs.completedAt ?? rhs.createdAt
                return lhsDate > rhsDate
            }
        return pending + completed
    }

    func startNewPatient() {
        newPatientName = ""
        newPatientEmoji = "🙂"
        isPresentingNewPatient = true
    }

    func cancelNewPatient() {
        isPresentingNewPatient = false
    }

    @discardableResult
    func saveNewPatient() -> Bool {
        let trimmedName = newPatientName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return false }

        let emoji = newPatientEmoji.trimmingCharacters(in: .whitespacesAndNewlines)
        let sanitizedEmoji = emoji.isEmpty ? "🙂" : emoji

        let nextSortIndex = (patients.first?.sortIndex ?? 0) + 1
        let patient = Patient(name: trimmedName, emoji: sanitizedEmoji, sortIndex: nextSortIndex)
        patients.insert(patient, at: 0)
        selectedPatientID = patient.id
        selectedThoughtID = nil
        subthoughtDraft = ""
        draft = ""
        newPatientName = ""
        newPatientEmoji = "🙂"
        isPresentingNewPatient = false

        let repository = self.repository
        sync {
            try await repository.upsertPatient(patient)
        }
        return true
    }

    func selectPatient(_ patient: Patient) {
        selectedPatientID = patient.id
        selectedThoughtID = nil
        subthoughtDraft = ""
    }

    func updatePatient(_ patientID: Patient.ID, name: String, emoji: String) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let sanitizedEmoji = emoji
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let finalEmoji = sanitizedEmoji.isEmpty ? "🙂" : sanitizedEmoji

        var updatedPatient: Patient?
        let didUpdate = updatePatients { patients in
            guard let index = patients.firstIndex(where: { $0.id == patientID }) else { return false }
            patients[index].name = trimmedName
            patients[index].emoji = finalEmoji
            updatedPatient = patients[index]
            return true
        }

        if didUpdate, let updatedPatient {
            let repository = self.repository
            sync {
                try await repository.upsertPatient(updatedPatient)
            }
        }
    }

    func deletePatient(_ patientID: Patient.ID) {
        let removed = updatePatients { patients in
            guard let index = patients.firstIndex(where: { $0.id == patientID }) else { return false }
            patients.remove(at: index)
            return true
        }

        guard removed else { return }

        if selectedPatientID == patientID {
            selectedPatientID = patients.first?.id
            selectedThoughtID = nil
            subthoughtDraft = ""
            draft = ""
        }

        let repository = self.repository
        sync {
            try await repository.deletePatient(id: patientID)
        }
    }

    func reorderPatients(_ orderedPatients: [Patient]) {
        guard orderedPatients.count == patients.count else { return }
        let originalIDs = Set(patients.map { $0.id })
        let newIDs = Set(orderedPatients.map { $0.id })
        guard originalIDs == newIDs else { return }

        var updatedPatients = orderedPatients
        let total = orderedPatients.count
        for index in updatedPatients.indices {
            updatedPatients[index].sortIndex = Double(total - index)
        }
        patients = updatedPatients

        let repository = self.repository
        sync {
            try await repository.upsertPatients(updatedPatients)
        }
    }

    @discardableResult
    func postThought() -> Thought? {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let selectedPatientID else { return nil }

        var didPost = false
        var newThought: Thought?
        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }) else { return false }
            let nextSortIndex = (patients[patientIndex].thoughts.first?.sortIndex ?? 0) + 1
            let thought = Thought(text: trimmed, sortIndex: nextSortIndex)
            patients[patientIndex].thoughts.insert(thought, at: 0)
            newThought = thought
            didPost = true
            return true
        }

        if didPost {
            draft = ""
            if let thought = newThought {
                selectedThoughtID = thought.id
                subthoughtDraft = ""
                let repository = self.repository
                sync {
                    try await repository.upsertThought(thought, patientID: selectedPatientID)
                }
            }
        }
        return newThought
    }

    func deleteThought(_ thought: Thought) {
        guard let selectedPatientID else { return }

        let removed = updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }) else { return false }
            let originalCount = patients[patientIndex].thoughts.count
            patients[patientIndex].thoughts.removeAll { $0.id == thought.id }
            return originalCount != patients[patientIndex].thoughts.count
        }

        if removed && selectedThoughtID == thought.id {
            selectedThoughtID = nil
            subthoughtDraft = ""
        }

        if removed {
            let repository = self.repository
            sync {
                try await repository.deleteThought(id: thought.id)
            }
        }
    }

    func toggleCompletion(_ thought: Thought) {
        guard let selectedPatientID else { return }

        var updatedThought: Thought?
        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].isCompleted.toggle()
            let isCompleted = patients[patientIndex].thoughts[thoughtIndex].isCompleted
            patients[patientIndex].thoughts[thoughtIndex].completedAt = isCompleted ? Date() : nil
            updatedThought = patients[patientIndex].thoughts[thoughtIndex]
            return true
        }

        if let updatedThought {
            let repository = self.repository
            sync {
                try await repository.upsertThought(updatedThought, patientID: selectedPatientID)
            }
        }
    }

    func selectThought(_ thought: Thought) {
        if selectedThoughtID == thought.id {
            selectedThoughtID = nil
            subthoughtDraft = ""
        } else {
            selectedThoughtID = thought.id
        }
    }

    func updateThought(_ thoughtID: Thought.ID, newText: String) {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let selectedPatientID else { return }

        var updatedThought: Thought?
        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thoughtID }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].text = trimmed
            updatedThought = patients[patientIndex].thoughts[thoughtIndex]
            return true
        }

        if let updatedThought {
            let repository = self.repository
            sync {
                try await repository.upsertThought(updatedThought, patientID: selectedPatientID)
            }
        }
    }

    @discardableResult
    func postSubthought() -> Bool {
        guard let selectedThoughtID,
              let selectedPatientID else { return false }
        let trimmed = subthoughtDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        var didPost = false
        var newSubthought: Subthought?
        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == selectedThoughtID }) else { return false }
            let nextSortIndex = (patients[patientIndex].thoughts[thoughtIndex].subthoughts.first?.sortIndex ?? 0) + 1
            let subthought = Subthought(text: trimmed, kind: subthoughtComposerKind, sortIndex: nextSortIndex)
            patients[patientIndex].thoughts[thoughtIndex].subthoughts.insert(subthought, at: 0)
            newSubthought = subthought
            didPost = true
            return true
        }

        if didPost {
            subthoughtDraft = ""
            if let subthought = newSubthought {
                let repository = self.repository
                sync {
                    try await repository.upsertSubthought(subthought, thoughtID: selectedThoughtID)
                }
            }
        }
        return didPost
    }

    func deleteSubthought(_ subthought: Subthought, in thought: Thought) {
        guard let selectedPatientID else { return }

        let removed = updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].subthoughts.removeAll { $0.id == subthought.id }
            return true
        }

        if removed {
            let repository = self.repository
            sync {
                try await repository.deleteSubthought(id: subthought.id)
            }
        }
    }

    func toggleSubthought(_ subthought: Subthought, in thought: Thought) {
        guard let selectedPatientID else { return }

        var updatedSubthought: Subthought?
        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }),
                  let subIndex = patients[patientIndex].thoughts[thoughtIndex].subthoughts.firstIndex(where: { $0.id == subthought.id }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].isCompleted.toggle()
            let isCompleted = patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].isCompleted
            patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].completedAt = isCompleted ? Date() : nil
            updatedSubthought = patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex]
            return true
        }

        if let updatedSubthought {
            let repository = self.repository
            sync {
                try await repository.upsertSubthought(updatedSubthought, thoughtID: thought.id)
            }
        }
    }

    func updateSubthought(_ subthoughtID: Subthought.ID, in thought: Thought.ID, newText: String) {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let selectedPatientID else { return }

        var updatedSubthought: Subthought?
        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought }),
                  let subIndex = patients[patientIndex].thoughts[thoughtIndex].subthoughts.firstIndex(where: { $0.id == subthoughtID }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].text = trimmed
            updatedSubthought = patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex]
            return true
        }

        if let updatedSubthought {
            let repository = self.repository
            sync {
                try await repository.upsertSubthought(updatedSubthought, thoughtID: thought)
            }
        }
    }

    func subthoughtSections(for thought: Thought) -> [SubthoughtSection] {
        ThoughtKind.allCases.compactMap { kind in
            let ofKind = thought.subthoughts.filter { $0.kind == kind }
            guard !ofKind.isEmpty else { return nil }

            let sorted: [Subthought]
            if kind == .insight {
                sorted = ofKind.sorted { $0.createdAt > $1.createdAt }
            } else {
                sorted = sortSubthoughts(ofKind)
            }

            return SubthoughtSection(kind: kind, subthoughts: sorted)
        }
    }

    func handleNumericShortcutIfNeeded(_ newValue: String) {
        let fieldWasEmpty = previousSubthoughtDraft.isEmpty
        defer { previousSubthoughtDraft = newValue }

        guard fieldWasEmpty,
              newValue.count == 1,
              let digit = newValue.first,
              let kind = ThoughtKind.shortcut(digit) else { return }

        subthoughtComposerKind = kind
        subthoughtDraft = ""
    }

    func reorderThoughts(draggingThought: Thought, targetThought: Thought?) {
        guard let selectedPatientIndex,
              let selectedPatientID else { return }

        var reorderedThoughts: [Thought]?
        updatePatients { patients in
            var timeline = patients[selectedPatientIndex].thoughts
            guard let fromIndex = timeline.firstIndex(where: { $0.id == draggingThought.id }) else { return false }

            let destinationIndex: Int
            if let targetThought,
               let targetIndex = timeline.firstIndex(where: { $0.id == targetThought.id }) {
                if targetIndex == fromIndex { return false }
                destinationIndex = targetIndex > fromIndex ? targetIndex + 1 : targetIndex
            } else {
                let pendingIndices = timeline.enumerated()
                    .filter { !$0.element.isCompleted && $0.element.id != draggingThought.id }
                    .map { $0.offset }
                destinationIndex = (pendingIndices.last ?? -1) + 1
            }

            guard destinationIndex != fromIndex && destinationIndex != fromIndex + 1 else { return false }

            timeline.move(fromOffsets: IndexSet(integer: fromIndex), toOffset: destinationIndex)
            let total = timeline.count
            for index in timeline.indices {
                timeline[index].sortIndex = Double(total - index)
            }
            patients[selectedPatientIndex].thoughts = timeline
            reorderedThoughts = timeline
            return true
        }

        if let reorderedThoughts {
            let repository = self.repository
            sync {
                try await repository.upsertThoughts(reorderedThoughts, patientID: selectedPatientID)
            }
        }
    }

    func reorderSubthoughts(draggingSubthought: Subthought, targetSubthought: Subthought?, parentThoughtID: Thought.ID) {
        guard let selectedPatientIndex else { return }

        var updatedSubthoughts: [Subthought]?
        updatePatients { patients in
            var timeline = patients[selectedPatientIndex].thoughts
            guard let parentIndex = timeline.firstIndex(where: { $0.id == parentThoughtID }) else { return false }

            var subthoughts = timeline[parentIndex].subthoughts
            guard let fromIndex = subthoughts.firstIndex(where: { $0.id == draggingSubthought.id }) else { return false }

            let destinationIndex: Int
            if let targetSubthought,
               let targetIndex = subthoughts.firstIndex(where: { $0.id == targetSubthought.id }),
               !targetSubthought.isCompleted {
                if targetIndex == fromIndex { return false }
                destinationIndex = targetIndex > fromIndex ? targetIndex + 1 : targetIndex
            } else {
                let pendingIndices = subthoughts.enumerated()
                    .filter { !$0.element.isCompleted && $0.element.id != draggingSubthought.id }
                    .map { $0.offset }
                destinationIndex = (pendingIndices.last ?? -1) + 1
            }

            guard destinationIndex != fromIndex && destinationIndex != fromIndex + 1 else { return false }

            subthoughts.move(fromOffsets: IndexSet(integer: fromIndex), toOffset: destinationIndex)
            let total = subthoughts.count
            for index in subthoughts.indices {
                subthoughts[index].sortIndex = Double(total - index)
            }
            timeline[parentIndex].subthoughts = subthoughts
            patients[selectedPatientIndex].thoughts = timeline
            updatedSubthoughts = subthoughts
            return true
        }

        if let updatedSubthoughts {
            let repository = self.repository
            sync {
                try await repository.upsertSubthoughts(updatedSubthoughts, thoughtID: parentThoughtID)
            }
        }
    }

    private func sortSubthoughts(_ subthoughts: [Subthought]) -> [Subthought] {
        let pending = subthoughts.filter { !$0.isCompleted }
        let completed = subthoughts
            .filter { $0.isCompleted }
            .sorted { lhs, rhs in
                let lhsDate = lhs.completedAt ?? lhs.createdAt
                let rhsDate = rhs.completedAt ?? rhs.createdAt
                return lhsDate > rhsDate
            }
        return pending + completed
    }

    @discardableResult
    private func updatePatients(_ mutate: (inout [Patient]) -> Bool) -> Bool {
        var updated = patients
        let didMutate = mutate(&updated)
        if didMutate {
            patients = updated
        }
        return didMutate
    }
}

struct SubthoughtSection {
    let kind: ThoughtKind
    let subthoughts: [Subthought]
}
