import SwiftUI

struct ContentView: View {
    @State private var draft = ""
    @State private var timeline: [Thought] = []
    @FocusState private var composerIsFocused: Bool

    private let characterLimit = 140
    private var isAtCharacterLimit: Bool { draft.count >= characterLimit }
    private var sortedTimeline: [Thought] {
        timeline.sorted { lhs, rhs in
            switch (lhs.isCompleted, rhs.isCompleted) {
            case (false, true):
                return true
            case (true, false):
                return false
            case (false, false):
                return lhs.createdAt > rhs.createdAt
            case (true, true):
                let lhsDate = lhs.completedAt ?? lhs.createdAt
                let rhsDate = rhs.completedAt ?? rhs.createdAt
                return lhsDate > rhsDate
            }
        }
    }

    var body: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Share a thought", text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .submitLabel(.send)
                    .focused($composerIsFocused)
                    .onSubmit(postThought)
                    .onChange(of: draft) { newValue in
                        guard newValue.count > characterLimit else { return }
                        draft = String(newValue.prefix(characterLimit))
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
                        ThoughtRow(
                            thought: thought,
                            toggleCompletion: { toggleCompletion(thought) },
                            deleteThought: { deleteThought(thought) }
                        )
                        Divider()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear(perform: focusComposer)
    }

    private func postThought() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        timeline.insert(Thought(text: trimmed), at: 0)
        draft = ""
        focusComposer()
    }
    
    private func deleteThought(_ thought: Thought) {
        timeline.removeAll { $0.id == thought.id }
    }
    
    private func toggleCompletion(_ thought: Thought) {
        guard let index = timeline.firstIndex(where: { $0.id == thought.id }) else { return }
        timeline[index].isCompleted.toggle()
        timeline[index].completedAt = timeline[index].isCompleted ? Date() : nil
    }
    
    private func focusComposer() {
        DispatchQueue.main.async {
            composerIsFocused = true
        }
    }
}

private struct ThoughtRow: View {
    let thought: Thought
    let toggleCompletion: () -> Void
    let deleteThought: () -> Void
    
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button(action: toggleCompletion) {
                Image(systemName: thought.isCompleted ? "checkmark.square.fill" : "square")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(thought.isCompleted ? "Mark as not done" : "Mark as done")
            
            Text(thought.text)
                .font(.body)
                .strikethrough(thought.isCompleted)
                .foregroundStyle(thought.isCompleted ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            Button(role: .destructive, action: deleteThought) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Delete thought")
        }
        .padding(.vertical, 8)
    }
}

private struct Thought: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let createdAt: Date
    var isCompleted: Bool
    var completedAt: Date?
    
    init(text: String, createdAt: Date = Date(), isCompleted: Bool = false, completedAt: Date? = nil) {
        self.text = text
        self.createdAt = createdAt
        self.isCompleted = isCompleted
        self.completedAt = completedAt
    }
}

#Preview {
    ContentView()
}
