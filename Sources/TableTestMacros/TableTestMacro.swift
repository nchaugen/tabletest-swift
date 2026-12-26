import SwiftCompilerPlugin
import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros
import TableTestParser
import TableTestSyntax

/// Expands `@TableTest` on a function to a Swift Testing test that calls the function once
/// for each row of the table.
///
/// The expansion is a nested type that holds the `@Test` function `scenarios`, so the Xcode
/// test tree reads `Suite > title > scenarios(_:) > case`. The type takes the test's title as a
/// raw identifier, or else the function's name. A one-word title is a plain identifier, which
/// would hide an app type of that name in the suite, so it also gives the function's name. A `@Test`
/// written directly beside the function does not compile, because a nested macro expansion does
/// not see the enclosing type. The `@Test` function cannot share the type's name: Swift Testing
/// creates the suite instance by the type's name, which inside the type would name the function.
/// A static function cannot share its name with a type, so its type is `__tabletest_<name>`. The
/// table text goes to the runtime, which parses it and converts the cells: the macro only reads
/// the syntax around it. The runtime also makes the call for a row, so that a row marked as a known
/// issue gets its own result. In a build with `TABLETEST_REPORTING`, the type also holds a companion
/// test that attaches the table's manifest for report exporters.
public struct TableTestMacro: PeerMacro {
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        guard let function = declaration.as(FunctionDeclSyntax.self) else {
            throw MacroError("@TableTest applies only to a function")
        }
        guard context.lexicalContext.contains(where: { $0.typeName != nil }) else {
            throw MacroError(
                "@TableTest applies only to a function inside a type: the generated test calls it through the type"
            )
        }
        let arguments: TableTestArguments
        do {
            arguments = try TableTestArguments(of: node)
        } catch let error as ArgumentError {
            context.diagnose(Diagnostic(node: error.node, message: TableTestDiagnostic(error.message)))
            return []
        }
        if let interpolation = arguments.table.segments.first(where: { $0.is(ExpressionSegmentSyntax.self) }) {
            context.diagnose(Diagnostic(
                node: interpolation,
                message: TableTestDiagnostic("@TableTest needs a table without string interpolation")
            ))
            return []
        }
        guard let table = arguments.table.representedLiteralValue else {
            throw MacroError("@TableTest cannot read the table literal")
        }
        if let problem = problem(in: table, parameterCount: function.parameters.count) {
            context.diagnose(Diagnostic(
                node: arguments.table.node(atLine: problem.line),
                message: TableTestDiagnostic(problem.message)
            ))
            return []
        }
        if let warning = orderWarning(in: table, function: function) {
            context.diagnose(Diagnostic(
                node: arguments.table.node(atLine: warning.line),
                message: TableTestDiagnostic(warning.message, severity: .warning)
            ))
        }
        if let refused = refusedRole(of: function) {
            context.diagnose(Diagnostic(node: refused.name, message: TableTestDiagnostic(refused.problem)))
            return []
        }
        guard let fileID = context.location(of: arguments.table, at: .afterLeadingTrivia, filePathMode: .fileID),
              let filePath = context.location(of: arguments.table, at: .afterLeadingTrivia, filePathMode: .filePath)
        else {
            throw MacroError("@TableTest cannot find the location of the table")
        }

        let name = function.name.text
        let parameterList = function.parameters
            .map { "TableParameter((\($0.type.trimmedDescription)).self\(rolesArgument(of: $0)))" }
            .joined(separator: ", ")
        let title = arguments.displayName?.trimmedDescription
            ?? StringLiteralExprSyntax(content: name.withoutBackticks.asTestTitle).trimmedDescription
        let tableArguments = """
                table: \(StringLiteralExprSyntax(content: table)),
                parameters: [\(parameterList)],
                source: TableSource(fileID: \(fileID.file), filePath: \(filePath.file), line: \(fileID.line), \
            column: \(fileID.column), indentation: \(arguments.table.indentation), \
            isMultiline: \(arguments.table.isMultiline))
            """
        let testAttributeArguments = ([title] + arguments.traits.map(\.trimmedDescription) + [
            """
            arguments: try TableTestRows.make(
            \(tableArguments)
            )
            """,
        ]).joined(separator: ", ")

