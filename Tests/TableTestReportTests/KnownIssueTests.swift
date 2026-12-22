import Foundation
import Testing
@testable import TableTestReport

@Suite("A known issue in a result bundle")
struct KnownIssueTests {
    /// The details are the ones that `xcresulttool` gives for a case with
    /// `withKnownIssue("a five rounds down")`, with the type of the argument changed to a table row.
    @Test("Reads the comment of the known issue")
    func readsTheCommentOfTheKnownIssue() throws {
        let details = try JSONDecoder().decode(TestDetails.self, from: Data("""
            {
              "devices": [{"deviceId": "mac", "deviceName": "My Mac"}],
              "testPlanConfigurations": [{"configurationId": "1", "configurationName": "Test Scheme Action"}],
              "testRuns": [{
                "nodeType": "Arguments", "name": "15 | 20", "result": "Expected Failure",
                "nodeIdentifierURL": "test://com.apple.xcode/Known/KnownTests/rounds?args=1",
                "children": [
                  {"nodeType": "Arguments", "name": "Arguments", "children": [
                    {"nodeType": "Test Value", "name": "row : 15 | 20", "details": "TableTest.TableTestRow", "children": [
                      {"nodeType": "Test Value", "name": "index : 2", "details": "Swift.Int"},
                      {"nodeType": "Test Value", "name": "caseNumber : 1", "details": "Swift.Int"}
                    ]}
                  ]},
                  {"nodeType": "Test Case Run", "name": "a five rounds down", "result": "Expected Failure"}
                ]
              }]
            }
            """.utf8))

        let run = try #require(try details.runs().first)

        #expect(run.status.result == .knownIssue)
        #expect(run.message == "a five rounds down")
    }
}
