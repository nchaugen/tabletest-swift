import Testing
@testable import TableTestMacros

/// The title that a table takes from its function name when it has no title of its own.
@Suite("Derived title")
struct DerivedTitleTests {
    @Test("Writes a function name as a sentence", arguments: [
        ("knowsALeapYear", "Knows a leap year"),
        ("parsesLWINCode", "Parses LWIN code"),
        ("readsXML", "Reads XML"),
        ("roundsTo2Decimals", "Rounds to2 decimals"),
        ("knows_a_leap_year", "Knows a leap year"),
        ("leap", "Leap"),
    ])
    func writesASentence(name: String, title: String) {
        #expect(name.asTestTitle == title)
    }

    @Test("Keeps the spelling of a raw identifier with spaces", arguments: [
        "knows a leap year",
        "Parses an LWIN code",
    ])
    func keepsARawIdentifier(name: String) {
        #expect(name.asTestTitle == name)
    }
}
