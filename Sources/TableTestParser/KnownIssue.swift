/// The statement that a data row fails because of a fault that is known, as the comment line
/// `// @known-issue: reason` above the row makes it (SPEC 1.9).
public struct KnownIssue: Sendable, Equatable {
    /// Why the row fails, or `nil` when the marker does not say.
    public let reason: String?
}

extension SourceLine {
    /// The known issue that the line states, or `nil` when the line is not a marker.
    var knownIssue: KnownIssue? {
        guard let comment = scalars.drop(while: \.isTableWhitespace).removingPrefix("//"),
              let rest = comment.drop(while: \.isTableWhitespace).removingPrefix("@known-issue"),
              rest.first.map({ $0 == ":" || $0.isTableWhitespace }) ?? true
        else { return nil }
        let reason = (rest.removingPrefix(":") ?? rest)
            .drop(while: \.isTableWhitespace)
            .reversed().drop(while: \.isTableWhitespace).reversed()
        return KnownIssue(reason: reason.isEmpty ? nil : String(String.UnicodeScalarView(reason)))
    }
}

extension ArraySlice<Unicode.Scalar> {
    /// The scalars after a prefix, or `nil` when they do not start with it.
    fileprivate func removingPrefix(_ prefix: String) -> ArraySlice<Unicode.Scalar>? {
        starts(with: prefix.unicodeScalars) ? dropFirst(prefix.unicodeScalars.count) : nil
    }
}
