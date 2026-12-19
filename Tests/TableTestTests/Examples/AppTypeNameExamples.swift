import AppTypeNames
import TableTest
import Testing

/// A test file that imports `TableTest` sees no parser type, so an app type named `Table`, `Row`
/// or `Cell` needs no module name.
struct AppTypeNameExamples {
    @TableTest("""
        Width
        3
        """)
    func usesAppTypesByTheirPlainNames(width: Int) {
        let cell: Cell = Cell(width: width)
        let row: Row = Row(cells: [cell])
        let table: Table = Table(rows: [row])
        #expect(table.rows.first?.cells.first?.width == width)
    }
}
