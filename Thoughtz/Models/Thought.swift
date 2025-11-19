import Foundation
import SwiftUI

struct Thought: Identifiable, Equatable {
    let id: UUID
    var text: String
    let createdAt: Date
    var isCompleted: Bool
    var completedAt: Date?
    var subthoughts: [Subthought]
    var sortIndex: Double

    init(
        id: UUID = UUID(),
        text: String,
        createdAt: Date = Date(),
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        subthoughts: [Subthought] = [],
        sortIndex: Double = Date().timeIntervalSinceReferenceDate
    ) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.subthoughts = subthoughts
        self.sortIndex = sortIndex
    }
}

struct Subthought: Identifiable, Equatable {
    let id: UUID
    var text: String
    let createdAt: Date
    var isCompleted: Bool
    var completedAt: Date?
    var kind: ThoughtKind
    var sortIndex: Double

    init(
        id: UUID = UUID(),
        text: String,
        createdAt: Date = Date(),
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        kind: ThoughtKind = .trigger,
        sortIndex: Double = Date().timeIntervalSinceReferenceDate
    ) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.kind = kind
        self.sortIndex = sortIndex
    }
}

enum ThoughtKind: String, CaseIterable, Equatable {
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
