import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

#if os(macOS)
private let composerFieldBackground = Color(nsColor: .textBackgroundColor)
private let sheetBackground = Color(nsColor: .windowBackgroundColor)
#else
private let composerFieldBackground = Color(uiColor: .secondarySystemBackground)
private let sheetBackground = Color(uiColor: .systemBackground)
#endif

struct ContentView: View {
    @State private var draft = ""
    @State private var subthoughtDraft = ""
    @State private var previousSubthoughtDraft = ""
    @State private var subthoughtComposerKind: ThoughtKind = .trigger
    @State private var patients: [Patient] = Patient.samples
    @State private var selectedPatientID: Patient.ID? = Patient.samples.first?.id
    @State private var selectedThoughtID: Thought.ID?
    @State private var draggingThought: Thought?
    @State private var draggingSubthought: Subthought?
    @State private var draggingSubthoughtParentID: Thought.ID?
    @State private var isPresentingNewPatient = false
    @State private var newPatientName = ""
    @State private var newPatientEmoji = "🙂"
    @FocusState private var mainComposerIsFocused: Bool
    @FocusState private var subComposerIsFocused: Bool
    @FocusState private var newPatientNameIsFocused: Bool

    private let characterLimit = 140
    private let emojiSuggestions = [
        "🙂", "😀", "🫶", "🤍", "🔥", "🌿", "🌸", "🌼", "🌙", "🌊", "🌤", "🌵",
        "✨", "⚡️", "🎯", "🎧", "🎸", "📚", "🧠", "💡", "🎨", "🧘", "🥑", "☕️"
    ]
    private var isAtCharacterLimit: Bool { draft.count >= characterLimit }
    private var selectedPatient: Patient? {
        guard let selectedPatientID else { return nil }
        return patients.first { $0.id == selectedPatientID }
    }
    private var selectedTimeline: [Thought] {
        guard let selectedPatient else { return [] }
        return selectedPatient.thoughts
    }
    private var sortedTimeline: [Thought] {
        let pending = selectedTimeline.filter { !$0.isCompleted }
        let completed = selectedTimeline
            .filter { $0.isCompleted }
            .sorted { lhs, rhs in
                let lhsDate = lhs.completedAt ?? lhs.createdAt
                let rhsDate = rhs.completedAt ?? rhs.createdAt
                return lhsDate > rhsDate
            }
        return pending + completed
    }
    private var selectedThought: Thought? {
        selectedTimeline.first { $0.id == selectedThoughtID }
    }
    private var selectedThoughtsBinding: Binding<[Thought]>? {
        guard let selectedPatientID,
              let index = patients.firstIndex(where: { $0.id == selectedPatientID }) else { return nil }
        return Binding(
            get: { patients[index].thoughts },
            set: { patients[index].thoughts = $0 }
        )
    }
    private var selectedPatientIndex: Int? {
        guard let selectedPatientID else { return nil }
        return patients.firstIndex { $0.id == selectedPatientID }
    }
    private var canSaveNewPatient: Bool {
        !newPatientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        ZStack {
            HStack(alignment: .top, spacing: 10) {
                patientColumn
                Divider()
                    .frame(maxHeight: .infinity)
                    .overlay(Color.secondary.opacity(0.2))
                mainColumn
                Divider()
                    .frame(maxHeight: .infinity)
                    .overlay(Color.secondary.opacity(0.2))
                subColumn
            }
            .padding(.horizontal, 10)
            .padding(.vertical)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if isPresentingNewPatient {
                Color.black.opacity(0.25)
                    .ignoresSafeArea()
                    .onTapGesture(perform: dismissNewPatient)

                addPatientOverlay
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isPresentingNewPatient)
        .onAppear(perform: focusMainComposer)
    }

    private var patientColumn: some View {
        VStack(spacing: 12) {
            AddPatientButton(action: presentNewPatient)

            ScrollView {
                VStack(spacing: 14) {
                    ForEach(patients) { patient in
                        PatientStoryButton(
                            patient: patient,
                            isSelected: patient.id == selectedPatientID,
                            action: { selectPatient(patient) }
                        )
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(width: 70, alignment: .top)
    }

    private var addPatientOverlay: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Person")
                .font(.headline)

            HStack(spacing: 12) {
                EmojiAvatar(
                    emoji: newPatientEmoji,
                    size: 48,
                    strokeColor: Color.secondary.opacity(0.4),
                    strokeWidth: 1
                )

                VStack(alignment: .leading, spacing: 6) {
                    ZStack(alignment: .leading) {
                        if newPatientName.isEmpty {
                            Text("Name")
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 10)
                                .allowsHitTesting(false)
                        }
                        TextField("", text: $newPatientName)
                            .textFieldStyle(.plain)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .foregroundStyle(.primary)
                            .tint(.accentColor)
                            .focused($newPatientNameIsFocused)
                            .accessibilityLabel("Name")
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(composerFieldBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
                    )
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Emoji quick pick")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(emojiSuggestions, id: \.self) { emoji in
                            Button(action: {
                                newPatientEmoji = emoji
                            }) {
                                Text(emoji)
                                    .font(.title3)
                                    .padding(.vertical, 6)
                                    .padding(.horizontal, 10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(emoji == newPatientEmoji ? Color.accentColor.opacity(0.2) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack {
                Button("Cancel", role: .cancel, action: dismissNewPatient)
                    .buttonStyle(.bordered)

                Spacer()

                Button("Save", action: saveNewPatient)
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSaveNewPatient)
            }
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(sheetBackground)
                .shadow(radius: 20)
        )
        .frame(maxWidth: 320)
        .onAppear {
            DispatchQueue.main.async {
                newPatientNameIsFocused = true
            }
        }
        .onDisappear {
            newPatientNameIsFocused = false
        }
    }

    private var mainColumn: some View {
        VStack(spacing: 16) {
            let composerDisabled = selectedPatient == nil
            VStack(alignment: .leading, spacing: 8) {
                TextField("Share a thought", text: $draft)
                    .textFieldStyle(.plain)
                    .padding(.vertical, 10)
                    .padding(.leading, 12)
                    .padding(.trailing, 44)
                    .background(
                        RoundedRectangle(cornerRadius: 12)
                            .fill(composerFieldBackground)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(ThoughtKind.trigger.tintColor, lineWidth: 2)
                    )
                    .overlay(alignment: .trailing) {
                        Text(ThoughtKind.trigger.emoji)
                            .font(.title3)
                            .padding(.trailing, 12)
                            .accessibilityHidden(true)
                    }
                    .submitLabel(.send)
                    .focused($mainComposerIsFocused)
                    .onSubmit(postThought)
                    .onChange(of: draft) { newValue in
                        guard newValue.count <= characterLimit else {
                            draft = String(newValue.prefix(characterLimit))
                            return
                    }
                }
                .disabled(composerDisabled)
                .opacity(composerDisabled ? 0.5 : 1)
                if isAtCharacterLimit {
                    Text("Character limit reached (\(characterLimit)).")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            ScrollView {
                if let thoughtsBinding = selectedThoughtsBinding, !sortedTimeline.isEmpty {
                    LazyVStack(spacing: 0) {
                        ForEach(sortedTimeline) { thought in
                            mainRow(for: thought, timelineBinding: thoughtsBinding)
                            Divider()
                        }
                        Color.clear
                            .frame(height: 32)
                            .onDrop(
                                of: [UTType.plainText],
                                delegate: ThoughtDropDelegate(
                                    targetThought: nil,
                                    timeline: thoughtsBinding,
                                    draggingThought: $draggingThought
                                )
                            )
                    }
                } else if selectedPatient != nil {
                    VStack(spacing: 8) {
                        Image(systemName: "text.badge.plus")
                            .font(.title)
                            .foregroundStyle(.secondary)
                        Text("No thoughts yet")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("Share a thought for this person to get started.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "person.crop.circle")
                            .font(.title)
                            .foregroundStyle(.secondary)
                        Text("No person selected")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text("Pick someone on the left to see their thoughts.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 40)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func mainRow(for thought: Thought, timelineBinding: Binding<[Thought]>) -> some View {
        let row = ThoughtRow(
            thought: thought,
            isSelected: thought.id == selectedThoughtID,
            selectThought: { selectThought(thought) },
            toggleCompletion: { toggleCompletion(thought) },
            deleteThought: { deleteThought(thought) },
            supportsReorder: !thought.isCompleted
        )

        if thought.isCompleted {
            row
        } else {
            row
                .onDrag {
                    draggingThought = thought
                    return NSItemProvider(object: thought.id.uuidString as NSString)
                }
                .onDrop(
                    of: [UTType.plainText],
                    delegate: ThoughtDropDelegate(
                        targetThought: thought,
                        timeline: timelineBinding,
                        draggingThought: $draggingThought
                    )
                )
        }
    }

    private var subColumn: some View {
        let composerDisabled = selectedThought == nil

        return VStack(spacing: 16) {
            TextField("", text: $subthoughtDraft)
                .textFieldStyle(.plain)
                .padding(.vertical, 10)
                .padding(.leading, 12)
                .padding(.trailing, 44)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(composerFieldBackground)
                )
                .overlay(alignment: .leading) {
                    if subthoughtDraft.isEmpty {
                        TypeBadge(kind: subthoughtComposerKind)
                            .padding(.leading, 12)
                            .allowsHitTesting(false)
                    }
                }
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            subthoughtComposerKind.tintColor.opacity(composerDisabled ? 0.4 : 1),
                            lineWidth: 2
                        )
                )
                .overlay(alignment: .trailing) {
                    Text(subthoughtComposerKind.emoji)
                        .font(.title3)
                        .padding(.trailing, 12)
                        .accessibilityHidden(true)
                }
                .disabled(composerDisabled)
                .opacity(composerDisabled ? 0.5 : 1)
                .submitLabel(.return)
                .focused($subComposerIsFocused)
                .onSubmit(postSubthought)
                .accessibilityValue("Type: \(subthoughtComposerKind.displayName)")
                .accessibilityLabel("Add a subthought")
                .animation(.easeInOut(duration: 0.15), value: subthoughtComposerKind)
                .onChange(of: subthoughtDraft) { newValue in
                    handleNumericShortcutIfNeeded(newValue)
                }

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let thought = selectedThought,
                       let thoughtsBinding = selectedThoughtsBinding {
                        let sections = subthoughtSections(for: thought)
                        ForEach(Array(sections.indices), id: \.self) { index in
                            let section = sections[index]
                            SubthoughtSectionHeader(kind: section.kind)
                                .padding(.horizontal, 8)
                                .padding(.top, index == 0 ? 0 : 16)
                                .padding(.bottom, 4)

                            ForEach(section.subthoughts) { subthought in
                                subthoughtRow(subthought, in: thought, timelineBinding: thoughtsBinding)
                                Divider()
                            }
                        }
                        Color.clear
                            .frame(height: 32)
                            .onDrop(
                                of: [UTType.plainText],
                                delegate: SubthoughtDropDelegate(
                                    targetSubthought: nil,
                                    parentThoughtID: thought.id,
                                    timeline: thoughtsBinding,
                                    draggingSubthought: $draggingSubthought,
                                    draggingParentID: $draggingSubthoughtParentID
                                )
                            )
                    } else if selectedPatient == nil {
                        VStack(spacing: 8) {
                            Image(systemName: "person.3")
                                .font(.title)
                                .foregroundStyle(.secondary)
                            Text("Select a person")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Pick someone on the left to explore their thoughts.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "square.and.pencil")
                                .font(.title)
                                .foregroundStyle(.secondary)
                            Text("No thought selected")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Pick a thought in the middle column to see its subthoughts.")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.top, 40)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func subthoughtRow(
        _ subthought: Subthought,
        in thought: Thought,
        timelineBinding: Binding<[Thought]>
    ) -> some View {
        let allowsReorder = subthought.kind != .insight && !subthought.isCompleted
        let row = SubthoughtRow(
            subthought: subthought,
            toggleCompletion: { toggleSubthought(subthought, in: thought) },
            deleteSubthought: { deleteSubthought(subthought, in: thought) },
            supportsReorder: allowsReorder
        )

        if allowsReorder {
            row
                .onDrag {
                    draggingSubthought = subthought
                    draggingSubthoughtParentID = thought.id
                    return NSItemProvider(object: subthought.id.uuidString as NSString)
                }
                .onDrop(
                    of: [UTType.plainText],
                    delegate: SubthoughtDropDelegate(
                        targetSubthought: subthought,
                        parentThoughtID: thought.id,
                        timeline: timelineBinding,
                        draggingSubthought: $draggingSubthought,
                        draggingParentID: $draggingSubthoughtParentID
                    )
                )
        } else {
            row
        }
    }

    private func postThought() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard let patientIndex = selectedPatientIndex else { return }

        patients[patientIndex].thoughts.insert(Thought(text: trimmed), at: 0)
        draft = ""
        focusMainComposer()
    }

    private func deleteThought(_ thought: Thought) {
        guard let patientIndex = selectedPatientIndex else { return }

        patients[patientIndex].thoughts.removeAll { $0.id == thought.id }
        if selectedThoughtID == thought.id {
            selectedThoughtID = nil
            subthoughtDraft = ""
            subComposerIsFocused = false
        }
    }

    private func presentNewPatient() {
        newPatientName = ""
        newPatientEmoji = "🙂"
        mainComposerIsFocused = false
        subComposerIsFocused = false
        isPresentingNewPatient = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            newPatientNameIsFocused = true
        }
    }

    private func dismissNewPatient() {
        isPresentingNewPatient = false
        newPatientNameIsFocused = false
    }

    private func saveNewPatient() {
        let trimmedName = newPatientName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        let emoji = newPatientEmoji.trimmingCharacters(in: .whitespacesAndNewlines)
        let sanitizedEmoji = emoji.isEmpty ? "🙂" : emoji

        let patient = Patient(name: trimmedName, emoji: sanitizedEmoji)
        patients.insert(patient, at: 0)
        selectedPatientID = patient.id
        selectedThoughtID = nil
        subthoughtDraft = ""
        draft = ""
        dismissNewPatient()
        focusMainComposer()
    }

    private func selectPatient(_ patient: Patient) {
        selectedPatientID = patient.id
        selectedThoughtID = nil
        subthoughtDraft = ""
        subComposerIsFocused = false
        focusMainComposer()
    }

    private func toggleCompletion(_ thought: Thought) {
        guard let patientIndex = selectedPatientIndex,
              let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }) else { return }

        patients[patientIndex].thoughts[thoughtIndex].isCompleted.toggle()
        let isCompleted = patients[patientIndex].thoughts[thoughtIndex].isCompleted
        patients[patientIndex].thoughts[thoughtIndex].completedAt = isCompleted ? Date() : nil
    }

    private func selectThought(_ thought: Thought) {
        if selectedThoughtID == thought.id {
            selectedThoughtID = nil
            subthoughtDraft = ""
            subComposerIsFocused = false
            focusMainComposer()
        } else {
            selectedThoughtID = thought.id
            focusSubComposer()
        }
    }

    private func postSubthought() {
        guard let selectedThoughtID,
              let patientIndex = selectedPatientIndex,
              let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == selectedThoughtID }) else { return }
        let trimmed = subthoughtDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        patients[patientIndex].thoughts[thoughtIndex].subthoughts.insert(
            Subthought(text: trimmed, kind: subthoughtComposerKind),
            at: 0
        )
        subthoughtDraft = ""
        focusSubComposer()
    }

    private func deleteSubthought(_ subthought: Subthought, in thought: Thought) {
        guard let patientIndex = selectedPatientIndex,
              let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }) else { return }

        patients[patientIndex].thoughts[thoughtIndex].subthoughts.removeAll { $0.id == subthought.id }
    }

    private func toggleSubthought(_ subthought: Subthought, in thought: Thought) {
        guard let patientIndex = selectedPatientIndex,
              let thoughtIndex = patients[patientIndex].thoughts.firstIndex(where: { $0.id == thought.id }),
              let subIndex = patients[patientIndex].thoughts[thoughtIndex].subthoughts.firstIndex(where: { $0.id == subthought.id }) else { return }

        patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].isCompleted.toggle()
        let isCompleted = patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].isCompleted
        patients[patientIndex].thoughts[thoughtIndex].subthoughts[subIndex].completedAt = isCompleted ? Date() : nil
    }

    private func subthoughtSections(for thought: Thought) -> [SubthoughtSection] {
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

    private func handleNumericShortcutIfNeeded(_ newValue: String) {
        let fieldWasEmpty = previousSubthoughtDraft.isEmpty
        defer { previousSubthoughtDraft = newValue }

        guard fieldWasEmpty,
              newValue.count == 1,
              let digit = newValue.first,
              let kind = ThoughtKind.shortcut(digit) else { return }

        subthoughtComposerKind = kind
        subthoughtDraft = ""
    }

    private func focusMainComposer() {
        DispatchQueue.main.async {
            mainComposerIsFocused = true
        }
    }

    private func focusSubComposer() {
        DispatchQueue.main.async {
            subComposerIsFocused = true
        }
    }
}

private struct ThoughtRow: View {
    let thought: Thought
    let isSelected: Bool
    let selectThought: () -> Void
    let toggleCompletion: () -> Void
    let deleteThought: () -> Void
    let supportsReorder: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: toggleCompletion) {
                Image(systemName: thought.isCompleted ? "checkmark.square.fill" : "square")
                    .foregroundStyle(ThoughtKind.trigger.tintColor)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(thought.isCompleted ? "Mark as not done" : "Mark as done")

            Text(thought.text)
                .font(.body)
                .strikethrough(thought.isCompleted)
                .foregroundStyle(thought.isCompleted ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .opacity(supportsReorder ? 1 : 0)
                .accessibilityHidden(true)

            Button(role: .destructive, action: deleteThought) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete thought")
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.clear)
        )
        .overlay(alignment: .leading) {
            if isSelected {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 3)
                    .cornerRadius(1.5)
                    .padding(.vertical, 4)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: selectThought)
    }
}

private struct SubthoughtRow: View {
    let subthought: Subthought
    let toggleCompletion: () -> Void
    let deleteSubthought: () -> Void
    let supportsReorder: Bool

    var body: some View {
        let isInsight = subthought.kind == .insight
        let showsCompletedState = isInsight || subthought.isCompleted
        let shouldStrikethrough = subthought.isCompleted && !isInsight

        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: toggleCompletion) {
                Image(systemName: showsCompletedState ? "checkmark.square.fill" : "square")
                    .foregroundStyle(subthought.kind.tintColor)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(subthought.isCompleted ? "Mark as not done" : "Mark as done")

            Text(subthought.text)
                .font(.body)
                .strikethrough(shouldStrikethrough)
                .foregroundStyle(subthought.isCompleted ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .opacity(supportsReorder ? 1 : 0)
                .accessibilityHidden(true)

            Button(role: .destructive, action: deleteSubthought) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete subthought")
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 8)
    }
}

private struct SubthoughtSection {
    let kind: ThoughtKind
    let subthoughts: [Subthought]
}

private struct SubthoughtSectionHeader: View {
    let kind: ThoughtKind

    var body: some View {
        HStack {
            Text(kind.sectionTitle)
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .accessibilityAddTraits(.isHeader)
    }
}

private struct TypeBadge: View {
    let kind: ThoughtKind

    var body: some View {
        Text(kind.displayName)
            .font(.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(kind.tintColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(kind.tintColor.opacity(0.12))
            .clipShape(Capsule())
    }
}

private struct PatientStoryButton: View {
    let patient: Patient
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
                VStack(spacing: 8) {
                    EmojiAvatar(
                        emoji: patient.emoji,
                        size: 42,
                        strokeColor: isSelected ? Color.accentColor : Color.secondary.opacity(0.4),
                        strokeWidth: isSelected ? 2.5 : 1.2
                    )
                    Text(patient.name)
                        .font(.caption)
                        .fontWeight(isSelected ? .semibold : .regular)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(width: 70)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct AddPatientButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1.2)
                        .background(Circle().fill(Color.secondary.opacity(0.08)))
                        .frame(width: 42, height: 42)
                    Image(systemName: "plus")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
                Text("Add")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .frame(width: 70)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct Patient: Identifiable, Equatable {
    let id = UUID()
    let name: String
    let emoji: String
    var thoughts: [Thought]

    init(name: String, emoji: String, thoughts: [Thought] = []) {
        self.name = name
        self.emoji = emoji
        self.thoughts = thoughts
    }
}

private struct EmojiAvatar: View {
    let emoji: String
    var size: CGFloat = 48
    var strokeColor: Color = Color.secondary.opacity(0.4)
    var strokeWidth: CGFloat = 1
    var fillColor: Color = Color.secondary.opacity(0.08)

    private var displayEmoji: String {
        let trimmed = emoji.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "🙂" : trimmed
    }

    var body: some View {
        Circle()
            .fill(fillColor)
            .overlay(
                Circle()
                    .strokeBorder(strokeColor, lineWidth: strokeWidth)
            )
            .frame(width: size, height: size)
            .overlay {
                GeometryReader { proxy in
                    Text(displayEmoji)
                        .font(.system(size: size * 0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

private struct Thought: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let createdAt: Date
    var isCompleted: Bool
    var completedAt: Date?
    var subthoughts: [Subthought]

    init(
        text: String,
        createdAt: Date = Date(),
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        subthoughts: [Subthought] = []
    ) {
        self.text = text
        self.createdAt = createdAt
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.subthoughts = subthoughts
    }
}

private struct Subthought: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let createdAt: Date
    var isCompleted: Bool
    var completedAt: Date?
    var kind: ThoughtKind

    init(
        text: String,
        createdAt: Date = Date(),
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        kind: ThoughtKind = .trigger
    ) {
        self.text = text
        self.createdAt = createdAt
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.kind = kind
    }
}

private extension Patient {
    static let samples: [Patient] = [
        Patient(
            name: "Ana",
            emoji: "🌿",
            thoughts: [
                Thought(
                    text: "Talked through morning anxiety triggers",
                    subthoughts: [
                        Subthought(text: "Breathing exercise before coffee", kind: .prompt),
                        Subthought(text: "Anxiety dropped after walk", kind: .insight)
                    ]
                ),
                Thought(
                    text: "Prep for upcoming presentation",
                    subthoughts: [
                        Subthought(text: "Outline story arc", kind: .prompt)
                    ]
                )
            ]
        ),
        Patient(
            name: "Luis",
            emoji: "🎸",
            thoughts: [
                Thought(
                    text: "Reflect on rehearsal feedback",
                    subthoughts: [
                        Subthought(text: "Noticed tension on second verse", kind: .insight),
                        Subthought(text: "Try slower warmup", kind: .prompt)
                    ]
                )
            ]
        ),
        Patient(
            name: "Maya",
            emoji: "✨",
            thoughts: [
                Thought(
                    text: "Celebrate small wins this week",
                    subthoughts: [
                        Subthought(text: "Shared gratitude note", kind: .trigger),
                        Subthought(text: "Client call felt calmer", kind: .insight)
                    ]
                )
            ]
        )
    ]
}

private enum ThoughtKind: CaseIterable, Equatable {
    case trigger
    case insight
    case prompt

    var displayName: String {
        switch self {
        case .trigger:
            return "Trigger"
        case .insight:
            return "Insight"
        case .prompt:
            return "Prompt"
        }
    }

    var emoji: String {
        switch self {
        case .trigger:
            return "🔥"
        case .insight:
            return "🔷"
        case .prompt:
            return "⚡️"
        }
    }

    var tintColor: Color {
        switch self {
        case .trigger:
            return Color(red: 0.93, green: 0.24, blue: 0.21)
        case .insight:
            return Color(red: 0.15, green: 0.45, blue: 0.84)
        case .prompt:
            return Color(red: 0.96, green: 0.75, blue: 0.25)
        }
    }

    var sectionTitle: String {
        switch self {
        case .trigger:
            return "Triggers"
        case .insight:
            return "Insights"
        case .prompt:
            return "Prompts"
        }
    }

    static func shortcut(_ digit: Character) -> ThoughtKind? {
        switch digit {
        case "1":
            return .trigger
        case "2":
            return .insight
        case "3":
            return .prompt
        default:
            return nil
        }
    }
}

private struct ThoughtDropDelegate: DropDelegate {
    let targetThought: Thought?
    @Binding var timeline: [Thought]
    @Binding var draggingThought: Thought?

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func validateDrop(info: DropInfo) -> Bool {
        draggingThought != nil
    }

    func dropEntered(info: DropInfo) {
        guard let draggingThought else { return }
        guard !draggingThought.isCompleted else { return }
        if let targetThought, targetThought.isCompleted { return }
        guard let fromIndex = timeline.firstIndex(where: { $0.id == draggingThought.id }) else { return }

        let destinationIndex: Int
        if let targetThought,
           let targetIndex = timeline.firstIndex(where: { $0.id == targetThought.id }) {
            if targetIndex == fromIndex { return }
            destinationIndex = targetIndex > fromIndex ? targetIndex + 1 : targetIndex
        } else {
            let pendingIndices = timeline.enumerated()
                .filter { !$0.element.isCompleted && $0.element.id != draggingThought.id }
                .map { $0.offset }
            destinationIndex = (pendingIndices.last ?? -1) + 1
        }

        guard destinationIndex != fromIndex && destinationIndex != fromIndex + 1 else { return }

        withAnimation(.easeInOut(duration: 0.15)) {
            timeline.move(fromOffsets: IndexSet(integer: fromIndex), toOffset: destinationIndex)
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingThought = nil
        return true
    }

}

private struct SubthoughtDropDelegate: DropDelegate {
    let targetSubthought: Subthought?
    let parentThoughtID: Thought.ID
    @Binding var timeline: [Thought]
    @Binding var draggingSubthought: Subthought?
    @Binding var draggingParentID: Thought.ID?

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func validateDrop(info: DropInfo) -> Bool {
        draggingSubthought != nil && draggingParentID == parentThoughtID
    }

    func dropEntered(info: DropInfo) {
        guard let draggingSubthought,
              let draggingParentID,
              draggingParentID == parentThoughtID,
              !draggingSubthought.isCompleted else { return }
        guard let parentIndex = timeline.firstIndex(where: { $0.id == parentThoughtID }) else { return }

        var subthoughts = timeline[parentIndex].subthoughts
        guard let fromIndex = subthoughts.firstIndex(where: { $0.id == draggingSubthought.id }) else { return }

        let destinationIndex: Int
        if let targetSubthought,
           let targetIndex = subthoughts.firstIndex(where: { $0.id == targetSubthought.id }),
           !targetSubthought.isCompleted {
            if targetIndex == fromIndex { return }
            destinationIndex = targetIndex > fromIndex ? targetIndex + 1 : targetIndex
        } else {
            let pendingIndices = subthoughts.enumerated()
                .filter { !$0.element.isCompleted && $0.element.id != draggingSubthought.id }
                .map { $0.offset }
            destinationIndex = (pendingIndices.last ?? -1) + 1
        }

        guard destinationIndex != fromIndex && destinationIndex != fromIndex + 1 else { return }

        withAnimation(.easeInOut(duration: 0.15)) {
            subthoughts.move(fromOffsets: IndexSet(integer: fromIndex), toOffset: destinationIndex)
            timeline[parentIndex].subthoughts = subthoughts
        }
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingSubthought = nil
        draggingParentID = nil
        return true
    }
}

#Preview {
    ContentView()
}
