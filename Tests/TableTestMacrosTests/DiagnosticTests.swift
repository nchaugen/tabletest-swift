import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacroExpansion
import SwiftSyntaxMacrosGenericTestSupport
import Testing
@testable import TableTestMacros

/// The compile-time errors of `@TableTest`. An error in the table points at the start of the row
/// that causes it: the compiler places a macro diagnostic at the start of a syntax node, and a
/// line of a multiline literal is the smallest node inside the table. The message names the
/// cell.
@Suite("Diagnostics")
struct DiagnosticTests {
    @Test("Reports an error at the cause in the source", arguments: [
        (scenario: "Attached to a property",
         source: """
            struct YearTests {
                @TableTest(\"\"\"
                    Year
                    2004
                    \"\"\")
                var year = 2004
            }
            """,
         expanded: """
            struct YearTests {
                var year = 2004
            }
            """,
         message: "@TableTest applies only to a function", line: 2, column: 5),
        (scenario: "A function at file scope",
         source: """
            @TableTest(\"\"\"
                Year
                2004
                \"\"\")
            func knowsALeapYear(year: Int) {}
            """,
         expanded: """
            func knowsALeapYear(year: Int) {}
            """,
         message: "@TableTest applies only to a function inside a type: the generated test calls it through the type",
         line: 1, column: 1),
        (scenario: "A table that is not a literal",
         source: """
            struct YearTests {
                @TableTest(yearTable)
                func knowsALeapYear(year: Int) {}
            }
            """,
         expanded: """
            struct YearTests {
                func knowsALeapYear(year: Int) {}
            }
            """,
         message: "@TableTest needs the table as a string literal, so that it can check the table at compile time",
         line: 2, column: 16),
        (scenario: "A table with interpolation",
         source: """
            struct YearTests {
                @TableTest(\"\"\"
                    Year
                    \\(year)
                    \"\"\")
                func knowsALeapYear(year: Int) {}
            }
            """,
         expanded: """
            struct YearTests {
                func knowsALeapYear(year: Int) {}
            }
            """,
         message: "@TableTest needs a table without string interpolation", line: 4, column: 9),
        (scenario: "A cell that does not parse, after a comment line",
         source: """
            struct IslandTests {
                @TableTest(\"\"\"
                    Island | Leap?
                    // Danish islands
                    Ærø    | [true
                    \"\"\")
                func knowsAnIsland(island: String, leap: Bool) {}
            }
            """,
         expanded: """
            struct IslandTests {
                func knowsAnIsland(island: String, leap: Bool) {}
            }
            """,
         message: "Failed to parse `[true` in row `Ærø    | [true`", line: 5, column: 9),
        (scenario: "A known-issue marker with no row below it",
         source: """
            struct YearTests {
                @TableTest(\"\"\"
                    Year | Leap?
                    2004 | true
                    // @known-issue: late
                    \"\"\")
                func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
         expanded: """
            struct YearTests {
                func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
         message: "`// @known-issue: late` marks no row: a data row must be on the next line", line: 5, column: 9),
        (scenario: "More columns than parameters and a scenario column",
         source: """
            struct YearTests {
                @TableTest(\"\"\"
                    Year | Leap? | Note
                    2004 | true  | common
                    \"\"\")
                func knowsALeapYear(year: Int) {}
            }
            """,
         expanded: """
            struct YearTests {
                func knowsALeapYear(year: Int) {}
            }
            """,
         message: "The table has 3 columns, but the function has 1 parameter: give it one parameter for each column, or for each column after a scenario column",
         line: 3, column: 9),
        (scenario: "A row with a missing cell",
         source: """
            struct YearTests {
                @TableTest(\"\"\"
                    Year | Leap?
                    2004 | true
                    2001
                    \"\"\")
                func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
         expanded: """
            struct YearTests {
                func knowsALeapYear(year: Int, leap: Bool) {}
            }
            """,
         message: "Row 2 has 1 cell, but the header has 2", line: 5, column: 9),
    ])
    func reportsAnErrorAtItsCause(
        scenario: String,
        source: String,
        expanded: String,
        message: String,
        line: Int,
        column: Int
    ) {
        assertTableTestExpansion(
            source,
            expandedSource: expanded,
            diagnostics: [DiagnosticSpec(message: message, line: line, column: column)]
        )
    }

    @Test("Warns when the header names the parameters in another order", arguments: [
        (scenario: "Two names swapped", header: "From | To", parameters: "to: Int, from: Int",
         column: "From", mapsTo: "to", sameName: "from"),
        (scenario: "Names of two words", header: "Leap Year? | Start Year", parameters: "startYear: Int, leapYear: Int",
         column: "Leap Year?", mapsTo: "startYear", sameName: "leapYear"),
        (scenario: "After a scenario column", header: "Scenario | From | To", parameters: "to: Int, from: Int",
         column: "From", mapsTo: "to", sameName: "from"),
        (scenario: "A label and a name", header: "From | To", parameters: "end to: Int, start from: Int",
         column: "From", mapsTo: "to", sameName: "from"),
        (scenario: "One pair swapped among other names", header: "Port | From | To",
         parameters: "harbour: Int, to: Int, from: Int", column: "From", mapsTo: "to", sameName: "from"),
    ])
    func warnsAboutAnotherOrder(
        scenario: String, header: String, parameters: String, column: String, mapsTo: String, sameName: String
    ) throws {
        let message = "The column `\(column)` maps to the parameter `\(mapsTo)`, and the parameter `\(sameName)` "
            + "is in another place: columns map to parameters by order, not by name"
        #expect(try warnings(header: header, parameters: parameters) == [Warning(message: message, line: 3)])
    }

    @Test("Accepts names in the same order, and names that only one side has", arguments: [
        (scenario: "The same names", header: "From | To", parameters: "from: Int, to: Int"),
        (scenario: "Other names", header: "Start | End", parameters: "from: Int, to: Int"),
        (scenario: "One name in another place", header: "Items | Count", parameters: "count: Int, total: Int"),
        (scenario: "The name of the scenario column", header: "Year | Leap? | Next", parameters: "leap: Int, year: Int"),
        (scenario: "An input and an expectation of one name", header: "Width | Cap | Width?",
         parameters: "width: Int, cap: Int, newWidth: Int"),
        (scenario: "An expectation with the name of an input", header: "Text | Smell? | Taste?",
         parameters: "taste: Int, smell: Int, tasteNote: Int"),
        (scenario: "A parameter with no name", header: "From | To", parameters: "_: Int, from: Int"),
    ])
    func acceptsOtherNames(scenario: String, header: String, parameters: String) throws {
        #expect(try warnings(header: header, parameters: parameters).isEmpty)
    }

    @Test("Reports a role name that a report cannot use", arguments: [
        (role: "Source Lines",
         message: "The column role `Source Lines` must be lower-case words with a hyphen between them, such as `source-lines`"),
        (role: "skipped", message: "The column role `skipped` has a meaning of its own in a report: choose another name"),
    ])
    func reportsARoleName(role: String, message: String) {
        assertTableTestExpansion(
            """
            struct BriefTests {
                @TableTest(\"\"\"
                    Lines?
                    [a]
                    \"\"\")
                func writes(@ColumnRole("\(role)") lines: [String]) {}
            }
            """,
            expandedSource: """
            struct BriefTests {
                func writes(@ColumnRole("\(role)") lines: [String]) {}
            }
            """,
            diagnostics: [DiagnosticSpec(message: message, line: 6, column: 29)]
        )
    }

    private struct Warning: Equatable {
        let message: String
        let line: Int
    }

    /// The warnings of a table with this header on a function with these parameters. The macro
    /// must still expand, because a warning stops no test.
    private func warnings(header: String, parameters: String) throws -> [Warning] {
        let cells = header.split(separator: "|").map { _ in "1" }.joined(separator: " | ")
        let source: SourceFileSyntax = """
            struct RouteTests {
                @TableTest(\"\"\"
                    \(raw: header)
                    \(raw: cells)
                    \"\"\")
                func plansARoute(\(raw: parameters)) {}
            }
            """
        let context = BasicMacroExpansionContext(
            sourceFiles: [source: .init(moduleName: "TestModule", fullFilePath: "test.swift")]
        )
        let expanded = source.expand(macros: ["TableTest": TableTestMacro.self]) { node in
            BasicMacroExpansionContext(sharingWith: context, lexicalContext: node.allMacroLexicalContexts())
        }
        #expect(expanded.description.contains("func scenarios"))
        return context.diagnostics.map {
            #expect($0.diagMessage.severity == .warning)
            let location = context.location(for: $0.position, anchoredAt: $0.node, fileName: "test.swift")
            return Warning(message: $0.message, line: location.line)
        }
    }
}
