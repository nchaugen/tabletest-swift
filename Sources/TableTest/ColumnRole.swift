import TableTestParser

/// Tells a report how to show the column of a parameter.
///
/// ```swift
/// @TableTest("""
///     Scenario | Name | Letter?
///     A friend | Ada  | ["Dear Ada,", "", "Thank you."]
///     """)
/// func writesALetter(name: String, @ColumnRole(.lines) letter: [String]) {
///     #expect(Letter(to: name).lines == letter)
/// }
/// ```
///
/// The role changes only the report. The test runs as it does without the role, and the function
/// takes a plain value.
@propertyWrapper
public struct ColumnRole<Value> {
    public var wrappedValue: Value

    public init(wrappedValue: Value, _ role: TableColumnRole) {
        self.wrappedValue = wrappedValue
    }
}

extension ColumnRole: Sendable where Value: Sendable {}

/// Names how a report shows a column: one of the roles that each report knows, or a name of your
/// own that your report template styles, such as `"source-lines"`.
public struct TableColumnRole: Sendable, Hashable, ExpressibleByStringLiteral {
    /// The names of the role in a report.
    let names: [String]

    /// A list of strings as one block of text, one line for each string.
    public static let lines = lines(numbered: false)

    /// A list of strings as one block of text, one line for each string, with or without line
    /// numbers.
    public static func lines(numbered: Bool) -> TableColumnRole {
        TableColumnRole(names: ["lines"] + (numbered ? ["numbered"] : []))
    }

    /// A map from a name to a list of strings, as one block of text for each name.
    public static let namedLines = namedLines(numbered: false)

    /// A map from a name to a list of strings, as one block of text for each name, with or without
    /// line numbers.
    public static func namedLines(numbered: Bool) -> TableColumnRole {
        TableColumnRole(names: ["named-lines"] + (numbered ? ["numbered"] : []))
    }

    /// A list or a map, nested to any depth, as a tree with each level below its parent.
    public static let tree = TableColumnRole(names: ["tree"])

    /// A role of your own: lower-case words with a hyphen between them.
    public init(stringLiteral name: String) {
        self.init(names: [name])
    }

    private init(names: [String]) {
        self.names = names
    }

    /// The names of the role, or an error for a name that a test cannot use.
    func checkedNames() throws(ColumnRoleError) -> [String] {
        if let problem = names.lazy.compactMap({ ColumnRoleName($0).problem }).first {
            throw ColumnRoleError(description: problem)
        }
        return names
    }
}

/// A role name that a report cannot use. The macro reports a name written in the attribute; this
/// error is for a name that reaches the report another way, such as a constant.
struct ColumnRoleError: Error, CustomStringConvertible {
    let description: String
}
