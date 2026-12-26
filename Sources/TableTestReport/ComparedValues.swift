import TableTestManifest

/// What a failed check says of a row (SPEC 5.8): the two values that it compared, each as the text
/// that Swift Testing gives for it, and the cell that it is about.
///
/// A value that is `nil` in Swift is `nil` here, not the text `nil`.
struct ComparedValues: Equatable, Sendable, Encodable {
    let expected: String?
    let actual: String?
    /// The cell that holds the expected value, or `nil` when nothing says which cell it is.
    let cell: ComparedCell?

    init(expected: String?, actual: String?, cell: ComparedCell? = nil) {
        self.expected = expected
        self.actual = actual
        self.cell = cell
    }

    private enum CodingKeys: String, CodingKey {
        case expected, actual, expectedColumn, actualValue
    }

    /// Writes the two texts, with null for a value that is `nil`, and the two keys of the cell
    /// when there is one.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(expected, forKey: .expected)
        try container.encode(actual, forKey: .actual)
        if let cell {
            try container.encode(cell.column, forKey: .expectedColumn)
            try container.encode(cell.given, forKey: .actualValue)
        }
    }
}

/// The cell that a failed check is about: the position of its column in the table, from 1, and
/// the value that the code gave in place of the cell, in the form that a cell holds a value.
struct ComparedCell: Equatable, Sendable {
    let column: Int
    let given: ReportValue
}
