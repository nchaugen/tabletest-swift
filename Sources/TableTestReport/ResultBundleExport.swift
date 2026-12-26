import Foundation
import TableTestManifest

/// Exports TableTest manifests and outcomes from the public Xcode result bundle commands.
package enum ResultBundleExport {
    /// Writes the export of the bundle to the new output directory. A table that the report
    /// leaves out, but that the export can name, goes to `warn`.
    package static func run(bundle: URL, output: URL, warn: (String) -> Void) throws {
        try run(results: XcodeResults(bundle: bundle), output: output, warn: warn)
    }

    static func run(results: some TestResults, output: URL, warn: (String) -> Void) throws {
        let files = FileManager.default
        guard !files.fileExists(atPath: output.path) else {
            throw ExportError("Output directory already exists: \(output.path)")
        }
        let staging = output.deletingLastPathComponent()
            .appendingPathComponent(".tabletest-export-\(UUID().uuidString)", isDirectory: true)
        try files.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: staging) }

        let attachments = staging.appendingPathComponent("attachments", isDirectory: true)
        let groups = try results.exportManifests(to: attachments)
        let report = try results.tests()
        let results = PrefetchedResults(results, report: report)
        let tables = try tables(in: groups, attachments: attachments, report: report, results: results)
        guard !tables.isEmpty else {
            throw ExportError("No TableTest manifests found. Enable TABLETEST_REPORTING and include the companion tests.")
        }
        try testsWithoutManifests(in: report, groups: groups, results: results).forEach { test in
            warn(
                "No manifest for \(test), so the report leaves it out. "
                    + "Run its tableTestManifest() test too, in a build with TABLETEST_REPORTING."
            )
        }
        try ReportFiles.write(tables, devices: report.devices, to: staging)
        try files.removeItem(at: attachments)
        try files.moveItem(at: staging, to: output)
    }

    private static func tables(
        in groups: [AttachmentGroup], attachments: URL, report: TestReport, results: some TestResults
    ) throws -> [[TableAttempt]] {
        let index = RunIndex(report)
        return try groups.sorted { $0.testIdentifierURL < $1.testIdentifierURL }.compactMap { group in
            try table(of: group, attachments: attachments, report: report, index: index, results: results)
        }
    }

    /// The attempts of the table whose companion test is `group`, or `nil` when the group holds no
    /// manifest. Each destination and configuration of the run gives the attempts it made.
    private static func table(
        of group: AttachmentGroup, attachments: URL, report: TestReport, index: RunIndex, results: some TestResults
    ) throws -> [TableAttempt]? {
        let copies = group.attachments.filter(\.isTableManifest)
        guard !copies.isEmpty else { return nil }
        let contexts = Dictionary(grouping: copies) {
            RunContext(deviceID: $0.deviceId, configurationName: $0.configurationName)
        }
        let manifests = try contexts.map { context, copies in
            (context: context, manifest: try manifest(in: attachments, copies: copies, test: group, context: context))
        }.sorted { $0.context < $1.context }
        let parent = parentURL(of: group.testIdentifierURL)
        // The companion's last suite is the generated type of the table, and the one above it holds the table.
        let suiteTitle = report.suiteNames(ofTest: group.testIdentifierURL).dropLast().last
        let functions = Set(manifests.map(\.manifest.testFunction))
        let tableTests = try Dictionary(uniqueKeysWithValues: functions.map { function in
            (function, try TableTestRuns(parent: parent, function: function, tests: index.tests, results: results))
        })

        let attempts = try manifests.flatMap { context, manifest in
            try self.attempts(
                of: manifest, in: context, tableTest: tableTests[manifest.testFunction] ?? .notRun,
                suiteTitle: suiteTitle, index: index, companion: group.testIdentifier
            )
        }
        let observedContexts = Set(tableTests.values.flatMap { $0.runs.map(\.context) })
        let missing = observedContexts.subtracting(contexts.keys)
        guard missing.isEmpty else {
            let names = missing.sorted().map { "\($0.deviceID) / \($0.configurationName)" }.joined(separator: ", ")
            throw ExportError("Missing manifests for \(group.testIdentifier) on \(names).")
        }
        return attempts
    }

    /// The attempts of a table on one destination and configuration: its cases, numbered in table
    /// order, with the outcome of each attempt.
    private static func attempts(
        of manifest: ReportManifest, in context: RunContext, tableTest: TableTestRuns,
        suiteTitle: String?, index: RunIndex, companion: String
    ) throws -> [TableAttempt] {
        let (device, configuration) = try index.destination(of: context, companion: companion)
        let runs = tableTest.runs.filter { $0.context == context }
        let fallback = TestRun(
            device: device, configuration: configuration, attempt: 1, attemptName: "First Run",
            identity: nil, xcodeDisplayName: nil, caseURL: nil, status: .notRun, message: nil, failedCheck: nil
        )
        let planned = Set(manifest.rows.flatMap { row in row.cases.map { CaseIdentity(row: row.index, number: $0.number) } })
        guard runs.compactMap(\.identity).allSatisfy(planned.contains) else {
            throw ExportError("Unexpected case identities in \(tableTest.url ?? companion).")
        }
        let firstInvocations = manifest.rows.reduce(into: [1]) { starts, row in
            starts.append(starts[starts.count - 1] + row.cases.count)
        }
        let outcomes = try zip(manifest.rows, firstInvocations).flatMap { row, firstInvocation in
            try self.outcomes(
                for: row, comparisons: manifest.comparisons, testURL: tableTest.url, firstInvocation: firstInvocation,
                runs: runs, fallback: fallback
            )
        }
        let byAttempt = outcomes.isEmpty ? [1: []] : Dictionary(grouping: outcomes, by: \.attempt)
        return byAttempt.keys.sorted().map { number in
            let cases = byAttempt[number, default: []]
            let names = Set(cases.map(\.attemptName))
            return TableAttempt(
                manifest: manifest, suiteTitle: suiteTitle, outcomes: cases, device: device, configuration: configuration,
                attemptName: names.count == 1 ? names.first ?? "Attempt \(number)" : "Attempt \(number)"
            )
        }
    }

    /// The tests, destinations and configurations of a run, for the lookups of the join.
    private struct RunIndex {
        let tests: [RowTestKey: [TestNode]]
        let devices: [String: [Device]]
        let configurations: [String: [Configuration]]

        init(_ report: TestReport) {
            tests = Dictionary(grouping: report.testNodes.flatMap(\.descendants).filter { $0.kind == .test }, by: RowTestKey.init)
            devices = Dictionary(grouping: report.devices, by: \.id)
            configurations = Dictionary(grouping: report.testPlanConfigurations, by: \.name)
        }

        func destination(of context: RunContext, companion: String) throws -> (Device, Configuration) {
            guard let matchingDevices = devices[context.deviceID], matchingDevices.count == 1 else {
                throw ExportError("Ambiguous destination \(context.deviceID) for \(companion).")
            }
            guard let matchingConfigurations = configurations[context.configurationName], matchingConfigurations.count == 1 else {
                throw ExportError("Ambiguous configuration \(context.configurationName) for \(companion).")
            }
            return (matchingDevices[0], matchingConfigurations[0])
        }
    }

    /// The table tests that ran without a manifest beside them, as when a run selects a table's
    /// test but not its companion. A test with arguments of another type is not a table test.
    private static func testsWithoutManifests(
        in report: TestReport, groups: [AttachmentGroup], results: some TestResults
    ) throws -> [String] {
        let tablesWithManifests = Set(groups.filter { $0.attachments.contains(where: \.isTableManifest) }
            .map { parentURL(of: $0.testIdentifierURL) })
        return try report.testNodes.flatMap(\.descendants)
            .filter { test in
                test.kind == .test && test.nodeIdentifier?.hasSuffix("/" + ReportManifest.tableTestFunction) == true
                    && !tablesWithManifests.contains(parentURL(of: test.nodeIdentifierURL ?? ""))
            }
            .filter { test in try test.nodeIdentifierURL.map { try results.testDetails(id: $0).takesTableTestRows } ?? true }
            .compactMap(\.nodeIdentifier)
    }

    /// The runs of the Swift Testing function that runs the cases of a table.
    private struct TableTestRuns {
        static let notRun = TableTestRuns(url: nil, runs: [])

        let url: String?
        let runs: [TestRun]

        init(url: String?, runs: [TestRun]) {
            self.url = url
            self.runs = runs
        }

        init(parent: String, function: String, tests: [RowTestKey: [TestNode]], results: some TestResults) throws {
            let matches = tests[RowTestKey(parent: parent, function: function)] ?? []
            guard matches.count <= 1 else {
                throw ExportError("Expected at most one result for \(parent)/\(function), found \(matches.count).")
            }
            url = matches.first?.nodeIdentifierURL
            runs = try url.map { try results.testDetails(id: $0).runs() } ?? []
        }
    }

    private static func manifest(
        in directory: URL, copies: [AttachmentGroup.Attachment], test: AttachmentGroup, context: RunContext
    ) throws -> ReportManifest {
        let decoder = JSONDecoder()
        var manifest: ReportManifest?
        for copy in copies {
            let filename = copy.exportedFileName
            guard !filename.isEmpty, filename != ".", filename != "..", !filename.contains("/") else {
                throw ExportError("Invalid exported attachment filename: \(filename)")
            }
            let data = try Data(contentsOf: directory.appendingPathComponent(filename))
            let decoded = try decoder.decode(ReportManifest.self, from: data)
            guard decoded.version == 1 else {
                throw ExportError("Unsupported TableTest manifest version for \(test.testIdentifier): \(decoded.version).")
            }
            if let manifest, manifest != decoded {
                throw ExportError("Conflicting manifests for \(test.testIdentifier) on \(context.deviceID) in \(context.configurationName).")
            }
            manifest = decoded
        }
        guard let manifest else { throw ExportError("No manifest for \(test.testIdentifier).") }
        return manifest
    }

    /// The outcome of each case of a row, on each attempt. A failure has the two values of its
    /// check when the check is one of the comparisons of the table's function.
    private static func outcomes(
        for row: ReportRow, comparisons: [ReportComparison], testURL: String?, firstInvocation: Int, runs: [TestRun],
        fallback: TestRun
    ) throws -> [CaseOutcome] {
        let caseRuns = Dictionary(grouping: runs.filter { $0.identity?.row == row.index }, by: \.identity)
        let rowRuns = runs.filter { $0.identity == nil }
        return try row.cases.enumerated().flatMap { offset, entry in
            let identity = CaseIdentity(row: row.index, number: entry.number)
            let attempts = caseRuns[identity] ?? (rowRuns.isEmpty ? [fallback] : rowRuns)
            guard Set(attempts.map(\.attempt)).count == attempts.count else {
                throw ExportError("Xcode returned indistinguishable attempts for row \(row.index), case \(entry.number).")
            }
            return attempts.sorted { $0.attempt < $1.attempt }.map { run in
                CaseOutcome(
                    rowIndex: row.index, caseNumber: entry.number, invocationIndex: firstInvocation + offset,
                    displayName: entry.displayName, xcodeDisplayName: run.xcodeDisplayName,
                    device: run.device, configuration: run.configuration, attempt: run.attempt, attemptName: run.attemptName,
                    status: run.status, testURL: testURL, caseURL: run.caseURL, message: run.message,
                    compared: run.failedCheck?.comparedValues(among: comparisons)
                )
            }
        }
    }

    private struct RowTestKey: Hashable {
        let parent: String
        let function: String

        init(parent: String, function: String) {
            self.parent = parent
            self.function = function
        }

        init(_ test: TestNode) {
            parent = parentURL(of: test.nodeIdentifierURL ?? "")
            function = test.nodeIdentifier?.split(separator: "/").last.map(String.init) ?? ""
        }
    }

    private static func parentURL(of url: String) -> String {
        guard let separator = url.lastIndex(of: "/") else { return "" }
        return String(url[..<separator])
    }
}

