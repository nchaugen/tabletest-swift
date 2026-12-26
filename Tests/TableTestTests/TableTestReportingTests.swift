import Foundation
import TableTestManifest
import TableTestParser
import Testing
@testable import TableTest

/// The manifest that the companion test attaches in a reporting build.
@Suite("Manifest of a table")
struct TableTestReportingTests {
    private static let source = TableSource(
        fileID: "Module/YearTests.swift", filePath: "/src/YearTests.swift",
        line: 10, column: 20, indentation: 4, isMultiline: true
    )

    @Test("Gives a column the names of its declared role", arguments: [
        (role: TableColumnRole.lines, names: ["lines"]),
        (role: .lines(numbered: true), names: ["lines", "numbered"]),
        (role: .lines(numbered: false), names: ["lines"]),
        (role: .namedLines, names: ["named-lines"]),
        (role: .namedLines(numbered: true), names: ["named-lines", "numbered"]),
        (role: .tree, names: ["tree"]),
        (role: "source-lines" as TableColumnRole, names: ["source-lines"]),
    ])
    func givesAColumnItsDeclaredRole(role: TableColumnRole, names: [String]) throws {
        let manifest = try Self.manifest(declaring: role)

        #expect(manifest.headers.map(\.roles) == [["scenario"], [], ["expectation"] + names])
        #expect(manifest.rows.map { $0.cells.map(\.roles) } == [[["scenario"], [], ["expectation"] + names]])
    }

    @Test("Refuses a role name that a report cannot use", arguments: [
        (role: "Source Lines" as TableColumnRole,
         message: "The column role `Source Lines` must be lower-case words with a hyphen between them, such as `source-lines`"),
        (role: "scenario" as TableColumnRole, message: "The column role `scenario` has a meaning of its own in a report: choose another name"),
    ])
    func refusesARoleName(role: TableColumnRole, message: String) {
        let error = #expect(throws: ColumnRoleError.self) { try Self.manifest(declaring: role) }
        #expect(error?.description == message)
    }

    private static func manifest(declaring role: TableColumnRole) throws -> ReportManifest {
        try TableTestReporting.manifest(
            table: """
                Scenario | Name | Lines?
                Two      | a    | [a, b]
                """,
            parameters: [TableParameter(String.self), TableParameter([String].self, roles: [role])],
            source: source, suite: ["Module", "YearTests"], methodName: "writes", title: "Writes"
        )
    }

