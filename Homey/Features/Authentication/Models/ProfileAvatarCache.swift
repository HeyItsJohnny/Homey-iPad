import Foundation

/// The stored public URL stays canonical. Each published profile gets a fresh
/// image request, including consecutive uploads and later session restoration.
enum ProfileAvatarCache {
    static func freshURL(_ url: URL) -> URL {
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        var items = components?.queryItems ?? []
        items.removeAll { $0.name == "v" }
        items.append(URLQueryItem(name: "v", value: UUID().uuidString))
        components?.queryItems = items
        return components?.url ?? url
    }
}
