import Foundation

/// The only code in Wholdit that goes online. A test checks that no other file does.
/// It asks Wholdit's own website for the newest version number. It downloads nothing else, and sends nothing about the person or the Mac.
public enum UpdateCheck {
    static let versionURL = URL(string: "https://shreyascode11.github.io/Wholdit/version.json")!
    /// Opened in the browser. It is written down here, so that nobody can send people anywhere else.
    public static let downloadURL = URL(string: "https://shreyascode11.github.io/Wholdit/#get")!
    static let largestAnswer = 1024

    static var settings: URLSessionConfiguration {
        let settings = URLSessionConfiguration.ephemeral // nothing on disk
        settings.httpCookieStorage = nil
        settings.urlCache = nil
        settings.urlCredentialStorage = nil
        settings.timeoutIntervalForRequest = 15
        settings.timeoutIntervalForResource = 20
        return settings
    }
    static var request: URLRequest {
        var request = URLRequest(url: versionURL, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData)
        request.httpShouldHandleCookies = false
        // Without these, macOS would send its own version and the person's languages.
        request.setValue("Wholdit", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        return request
    }

    static func fetch() async throws -> Data {
        let session = URLSession(configuration: settings, delegate: StaysHere(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        var answer = Data()
        for try await byte in bytes {
            answer.append(byte)
            if answer.count > largestAnswer { throw URLError(.dataLengthExceedsMaximum) }
        }
        return answer
    }

    /// Never follows a redirect to another place.
    private final class StaysHere: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? { nil }
    }
}
