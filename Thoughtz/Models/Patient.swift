import Foundation

struct Patient: Identifiable, Equatable {
    let id: UUID
    var name: String
    var emoji: String
    var thoughts: [Thought]

    init(id: UUID = UUID(), name: String, emoji: String, thoughts: [Thought] = []) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.thoughts = thoughts
    }
}

extension Patient {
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