        let isAsync = function.signature.effectSpecifiers?.asyncSpecifier != nil
            || isIsolatedToAnActorSuite(function, in: context)
        let callArguments = function.parameters.enumerated().map { column, parameter in
            let label = parameter.firstName.tokenKind == .wildcard ? "" : "\(parameter.firstName.text): "
            return "\(label)row.decode(\(column), as: (\(parameter.type.trimmedDescription)).self)"
        }.joined(separator: ", ")
        let receiver = receiver(of: function, in: context)
        let call = "try \(isAsync ? "await " : "")\(receiver.prefix)\(name)(\(callArguments))"

        return [
            """
            \(raw: isolation(of: function, in: context))struct \(raw: typeName(for: function, title: arguments.displayName)) {
                #if TABLETEST_REPORTING
                @Test("TableTest manifest")
                func tableTestManifest() throws {
                    try TableTestReporting.recordManifest(
                    \(raw: indentingLinesAfterTheFirst(of: tableArguments, by: 8)),
                        methodName: \(StringLiteralExprSyntax(content: name.withoutBackticks)),
                        title: \(raw: title)\(raw: descriptionArgument(of: declaration))\(raw: suiteDescriptionArgument(in: context))\(raw: comparisonsArgument(of: function))
                    )
                }
                #endif

                @Test(\(raw: testAttributeArguments))
                func scenarios(_ row: TableTestRow) \(raw: isAsync || receiver.makesSuite ? "async " : "")throws {
                    \(raw: receiver.statement)do {
                        try \(raw: isAsync ? "await TableTestRows.runAsync" : "TableTestRows.run")(row) {
                            \(raw: call)
                        }
                    } catch let error as TableCellError {
                        Issue.record(error, sourceLocation: error.sourceLocation)
                    }
                }
            }
            """,
        ]
    }

    /// The text, with each line after the first indented as the first line is where the
    /// template places it.
    private static func indentingLinesAfterTheFirst(of text: String, by width: Int) -> String {
        text.split(separator: "\n", omittingEmptySubsequences: false)
            .joined(separator: "\n" + String(repeating: " ", count: width))
    }

    /// The first reason the table does not parse or does not fit the function, with its position
    /// in the table text.
    private static func problem(in table: String, parameterCount: Int) -> (line: Int, column: Int, message: String)? {
        do {
            _ = try TableParser.parse(table).columnLayout(parameterCount: parameterCount)
            return nil
        } catch let error as TableParseError {
            return (error.line, error.column, error.message)
        } catch let error as TableFitError {
            return (error.line, error.column, error.message)
        } catch {
            return (0, 0, String(describing: error))
        }
    }

    /// The warning when the header names the parameters in another order, with the header's line in
    /// the table text.
    private static func orderWarning(in table: String, function: FunctionDeclSyntax) -> (line: Int, message: String)? {
        guard let parsed = try? TableParser.parse(table),
              let layout = try? parsed.columnLayout(parameterCount: function.parameters.count)
        else { return nil }
        let order = ColumnOrder(
            headers: parsed.headers.dropFirst(layout.leadingColumns).map(\.columnName),
            parameters: function.parameters.map { ($0.secondName ?? $0.firstName).text.withoutBackticks }
        )
        return order.warning.map { (parsed.header.line, $0) }
    }

    /// The first role name in the parameters' attributes that a report cannot use, and why.
    private static func refusedRole(of function: FunctionDeclSyntax) -> (name: ExprSyntax, problem: String)? {
        function.parameters.lazy.flatMap(\.columnRoles).compactMap { role in
            role.as(StringLiteralExprSyntax.self)?.representedLiteralValue
                .flatMap { ColumnRoleName($0).problem }
                .map { (role, $0) }
        }.first
    }

    /// The `roles:` argument of a parameter: the roles its `@ColumnRole` attributes name, as written,
    /// or nothing when it has none.
    private static func rolesArgument(of parameter: FunctionParameterSyntax) -> String {
        let roles = parameter.columnRoles
        return roles.isEmpty ? "" : ", roles: [\(roles.map(\.trimmedDescription).joined(separator: ", "))]"
    }

    /// Whether the actor that holds the function isolates it, so that the generated test must await
    /// the call. A static or `nonisolated` function is not isolated. An extension does not say
    /// whether it extends an actor.
    private static func isIsolatedToAnActorSuite(
        _ function: FunctionDeclSyntax, in context: some MacroExpansionContext
    ) -> Bool {
        let suite = context.lexicalContext.first { $0.typeName != nil }
        return suite?.is(ActorDeclSyntax.self) == true && !function.isStatic && !function.isNonisolated
    }

    /// The `description:` argument of the manifest call: the doc comment above the function, or
    /// nothing when it has none.
    private static func descriptionArgument(of declaration: some DeclSyntaxProtocol) -> String {
        guard let text = declaration.leadingTrivia.docCommentText else { return "" }
        return ",\n            description: \(StringLiteralExprSyntax(content: text))"
    }

    /// The `suiteDescription:` argument of the manifest call: the doc comment above the type that
    /// holds the function. An extension's doc comment is about the extension, so it gives none.
    private static func suiteDescriptionArgument(in context: some MacroExpansionContext) -> String {
        guard let type = context.lexicalContext.first, !type.is(ExtensionDeclSyntax.self),
              let text = type.leadingTrivia.docCommentText
        else { return "" }
        return ",\n            suiteDescription: \(StringLiteralExprSyntax(content: text))"
    }

    /// The `comparisons:` argument of the manifest call: the checks of the function that compare a
    /// value with a parameter, or nothing when it has none.
    private static func comparisonsArgument(of function: FunctionDeclSyntax) -> String {
        let comparisons = ParameterComparison.all(in: function).map { comparison in
            "TableComparison(expected: \(StringLiteralExprSyntax(content: comparison.expected)), "
                + "actual: \(StringLiteralExprSyntax(content: comparison.actual)), parameter: \(comparison.parameter))"
        }
        return comparisons.isEmpty ? "" : ",\n            comparisons: [\(comparisons.joined(separator: ", "))]"
    }

    /// The test's title as a raw identifier, so Xcode shows the title. Else the function's own
    /// name: for a table with no title, and for a title that is one word or that a raw identifier
    /// cannot hold. For a static function, which cannot share its name with a type,
    /// `__tabletest_<name>`.
    private static func typeName(for function: FunctionDeclSyntax, title: StringLiteralExprSyntax?) -> String {
        let name = function.name.text
        if function.isStatic {
            return name.hasPrefix("`") ? "`__tabletest_\(name.withoutBackticks)`" : "__tabletest_\(name)"
        }
        if let title = title?.representedLiteralValue, title.canBeRawIdentifier, !title.isPlainIdentifier {
            return "`\(title)`"
        }
        return name
    }

    /// How the expansion reaches the function: `Type.` for a static function. For an instance
    /// function it makes the suite first, as Swift Testing does, so that the suite's `init` can
    /// throw or suspend outside the block that catches only cell errors.
    private static func receiver(of function: FunctionDeclSyntax,
                                 in context: some MacroExpansionContext) -> (statement: String, prefix: String, makesSuite: Bool) {
        guard let enclosingType = context.lexicalContext.lazy.compactMap(\.typeName).first else {
            return ("", "", false)
        }
        if function.isStatic {
            return ("", "\(enclosingType).", false)
        }
        return ("let suite = try await TableTestRows.suite(\(enclosingType)())\n        ", "suite.", true)
    }

    /// The global actor of the function, or else of its enclosing type, as an attribute prefix.
    private static func isolation(of function: FunctionDeclSyntax, in context: some MacroExpansionContext) -> String {
        let enclosingAttributes = context.lexicalContext.lazy
            .compactMap { $0.asProtocol(WithAttributesSyntax.self)?.attributes }
            .first ?? []
        return (Array(enclosingAttributes) + Array(function.attributes))
            .compactMap(\.globalActorName)
            .last
            .map { "@\($0) " } ?? ""
    }
}

