import SwiftUI

enum EventTemplate: String, Identifiable, CaseIterable {
    case birthday, travel, game, concert
    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .birthday: return "День рождения"
        case .travel: return "Путешествие"
        case .game: return "Выход игры"
        case .concert: return "Концерт"
        }
    }

    var symbol: String {
        switch self {
        case .birthday: return "gift"
        case .travel: return "airplane"
        case .game: return "gamecontroller"
        case .concert: return "music.note"
        }
    }

    var theme: EventTheme {
        switch self {
        case .birthday: return .rose
        case .travel: return .aqua
        case .game: return .violet
        case .concert: return .peach
        }
    }

    var category: String {
        switch self {
        case .birthday, .concert: return "celebration"
        case .travel: return "travel"
        case .game: return "games"
        }
    }

    var reminders: Set<Int> {
        switch self {
        case .birthday, .travel: return [86_400, 0]
        case .game: return [3_600, 0]
        case .concert: return [86_400, 3_600]
        }
    }
}
