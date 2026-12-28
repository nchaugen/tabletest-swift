import TableTestParser
import Testing

/// Knows how a cell writes the values of an enum whose cells hold raw values.
///
/// Swift Testing shows such a value by the name of its case, as `.glutenFree`, where the cell of a
/// table holds `gluten-free`. Only the test process knows the type, so the manifest tells an
/// exporter which cell text belongs to which shown text.
enum CellTexts {
    /// The cell text for each text that Swift Testing shows for a value of the type: for every case
    /// of an enum with a case list, and else for the values that the cells give. An optional, a
    /// list, a set and a map have the texts of their elements. A shown text that two values share
    /// says nothing, so it is left out.
    static func byShownText(of type: Any.Type, cells: [TableValue]) -> [String: String] {
        let shownValues = elementTypes(of: type).flatMap { pairs(of: $0, cells: cells) }
        return Dictionary(grouping: shownValues, by: \.shown).compactMapValues { sameShownText in
            let texts = Set(sameShownText.map(\.cell))
            return texts.count == 1 ? texts.first : nil
        }
    }

    private typealias Pair = (shown: String, cell: String)

    /// The type itself, or the types of the values that a collection holds at any depth.
    private static func elementTypes(of type: Any.Type) -> [Any.Type] {
        guard let collection = type as? any EnumCollection.Type else { return [type] }
        return collection.elementTypes.flatMap(elementTypes(of:))
    }

    private static func pairs(of type: Any.Type, cells: [TableValue]) -> [Pair] {
        guard !(type is any TableValueDecodable.Type), let rawValued = type as? any RawRepresentable.Type else { return [] }
        return pairs(ofRawValued: rawValued, cells: cells)
    }

    /// A cell holds a text raw value. It holds another raw value only when the enum has no case list.
    private static func pairs<T: RawRepresentable>(ofRawValued type: T.Type, cells: [TableValue]) -> [Pair] {
        if let enumerable = T.self as? any CaseIterable.Type {
            return T.RawValue.self == String.self ? pairs(ofCasesOf: enumerable) : []
        }
        return cells.flatMap(\.texts).compactMap { text in
            (try? TableValueDecoding.instance(of: T.self, from: .string(text)))
                .map { (shown: String(describingForTest: $0), cell: text) }
        }
    }

    private static func pairs<T: CaseIterable>(ofCasesOf type: T.Type) -> [Pair] {
        T.allCases.compactMap { enumCase in
            TableValueDecoding.rawValueText(of: enumCase).map { (shown: String(describingForTest: enumCase), cell: $0) }
        }
    }
}

extension TableValue {
    /// Each text in the value, the keys of a map too.
    fileprivate var texts: [String] {
        switch self {
        case .null: []
        case .string(let text): [text]
        case .list(let values), .set(let values): values.flatMap(\.texts)
        case .map(let entries): entries.flatMap { [$0.key] + $0.value.texts }
        }
    }
}
