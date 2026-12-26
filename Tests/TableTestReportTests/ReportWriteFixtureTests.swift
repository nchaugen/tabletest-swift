import Foundation
import SpecFixtures
import TableTestManifest
import Testing
@testable import TableTest
@testable import TableTestReport

/// Runs the report-write fixtures of `tabletest-spec` against the manifest of a table and the
/// table document that ``ReportFiles`` makes from it (SPEC 5.3 to 5.9). The JVM reporter runs
/// the same fixtures, so a table and its results give the same document from both.
@Suite("Spec report-write fixtures")
struct ReportWriteFixtureTests {
    @Test("Finds the vendored report-write fixture cases")
    func findsVendoredReportWriteFixtureCases() throws {
        #expect(try ReportWriteFixture.all().count > 0)
    }

    @Test("Makes the table document of each fixture", arguments: try ReportWriteFixture.all())
    func makesTheTableDocument(_ fixture: ReportWriteFixture) throws {
        let manifest = try TableTestReporting.manifest(
            table: fixture.input.joined(separator: "\n"),
            parameters: fixture.tableParameters,
            source: TableSource(
                fileID: "Fixtures/Fixture.swift", filePath: "/Fixtures/Fixture.swift",
                line: 1, column: 1, indentation: 0, isMultiline: true
            ),
            suite: ["Fixtures", "Fixture"], methodName: "fixture", title: "Fixture"
        )

        let content = try TableContent(ReportFiles.tableContent(of: manifest, outcomes: fixture.outcomes(of: manifest)))

        #expect(content == fixture.expect, "rule \(fixture.rule)")
    }
}

/// One report-write fixture case: a table, the parameters of its test function, the outcome of
/// each test case, and the table document a writer must give.
struct ReportWriteFixture: Sendable, Decodable, CustomTestStringConvertible {
    /// The fixture file the case comes from, set after decoding.
    var file = ""
    let name: String
    let rule: String
    let input: [String]
    let parameters: [String]
    /// The roles that the test declares for each parameter, or `nil` when it declares none.
    let roles: [[String]]?
    /// The outcome of each test case in run order, or `nil` when the table did not run.
    let results: [Result]?
    let expect: TableContent

    struct Result: Sendable, Decodable {
        let name: String
        let outcome: String
        let message: String?
        /// The two values that the failure states, or `nil` when it states none.
        let compared: ComparedValues?

        private enum CodingKeys: String, CodingKey {
            case name, outcome, message
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decode(String.self, forKey: .name)
            outcome = try container.decode(String.self, forKey: .outcome)
            message = try container.decodeIfPresent(String.self, forKey: .message)
            compared = try ComparedValues.stated(in: decoder)
        }

        var status: CaseStatus {
            get throws {
                switch outcome {
                case "passed": .passed
                case "failed": .failed
                case "known-issue": .expectedFailure
                case "skipped": .skipped
                default: throw FixtureError("Unknown outcome \"\(outcome)\"")
                }
            }
        }
    }

    private enum CodingKeys: String, CodingKey {
        case name, rule, input, parameters, roles, results, expect
    }

    var testDescription: String {
        "\(file) › \(name)"
    }

    /// The parameters with the roles that the test declares for them.
    var tableParameters: [TableParameter] {
        parameters.enumerated().map { index, parameter in
            TableParameter(takesSet: parameter == "set", roles: roles?[index].map(TableColumnRole.init(stringLiteral:)) ?? [])
        }
    }

    /// The outcomes of the planned cases of the manifest, one for each result of the fixture in
    /// run order.
    func outcomes(of manifest: ReportManifest) throws -> [CaseOutcome] {
        guard let results else { return [] }
        let planned = manifest.rows.flatMap { row in row.cases.map { (row: row.index, number: $0.number) } }
        guard planned.count == results.count else {
            throw FixtureError("\(name): \(results.count) results for \(planned.count) planned cases")
        }
        let device = Device(
            deviceId: "fixture", deviceName: "Fixture", architecture: nil, modelName: nil, platform: nil,
            osVersion: nil, osBuildNumber: nil
        )
        let configuration = Configuration(configurationId: "1", configurationName: "Fixture")
        return try zip(planned, results).enumerated().map { offset, pair in
            let (testCase, result) = pair
            return CaseOutcome(
                rowIndex: testCase.row, caseNumber: testCase.number, invocationIndex: offset + 1,
                displayName: result.name, xcodeDisplayName: nil, device: device, configuration: configuration,
                attempt: 1, attemptName: "", status: try result.status, testURL: nil, caseURL: nil,
                message: result.message, compared: result.compared
            )
        }
    }

