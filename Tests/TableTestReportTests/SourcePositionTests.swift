import TableTest
import TableTestManifest
import Testing
@testable import TableTestReport

@Suite("The order of the tables")
struct SourcePositionTests {
    /// A place is the file and the line of a table. A run that an earlier version of TableTest
    /// recorded has no places, so its tables get no positions.
    @TableTest("Numbers the tables of a suite in the order of the source", table: """
        Scenario                                   | Places                                                                     | Positions?
        Tables in one file                         | ['YearTests.swift:90', 'YearTests.swift:8', 'YearTests.swift:40']          | [3, 1, 2]
        A suite with an extension in a second file | ['YearTests.swift:8', 'YearTests+Leap.swift:20', 'YearTests+Leap.swift:5'] | [1, 3, 2]
        One table that ran on two devices          | ['YearTests.swift:40', 'YearTests.swift:40', 'YearTests.swift:8']          | [2, 3, 1]
        One table with no place                    | ['YearTests.swift:40', none, 'YearTests.swift:8']                          | [none, none, none]
        """)
    func numbersTheTables(places: [RecordedPlace], positions: [Position]) {
        #expect(ReportFiles.positions(of: places.map(\.place)).map(Position.init) == positions)
    }
}

/// The place that a manifest holds for a table: `YearTests.swift:40`, or `none`.
struct RecordedPlace: TableTextDecodable {
    let place: SourcePlace?

    init?(tableText: String) {
        guard tableText != "none" else {
            place = nil
            return
        }
        let parts = tableText.split(separator: ":")
        guard parts.count == 2, let line = Int(parts[1]) else { return nil }
        place = SourcePlace(file: String(parts[0]), line: line)
    }
}

/// The position of a table: a number, or `none`.
struct Position: TableTextDecodable, Equatable {
    let number: Int?

    init(number: Int?) {
        self.number = number
    }

    init?(tableText: String) {
        number = Int(tableText)
        guard number != nil || tableText == "none" else { return nil }
    }
}
