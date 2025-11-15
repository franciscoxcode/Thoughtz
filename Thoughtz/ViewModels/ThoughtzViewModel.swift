import Foundation
import Combine
import SwiftUI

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

    let characterLimit = 140
    let emojiSuggestions: [String] = [
        "🙂", "😀", "🫶", "🤍", "🔥", "🌿", "🌸", "🌼", "🌙", "🌊", "🌤", "🌵",
        "✨", "⚡️", "🎯", "🎧", "🎸", "📚", "🧠", "💡", "🎨", "🧘", "🥑", "☕️"
    ]

    private var previousSubthoughtDraft: String = ""

    init(patients: [Patient] = Patient.samples) {
        self.patients = patients
        self.selectedPatientID = patients.first?.id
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

        let patient = Patient(name: trimmedName, emoji: sanitizedEmoji)
        patients.insert(patient, at: 0)
        selectedPatientID = patient.id
        selectedThoughtID = nil
        subthoughtDraft = ""
        draft = ""
        newPatientName = ""
        newPatientEmoji = "🙂"
        isPresentingNewPatient = false
        return true
    }

    func selectPatient(_ patient: Patient) {
        selectedPatientID = patient.id
        selectedThoughtID = nil
        subthoughtDraft = ""
    }

    @discardableResult
    func postThought() -> Bool {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard let selectedPatientID else { return false }

        var didPost = false
        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }) else { return false }
            patients[patientIndex].thoughts.insert(Thought(text: trimmed), at: 0)
            didPost = true
            return true
        }

        if didPost {
            draft = ""
        }
        return didPost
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
    }

    func toggleCompletion(_ thought: Thought) {
        guard let selectedPatientID else { return }

        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].isCompleted.toggle()
            let isCompleted = patients[patientIndex].thoughts[thoughtIndex].isCompleted
            patients[patientIndex].thoughts[thoughtIndex].completedAt = isCompleted ? Date() : nil
            return true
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

        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thoughtID }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].text = trimmed
            return true
        }
    }

    @discardableResult
    func postSubthought() -> Bool {
        guard let selectedThoughtID,
              let selectedPatientID else { return false }
        let trimmed = subthoughtDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        var didPost = false
        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == selectedThoughtID }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].subthoughts.insert(
                Subthought(text: trimmed, kind: subthoughtComposerKind),
                at: 0
            )
            didPost = true
            return true
        }

        if didPost {
            subthoughtDraft = ""
        }
        return didPost
    }

    func deleteSubthought(_ subthought: Subthought, in thought: Thought) {
        guard let selectedPatientID else { return }

        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].subthoughts.removeAll { $0.id == subthought.id }
            return true
        }
    }

    func toggleSubthought(_ subthought: Subthought, in thought: Thought) {
        guard let selectedPatientID else { return }

        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }),
                  let subIndex = patients[patientIndex].thoughts[thoughtIndex].subthoughts.firstIndex(where: { $0.id == subthought.id }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].isCompleted.toggle()
            let isCompleted = patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].isCompleted
            patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].completedAt = isCompleted ? Date() : nil
            return true
        }
    }

    func updateSubthought(_ subthoughtID: Subthought.ID, in thought: Thought.ID, newText: String) {
        let trimmed = newText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let selectedPatientID else { return }

        updatePatients { patients in
            guard let patientIndex = patients.firstIndex(where: { $0.id == selectedPatientID }),
                  let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought }),
                  let subIndex = patients[patientIndex].thoughts[thoughtIndex].subthoughts.firstIndex(where: { $0.id == subthoughtID }) else { return false }
            patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].text = trimmed
            return true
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
        guard let selectedPatientIndex else { return }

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
            patients[selectedPatientIndex].thoughts = timeline
            return true
        }
    }

    func reorderSubthoughts(draggingSubthought: Subthought, targetSubthought: Subthought?, parentThoughtID: Thought.ID) {
        guard let selectedPatientIndex else { return }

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
            timeline[parentIndex].subthoughts = subthoughts
            patients[selectedPatientIndex].thoughts = timeline
            return true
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
