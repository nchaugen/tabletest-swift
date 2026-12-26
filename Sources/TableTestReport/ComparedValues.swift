/// The two values that a failed check compared, each as the text that Swift Testing gives for it
/// (SPEC 5.8). A value that is `nil` in Swift is `nil` here, not the text `nil`.
struct ComparedValues: Equatable, Sendable, Encodable {
    let expected: String?
    let actual: String?

    private enum CodingKeys: String, CodingKey {
        case expected, actual
    }

    /// Writes both keys, with null for a value that is `nil`.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(expected, forKey: .expected)
        try container.encode(actual, forKey: .actual)
    }
}
