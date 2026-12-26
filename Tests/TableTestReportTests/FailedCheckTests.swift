import Foundation
import TableTestManifest
import Testing
@testable import TableTestReport

/// The values of a failed check in a result bundle. Each failure has the form that
/// `xcresulttool` of Xcode 27.2 gives for a check of Swift 6.4.
@Suite("The values of a failed check")
struct FailedCheckTests {
    private static let leapYear = ReportComparison(expected: "leap", actual: "Year(year).isLeap", column: 2)

    @Test("Takes the side that is the parameter as the expected value")
    func takesTheParameterAsExpected() throws {
        let onTheRight = try failure(value("Year(year).isLeap : false", "Swift.Bool"), value("leap : true", "Swift.Bool"))
        let onTheLeft = try failure(value("leap : true", "Swift.Bool"), value("Year(year).isLeap : false", "Swift.Bool"))

        #expect(compared(in: onTheRight, by: Self.leapYear) == ComparedValues(expected: "true", actual: "false"))
        #expect(compared(in: onTheLeft, by: Self.leapYear) == ComparedValues(expected: "true", actual: "false"))
    }

    @Test("Names the column of the parameter as the column of the failure")
    func namesTheColumnOfTheParameter() throws {
        let check = try failure(value("Year(year).isLeap : false", "Swift.Bool"), value("leap : true", "Swift.Bool"))
        let inColumnThree = ReportComparison(expected: "leap", actual: "Year(year).isLeap", column: 3)

        #expect(cell(in: check, by: Self.leapYear) == ComparedCell(column: 2, given: .string("false")))
        #expect(cell(in: check, by: inColumnThree) == ComparedCell(column: 3, given: .string("false")))
    }

    @Test("Gives the value of the code in the form that a cell holds", arguments: [
        (scenario: "A string loses its quotes", given: value("made : \"Hi Ann\"", "Swift.String"), cell: .string("Hi Ann")),
        (scenario: "A string of one quote", given: value("made : \"\"\"", "Swift.String"), cell: .string("\"")),
        (scenario: "An enum case loses its dot", given: value("made : .red", "Shop.Colour"), cell: .string("red")),
        (scenario: "An enum case with a value keeps its text",
         given: value("made : .circle(radius: 2)", "Shop.Shape"), cell: .string(".circle(radius: 2)")),
        (scenario: "A number keeps its text", given: value("made : 4", "Swift.Int"), cell: .string("4")),
        (scenario: "A dot before a digit is no enum case", given: value("made : .5", "Shop.Share"), cell: .string(".5")),
        (scenario: "A value of another type keeps its text",
         given: value("made : Money(amount: 5, currency: \"NOK\")", "Shop.Money"),
         cell: .string("Money(amount: 5, currency: \"NOK\")")),
        (scenario: "A value that is nil is null", given: value("made : nil", "Swift.Optional<Swift.Int>"), cell: .null),
        (scenario: "A list has the form of each element",
         given: value("made : 2 elements", "Swift.Array<Swift.Optional<Swift.String>>", [
             element(0, "\"a b\"", "Swift.Optional<Swift.String>"), element(1, "nil", "Swift.Optional<Swift.String>"),
         ]),
         cell: .list([.string("a b"), .null])),
        (scenario: "A set is a set",
         given: value("made : 1 element", "Swift.Set<Shop.Colour>", [element(0, ".red", "Shop.Colour")]),
         cell: .set([.string("red")])),
        (scenario: "A dictionary is a map, with a key as a cell writes it",
         given: value("made : 1 element", "Swift.Dictionary<Swift.String, Swift.Array<Swift.Int>>", [
             element(0, "(key: \"a\", value: [1])", "(key: Swift.String, value: Swift.Array<Swift.Int>)", [
                 value("key : \"a\"", "Swift.String"),
                 value("value : 1 element", "Swift.Array<Swift.Int>", [element(0, "1", "Swift.Int")]),
             ]),
         ]),
         cell: .map([ReportValue.Entry(key: "a", value: .list([.string("1")]))])),
    ] as [CellCase])
    func givesTheValueOfTheCodeAsACell(_ example: CellCase) throws {
        let check = try failure(example.given, value("wanted : 0", "Swift.Int"))

        #expect(cell(in: check, by: ReportComparison(expected: "wanted", actual: "made", column: 2))?.given == example.cell)
    }

