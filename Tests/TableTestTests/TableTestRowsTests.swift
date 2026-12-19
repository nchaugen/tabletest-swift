import Foundation
import TableTestParser
import Testing
@testable import TableTest

/// The rows that a table gives to the generated test. Every table here is a multiline literal
/// whose opening quote is on line 10 at column 20, indented by 4 spaces, unless a case says
/// otherwise.
@Suite("Rows of a table")
struct TableTestRowsTests {
    private static let source = TableSource(
        fileID: "Module/YearTests.swift", filePath: "/src/YearTests.swift",
        line: 10, column: 20, indentation: 4, isMultiline: true
    )

    @Test("Reads the first column as the scenario when it has no parameter", arguments: [
        (scenario: "One column more than parameters", table: ["Scenario | Year", "Leap | 2004", "Common | 2001"],
         parameters: 1, names: ["Leap", "Common"], cells: [["2004"], ["2001"]]),
        (scenario: "As many columns as parameters", table: ["Year | Leap?", "2004 | true"],
         parameters: 2, names: ["2004 | true"], cells: [["2004", "true"]]),
        (scenario: "A blank scenario cell", table: ["Scenario | Year", " | 2004"],
         parameters: 1, names: ["2004"], cells: [["2004"]]),
        (scenario: "Collections and a blank cell", table: ["Values | Note | Size?", "[1, 2] |  | 2"],
         parameters: 3, names: ["[1, 2] |  | 2"], cells: [["[1, 2]", "", "2"]]),
    ])
    func readsTheScenarioColumn(
        scenario: String,
        table: [String],
        parameters: Int,
        names: [String],
        cells: [[String]]
    ) throws {
        let rows = try TableTestRows.make(table: table.joined(separator: "\n"), parameters: .values(parameters), source: Self.source)

        #expect(rows.map(\.testDescription) == names)
        #expect(rows.map { $0.cells.map(\.value.tableText) } == cells)
    }

    @Test("Places each parameter cell at its line and column in the source", arguments: [
        (scenario: "Multiline literal", isMultiline: true,
         table: ["Scenario | Year", "Leap | 2004", "", "  Common  | 2001"],
         locations: [[Position(line: 12, column: 12)], [Position(line: 14, column: 17)]]),
        (scenario: "Single-line literal", isMultiline: false,
         table: ["Scenario | Year", "Leap | 2004", "", "  Common  | 2001"],
         locations: [[Position(line: 10, column: 20)], [Position(line: 10, column: 20)]]),
    ])
    func placesEachCell(scenario: String, isMultiline: Bool, table: [String], locations: [[Position]]) throws {
        let source = TableSource(
            fileID: "Module/YearTests.swift", filePath: "/src/YearTests.swift",
            line: 10, column: 20, indentation: 4, isMultiline: isMultiline
        )

        let rows = try TableTestRows.make(table: table.joined(separator: "\n"), parameters: .values(1), source: source)

        #expect(rows.map { $0.cells.map { Position($0.location) } } == locations)
    }

    @Test("Encodes the row and case numbers as the test argument")
    func encodesTheRowAndCaseNumbers() throws {
        let rows = try TableTestRows.make(table: "Year\n{2004, 2008}\n2001", parameters: .values(1), source: Self.source)

        let encoded = try rows.map { String(decoding: try JSONEncoder().encode(EncodedArgument(row: $0)), as: UTF8.self) }

        #expect(encoded == ["[1,1]", "[1,2]", "[2,1]"])
    }

    @Test("Reflects the row and case number of each case")
    func reflectsCaseIdentifiers() throws {
        let rows = try TableTestRows.make(table: "Year\n{2004, 1900}\n2001", parameters: .values(1), source: Self.source)

        let identifiers = rows.map { row in
            let mirror = Mirror(reflecting: row)
            return ["index", "caseNumber"].map { mirror.descendant($0) as? Int }
        }
        #expect(identifiers == [[1, 1], [1, 2], [2, 1]])
    }

    @Test("Adds the row and case number to a name that repeats across rows")
    func numbersANameRepeatedAcrossRows() throws {
        let rows = try TableTestRows.make(
            table: """
                Scenario | Year
                Check    | {2004, 1900}
                Check    | {2004}
                """,
            parameters: .values(1),
            source: Self.source
        )

        #expect(rows.map(\.testDescription) == ["Check (Year = 2004) [1.1]", "Check (Year = 1900)", "Check (Year = 2004) [2.1]"])
    }

    @Test("Adds the row and case number to a name that repeats in a row")
    func numbersANameRepeatedInARow() throws {
        let rows = try TableTestRows.make(
            table: "Values\n{[a, b], [\"a, b\"], [c]}",
            parameters: [TableParameter([String].self)],
            source: Self.source
        )

        #expect(rows.map(\.testDescription) == ["[a, b] [1.1]", "[a, b] [1.2]", "[c]"])
    }

