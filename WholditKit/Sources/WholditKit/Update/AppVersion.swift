import Foundation

/// A version such as 0.6.0. Anything that isn't exactly that is no version, because it can come from the internet.
public struct AppVersion: Comparable, Sendable, CustomStringConvertible {
    private let parts: [Int]
    public let description: String

    public init?(_ text: String) {
        guard text.range(of: #"\A[0-9]{1,4}(\.[0-9]{1,4}){1,2}\z"#, options: .regularExpression) != nil else { return nil }
        let numbers = text.split(separator: ".").compactMap { Int($0) }
        parts = numbers + Array(repeating: 0, count: 3 - numbers.count)
        description = text
    }

    /// What the website says in `version.json`. Only the number is used, never an address.
    init?(answer: Data) {
        struct Answer: Decodable { let version: String }
        guard answer.count <= UpdateCheck.largestAnswer, let answer = try? JSONDecoder().decode(Answer.self, from: answer) else { return nil }
        self.init(answer.version)
    }

    public static func == (a: Self, b: Self) -> Bool { a.parts == b.parts }
    public static func < (a: Self, b: Self) -> Bool { a.parts.lexicographicallyPrecedes(b.parts) }
}