    /// Every case of every vendored report-write fixture file, in file and case order.
    static func all() throws -> [ReportWriteFixture] {
        let directory = Bundle.module.url(forResource: "report-write", withExtension: nil, subdirectory: "spec")
        return try FixtureFiles.files(in: directory).flatMap { file in
            try FixtureFiles.cases(ReportWriteFixture.self, in: file).map { fixture in
                var located = fixture
                located.file = file.lastPathComponent
                return located
            }
        }
    }
}

/// The keys of a table document that come from the table and its results, in the form that a
/// fixture states them: each cell value is a value tree, and the roles of a cell have no order.
struct TableContent: Sendable, Decodable, Equatable {
    let headers: [Cell]
    let rows: [[Cell]]
    let rowResults: [RowResult]

    struct Cell: Sendable, Decodable, Equatable {
        let value: ValueTree
        let roles: Set<String>
    }

    struct RowResult: Sendable, Decodable, Equatable {
        let rowIndex: Int
        let passed: Bool
        let status: String
        let displayName: String
        let errorMessage: String?
        /// The `expected` and `actual` keys of the result, or `nil` when it has neither.
        let compared: ComparedValues?

        private enum CodingKeys: String, CodingKey {
            case rowIndex, passed, status, displayName, errorMessage
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            rowIndex = try container.decode(Int.self, forKey: .rowIndex)
            passed = try container.decode(Bool.self, forKey: .passed)
            status = try container.decode(String.self, forKey: .status)
            displayName = try container.decode(String.self, forKey: .displayName)
            errorMessage = try container.decodeIfPresent(String.self, forKey: .errorMessage)
            compared = try ComparedValues.stated(in: decoder)
        }
    }
}

extension ComparedValues {
    private enum CodingKeys: String, CodingKey {
        case expected, actual, expectedColumn, actualValue
    }

    /// The values of the `expected` and `actual` keys of a fixture object, or `nil` when it has
    /// neither, with the cell of the keys `expectedColumn` and `actualValue` when it has them. A
    /// key with the value null states a value that is null.
    fileprivate static func stated(in decoder: any Decoder) throws -> ComparedValues? {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard container.contains(.expected) || container.contains(.actual) else { return nil }
        guard container.contains(.expected), container.contains(.actual) else {
            throw FixtureError("A result has only one of the keys expected and actual")
        }
        guard container.contains(.expectedColumn) == container.contains(.actualValue) else {
            throw FixtureError("A result has only one of the keys expectedColumn and actualValue")
        }
        let cell = try container.decodeIfPresent(Int.self, forKey: .expectedColumn).map { column in
            ComparedCell(
                column: column,
                given: ReportValue(try container.decodeIfPresent(ValueTree.self, forKey: .actualValue) ?? .null)
            )
        }
        return ComparedValues(
            expected: try container.decodeIfPresent(String.self, forKey: .expected),
            actual: try container.decodeIfPresent(String.self, forKey: .actual),
            cell: cell
        )
    }

    /// The values of the `expected` and `actual` keys that ``ReportFiles`` writes in a row result,
    /// with the cell of the keys `expectedColumn` and `actualValue`.
    fileprivate static func written(in fields: [String: YAMLValue]) throws -> ComparedValues? {
        guard fields["expected"] != nil || fields["actual"] != nil else {
            guard fields["expectedColumn"] == nil, fields["actualValue"] == nil else {
                throw FixtureError("A row result names a cell and has no values of the failure")
            }
            return nil
        }
        guard let expected = fields["expected"], let actual = fields["actual"] else {
            throw FixtureError("A row result has only one of the keys expected and actual")
        }
        return ComparedValues(expected: try text(of: expected), actual: try text(of: actual), cell: try cell(in: fields))
    }

