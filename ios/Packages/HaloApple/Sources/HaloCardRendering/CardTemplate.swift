import Foundation
import HaloDomain

/// A ready-made card in the designer's gallery (CARDS FR-C1). Presentation data: what the designer fills in when one is picked.
/// `title` and `description` are the English values that go into the card (D129: what is sent doesn't depend on the sender's
/// language); `localizedTitle` and `localizedDescription` are what the gallery shows the sender.
public struct CardTemplate: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let description: String
    public let category: CardModule.Category
    public let artwork: CardArtwork
    public let emoji: String

    public var isCustom: Bool { id == Self.customID }

    public static let customID = "custom"

    /// A blank card: the sender writes everything.
    public static let custom = CardTemplate(id: customID, title: "", description: "", category: .gift, artwork: .rose, emoji: "🎁")

    /// The gallery, in the order it is shown; `custom` comes first.
    public static let all: [CardTemplate] = [custom] + presets

    public static func template(id: String) -> CardTemplate? { all.first { $0.id == id } }

    public static let presets: [CardTemplate] = [
        CardTemplate(id: "breakfast_in_bed", title: "Breakfast in bed", description: "I'll bring you breakfast in bed, just the way you like it.",  // l10n:exempt: card content sent to other clients
                     category: .service, artwork: .sunrise, emoji: "🥐"),
        CardTemplate(id: "movie_night", title: "Movie night", description: "You pick the film, I bring the snacks and the blanket.",  // l10n:exempt: card content sent to other clients
                     category: .experience, artwork: .midnight, emoji: "🎬"),
        CardTemplate(id: "massage", title: "A massage", description: "Thirty minutes of shoulders, back and no complaints.",  // l10n:exempt: card content sent to other clients
                     category: .service, artwork: .aurora, emoji: "💆"),
        CardTemplate(id: "day_off_chores", title: "Day off chores", description: "One whole day without a single chore. I've got them all.",  // l10n:exempt: card content sent to other clients
                     category: .privilege, artwork: .gold, emoji: "🧹"),
        CardTemplate(id: "coffee_on_me", title: "Coffee on me", description: "Your next coffee is on me, wherever and whenever.",  // l10n:exempt: card content sent to other clients
                     category: .gift, artwork: .paper, emoji: "☕️"),
        CardTemplate(id: "adventure_day", title: "Adventure day", description: "A day out somewhere new. Wear comfortable shoes.",  // l10n:exempt: card content sent to other clients
                     category: .challenge, artwork: .forest, emoji: "🧭"),
        CardTemplate(id: "mystery_surprise", title: "Mystery surprise", description: "I'll plan something. You won't know what until it happens.",  // l10n:exempt: card content sent to other clients
                     category: .mystery, artwork: .nebula, emoji: "🎁"),
        CardTemplate(id: "best_friend_pass", title: "Best-friend pass", description: "One favour, no questions asked. I've got your back.",  // l10n:exempt: card content sent to other clients
                     category: .friendship, artwork: .confetti, emoji: "🫶"),
        CardTemplate(id: "skip_the_dishes", title: "Skip the dishes", description: "Good for one night off washing up.",  // l10n:exempt: card content sent to other clients
                     category: .privilege, artwork: .ocean, emoji: "🍽️"),
        CardTemplate(id: "choose_the_restaurant", title: "Choose the restaurant", description: "You decide where we eat. No vetoes.",  // l10n:exempt: card content sent to other clients
                     category: .privilege, artwork: .sunrise, emoji: "🍜"),
        CardTemplate(id: "road_trip", title: "Road trip", description: "A weekend drive, a playlist you choose and a destination we find on the way.",  // l10n:exempt: card content sent to other clients
                     category: .experience, artwork: .aurora, emoji: "🚗"),
        CardTemplate(id: "thirty_minutes", title: "Thirty minutes of my time", description: "Thirty minutes of my full attention, for anything you like.",  // l10n:exempt: card content sent to other clients
                     category: .time, artwork: .midnight, emoji: "⏳"),
    ]

    /// The gallery tile's title in the sender's language.
    public var localizedTitle: String {
        switch id {
        case "breakfast_in_bed": String(localized: "Breakfast in bed", bundle: .module)
        case "movie_night": String(localized: "Movie night", bundle: .module)
        case "massage": String(localized: "A massage", bundle: .module)
        case "day_off_chores": String(localized: "Day off chores", bundle: .module)
        case "coffee_on_me": String(localized: "Coffee on me", bundle: .module)
        case "adventure_day": String(localized: "Adventure day", bundle: .module)
        case "mystery_surprise": String(localized: "Mystery surprise", bundle: .module)
        case "best_friend_pass": String(localized: "Best-friend pass", bundle: .module)
        case "skip_the_dishes": String(localized: "Skip the dishes", bundle: .module)
        case "choose_the_restaurant": String(localized: "Choose the restaurant", bundle: .module)
        case "road_trip": String(localized: "Road trip", bundle: .module)
        case "thirty_minutes": String(localized: "Thirty minutes of my time", bundle: .module)
        default: String(localized: "Custom card", bundle: .module)
        }
    }

    /// The description in the sender's language, shown in the gallery's accessibility hint.
    public var localizedDescription: String {
        switch id {
        case "breakfast_in_bed": String(localized: "I'll bring you breakfast in bed, just the way you like it.", bundle: .module)
        case "movie_night": String(localized: "You pick the film, I bring the snacks and the blanket.", bundle: .module)
        case "massage": String(localized: "Thirty minutes of shoulders, back and no complaints.", bundle: .module)
        case "day_off_chores": String(localized: "One whole day without a single chore. I've got them all.", bundle: .module)
        case "coffee_on_me": String(localized: "Your next coffee is on me, wherever and whenever.", bundle: .module)
        case "adventure_day": String(localized: "A day out somewhere new. Wear comfortable shoes.", bundle: .module)
        case "mystery_surprise": String(localized: "I'll plan something. You won't know what until it happens.", bundle: .module)
        case "best_friend_pass": String(localized: "One favour, no questions asked. I've got your back.", bundle: .module)
        case "skip_the_dishes": String(localized: "Good for one night off washing up.", bundle: .module)
        case "choose_the_restaurant": String(localized: "You decide where we eat. No vetoes.", bundle: .module)
        case "road_trip": String(localized: "A weekend drive, a playlist you choose and a destination we find on the way.", bundle: .module)
        case "thirty_minutes": String(localized: "Thirty minutes of my full attention, for anything you like.", bundle: .module)
        default: String(localized: "Write your own promise.", bundle: .module)
        }
    }
}

extension CardModule.Category {
    /// The category's name in the sender's and reader's language.
    public var displayName: String {
        switch self {
        case .experience: String(localized: "Experience", bundle: .module)
        case .gift: String(localized: "Gift", bundle: .module)
        case .service: String(localized: "Service", bundle: .module)
        case .time: String(localized: "Time", bundle: .module)
        case .privilege: String(localized: "Privilege", bundle: .module)
        case .challenge: String(localized: "Challenge", bundle: .module)
        case .mystery: String(localized: "Mystery", bundle: .module)
        case .friendship: String(localized: "Friendship", bundle: .module)
        }
    }

    /// An SF Symbol for the category chip.
    public var symbolName: String {
        switch self {
        case .experience: "sparkles"
        case .gift: "gift"
        case .service: "hands.sparkles"
        case .time: "hourglass"
        case .privilege: "crown"
        case .challenge: "flag.checkered"
        case .mystery: "questionmark.diamond"
        case .friendship: "heart.circle"
        }
    }
}