    @Test("States no values for a check that is not a comparison of the function")
    func statesNoValuesForAnotherCheck() throws {
        let call = try failure(value("year : 1900", "Swift.Int"), value("leap : true", "Swift.Bool"))
        let threeValues = try failure(
            value("Year(year).isLeap : false", "Swift.Bool"), value("leap : true", "Swift.Bool"), value("year : 1900", "Swift.Int")
        )

        #expect(compared(in: call, by: Self.leapYear) == nil)
        #expect(compared(in: threeValues, by: Self.leapYear) == nil)
        #expect(FailedCheck(statedBy: call)?.comparedValues(among: []) == nil)
    }

    @Test("States no values for a failure that is not a check")
    func statesNoValuesForAnError() throws {
        let error = try node(["nodeType": "Test Case Run", "name": "Caught error: YearError()", "result": "Failed"])

        #expect(FailedCheck(statedBy: error) == nil)
    }

    @Test("States no values for a side that Swift Testing did not evaluate")
    func statesNoValuesForASideNotEvaluated() throws {
        let check = try failure(value("Year(year).isLeap : <not evaluated>", nil), value("leap : true", "Swift.Bool"))

        #expect(compared(in: check, by: Self.leapYear) == nil)
    }

    @Test("Leaves out the fields that the bundle repeats after a value")
    func leavesOutTheRepeatedFields() throws {
        let some = value("some : Money(amount: 5, currency: \"NOK\")", "Shop.Money", [
            value("amount : 5", "Swift.Int"), value("currency : \"NOK\"", "Swift.String"),
        ])
        let check = try failure(
            value("basket.total : Money(amount: 5, currency: \"NOK\")", "Swift.Optional<Shop.Money>", [some]),
            some,
            value("amount : 5", "Swift.Int"),
            value("currency : \"NOK\"", "Swift.String"),
            value("total : Money(amount: 6, currency: \"NOK\")", "Shop.Money", [
                value("amount : 6", "Swift.Int"), value("currency : \"NOK\"", "Swift.String"),
            ]),
            value("amount : 6", "Swift.Int"),
            value("currency : \"NOK\"", "Swift.String")
        )

        #expect(compared(in: check, by: ReportComparison(expected: "total", actual: "basket.total", column: 2)) == ComparedValues(
            expected: "Money(amount: 6, currency: \"NOK\")", actual: "Money(amount: 5, currency: \"NOK\")"
        ))
    }

    @Test("Gives nil for a value that is nil, and the text for a string")
    func givesNilForAValueThatIsNil() throws {
        let missing = try failure(value("name(of: year) : \"nil\"", "Swift.String"), value("name : nil", "Swift.Optional<Swift.String>"))

        #expect(compared(in: missing, by: ReportComparison(expected: "name", actual: "name(of: year)", column: 2))
            == ComparedValues(expected: nil, actual: "\"nil\""))
    }

    @Test("Writes a collection from its elements", arguments: [
        (scenario: "A list of strings",
         type: "Swift.Array<Swift.String>",
         elements: [element(0, "\"a\"", "Swift.String"), element(1, "\"b\"", "Swift.String")],
         text: "[\"a\", \"b\"]"),
        (scenario: "A list with no element", type: "Swift.Array<Swift.Int>", elements: [], text: "[]"),
        (scenario: "A list of one list",
         type: "Swift.Array<Swift.Array<Swift.Int>>",
         elements: [element(0, "2 elements", "Swift.Array<Swift.Int>", [element(0, "1", "Swift.Int"), element(1, "2", "Swift.Int")])],
         text: "[[1, 2]]"),
        (scenario: "A set", type: "Swift.Set<Swift.Int>", elements: [element(0, "7", "Swift.Int")], text: "[7]"),
        (scenario: "A dictionary",
         type: "Swift.Dictionary<Swift.String, Swift.Int>",
         elements: [
             element(0, "(key: \"a\", value: 1)", "(key: Swift.String, value: Swift.Int)", [
                 value("key : \"a\"", "Swift.String"), value("value : 1", "Swift.Int"),
             ]),
             element(1, "(key: \"b\", value: 2)", "(key: Swift.String, value: Swift.Int)", [
                 value("key : \"b\"", "Swift.String"), value("value : 2", "Swift.Int"),
             ]),
         ],
         text: "[\"a\": 1, \"b\": 2]"),
        (scenario: "A dictionary with no entry", type: "Swift.Dictionary<Swift.String, Swift.Int>", elements: [], text: "[:]"),
    ] as [CollectionCase])
    func writesACollectionFromItsElements(_ collection: CollectionCase) throws {
        let count = collection.elements.count == 1 ? "1 element" : "\(collection.elements.count) elements"
        let check = try failure(
            value("sorted(input) : 0 elements", collection.type),
            value("output : \(count)", collection.type, collection.elements)
        )

        #expect(compared(in: check, by: ReportComparison(expected: "output", actual: "sorted(input)", column: 2))?.expected == collection.text)
    }

    @Test("States no values when the bundle cuts the elements of a list")
    func statesNoValuesForACutList() throws {
        let shown = (0..<10).map { element($0, String($0), "Swift.Int") }
        let cut = element(10, "(110 out of 120 elements omitted for brevity)", "Swift.String")
        let check = try failure(
            value("sorted(input) : 0 elements", "Swift.Array<Swift.Int>"),
            value("output : 11 elements", "Swift.Array<Swift.Int>", shown + [cut])
        )

        #expect(compared(in: check, by: ReportComparison(expected: "output", actual: "sorted(input)", column: 2)) == nil)
    }

    @Test("Reads source code of several lines, with any white space")
    func readsSourceCodeOfSeveralLines() throws {
        let check = try failure(
            value("sum(\n                1,\n                2\n            ) : 3", "Swift.Int"), value("total : 4", "Swift.Int")
        )

        #expect(compared(in: check, by: ReportComparison(expected: "total", actual: "sum(\n    1,\n    2\n)", column: 2))
            == ComparedValues(expected: "4", actual: "3"))
    }

    @Test("Reads source code and a value that hold the separator")
    func readsSourceCodeThatHoldsTheSeparator() throws {
        let check = try failure(
            value("(isLeap ? \"a : b\" : \"c\") : \"a : b\"", "Swift.String"), value("label : \"c : d\"", "Swift.String")
        )

        #expect(compared(in: check, by: ReportComparison(expected: "label", actual: "(isLeap ? \"a : b\" : \"c\")", column: 2))
            == ComparedValues(expected: "\"c : d\"", actual: "\"a : b\""))
    }

    typealias CellCase = (scenario: String, given: [String: any Sendable], cell: ReportValue)
    typealias CollectionCase = (scenario: String, type: String, elements: [[String: any Sendable]], text: String)

    /// The texts of the two values, without the cell.
    private func compared(in failure: TestNode, by comparison: ReportComparison) -> ComparedValues? {
        FailedCheck(statedBy: failure)?.comparedValues(among: [comparison])
            .map { ComparedValues(expected: $0.expected, actual: $0.actual) }
    }

    private func cell(in failure: TestNode, by comparison: ReportComparison) -> ComparedCell? {
        FailedCheck(statedBy: failure)?.comparedValues(among: [comparison])?.cell
    }

    /// The node of a failed check with the values that Xcode lists for it.
    private func failure(_ values: [String: any Sendable]...) throws -> TestNode {
        try node([
            "nodeType": "Test Case Run", "name": "Expectation failed", "result": "Failed",
            "children": [["nodeType": "Expression", "name": "Results", "children": values] as [String: any Sendable]],
        ])
    }

    private func node(_ json: [String: any Sendable]) throws -> TestNode {
        try JSONDecoder().decode(TestNode.self, from: JSONSerialization.data(withJSONObject: json))
    }
}

/// A value node as `xcresulttool` gives it: the name is `source : text`, and the details are the
/// type, which a side that was not evaluated lacks.
private func value(_ name: String, _ type: String?, _ children: [[String: any Sendable]] = []) -> [String: any Sendable] {
    var node: [String: any Sendable] = ["nodeType": "Test Value", "name": name, "children": children]
    node["details"] = type
    return node
}

/// The value node of an element of a collection, which has its index as its source.
private func element(
    _ index: Int, _ text: String, _ type: String, _ children: [[String: any Sendable]] = []
) -> [String: any Sendable] {
    value("\(index) : \(text)", type, children)
}
