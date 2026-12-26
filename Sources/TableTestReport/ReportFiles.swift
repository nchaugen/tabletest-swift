import Foundation
import TableTestManifest

enum ReportFiles {
    /// The version of the report format that the files have (SPEC 5.10).
    static let formatVersion = 1

    static func write(_ tables: [[TableAttempt]], devices: [Device], to output: URL) throws {
        let yaml = output.appendingPathComponent("yaml", isDirectory: true)
        try FileManager.default.createDirectory(at: yaml, withIntermediateDirectories: false)
        let deviceNames = Dictionary(grouping: devices, by: \.name)
        let suites = Dictionary(grouping: tables) { $0.first.map(reportPath) ?? [] }
        var tableOutcomes: [TableOutcomes] = []
        var suiteSlugs: Set<String> = []
        let sortedSuites = suites.keys.sorted { $0.lexicographicallyPrecedes($1) }
        for suite in sortedSuites {
            let className = suite.joined(separator: ".")
            let suiteTitle = title(of: suite, in: suites[suite, default: []]) ?? className
            let suiteSlug = slug(for: suiteTitle, reserved: &suiteSlugs)
            let directory = yaml.appendingPathComponent(suiteSlug, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
            var tableSlugs: Set<String> = [suiteSlug]
            var entries: [YAMLValue] = []
            let positions = positions(of: suites[suite, default: []].joined().map(\.manifest.place))
            for attempts in suites[suite, default: []] {
                guard let first = attempts.first else { continue }
                tableOutcomes.append(TableOutcomes(
                    title: first.manifest.title, suite: first.manifest.suite, methodName: first.manifest.methodName,
                    cases: attempts.flatMap(\.outcomes)
                ))
                for attempt in attempts {
                    let title = title(for: attempt, multiple: attempts.count > 1, deviceNames: deviceNames)
                    let tableSlug = slug(for: title, reserved: &tableSlugs)
                    let filename = "TABLETEST-\(tableSlug).yaml"
                    try write(table(attempt, title: title, slug: tableSlug), to: directory.appendingPathComponent(filename))
                    let position = positions[entries.count].map { [("position", YAMLValue.number($0))] } ?? []
                    entries.append(.mapping([
                        ("path", .text(filename)), ("methodName", .text(attempt.manifest.methodName)), ("slug", .text(tableSlug))
                    ] + position))
                }
            }
            var suiteFields: [(String, YAMLValue)] = [
                ("formatVersion", .number(formatVersion)),
                ("className", .text(className)), ("slug", .text(suiteSlug)), ("title", .text(suiteTitle))
            ]
            if let description = description(of: suites[suite, default: []]) {
                suiteFields.append(("description", .text(description)))
            }
            suiteFields.append(("tableTests", .sequence(entries)))
            try write(suiteFields, to: directory.appendingPathComponent("TABLETEST-\(suiteSlug).yaml"))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        var data = try encoder.encode(tableOutcomes)
        data.append(contentsOf: "\n".utf8)
        try data.write(to: output.appendingPathComponent("joined-results.json"), options: .atomic)
    }

    /// The position of each table of a suite in the order of the source, from 1 (SPEC 5.2). No table
    /// has a position when the place of one of them is not known.
    static func positions(of places: [SourcePlace?]) -> [Int?] {
        let known = places.compactMap { $0 }
        guard known.count == places.count else { return places.map { _ in nil } }
        let inOrder = known.indices.sorted { (known[$0], $0) < (known[$1], $1) }
        let positions = Dictionary(uniqueKeysWithValues: zip(inOrder, 1...))
        return known.indices.map { positions[$0] }
    }

    /// The outcomes of the cases of one table, as `joined-results.json` lists them.
    private struct TableOutcomes: Encodable {
        let title: String
        let suite: [String]
        let methodName: String
        let cases: [CaseOutcome]
    }

    /// Where a table's suite sits in the report: its module, the folders of its file, and its
    /// types. The reporter makes a level of each.
    private static func reportPath(of attempt: TableAttempt) -> [String] {
        let suite = attempt.manifest.suite
        let module = Array(suite.prefix(1))
        let types = Array(suite.dropFirst())
        return module + attempt.manifest.folders + types
    }

    private static func title(of suite: [String], in tables: [[TableAttempt]]) -> String? {
        tables.lazy.compactMap { $0.first?.suiteTitle }.first ?? suite.last
    }

    /// The doc comment of a suite, from the first of its tables that sits in the type itself.
    private static func description(of tables: [[TableAttempt]]) -> String? {
        tables.lazy.compactMap { $0.first?.manifest.suiteDescription }.first
    }

    private static func title(for attempt: TableAttempt, multiple: Bool, deviceNames: [String: [Device]]) -> String {
        guard multiple else { return attempt.manifest.title }
        let device = attempt.device
        let name = deviceNames[device.name, default: []].count > 1 ? "\(device.name) (\(device.id))" : device.name
        return "\(attempt.manifest.title) — \(name) / \(attempt.configuration.name) / \(attempt.attemptName)"
    }

    private static func table(_ attempt: TableAttempt, title: String, slug: String) throws -> [(String, YAMLValue)] {
        let manifest = attempt.manifest
        var fields: [(String, YAMLValue)] = [
            ("formatVersion", .number(formatVersion)),
            ("methodName", .text(manifest.methodName)), ("slug", .text(slug)), ("title", .text(title))
        ]
        let notes = manifest.rows.compactMap(\.expansionError) + attempt.outcomes.filter { $0.result == nil }.map { outcome in
            let prefix = "\(outcome.status.rawValue): \(outcome.displayName)."
            return outcome.message.map { "\(prefix) \($0)" } ?? prefix
        }
        let description = [manifest.description, notes.isEmpty ? nil : notes.joined(separator: "\n")]
            .compactMap { $0 }.joined(separator: "\n\n")
        if !description.isEmpty { fields.append(("description", .text(description))) }
        return fields + tableContent(of: manifest, outcomes: attempt.outcomes)
    }

    /// The keys of a table document that come from the table and the results of its cases
    /// (SPEC 5.3 to 5.9): the headers, the rows with their result roles, and the row results.
    static func tableContent(of manifest: ReportManifest, outcomes: [CaseOutcome]) -> [(String, YAMLValue)] {
        let byRow = Dictionary(grouping: outcomes, by: \.rowIndex)
        let rows = manifest.rows.map { row in
            let roles = resultRole(of: byRow[row.index, default: []]).map { [$0.rawValue] } ?? []
            return YAMLValue.sequence(row.cells.map { cell($0, extraRoles: roles) })
        }
        let results = outcomes.compactMap { outcome -> YAMLValue? in
            guard let result = outcome.result else { return nil }
            var fields: [(String, YAMLValue)] = [
                ("rowIndex", .number(outcome.invocationIndex)),
                ("passed", .boolean(result == .passed)),
                ("status", .text(result.rawValue)),
                ("displayName", .text(outcome.displayName))
            ]
            if let message = outcome.message { fields.append(("errorMessage", .text(message))) }
            if let compared = outcome.compared, result == .failed || result == .knownIssue {
                fields.append(("expected", compared.expected.map(YAMLValue.text) ?? .null))
                fields.append(("actual", compared.actual.map(YAMLValue.text) ?? .null))
                if let cell = compared.cell {
                    fields.append(("expectedColumn", .number(cell.column)))
                    fields.append(("actualValue", value(cell.given)))
                }
            }
            return YAMLValue.mapping(fields)
        }
        return [
            ("headers", .sequence(manifest.headers.map { cell($0) })),
            ("rows", .sequence(rows)),
            ("rowResults", .sequence(results))
        ]
    }

    /// The result role of a row, from the outcomes of its cases: failed, known issue, skipped,
    /// then passed (SPEC 5.9). A row with a case that has no result is not passed.
    private static func resultRole(of cases: [CaseOutcome]) -> CaseResult? {
        let results = cases.map(\.result)
        if results.contains(.failed) { return .failed }
        if results.contains(.knownIssue) { return .knownIssue }
        if results.contains(.skipped) { return .skipped }
        return !results.isEmpty && results.allSatisfy { $0 == .passed } ? .passed : nil
    }


    private static func cell(_ cell: ReportCell, extraRoles: [String] = []) -> YAMLValue {
        .mapping([
            ("value", value(cell.value)),
            ("roles", .sequence((cell.roles + extraRoles).map(YAMLValue.text)))
        ])
    }

    private static func value(_ value: ReportValue) -> YAMLValue {
        switch value {
        case .null: .null
        case .string(let text): .text(text)
        case .list(let items): .sequence(items.map(Self.value))
        case .set(let items): .set(items.map(Self.value))
        case .map(let entries): .mapping(entries.map { ($0.key, Self.value($0.value)) })
        }
    }

    private static func slug(for text: String, reserved: inout Set<String>) -> String {
        let slug = Slug.of(text)
        let base = slug.isEmpty ? "tabletest" : slug
        var candidate = base
        var number = 2
        while !reserved.insert(candidate).inserted {
            candidate = "\(base)-\(number)"
            number += 1
        }
        return candidate
    }

    private static func write(_ fields: [(String, YAMLValue)], to file: URL) throws {
        let content = try fields.map { key, value in "\(key): \(try value.rendered())\n" }.joined()
        try content.write(to: file, atomically: true, encoding: .utf8)
    }
}
