import Foundation
import Testing

/// What a known-issue marker says of one test case.
struct KnownIssueMark: Sendable {
    /// Why the row fails, or `nil` when the marker does not say.
    let reason: String?
    /// Whether the value sets of the row give more cases than this one.
    let sharesRow: Bool
    /// Where the marker is in the source.
    let location: SourceLocation

    var unexpectedPass: Comment {
        let advice = sharesRow
            ? "This case passes, but its row is marked @known-issue. "
                + "Remove the marker, or move the passing values to a row of their own"
            : "This row passes, so remove its @known-issue marker"
        return Comment(rawValue: advice + (reason.map { ": \($0)" } ?? ""))
    }
}

extension TableTestRows {
    /// Calls the test function for a row. When the row is marked as a known issue, a failure is a
    /// known issue, and a pass is a failure.
    public static func run(_ row: TableTestRow, _ call: () throws -> Void) throws {
        guard let mark = row.knownIssue else { return try call() }
        let failures = MarkedFailures()
        try withKnownIssue(
            mark.reason.map(Comment.init(rawValue:)), isIntermittent: true, sourceLocation: mark.location,
            call, matching: failures.areCovered
        )
        failures.refusePass(of: mark)
    }

    /// Calls an asynchronous test function for a row, as ``run(_:_:)`` does for a synchronous one.
    /// The name differs, because Swift prefers an asynchronous overload in an asynchronous context.
    public static func runAsync(
        _ row: TableTestRow, isolation: isolated (any Actor)? = #isolation, _ call: () async throws -> Void
    ) async throws {
        guard let mark = row.knownIssue else { return try await call() }
        let failures = MarkedFailures()
        try await withKnownIssue(
            mark.reason.map(Comment.init(rawValue:)), isIntermittent: true, isolation: isolation,
            sourceLocation: mark.location, call, matching: failures.areCovered
        )
        failures.refusePass(of: mark)
    }
}

/// Knows whether a marked case has failed, and which of its failures the marker covers.
///
/// Swift Testing can refuse a pass itself, but it then also reports "Known issue was not recorded"
/// for a cell that does not convert, and fails a cancelled case. So the known issue is
/// intermittent for Swift Testing, and this type refuses the pass.
private final class MarkedFailures: @unchecked Sendable {
    private let lock = NSLock()
    private var hasFailed = false

    /// Whether the marker covers an issue: not a cell that does not convert, because the function
    /// did not run, not the end of a cancelled case, and not a warning.
    @Sendable func areCovered(_ issue: Issue) -> Bool {
        guard !Task.isCancelled, issue.isFailure else { return false }
        lock.withLock { hasFailed = true }
        return !(issue.error is TableCellError)
    }

    func refusePass(of mark: KnownIssueMark) {
        guard !lock.withLock({ hasFailed }), !Task.isCancelled else { return }
        Issue.record(mark.unexpectedPass, sourceLocation: mark.location)
    }
}

extension Issue {
    /// Swift Testing has warnings from Swift 6.3. Before, every issue is a failure.
    fileprivate var isFailure: Bool {
        #if compiler(>=6.3)
        severity >= .error
        #else
        true
        #endif
    }
}
