import Foundation
import TableTestManifest
import Testing
@testable import TableTestReport

/// The values of a failed check in a result bundle. Each failure has the form that
/// `xcresulttool` of Xcode 27.2 gives for a check of Swift 6.4.
@Suite("The values of a failed check")
struct FailedCheckTests {
    private static let leapYear = ReportComparison(expected: "leap", actual: "Year(year).isLeap")

    @Test("Takes the side that is the parameter as the expected value")
    func takesTheParameterAsExpected() throws {
        let onTheRight = try failure(value("Year(year).isLeap : false", "Swift.Bool"), value("leap : true", "Swift.Bool"))
        let onTheLeft = try failure(value("leap : true", "Swift.Bool"), value("Year(year).isLeap : false", "Swift.Bool"))

        #expect(compared(in: onTheRight, by: Self.leapYear) == ComparedValues(expected: "true", actual: "false"))
        #expect(compared(in: onTheLeft, by: Self.leapYear) == ComparedValues(expected: "true", actual: "false"))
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

        #expect(compared(in: check, by: ReportComparison(expected: "total", actual: "basket.total")) == ComparedValues(
            expected: "Money(amount: 6, currency: \"NOK\")", actual: "Money(amount: 5, currency: \"NOK\")"
        ))
    }

    @Test("Gives nil for a value that is nil, and the text for a string")
    func givesNilForAValueThatIsNil() throws {
        let missing = try failure(value("name(of: year) : \"nil\"", "Swift.String"), value("name : nil", "Swift.Optional<Swift.String>"))

        #expect(compared(in: missing, by: ReportComparison(expected: "name", actual: "name(of: year)"))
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

        #expect(compared(in: check, by: ReportComparison(expected: "output", actual: "sorted(input)"))?.expected == collection.text)
    }

    @Test("States no values when the bundle cuts the elements of a list")
    func statesNoValuesForACutList() throws {
        let shown = (0..<10).map { element($0, String($0), "Swift.Int") }
        let cut = element(10, "(110 out of 120 elements omitted for brevity)", "Swift.String")
        let check = try failure(
            value("sorted(input) : 0 elements", "Swift.Array<Swift.Int>"),
            value("output : 11 elements", "Swift.Array<Swift.Int>", shown + [cut])
        )

        #expect(compared(in: check, by: ReportComparison(expected: "output", actual: "sorted(input)")) == nil)
    }

    @Test("Reads source code of several lines, with any white space")
    func readsSourceCodeOfSeveralLines() throws {
        let check = try failure(
            value("sum(\n                1,\n                2\n            ) : 3", "Swift.Int"), value("total : 4", "Swift.Int")
        )

        #expect(compared(in: check, by: ReportComparison(expected: "total", actual: "sum(\n    1,\n    2\n)"))
            == ComparedValues(expected: "4", actual: "3"))
    }

    @Test("Reads source code and a value that hold the separator")
    func readsSourceCodeThatHoldsTheSeparator() throws {
        let check = try failure(
            value("(isLeap ? \"a : b\" : \"c\") : \"a : b\"", "Swift.String"), value("label : \"c : d\"", "Swift.String")
        )

        #expect(compared(in: check, by: ReportComparison(expected: "label", actual: "(isLeap ? \"a : b\" : \"c\")"))
            == ComparedValues(expected: "\"c : d\"", actual: "\"a : b\""))
    }

    typealias CollectionCase = (scenario: String, type: String, elements: [[String: any Sendable]], text: String)

    private func compared(in failure: TestNode, by comparison: ReportComparison) -> ComparedValues? {
        FailedCheck(statedBy: failure)?.comparedValues(among: [comparison])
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
