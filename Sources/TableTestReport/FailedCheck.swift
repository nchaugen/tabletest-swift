import TableTestManifest

/// The check that failed, as a result bundle states it: the value of each side, with the source
/// code that gave it.
///
/// Xcode names a value `source : text`. After a value it repeats the fields of the value, and
/// the fields of those, as values of their own. It gives a list, a set or a dictionary as a
/// count, with one value for each element, and it cuts the elements after the tenth.
struct FailedCheck {
    /// The values of the sides in the order of the source, without the repeated fields.
    private let sides: [TestNode]

    /// The check of a failure, or `nil` when the failure states no values: an error, a recorded
    /// issue, or a check with `try` or `await`.
    init?(statedBy failure: TestNode) {
        guard let results = failure.directChildren.first(where: { $0.kind == .expression }) else { return nil }
        sides = Self.withoutRepeatedFields(results.directChildren)
    }

    /// The two values that the check compared, when it is one of the comparisons: a check of two
    /// sides, with the source code that the comparison has for each. `nil` for any other check,
    /// and when the bundle does not hold the whole of both values.
    func comparedValues(among comparisons: [ReportComparison]) -> ComparedValues? {
        guard sides.count == 2 else { return nil }
        return comparisons.lazy.compactMap { comparison in
            values(expected: sides[1], actual: sides[0], of: comparison)
                ?? values(expected: sides[0], actual: sides[1], of: comparison)
        }.first
    }

    private func values(expected: TestNode, actual: TestNode, of comparison: ReportComparison) -> ComparedValues? {
        guard let expected = StatedValue(of: expected, givenBy: comparison.expected),
              let actual = StatedValue(of: actual, givenBy: comparison.actual)
        else { return nil }
        return ComparedValues(expected: expected.text, actual: actual.text)
    }

    /// The fields of a value follow it in the order of a walk from the value down, but the
    /// elements of a collection do not. So a value that is no later field of the side before it
    /// is the next side.
    private static func withoutRepeatedFields(_ values: [TestNode]) -> [TestNode] {
        var sides: [TestNode] = []
        var fields: ArraySlice<TestNode> = []
        for value in values {
            if let repeated = fields.firstIndex(where: { $0.name == value.name && $0.details == value.details }) {
                fields = fields[(repeated + 1)...]
            } else {
                sides.append(value)
                fields = value.descendants.dropFirst()
            }
        }
        return sides
    }
}

/// The text that Swift Testing gives for one value of a failed check, or `nil` for a value that
/// is `nil`.
private struct StatedValue {
    let text: String?

    /// The value of a node when the given source code gave it. `nil` when other source code gave
    /// it, when Swift Testing did not evaluate the source code, and when Xcode cut the value.
    init?(of node: TestNode, givenBy source: String) {
        guard let type = node.details, let stated = node.name.text(after: source) else { return nil }
        if stated == "nil", type.hasPrefix("Swift.Optional<") {
            text = nil
        } else if let whole = Self.text(stated, of: node) {
            text = whole
        } else {
            return nil
        }
    }

    /// The text of a value. For a collection, which Xcode states as a count, it is the list of
    /// the elements as Swift writes one. `nil` when Xcode cut the elements.
    private static func text(_ stated: Substring, of node: TestNode) -> String? {
        let elements = node.directChildren
        guard stated == (elements.count == 1 ? "1 element" : "\(elements.count) elements"),
              elements.enumerated().allSatisfy({ index, element in element.name.hasPrefix("\(index) : ") })
        else { return String(stated) }
        let isDictionary = node.details?.hasPrefix("Swift.Dictionary<") == true
        var texts: [String] = []
        for (index, element) in elements.enumerated() {
            let stated = element.name.dropFirst("\(index) : ".count)
            guard !element.notesCutElements(stated),
                  let text = isDictionary ? entryText(of: element) : text(stated, of: element)
            else { return nil }
            texts.append(text)
        }
        return isDictionary && texts.isEmpty ? "[:]" : "[" + texts.joined(separator: ", ") + "]"
    }

    /// An entry of a dictionary as `key: value`. Xcode gives it as a tuple with two fields.
    private static func entryText(of entry: TestNode) -> String? {
        guard let key = fieldText("key", of: entry), let value = fieldText("value", of: entry) else { return nil }
        return "\(key): \(value)"
    }

    private static func fieldText(_ label: String, of node: TestNode) -> String? {
        let prefix = "\(label) : "
        guard let field = node.directChildren.first(where: { $0.name.hasPrefix(prefix) }) else { return nil }
        return text(field.name.dropFirst(prefix.count), of: field)
    }
}

extension TestNode {
    /// Whether the node stands in place of the elements that Xcode cut from a collection, as in
    /// `(110 out of 120 elements omitted for brevity)`. A string element has quotes round it.
    fileprivate func notesCutElements(_ stated: Substring) -> Bool {
        details == "Swift.String" && stated.hasPrefix("(") && stated.hasSuffix(" omitted for brevity)")
    }
}

extension String {
    /// The text that follows `source : ` when the text starts with the source code. White space
    /// in the source code does not count: Swift Testing keeps the line breaks of the source file,
    /// and the manifest has the source code as the macro saw it.
    fileprivate func text(after source: String) -> Substring? {
        var rest = self[...]
        for character in source where !character.isWhitespace {
            rest = rest.drop(while: \.isWhitespace)
            guard rest.first == character else { return nil }
            rest = rest.dropFirst()
        }
        return rest.hasPrefix(" : ") ? rest.dropFirst(3) : nil
    }
}
