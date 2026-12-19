/// Stands for an app module whose types have the names of the parser's types. A test file that
/// imports this module and `TableTest` must still mean these types.
public struct Table: Equatable {
    public let rows: [Row]

    public init(rows: [Row]) {
        self.rows = rows
    }
}

public struct Row: Equatable {
    public let cells: [Cell]

    public init(cells: [Cell]) {
        self.cells = cells
    }
}

public struct Cell: Equatable {
    public let width: Int

    public init(width: Int) {
        self.width = width
    }
}
