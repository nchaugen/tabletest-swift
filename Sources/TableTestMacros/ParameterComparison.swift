import SwiftSyntax

/// A check that compares a value with a parameter of its function: the source code of each side.
///
/// In `#expect(Year(year).isLeap == leap)`, the table states `leap`, so `leap` is the expected
/// value and the other side is the actual one. Swift Testing does not say which side is which, so
/// a report learns it from here. A check counts when it is `#expect` or `#require` of one `==`,
/// and exactly one side is the name of a parameter.
struct ParameterComparison: Equatable {
    let expected: String
    let actual: String

    /// The comparisons in the body of the function, each once, in the order of the source.
    static func all(in function: FunctionDeclSyntax) -> [ParameterComparison] {
        guard let body = function.body else { return [] }
        let finder = Finder(parameters: Set(function.parameters.map { ($0.secondName ?? $0.firstName).text }))
        finder.walk(body)
        return finder.found.reduce(into: []) { unique, comparison in
            if !unique.contains(comparison) { unique.append(comparison) }
        }
    }

    private final class Finder: SyntaxVisitor {
        private let parameters: Set<String>
        private(set) var found: [ParameterComparison] = []

        init(parameters: Set<String>) {
            self.parameters = parameters
            super.init(viewMode: .sourceAccurate)
        }

        override func visit(_ node: MacroExpansionExprSyntax) -> SyntaxVisitorContinueKind {
            found += comparison(in: node).map { [$0] } ?? []
            return .visitChildren
        }

        override func visit(_ node: MacroExpansionDeclSyntax) -> SyntaxVisitorContinueKind {
            found += comparison(in: node).map { [$0] } ?? []
            return .visitChildren
        }

        private func comparison(in check: some FreestandingMacroExpansionSyntax) -> ParameterComparison? {
            guard ["expect", "require"].contains(check.macroName.text),
                  let condition = check.arguments.first, condition.label == nil,
                  let sides = condition.expression.sidesOfOneEquality
            else { return nil }
            switch (isParameter(sides.left), isParameter(sides.right)) {
            case (false, true):
                return ParameterComparison(expected: sides.right.trimmedDescription, actual: sides.left.trimmedDescription)
            case (true, false):
                return ParameterComparison(expected: sides.left.trimmedDescription, actual: sides.right.trimmedDescription)
            default:
                return nil
            }
        }

        private func isParameter(_ side: ExprSyntax) -> Bool {
            guard let reference = side.as(DeclReferenceExprSyntax.self), reference.argumentNames == nil else { return false }
            return parameters.contains(reference.baseName.text)
        }
    }
}

extension ExprSyntax {
    /// The two sides when the expression is one `==` and nothing more. A macro sees the operators
    /// of an expression as a flat sequence, so `a == b` is three elements.
    fileprivate var sidesOfOneEquality: (left: ExprSyntax, right: ExprSyntax)? {
        guard let elements = self.as(SequenceExprSyntax.self).map({ Array($0.elements) }), elements.count == 3,
              elements[1].as(BinaryOperatorExprSyntax.self)?.operator.text == "=="
        else { return nil }
        return (elements[0], elements[2])
    }
}
