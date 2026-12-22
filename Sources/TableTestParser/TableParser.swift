/// Parses TableTest table text into a ``Table``, as `tabletest-spec` SPEC.md defines it.
public enum TableParser {
    /// The table that the text holds, or the reason the text is not a table.
    public static func parse(_ text: String) throws(TableParseError) -> Table {
        let lines = SourceLine.all(in: text)
        let rows = try lines
            .filter(\.isRow)
            .map { line throws(TableParseError) in
                var row = try RowReader.read(line)
                row.knownIssue = line.index == 0 ? nil : lines[line.index - 1].knownIssue
                return row
            }
        guard let header = rows.first else {
            throw TableParseError(
                kind: .noRows,
                line: 0,
                column: 0,
                message: "Table has no rows: the input is empty or holds only blank lines and comments"
            )
        }
        let dataRows = Array(rows.dropFirst())
        try refuseMisplacedMarkers(in: lines, dataRows: dataRows)
        try refuseBlankHeaderCells(in: header)
        return Table(header: header, rows: dataRows)
    }

    /// A known-issue marker is on the line directly above its data row (SPEC 1.9).
    private static func refuseMisplacedMarkers(in lines: [SourceLine], dataRows: [Row]) throws(TableParseError) {
        let markedLines = Set(dataRows.map { $0.line - 1 })
        guard let misplaced = lines.first(where: { $0.knownIssue != nil && !markedLines.contains($0.index) }) else {
            return
        }
        let marker = misplaced.scalars.drop(while: \.isTableWhitespace)
        throw TableParseError(
            kind: .misplacedKnownIssue,
            line: misplaced.index,
            column: marker.startIndex,
            message: "`\(misplaced.trimmedText)` marks no row: a data row must be on the next line"
        )
    }

    /// A header cell names a column, so it cannot be blank (SPEC 1.5).
    private static func refuseBlankHeaderCells(in header: Row) throws(TableParseError) {
        guard let blank = header.cells.firstIndex(where: { $0.value == .null }) else {
            return
        }
        throw TableParseError(
            kind: .blankHeader,
            line: header.line,
            column: header.cells[blank].column,
            message: "Header cell in column \(blank + 1) is blank"
        )
    }
}
