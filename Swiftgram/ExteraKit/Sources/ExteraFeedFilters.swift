import Foundation

/// Local feed filters never alter Telegram folders or mark a channel as read.
struct ExteraFeedCategory: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var channels: Set<Int64>

    static func key(for account: Int64) -> String {
        "extera.feed.categories.v1.\(account)"
    }

    static func load(for account: Int64, defaults: UserDefaults = .standard) -> [Self] {
        guard let data = defaults.data(forKey: key(for: account)),
              let categories = try? JSONDecoder().decode([Self].self, from: data) else { return [] }
        return categories
    }

    static func save(_ categories: [Self], for account: Int64, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(categories) {
            defaults.set(data, forKey: key(for: account))
        }
    }

    func matches(_ channel: Int64, unread: Bool, unreadOnly: Bool) -> Bool {
        channels.contains(channel) && (!unreadOnly || unread)
    }
}