extension FunctionDeclSyntax {
    var parameters: FunctionParameterListSyntax {
        signature.parameterClause.parameters
    }

    var isStatic: Bool {
        modifiers.contains { $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.class) }
    }

    var isNonisolated: Bool {
        modifiers.contains { $0.name.tokenKind == .keyword(.nonisolated) }
    }
}

extension FunctionParameterSyntax {
    /// The argument of each `@ColumnRole` attribute of the parameter.
    fileprivate var columnRoles: [ExprSyntax] {
        attributes.compactMap { element in
            guard case .attribute(let attribute) = element, attribute.namesColumnRole else { return nil }
            return attribute.arguments?.as(LabeledExprListSyntax.self)?.first?.expression
        }
    }
}

extension AttributeSyntax {
    /// Whether the attribute is `@ColumnRole`, also with the module's name before it.
    fileprivate var namesColumnRole: Bool {
        let name = attributeName.as(IdentifierTypeSyntax.self)?.name ?? attributeName.as(MemberTypeSyntax.self)?.name
        return name?.text == "ColumnRole"
    }
}

extension String {
    var withoutBackticks: String {
        filter { $0 != "`" }
    }

    /// Forms a sentence-case title from an identifier and preserves phrases written as raw identifiers.
    var asTestTitle: String {
        guard !contains(where: \.isWhitespace) else { return self }
        let characters = Array(self)
        var words: [String] = []
        var word = ""
        for (index, character) in characters.enumerated() {
            let startsCapitalisedWord = character.isUppercase && word.last.map { previous in
                previous.isLowercase || previous.isNumber
                    || (previous.isUppercase && index + 1 < characters.count && characters[index + 1].isLowercase)
            } == true
            if character == "_" || startsCapitalisedWord {
                if !word.isEmpty { words.append(word) }
                word = ""
            }
            if character != "_" { word.append(character) }
        }
        if !word.isEmpty { words.append(word) }

        let title = words.map { word in
            let isAcronym = word.count > 1 && !word.contains(where: \.isLowercase)
            return isAcronym ? word : word.lowercased()
        }.joined(separator: " ")
        guard let initial = title.first else { return self }
        return initial.uppercased() + title.dropFirst()
    }