    @Test("Takes a whole set for a parameter whose type can hold one", arguments: [
        (type: "Set<String>", parameter: TableParameter(Set<String>.self), takesSet: true),
        (type: "Typealias of Set<Int>", parameter: TableParameter(Years.self), takesSet: true),
        (type: "OptionSet", parameter: TableParameter(Permissions.self), takesSet: true),
        (type: "Optional Set<Int>", parameter: TableParameter(Set<Int>?.self), takesSet: true),
        (type: "TableValue", parameter: TableParameter(TableValue.self), takesSet: true),
        (type: "Array of Int", parameter: TableParameter([Int].self), takesSet: false),
        (type: "Dictionary", parameter: TableParameter([String: Int].self), takesSet: false),
        (type: "Int", parameter: TableParameter(Int.self), takesSet: false),
        (type: "Optional String", parameter: TableParameter(String?.self), takesSet: false),
    ])
    func takesAWholeSet(type: String, parameter: TableParameter, takesSet: Bool) {
        #expect(parameter.takesSet == takesSet)
    }

    @Test("Refuses a table that does not fit the function", arguments: [
        (scenario: "Two columns more than parameters", table: ["a | b | c", "1 | 2 | 3"], parameters: 1,
         kind: TableTestError.Kind.columnCount, message: "The table has 3 columns, but the function has 1 parameter: give it one parameter for each column, or for each column after a scenario column"),
        (scenario: "Fewer columns than parameters", table: ["a", "1"], parameters: 2,
         kind: .columnCount, message: "The table has 1 column, but the function has 2 parameters: give it one parameter for each column, or for each column after a scenario column"),
        (scenario: "A row with a missing cell", table: ["a | b", "1 | 2", "3"], parameters: 2,
         kind: .rowWidth, message: "Row 2 has 1 cell, but the header has 2"),
    ])
    func refusesATableThatDoesNotFit(
        scenario: String,
        table: [String],
        parameters: Int,
        kind: TableTestError.Kind,
        message: String
    ) {
        let error = #expect(throws: TableTestError.self) {
            try TableTestRows.make(table: table.joined(separator: "\n"), parameters: .values(parameters), source: Self.source)
        }

        #expect(error?.kind == kind)
        #expect(error?.description == message)
    }

    @Test("Reports a cell that does not convert by its row, column and position")
    func reportsACellThatDoesNotConvert() throws {
        let rows = try TableTestRows.make(table: "Scenario | Year\nLeap | 2004\nTypo | 200x", parameters: .values(1), source: Self.source)

        let error = #expect(throws: TableCellError.self) { try rows[1].decode(0, as: Int.self) }

        #expect(error?.description == "Row 2, column 'Year': Cannot convert `200x` to Int")
        #expect(error.map { Position($0.sourceLocation) } == Position(line: 13, column: 12))
    }
}

private let serializedTableTrait: any TestTrait = ParallelizationTrait.serialized

@MainActor
struct SerializedTableTests {
    private static let activeCases = ActiveCases()

    @TableTest("Serializes cases across source rows", serializedTableTrait, table: """
        Value
        {1, 2}
        {3, 4}
        """)
    func serializesCasesAcrossSourceRows(value: Int) async throws {
        let overlapped = try await Self.activeCases.overlapsWhileSuspended()
        #expect(!overlapped, "Case \(value) overlapped another case in the table")
    }

    private actor ActiveCases {
        private var count = 0

        func overlapsWhileSuspended() async throws -> Bool {
            count += 1
            defer { count -= 1 }
            let overlapped = count > 1
            try await Task.sleep(for: .milliseconds(40))
            return overlapped
        }
    }
}

/// A line and a column, compared without the file.
struct Position: Equatable, Sendable, CustomStringConvertible {
    let line: Int
    let column: Int

    init(line: Int, column: Int) {
        self.line = line
        self.column = column
    }

    init(_ location: SourceLocation) {
        self.init(line: location.line, column: location.column)
    }

    var description: String { "\(line):\(column)" }
}

/// Encodes a row the way Swift Testing does when it identifies a test case.
struct EncodedArgument: Encodable {
    let row: TableTestRow

    func encode(to encoder: any Encoder) throws {
        try row.encodeTestArgument(to: encoder)
    }
}


extension Array where Element == TableParameter {
    /// Parameters that do not take a set.
    static func values(_ count: Int) -> [TableParameter] {
        Array(repeating: TableParameter(takesSet: false), count: count)
    }
}

typealias Years = Set<Int>

struct Permissions: OptionSet, Sendable {
    let rawValue: Int
}
