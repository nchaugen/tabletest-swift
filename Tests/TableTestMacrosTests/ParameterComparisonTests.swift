import SwiftParser
import SwiftSyntax
import Testing
@testable import TableTestMacros

/// The checks of a function that compare a value with a parameter. The function of each case is
/// `func knowsALeapYear(for year: Int, _ leap: Bool) throws`, with the check as its body.
@Suite("Checks that compare a value with a parameter")
struct ParameterComparisonTests {
    @Test("Takes the parameter as the expected side, with its position", arguments: [
        (check: "#expect(Year(year).isLeap == leap)", expected: "leap", actual: "Year(year).isLeap", parameter: 2),
        (check: "#expect(leap == Year(year).isLeap)", expected: "leap", actual: "Year(year).isLeap", parameter: 2),
        (check: "try #require(Year(year).isLeap == leap)", expected: "leap", actual: "Year(year).isLeap", parameter: 2),
        (check: "#expect(Year(year).isLeap == leap, \"The rule is wrong\")", expected: "leap", actual: "Year(year).isLeap", parameter: 2),
        (check: "if year > 0 { #expect(Year(year).isLeap == leap) }", expected: "leap", actual: "Year(year).isLeap", parameter: 2),
        (check: "#expect(Year(1900).value == year)", expected: "year", actual: "Year(1900).value", parameter: 1),
        (check: "#expect(leap == true)", expected: "leap", actual: "true", parameter: 2),
    ])
    func takesTheParameterAsExpected(check: String, expected: String, actual: String, parameter: Int) {
        #expect(comparisons(in: check) == [ParameterComparison(expected: expected, actual: actual, parameter: parameter)])
    }

    @Test("Finds no comparison in a check of another form", arguments: [
        (check: "#expect(year == leap)", reason: "both sides are parameters"),
        (check: "#expect(Year(year).isLeap == isLeap)", reason: "no side is a parameter"),
        (check: "#expect(Year(year).isLeap != leap)", reason: "another operator"),
        (check: "#expect(Year(year).isLeap == leap && year > 0)", reason: "more than one comparison"),
        (check: "#expect(isLeap(year, leap))", reason: "a call"),
        (check: "#expect(leap.description == text)", reason: "a member of a parameter"),
        (check: "#expect(leap(year) == text)", reason: "a call of a function with the name of a parameter"),
        (check: "check(Year(year).isLeap == leap)", reason: "not a check of Swift Testing"),
        (check: "#expect(throws: YearError.self) { try Year(year) }", reason: "no condition"),
    ])
    func findsNoComparison(check: String, reason: String) {
        #expect(comparisons(in: check).isEmpty, "\(reason)")
    }

    @Test("Lists a comparison once, in the order of the source")
    func listsAComparisonOnce() {
        let body = """
            #expect(Year(year).isLeap == leap)
            #expect(Year(year).value == year)
            try #require(leap == Year(year).isLeap)
            """

        #expect(comparisons(in: body) == [
            ParameterComparison(expected: "leap", actual: "Year(year).isLeap", parameter: 2),
            ParameterComparison(expected: "year", actual: "Year(year).value", parameter: 1),
        ])
    }

    @Test("Keeps the source of a side as it is written, over several lines too")
    func keepsTheSourceOfASide() {
        let body = """
            #expect(
                Year(
                    year
                ).isLeap == leap
            )
            """

        #expect(comparisons(in: body) == [
            ParameterComparison(expected: "leap", actual: "Year(\n        year\n    ).isLeap", parameter: 2),
        ])
    }

    private func comparisons(in body: String) -> [ParameterComparison] {
        let source = Parser.parse(source: "func knowsALeapYear(for year: Int, _ leap: Bool) throws {\n\(body)\n}")
        guard let function = source.statements.first?.item.as(FunctionDeclSyntax.self) else { return [] }
        return ParameterComparison.all(in: function)
    }
}
