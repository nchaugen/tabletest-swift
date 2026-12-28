/// One indent level: a number of spaces or tabs. A level of tabs can end with spaces, where it is
/// not a whole number of tabs wide.
public struct Indentation: Equatable, Sendable {
    public enum Style: Sendable {
        case spaces
        case tabs
    }

    public let style: Style
    public let size: Int
    /// The number of spaces after the tabs.
    public let extraSpaces: Int

    public init(style: Style, size: Int, extraSpaces: Int = 0) {
        self.style = style
        self.size = size
        self.extraSpaces = extraSpaces
    }
}
