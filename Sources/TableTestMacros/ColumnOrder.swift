/// Knows whether a table's header names the function's parameters in another order.
///
/// Columns map to parameters by order, so two swapped columns of one type pass the wrong values
/// and nothing fails to convert. A column is out of place only when its name is another
/// parameter's and its own parameter has another column's name: one shared name alone is common,
/// as in a table with the columns `Width` and `Width?`.
struct ColumnOrder {
    /// The headers of the columns that map to a parameter.
    let headers: [String]
    let parameters: [String]

    /// The warning about the first column that is out of place, or nothing when none is.
    var warning: String? {
        let columnNames = headers.map(\.comparableName)
        let parameterNames = parameters.map(\.comparableName)
        for (place, (column, parameter)) in zip(columnNames, parameterNames).enumerated()
        where !column.isEmpty && !parameter.isEmpty && column != parameter {
            guard let sameName = parameterNames.firstIndex(of: column), columnNames.contains(parameter) else { continue }
            return "The column `\(headers[place])` maps to the parameter `\(parameters[place])`, "
                + "and the parameter `\(parameters[sameName])` is in another place: "
                + "columns map to parameters by order, not by name"
        }
        return nil
    }
}

extension String {
    /// The letters and digits in lower case, so `Leap Year?` and `leapYear` are the same name.
    fileprivate var comparableName: String {
        filter { $0.isLetter || $0.isNumber }.lowercased()
    }
}