    @Test("Gives each cell the roles that its column and its value have")
    func givesEachCellItsRoles() throws {
        let manifest = try TableTestReporting.manifest(
            table: """
                Scenario | Year         | Leap?
                Check    | {2004, 1900} | true
                Check    | {2004}       | false
                """,
            parameters: [TableParameter(Int.self), TableParameter(Bool.self)],
            source: Self.source, suite: ["Module", "YearTests"], methodName: "knowsALeapYear", title: "Leap years"
        )

        #expect(manifest == ReportManifest(
            suite: ["Module", "YearTests"], place: SourcePlace(file: "YearTests.swift", line: 10), methodName: "knowsALeapYear", title: "Leap years",
            testFunction: "scenarios(_:)",
            headers: [
                ReportCell(value: .string("Scenario"), roles: ["scenario"]),
                ReportCell(value: .string("Year"), roles: []),
                ReportCell(value: .string("Leap?"), roles: ["expectation"]),
            ],
            rows: [
                ReportRow(index: 1, cells: [
                    ReportCell(value: .string("Check"), roles: ["scenario"]),
                    ReportCell(value: .set([.string("2004"), .string("1900")]), roles: ["value-set"]),
                    ReportCell(value: .string("true"), roles: ["expectation"]),
                ], cases: [
                    ReportCase(number: 1, displayName: "Check (Year = 2004) [1.1]"),
                    ReportCase(number: 2, displayName: "Check (Year = 1900)"),
                ]),
                ReportRow(index: 2, cells: [
                    ReportCell(value: .string("Check"), roles: ["scenario"]),
                    ReportCell(value: .set([.string("2004")]), roles: ["value-set"]),
                    ReportCell(value: .string("false"), roles: ["expectation"]),
                ], cases: [
                    ReportCase(number: 1, displayName: "Check (Year = 2004) [2.1]"),
                ]),
            ]
        ))
    }

    @Test("Keeps a set whole for a parameter that takes a set")
    func keepsASetWhole() throws {
        let manifest = try TableTestReporting.manifest(
            table: "Years\n{2004, 1900}",
            parameters: [TableParameter(Set<Int>.self)],
            source: Self.source, suite: ["Module", "YearTests"], methodName: "readsYears", title: "readsYears"
        )

        #expect(manifest.rows.map(\.cells) == [[ReportCell(value: .set([.string("2004"), .string("1900")]), roles: [])]])
        #expect(manifest.rows.map(\.cases) == [[ReportCase(number: 1, displayName: "{2004, 1900}")]])
    }

    @Test("Puts the error of a row that does not expand in place of its cases")
    func recordsARowThatDoesNotExpand() throws {
        let manifest = try TableTestReporting.manifest(
            table: "Year\n2004\n{}",
            parameters: [TableParameter(Int.self)],
            source: Self.source, suite: ["Module", "YearTests"], methodName: "knowsALeapYear", title: "knowsALeapYear"
        )

        #expect(manifest.rows.map(\.cases) == [[ReportCase(number: 1, displayName: "2004")], []])
        #expect(manifest.rows.map { $0.expansionError != nil } == [false, true])
    }

    @Test("Keeps the description that the doc comment of the function gives")
    func keepsTheDescription() throws {
        let manifest = try TableTestReporting.manifest(
            table: "Year\n2004",
            parameters: [TableParameter(Int.self)],
            source: Self.source, suite: ["Module", "YearTests"], methodName: "readsYears", title: "readsYears",
            description: "Every year of the table is a leap year."
        )

        #expect(manifest.description == "Every year of the table is a leap year.")
    }

    @Test("Keeps the suite description that the doc comment of the type gives")
    func keepsTheSuiteDescription() throws {
        let manifest = try TableTestReporting.manifest(
            table: "Year\n2004",
            parameters: [TableParameter(Int.self)],
            source: Self.source, suite: ["Module", "YearTests"], methodName: "readsYears", title: "readsYears",
            suiteDescription: "Leap years by the Gregorian rules."
        )

        #expect(manifest.suiteDescription == "Leap years by the Gregorian rules.")
    }

    @TableTest("Finds the folders of the file below the test target", table: """
        Scenario                   | File                                          | Module     | Folders?
        In the target folder       | /src/Tests/AppTests/YearTests.swift           | AppTests   | []
        One folder below           | /src/Tests/AppTests/Cellar/BottleTests.swift  | AppTests   | [Cellar]
        Two folders below          | /src/AppTests/Cellar/Racks/RackTests.swift    | AppTests   | [Cellar, Racks]
        Repository named as target | /src/AppTests/AppTests/Cellar/RackTests.swift | AppTests   | [Cellar]
        No folder named as target  | /src/Tests/Unit/YearTests.swift               | AppTests   | []
        Dot in a folder name       | /src/AppTests/v1.2/YearTests.swift            | AppTests   | [v1-2]
        File name only             | test.swift                                    | TestModule | []
        """)
    func findsTheFolders(file: String, module: String, folders: [String]) {
        #expect(TableTestReporting.folders(ofFile: file, module: module) == folders)
    }

    @Test("Keeps the folders of the file")
    func keepsTheFolders() throws {
        let manifest = try TableTestReporting.manifest(
            table: "Year\n2004",
            parameters: [TableParameter(Int.self)],
            source: Self.source, suite: ["Module", "YearTests"], folders: ["Calendar"], methodName: "readsYears",
            title: "readsYears"
        )

        #expect(manifest.folders == ["Calendar"])
    }

    @Test("Keeps the file and the line of the table")
    func keepsThePlaceInTheSource() throws {
        let manifest = try TableTestReporting.manifest(
            table: "Year\n2004",
            parameters: [TableParameter(Int.self)],
            source: TableSource(
                fileID: "Module/YearTests.swift", filePath: "/src/YearTests.swift",
                line: 42, column: 5, indentation: 4, isMultiline: true
            ),
            suite: ["Module", "YearTests"], methodName: "readsYears", title: "readsYears"
        )

        #expect(manifest.place == SourcePlace(file: "YearTests.swift", line: 42))
    }

    @Test("Gives each comparison the column of its parameter", arguments: [
        (table: "Year | Leap?\n2004 | true", column: 2),
        (table: "Scenario | Year | Leap?\nA leap year | 2004 | true", column: 3),
    ])
    func givesAComparisonTheColumnOfItsParameter(table: String, column: Int) throws {
        let manifest = try TableTestReporting.manifest(
            table: table,
            parameters: [TableParameter(Int.self), TableParameter(Bool.self)],
            source: Self.source, suite: ["Module", "YearTests"], methodName: "knowsALeapYear", title: "Leap years",
            comparisons: [TableComparison(expected: "leap", actual: "Year(year).isLeap", parameter: 2)]
        )

        #expect(manifest.comparisons == [ReportComparison(expected: "leap", actual: "Year(year).isLeap", column: column)])
    }

    @Test("Reads a manifest without comparisons as one with none")
    func readsAManifestWithoutComparisons() throws {
        let manifest = try TableTestReporting.manifest(
            table: "Year\n2004",
            parameters: [TableParameter(Int.self)],
            source: Self.source, suite: ["Module", "YearTests"], methodName: "readsYears", title: "readsYears",
            comparisons: [TableComparison(expected: "year", actual: "Year(2004).value", parameter: 1)]
        )
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(manifest)) as? [String: Any])
        json["comparisons"] = nil

        let decoded = try JSONDecoder().decode(ReportManifest.self, from: JSONSerialization.data(withJSONObject: json))

        #expect(decoded.comparisons == [])
    }

    @Test("Reads a manifest without folders as one in the target folder")
    func readsAManifestWithoutFolders() throws {
        let manifest = try TableTestReporting.manifest(
            table: "Year\n2004",
            parameters: [TableParameter(Int.self)],
            source: Self.source, suite: ["Module", "YearTests"], methodName: "readsYears", title: "readsYears"
        )
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(manifest)) as? [String: Any])
        json["folders"] = nil

        let decoded = try JSONDecoder().decode(ReportManifest.self, from: JSONSerialization.data(withJSONObject: json))

        #expect(decoded.folders == [])
    }
}
