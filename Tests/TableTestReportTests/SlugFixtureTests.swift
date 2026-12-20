import Foundation
import SpecFixtures
import Testing
@testable import TableTestReport

/// Runs the slug fixtures of `tabletest-spec` against ``Slug`` (SPEC 5.11). The JVM reporter runs
/// the same fixtures, so a name gives the same slug from both.
@Suite("Spec slug fixtures")
struct SlugFixtureTests {
    @Test("Finds the vendored slug fixture cases")
    func findsVendoredSlugFixtureCases() throws {
        #expect(try SlugFixture.all().count > 0)
    }

    @Test("Makes the slug of each fixture's name", arguments: try SlugFixture.all())
    func makesTheSlug(_ fixture: SlugFixture) {
        #expect(Slug.of(fixture.input) == fixture.expect, "rule \(fixture.rule)")
    }
}

/// One slug fixture case: a name, and the slug a writer must make from it.
struct SlugFixture: Sendable, Decodable, CustomTestStringConvertible {
    /// The fixture file the case comes from, set after decoding.
    var file = ""
    let name: String
    let rule: String
    let input: String
    let expect: String

    private enum CodingKeys: String, CodingKey {
        case name, rule, input, expect
    }

    var testDescription: String {
        "\(file) › \(name)"
    }

    /// Every case of every vendored slug fixture file, in file and case order.
    static func all() throws -> [SlugFixture] {
        let directory = Bundle.module.url(forResource: "slug", withExtension: nil, subdirectory: "spec")
        return try FixtureFiles.files(in: directory).flatMap { file in
            try FixtureFiles.cases(SlugFixture.self, in: file).map { fixture in
                var located = fixture
                located.file = file.lastPathComponent
                return located
            }
        }
    }
}