    /// Whether the text is a name with no backticks: letters, digits and underscores only. A type
    /// with such a name hides an app type of the same name in the suite.
    var isPlainIdentifier: Bool {
        unicodeScalars.allSatisfy { $0.properties.isXIDContinue || $0 == "_" }
    }

    /// Whether the text can stand between backticks as a name: it holds a letter or a digit, and
    /// no backtick, backslash or control character.
    var canBeRawIdentifier: Bool {
        unicodeScalars.contains { $0.properties.isAlphabetic || $0.properties.numericType != nil }
            && !unicodeScalars.contains {
                $0 == "`" || $0 == "\\" || [.control, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory)
            }
    }
}

extension TableValue {
    /// The text of a header cell. A list, set or map in the header names no column.
    fileprivate var columnName: String {
        guard case .string(let name) = self else { return "" }
        return name
    }
}

extension SyntaxProtocol {
    /// The name of the type this syntax node declares or extends, if it is one.
    var typeName: String? {
        if let decl = self.as(StructDeclSyntax.self) { return decl.name.text }
        if let decl = self.as(ClassDeclSyntax.self) { return decl.name.text }
        if let decl = self.as(ActorDeclSyntax.self) { return decl.name.text }
        if let decl = self.as(EnumDeclSyntax.self) { return decl.name.text }
        if let decl = self.as(ExtensionDeclSyntax.self) { return decl.extendedType.trimmedDescription }
        return nil
    }
}

extension AttributeListSyntax.Element {
    /// The name of the global actor this attribute names: `MainActor`, or another name that
    /// ends in `Actor`. Syntax alone cannot tell a global actor from another attribute.
    fileprivate var globalActorName: String? {
        guard case .attribute(let attribute) = self else {
            return nil
        }
        let name = attribute.attributeName.trimmedDescription
        return name.hasSuffix("Actor") ? name : nil
    }
}

/// An error or a warning about a table, reported at its place in the source.
struct TableTestDiagnostic: DiagnosticMessage {
    let message: String
    let severity: DiagnosticSeverity

    init(_ message: String, severity: DiagnosticSeverity = .error) {
        self.message = message
        self.severity = severity
    }

    var diagnosticID: MessageID {
        MessageID(domain: "TableTest", id: "table")
    }
}

struct MacroError: Error, CustomStringConvertible {
    let description: String

    init(_ description: String) {
        self.description = description
    }
}

@main
struct TableTestPlugin: CompilerPlugin {
    let providingMacros: [Macro.Type] = [TableTestMacro.self]
}
