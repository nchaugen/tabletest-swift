import Foundation
import Testing
@testable import TableTest

/// What a marked row reports. A failure that the marker covers shows as a known issue of these
/// tests, and the tables state the failures that it does not cover.
@Suite("Known issues")
struct KnownIssueTests {
    @TableTest("Fails the test when a marked row passes", table: """
        Scenario                  | The Test                   | Reason             | Other Cases in Row | Failures?
        Assertion fails           | failsAnExpectation         | a five rounds down | false              | []
        Two assertions fail       | failsTwoExpectations       | a five rounds down | false              | []
        Error from the code       | throwsAnError              | a five rounds down | false              | []
        Marker without a reason   | failsAnExpectation         |                    | false              | []
        Fault is fixed            | passes                     | a five rounds down | false              | ['This row passes, so remove its @known-issue marker: a five rounds down']
        Fault is fixed, no reason | passes                     |                    | false              | ['This row passes, so remove its @known-issue marker']
        One value of a set passes | passes                     | a five rounds down | true               | ['This case passes, but its row is marked @known-issue. Remove the marker, or move the passing values to a row of their own: a five rounds down']
        Cell does not convert     | hasACellThatDoesNotConvert | a five rounds down | false              | ["Row 1, column 'Year': Cannot convert `200x` to Int"]
        """)
    func reportsAMarkedRow(behaviour: Behaviour, reason: String?, sharesRow: Bool, failures: [String]) async throws {
        let row = try markedRow(reason: reason, sharesRow: sharesRow)

        #expect(try failuresOutsideTheMarker { try TableTestRows.run(row) { try behaviour.run(row) } } == failures)
        #expect(try await failuresOutsideTheMarker { try await TableTestRows.runAsync(row) { try behaviour.run(row) } } == failures)
    }

    @Test("Leaves a cancelled case cancelled")
    func leavesACancelledCaseCancelled() async throws {
        let row = try markedRow(reason: "a five rounds down", sharesRow: false)

        let result = await Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try TableTestRows.run(row) { try Task.checkCancellation() }
        }.result

        #expect(throws: CancellationError.self) { try result.get() }
    }

    #if compiler(>=6.3)
    @Test("Does not take a warning for the known failure")
    func doesNotTakeAWarningForTheFailure() throws {
        let row = try markedRow(reason: nil, sharesRow: false)

        let failures = try failuresOutsideTheMarker {
            try TableTestRows.run(row) { Issue.record("careful", severity: .warning) }
        }

        #expect(failures == ["careful", "This row passes, so remove its @known-issue marker"])
    }
    #endif

    @Test("Places the marker at its own line in the source")
    func placesTheMarker() throws {
        let row = try markedRow(reason: nil, sharesRow: false)

        #expect(row.knownIssue?.location.line == 12)
        #expect(row.knownIssue?.location.column == 5)
    }

    private func markedRow(reason: String?, sharesRow: Bool) throws -> TableTestRow {
        let marker = "// @known-issue" + (reason.map { ": \($0)" } ?? "")
        let source = TableSource(
            fileID: "Module/YearTests.swift", filePath: "/src/YearTests.swift",
            line: 10, column: 20, indentation: 4, isMultiline: true
        )
        return try TableTestRows.make(
            table: "Year\n\(marker)\n\(sharesRow ? "{200x, 201x}" : "200x")",
            parameters: [TableParameter(Int.self)], source: source
        )[0]
    }
}

/// How the function of a marked row behaves.
enum Behaviour: CaseIterable {
    case passes, failsAnExpectation, failsTwoExpectations, throwsAnError, hasACellThatDoesNotConvert

    func run(_ row: TableTestRow) throws {
        switch self {
        case .passes: break
        case .failsAnExpectation: #expect(10 == 20)
        case .failsTwoExpectations:
            #expect(10 == 20)
            #expect(20 == 30)
        case .throwsAnError: throw CocoaError(.fileNoSuchFile)
        case .hasACellThatDoesNotConvert: _ = try row.decode(0, as: Int.self)
        }
    }
}

/// The messages of the issues that a call reports and that no marker inside it covers.
private func failuresOutsideTheMarker(_ call: () throws -> Void) throws -> [String] {
    let failures = Failures()
    try withKnownIssue("Observed by the test", isIntermittent: true, call, matching: failures.add)
    return failures.messages
}

private func failuresOutsideTheMarker(_ call: () async throws -> Void) async throws -> [String] {
    let failures = Failures()
    try await withKnownIssue("Observed by the test", isIntermittent: true, call, matching: failures.add)
    return failures.messages
}

private final class Failures: @unchecked Sendable {
    private let lock = NSLock()
    private var found: [String] = []

    var messages: [String] { lock.withLock { found } }

    @Sendable func add(_ issue: Issue) -> Bool {
        let message = issue.error.map { String(describing: $0) } ?? issue.comments.map(\.rawValue).joined()
        lock.withLock { found.append(message) }
        return true
    }
}
