/// Knows which names a test can give the role of a column (SPEC 5.7).
///
/// Both the macro, at compile time, and the runtime use it, so that they refuse the same names.
package struct ColumnRoleName {
    /// The roles that a report writer gives by itself, from the table and its results.
    private static let givenByTheWriter: Set = [
        "scenario", "expectation", "value-set", "passed", "failed", "known-issue", "skipped",
    ]

    private let text: String

    package init(_ text: String) {
        self.text = text
    }

    /// Why a test cannot use the name, or nothing when it can.
    package var problem: String? {
        if text.wholeMatch(of: #/[a-z0-9]+(-[a-z0-9]+)*/#) == nil {
            return "The column role `\(text)` must be lower-case words with a hyphen between them, such as `source-lines`"
        }
        if Self.givenByTheWriter.contains(text) {
            return "The column role `\(text)` has a meaning of its own in a report: choose another name"
        }
        return nil
    }
}