    private static func cell(in fields: [String: YAMLValue]) throws -> ComparedCell? {
        switch (fields["expectedColumn"], fields["actualValue"]) {
        case (nil, nil): return nil
        case (.number(let column)?, let given?): return ComparedCell(column: column, given: ReportValue(ValueTree(given)))
        default: throw FixtureError("A row result has only one of the keys expectedColumn and actualValue")
        }
    }

    private static func text(of value: YAMLValue) throws -> String? {
        switch value {
        case .text(let text): return text
        case .null: return nil
        default: throw FixtureError("A compared value is not a text: \(value)")
        }
    }
}

extension ReportValue {
    /// The cell value of a value tree of a fixture.
    fileprivate init(_ tree: ValueTree) {
        switch tree {
        case .string(let text): self = .string(text)
        case .null: self = .null
        case .list(let items): self = .list(items.map(ReportValue.init))
        case .set(let items): self = .set(items.map(ReportValue.init))
        case .map(let pairs): self = .map(pairs.map { Entry(key: $0.key, value: ReportValue($0.value)) })
        }
    }
}

extension TableContent {
    /// Reads the content that ``ReportFiles`` writes.
    init(_ content: [(String, YAMLValue)]) throws {
        let fields = Dictionary(uniqueKeysWithValues: content)
        headers = try Self.items(of: fields["headers"]).map(Cell.init)
        rows = try Self.items(of: fields["rows"]).map { try Self.items(of: $0).map(Cell.init) }
        rowResults = try Self.items(of: fields["rowResults"]).map(RowResult.init)
    }

    fileprivate static func items(of value: YAMLValue?) throws -> [YAMLValue] {
        guard case .sequence(let items) = value else { throw FixtureError("Expected a sequence, found \(String(describing: value))") }
        return items
    }

    fileprivate static func fields(of value: YAMLValue) throws -> [String: YAMLValue] {
        guard case .mapping(let entries) = value else { throw FixtureError("Expected a mapping, found \(value)") }
        return Dictionary(uniqueKeysWithValues: entries)
    }
}

extension TableContent.Cell {
    fileprivate init(_ cell: YAMLValue) throws {
        let fields = try TableContent.fields(of: cell)
        guard let value = fields["value"] else { throw FixtureError("A cell has no value") }
        self.value = ValueTree(value)
        roles = Set(try TableContent.items(of: fields["roles"]).map { role in
            guard case .text(let name) = role else { throw FixtureError("A role is not a text") }
            return name
        })
    }
}

extension TableContent.RowResult {
    fileprivate init(_ result: YAMLValue) throws {
        let fields = try TableContent.fields(of: result)
        guard case .number(let rowIndex) = fields["rowIndex"], case .boolean(let passed) = fields["passed"],
              case .text(let status) = fields["status"], case .text(let displayName) = fields["displayName"]
        else { throw FixtureError("A row result lacks a key: \(result)") }
        self.rowIndex = rowIndex
        self.passed = passed
        self.status = status
        self.displayName = displayName
        if case .text(let message) = fields["errorMessage"] { errorMessage = message } else { errorMessage = nil }
        compared = try ComparedValues.written(in: fields)
    }
}

extension ValueTree {
    /// The value tree of a cell value as ``ReportFiles`` writes it (SPEC 5.5).
    fileprivate init(_ value: YAMLValue) {
        switch value {
        case .text(let text): self = .string(text)
        case .null: self = .null
        case .sequence(let items): self = .list(items.map(ValueTree.init))
        case .set(let items): self = .set(items.map(ValueTree.init))
        case .mapping(let entries): self = .map(entries.map { MapPair(key: $0.0, value: ValueTree($0.1)) })
        case .number(let number): self = .string(String(number))
        case .boolean(let flag): self = .string(String(flag))
        }
    }
}
