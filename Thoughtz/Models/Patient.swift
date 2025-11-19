import Foundation

struct Patient: Identifiable, Equatable {
    let id: UUID
    var name: String
    var emoji: String
    var createdAt: Date
    var sortIndex: Double
    var thoughts: [Thought]

    init(
        id: UUID = UUID(),
        name: String,
        emoji: String,
        createdAt: Date = Date(),
        sortIndex: Double = Date().timeIntervalSinceReferenceDate,
        thoughts: [Thought] = []
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.createdAt = createdAt
        self.sortIndex = sortIndex
        self.thoughts = thoughts
    }
}
