import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import AppKit
#else
import UIKit
#endif

#if os(macOS)
private let composerFieldBackground = Color(nsColor: .textBackgroundColor)
#else
private let composerFieldBackground = Color(uiColor: .secondarySystemBackground)
#endif

struct ContentView: View {
    @State private var draft = ""
    @State private var subthoughtDraft = ""
    @State private var previousSubthoughtDraft = ""
    @State private var subthoughtComposerKind: ThoughtKind = .trigger
    @State private var timeline: [Thought] = []
    @State private var selectedThoughtID: Thought.ID?
    @State private var draggingThought: Thought?
    @State private var draggingSubthought: Subthought?
    @State private var draggingSubthoughtParentID: Thought.ID?
    @FocusState private var mainComposerIsFocused: Bool
    @FocusState private var subComposerIsFocused: Bool

    private let characterLimit = 140
    private var isAtCharacterLimit: Bool { draft.count >= characterLimit }
    private var sortedTimeline: [Thought] {
        let pending = timeline.filter { !$0.isCompleted }
        let completed = timeline
            .filter { $0.isCompleted }
            .sorted { lhs, rhs in
                let lhsDate = lhs.completedAt ?? lhs.createdAt
                let rhsDate = rhs.completedAt ?? rhs.createdAt
                return lhsDate > rhsDate
            }
        return pending + completed
    }
    private var selectedThought: Thought? {
        timeline.first { $0.id == selectedThoughtID }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            mainColumn
            Divider()
                .frame(maxHeight: .infinity)
                .overlay(Color.secondary.opacity(0.2))
            subColumn
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear(perform: focusMainComposer)
    }

    private var mainColumn: some View {
        VStack(spacing: 16) {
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
                if isAtCharacterLimit {
                    Text("Character limit reached (\(characterLimit)).")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(sortedTimeline) { thought in
                        mainRow(for: thought)
                        Divider()
                    }
                    Color.clear
                        .frame(height: 32)
                        .onDrop(
                            of: [UTType.plainText],
                            delegate: ThoughtDropDelegate(
                                targetThought: nil,
                                timeline: $timeline,
                                draggingThought: $draggingThought
                            )
                        )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }

    @ViewBuilder
    private func mainRow(for thought: Thought) -> some View {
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
                        timeline: $timeline,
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
                    if let thought = selectedThought {
                        let sections = subthoughtSections(for: thought)
                        ForEach(Array(sections.indices), id: \.self) { index in
                            let section = sections[index]
                            SubthoughtSectionHeader(kind: section.kind)
                                .padding(.horizontal, 8)
                                .padding(.top, index == 0 ? 0 : 16)
                                .padding(.bottom, 4)

                            ForEach(section.subthoughts) { subthought in
                                subthoughtRow(subthought, in: thought)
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
                                    timeline: $timeline,
                                    draggingSubthought: $draggingSubthought,
                                    draggingParentID: $draggingSubthoughtParentID
                                )
                            )
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "square.and.pencil")
                                .font(.title)
                                .foregroundStyle(.secondary)
                            Text("No thought selected")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Pick a thought on the left to see its subthoughts.")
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
    private func subthoughtRow(_ subthought: Subthought, in thought: Thought) -> some View {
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
                        timeline: $timeline,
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

        timeline.insert(Thought(text: trimmed), at: 0)
        draft = ""
        focusMainComposer()
    }

    private func deleteThought(_ thought: Thought) {
        timeline.removeAll { $0.id == thought.id }
        if selectedThoughtID == thought.id {
            selectedThoughtID = nil
            subthoughtDraft = ""
            subComposerIsFocused = false
        }
    }

    private func toggleCompletion(_ thought: Thought) {
        guard let index = timeline.firstIndex(where: { $0.id == thought.id }) else { return }
        timeline[index].isCompleted.toggle()
        timeline[index].completedAt = timeline[index].isCompleted ? Date() : nil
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
        guard let selectedThoughtID else { return }
        let trimmed = subthoughtDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard let index = timeline.firstIndex(where: { $0.id == selectedThoughtID }) else { return }

        timeline[index].subthoughts.insert(
            Subthought(text: trimmed, kind: subthoughtComposerKind),
            at: 0
        )
        subthoughtDraft = ""
        focusSubComposer()
    }

    private func deleteSubthought(_ subthought: Subthought, in thought: Thought) {
        guard let thoughtIndex = timeline.firstIndex(where: { $0.id == thought.id }) else { return }
        timeline[thoughtIndex].subthoughts.removeAll { $0.id == subthought.id }
    }

    private func toggleSubthought(_ subthought: Subthought, in thought: Thought) {
        guard let thoughtIndex = timeline.firstIndex(where: { $0.id == thought.id }) else { return }
        guard let subIndex = timeline[thoughtIndex].subthoughts.firstIndex(where: { $0.id == subthought.id }) else { return }
        timeline[thoughtIndex].subthoughts[subIndex].isCompleted.toggle()
        timeline[thoughtIndex].subthoughts[subIndex].completedAt = timeline[thoughtIndex].subthoughts[subIndex].isCompleted ? Date() : nil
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