struct TableAttempt {
    let manifest: ReportManifest
    /// The name that Xcode shows for the suite that holds the table.
    let suiteTitle: String?
    let outcomes: [CaseOutcome]
    let device: Device
    let configuration: Configuration
    let attemptName: String
}

struct CaseOutcome: Encodable {
    let rowIndex: Int
    let caseNumber: Int
    let invocationIndex: Int
    let displayName: String
    let xcodeDisplayName: String?
    let device: Device
    let configuration: Configuration
    let attempt: Int
    let attemptName: String
    let status: CaseStatus
    let testURL: String?
    let caseURL: String?
    let message: String?
    /// The values that the failure of the case compared, or `nil` when it states none.
    let compared: ComparedValues?

    var completed: Bool { status.completed }
    var failed: Bool { status == .failed }
    /// The result that the report states for the case, or `nil` when the run gives none.
    var result: CaseResult? { status.result }
}

/// The result of a case in the report format (SPEC 5.8). The raw values are the ones of the
/// `status` key and of the result roles.
enum CaseResult: String {
    case passed, failed, skipped
    case knownIssue = "known-issue"
}

/// The outcome of a case on one destination, configuration and attempt. The raw values are the
/// ones of Xcode's `TestResult`, and the two that the export adds.
enum CaseStatus: String, Codable {
    case passed = "Passed"
    case failed = "Failed"
    case skipped = "Skipped"
    case expectedFailure = "Expected Failure"
    /// Xcode gave no result for the case.
    case unknown = "Unknown"
    /// The case has no result in the bundle, because its test did not run.
    case notRun = "Not Run"

    /// Whether the case ran to an end that the report counts as passed or failed.
    var completed: Bool {
        [.passed, .failed, .expectedFailure].contains(self)
    }

    /// The result that the report states for the case. Xcode calls a case with a known issue an
    /// expected failure. A case with no result from Xcode, or whose test did not run, has none.
    var result: CaseResult? {
        switch self {
        case .passed: .passed
        case .failed: .failed
        case .expectedFailure: .knownIssue
        case .skipped: .skipped
        case .unknown, .notRun: nil
        }
    }

    init(from decoder: any Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        self = CaseStatus(rawValue: text) ?? .unknown
    }
}
