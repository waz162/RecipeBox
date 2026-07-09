import Foundation

/// Shared networking helpers for the extractors, including a desktop-browser
/// User-Agent so sites return full HTML rather than a bot/landing page.
enum HTTPClient {
    enum HTTPError: LocalizedError {
        case badURL
        case requestFailed(Int)
        case notText

        var errorDescription: String? {
            switch self {
            case .badURL: return "That doesn't look like a valid link."
            case .requestFailed(let code): return "The site returned an error (HTTP \(code))."
            case .notText: return "The link didn't return readable text."
            }
        }
    }

    static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " +
        "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    static func fetchString(from url: URL, accept: String = "text/html,application/xhtml+xml") async throws -> String {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(accept, forHTTPHeaderField: "Accept")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        request.timeoutInterval = 25

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw HTTPError.requestFailed(http.statusCode)
        }
        if let string = String(data: data, encoding: .utf8) {
            return string
        }
        if let string = String(data: data, encoding: .isoLatin1) {
            return string
        }
        throw HTTPError.notText
    }

    static func fetchData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 25
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw HTTPError.requestFailed(http.statusCode)
        }
        return data
    }
}
