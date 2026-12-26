import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosGenericTestSupport
import Testing
@testable import TableTestMacros

/// The code that `@TableTest` generates, as `swift-syntax` expands it in a test module named
/// `TestModule` and a file named `test.swift`.
@Suite("Expansion")
struct ExpansionTests {
    @Test("Derives a readable title from the function name")
    func callsAnInstanceFunction() {
        assertTableTestExpansion(
            """
            struct YearTests {
                @TableTest(\"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
            expandedSource: #"""
            struct YearTests {
                func knowsALeapYear(year: Int, leap: Bool) {}

                struct knowsALeapYear {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 16, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Knows a leap year"
                        )
                    }
                    #endif

                    @Test("Knows a leap year", arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 16, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) async throws {
                        let suite = try await TableTestRows.suite(YearTests())
                        do {
                            try TableTestRows.run(row) {
                                try suite.knowsALeapYear(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Copies the title, traits, effects and global actor of the function")
    func copiesTitleTraitsEffectsAndActor() {
        assertTableTestExpansion(
            """
            @MainActor
            struct YearTests {
                @TableTest("Leap years", .tags(.calendar), table: \"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                static func knowsALeapYear(_ year: Int, _ leap: Bool) async throws {}
            }
            """,
            expandedSource: #"""
            @MainActor
            struct YearTests {
                static func knowsALeapYear(_ year: Int, _ leap: Bool) async throws {}

                @MainActor struct __tabletest_knowsALeapYear {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 3, column: 55, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Leap years"
                        )
                    }
                    #endif

                    @Test("Leap years", .tags(.calendar), arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 3, column: 55, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) async throws {
                        do {
                            try await TableTestRows.runAsync(row) {
                                try await YearTests.knowsALeapYear(row.decode(0, as: (Int).self), row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Passes the column roles that the parameters declare")
    func passesTheColumnRoles() {
        assertTableTestExpansion(
            """
            struct BriefTests {
                @TableTest(\"\"\"
                    Name | Lines? | Files?
                    a    | [a]    | [b: [c]]
                    \"\"\")
                static func writes(name: String, @ColumnRole(.lines) lines: [String], @TableTest.ColumnRole("files") files: Files) {}
            }
            """,
            expandedSource: #"""
            struct BriefTests {
                static func writes(name: String, @ColumnRole(.lines) lines: [String], @TableTest.ColumnRole("files") files: Files) {}

                struct __tabletest_writes {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Name | Lines? | Files?\na    | [a]    | [b: [c]]",
                            parameters: [TableParameter((String).self), TableParameter(([String]).self, roles: [.lines]), TableParameter((Files).self, roles: ["files"])],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 16, indentation: 8, isMultiline: true),
                            methodName: "writes",
                            title: "Writes"
                        )
                    }
                    #endif

                    @Test("Writes", arguments: try TableTestRows.make(
                    table: "Name | Lines? | Files?\na    | [a]    | [b: [c]]",
                    parameters: [TableParameter((String).self), TableParameter(([String]).self, roles: [.lines]), TableParameter((Files).self, roles: ["files"])],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 16, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) throws {
                        do {
                            try TableTestRows.run(row) {
                                try BriefTests.writes(name: row.decode(0, as: (String).self), lines: row.decode(1, as: ([String]).self), files: row.decode(2, as: (Files).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Passes the doc comment of the function as the description")
    func passesTheDocComment() {
        assertTableTestExpansion(
            """
            struct YearTests {
                /// Divisible by 4, except by 100,
                /// unless by 400.
                @TableTest(\"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                static func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
            expandedSource: #"""
            struct YearTests {
                /// Divisible by 4, except by 100,
                /// unless by 400.
                static func knowsALeapYear(year: Int, leap: Bool) {}

                struct __tabletest_knowsALeapYear {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 4, column: 16, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Knows a leap year",
                            description: "Divisible by 4, except by 100,\nunless by 400."
                        )
                    }
                    #endif

                    @Test("Knows a leap year", arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 4, column: 16, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) throws {
                        do {
                            try TableTestRows.run(row) {
                                try YearTests.knowsALeapYear(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Passes the checks that compare a value with a parameter")
    func passesTheComparisons() {
        assertTableTestExpansion(
            """
            struct YearTests {
                @TableTest(\"\"\"
                    Year | Leap? | Name?
                    2004 | true  | MMIV
                    \"\"\")
                static func knowsALeapYear(year: Int, leap: Bool, name: String) {
                    #expect(Year(year).isLeap == leap)
                    #expect(name == Year(year).name(quoted: "\\""))
                }
            }
            """,
            expandedSource: ##"""
            struct YearTests {
                static func knowsALeapYear(year: Int, leap: Bool, name: String) {
                    #expect(Year(year).isLeap == leap)
                    #expect(name == Year(year).name(quoted: "\""))
                }

                struct __tabletest_knowsALeapYear {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap? | Name?\n2004 | true  | MMIV",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self), TableParameter((String).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 16, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Knows a leap year",
                            comparisons: [TableComparison(expected: "leap", actual: "Year(year).isLeap", parameter: 2), TableComparison(expected: "name", actual: #"Year(year).name(quoted: "\"")"#, parameter: 3)]
                        )
                    }
                    #endif

                    @Test("Knows a leap year", arguments: try TableTestRows.make(
                    table: "Year | Leap? | Name?\n2004 | true  | MMIV",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self), TableParameter((String).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 16, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) throws {
                        do {
                            try TableTestRows.run(row) {
                                try YearTests.knowsALeapYear(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self), name: row.decode(2, as: (String).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """##
        )
    }

    @Test("Passes the doc comment of the enclosing type as the suite description")
    func passesTheSuiteDocComment() {
        assertTableTestExpansion(
            """
            /// Leap years by the Gregorian rules.
            struct YearTests {
                @TableTest(\"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                static func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
            expandedSource: #"""
            /// Leap years by the Gregorian rules.
            struct YearTests {
                static func knowsALeapYear(year: Int, leap: Bool) {}

                struct __tabletest_knowsALeapYear {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 3, column: 16, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Knows a leap year",
                            suiteDescription: "Leap years by the Gregorian rules."
                        )
                    }
                    #endif

                    @Test("Knows a leap year", arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 3, column: 16, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) throws {
                        do {
                            try TableTestRows.run(row) {
                                try YearTests.knowsALeapYear(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Leaves out the doc comment of an extension")
    func leavesOutTheExtensionDocComment() {
        assertTableTestExpansion(
            """
            /// More leap years.
            extension YearTests {
                @TableTest(\"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                static func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
            expandedSource: #"""
            /// More leap years.
            extension YearTests {
                static func knowsALeapYear(year: Int, leap: Bool) {}

                struct __tabletest_knowsALeapYear {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 3, column: 16, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Knows a leap year"
                        )
                    }
                    #endif

                    @Test("Knows a leap year", arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 3, column: 16, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) throws {
                        do {
                            try TableTestRows.run(row) {
                                try YearTests.knowsALeapYear(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Names the nested test type after the title")
    func namesTheTypeAfterTheTitle() {
        assertTableTestExpansion(
            """
            struct YearTests {
                @TableTest("Leap years, by rule", table: \"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
            expandedSource: #"""
            struct YearTests {
                func knowsALeapYear(year: Int, leap: Bool) {}

                struct `Leap years, by rule` {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 46, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Leap years, by rule"
                        )
                    }
                    #endif

                    @Test("Leap years, by rule", arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 46, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) async throws {
                        let suite = try await TableTestRows.suite(YearTests())
                        do {
                            try TableTestRows.run(row) {
                                try suite.knowsALeapYear(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Names the type after the function when a type name cannot hold the title")
    func fallsBackToTheFunctionName() {
        assertTableTestExpansion(
            """
            struct YearTests {
                @TableTest("Leap years by `year`", table: \"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
            expandedSource: #"""
            struct YearTests {
                func knowsALeapYear(year: Int, leap: Bool) {}

                struct knowsALeapYear {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 47, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Leap years by `year`"
                        )
                    }
                    #endif

                    @Test("Leap years by `year`", arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 47, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) async throws {
                        let suite = try await TableTestRows.suite(YearTests())
                        do {
                            try TableTestRows.run(row) {
                                try suite.knowsALeapYear(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Names the type after the function when the title is one word")
    func keepsAOneWordTitleOutOfTheTypeName() {
        assertTableTestExpansion(
            """
            struct YearTests {
                @TableTest("Year", table: \"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
            expandedSource: #"""
            struct YearTests {
                func knowsALeapYear(year: Int, leap: Bool) {}

                struct knowsALeapYear {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 31, indentation: 8, isMultiline: true),
                            methodName: "knowsALeapYear",
                            title: "Year"
                        )
                    }
                    #endif

                    @Test("Year", arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 31, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) async throws {
                        let suite = try await TableTestRows.suite(YearTests())
                        do {
                            try TableTestRows.run(row) {
                                try suite.knowsALeapYear(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }

    @Test("Takes the title from a raw identifier")
    func takesTheTitleFromARawIdentifier() {
        assertTableTestExpansion(
            """
            extension YearTests {
                @TableTest(\"\"\"
                    Year | Leap?
                    2004 | true
                    \"\"\")
                func `knows a leap year`(year: Int, leap: Bool) {}
            }
            """,
            expandedSource: #"""
            extension YearTests {
                func `knows a leap year`(year: Int, leap: Bool) {}

                struct `knows a leap year` {
                    #if TABLETEST_REPORTING
                    @Test("TableTest manifest")
                    func tableTestManifest() throws {
                        try TableTestReporting.recordManifest(
                            table: "Year | Leap?\n2004 | true",
                            parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                            source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 16, indentation: 8, isMultiline: true),
                            methodName: "knows a leap year",
                            title: "knows a leap year"
                        )
                    }
                    #endif

                    @Test("knows a leap year", arguments: try TableTestRows.make(
                    table: "Year | Leap?\n2004 | true",
                    parameters: [TableParameter((Int).self), TableParameter((Bool).self)],
                    source: TableSource(fileID: "TestModule/test.swift", filePath: "test.swift", line: 2, column: 16, indentation: 8, isMultiline: true)
                    ))
                    func scenarios(_ row: TableTestRow) async throws {
                        let suite = try await TableTestRows.suite(YearTests())
                        do {
                            try TableTestRows.run(row) {
                                try suite.`knows a leap year`(year: row.decode(0, as: (Int).self), leap: row.decode(1, as: (Bool).self))
                            }
                        } catch let error as TableCellError {
                            Issue.record(error, sourceLocation: error.sourceLocation)
                        }
                    }
                }
            }
            """#
        )
    }
}

func assertTableTestExpansion(
    _ originalSource: String,
    expandedSource: String,
    diagnostics: [DiagnosticSpec] = [],
    sourceLocation: SourceLocation = #_sourceLocation
) {
    assertMacroExpansion(
        originalSource,
        expandedSource: expandedSource,
        diagnostics: diagnostics,
        macroSpecs: ["TableTest": MacroSpec(type: TableTestMacro.self)],
        failureHandler: { failure in
            Issue.record(Comment(rawValue: failure.message), sourceLocation: sourceLocation)
        }
    )
}
