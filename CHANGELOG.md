# TableTest for Swift Changelog

## [Unreleased]

### Added
- An exported report has the two values that a failed `#expect(a == b)` compared, and the column
  that the failure is about, when one side is a parameter of the function. See
  [What the report shows](https://github.com/nchaugen/tabletest-swift#what-the-report-shows).

### Changed
- **Breaking:** `tabletest-format` reads `indent_size` in `.editorconfig` as a number of columns, as
  EditorConfig says, and `tab_width` for tabs. With `indent_style = tab` and `indent_size = 4`, a
  table gets one tab where it got four. Run it once on a project that uses tabs. See
  [Indentation](https://github.com/nchaugen/tabletest-swift#indentation).

### Fixed
- `tabletest-format` no longer deletes the start of a row that has `"""` in a cell of a plain
  `"""` literal. It leaves that table unchanged. Use a raw literal `#"""…"""#` for such a cell.

## [0.5.1] - 2026-12-24

### Changed
- A report can list the tables of a suite in the order of the source file. It needs a
  `tabletest-reporter` version later than 1.8.0.

## [0.5.0] - 2026-12-23

### Added
- Mark a row as a known issue with a `// @known-issue: reason` comment on the line above it. The row does not fail the run while it fails, and fails the test when it passes. See [Known issues](https://github.com/nchaugen/tabletest-swift#known-issues).
- `@ColumnRole` on a parameter tells a report how to show its column: `.lines`, `.namedLines`, `.tree`, or a name of your own. See [Choose how a report shows a column](https://github.com/nchaugen/tabletest-swift#choose-how-a-report-shows-a-column).
- A compile-time warning when the header names the parameters in another order: `From | To` above `(to: Int, from: Int)`. Columns map to parameters by order, so such a table passes the wrong values.
- `CGPoint`, `CGSize` and `CGRect` read a map, such as `[x: 1, y: 2, width: 3, height: 4]`. The list form still works.
- A suite can be an `actor`. Before, a `@TableTest` in an actor did not compile.

### Changed
- **Breaking:** an exported report states a skipped case as a result, with the reason for the skip. Render it with TableTest Reporter 1.8.0 or later: an earlier reporter shows the case as failed.
- **Breaking:** an exported report states a case with a known issue as a result of its own, with the comment of `withKnownIssue`. Before, it was a passed case. This too needs TableTest Reporter 1.8.0 or later.
- An exported report follows version 1 of the report format in [tabletest-spec](https://github.com/nchaugen/tabletest-spec). Each result has a `status`.

### Fixed
- **Breaking:** a page address keeps letters that have no ASCII form: `HTTP запрос` gives `http-запрос`, not `http`. `Satır` gives `satir`, not `satr`. Links to pages with such names break.

## [0.4.0] - 2026-12-19

### Changed
- **Breaking:** `import TableTest` no longer brings in the parser's types `Table`, `Row`, `Cell`, `TableParser`, `ColumnLayout`, `TableFitError` and `TableParseError`. An app type named `Table`, `Row` or `Cell` was ambiguous in a test file. `TableValue` and `TableMapEntry` stay, so a conversion needs no change. A file that uses another parser type adds `import TableTestParser`.
- **Breaking:** a table with a title of one word, such as `@TableTest("Year", table: …)`, has the name of its function in its test ID, not the title: `YearTests/knowsALeapYear/scenarios(_:)`. Before, the macro declared a type `Year` in the suite, and that type hid an app type of the same name. The title is still the display name and the title in a report.
- The declarations that only the generated code calls are out of the documentation: `TableTestRows`, `TableTestRow.decode`, `TableParameter`, `TableSource`, `TableCellError` and `TableTestReporting`. Any release can change them.
- The package accepts swift-syntax 604: the range is `602.0.0..<605.0.0`.
- A table with no title takes a title from its function name: `knowsALeapYear` gives `Knows a leap year` in Swift Testing and in an exported report. An acronym keeps its capitals, and a raw identifier with spaces keeps its spelling. The test ID does not change.

### Documentation
- The README says that a display name is part of the test ID, and that two tables in one type cannot have the same display name or the same function base name.

## [0.3.0] - 2026-11-25

### Added
- A table takes the doc comment above its `@TableTest` function as its description in an exported report. A note about a skipped or unfinished case follows it.
- A suite takes the doc comment above its type as its description in an exported report. The doc comment of an extension does not count.
- An exported report groups the suites by the folders of their files below the test target: a suite in `AppTests/Cellar/` has the class name `AppTests.Cellar.BottleTests`. `joined-results.json` lists its tables in that order.

### Changed
- `tabletest-export` fetches the details of the table tests in parallel. On a run of 1,097 tables the export takes 7 seconds instead of 123.

## [0.2.0] - 2026-11-24

### Added
- `TableTestRow` guarantees direct reflected `Int` fields named `index` and `caseNumber` for report exporters.
- Reporting builds emit a companion manifest per table.
- The `tabletest-export` executable exports Xcode result bundles as TableTest Reporter YAML and preserves outcomes by destination, configuration, and attempt. A suite takes its `@Suite` display name as its title, and suites and tables get the same slugs as in a JVM report. The exporter warns about a table test that ran without its companion.

### Fixed
- Xcode shows a separate result for each case whose name another case of the table also has. Each of these cases adds its row and case number to its name, as in `Check leap years (Year = 2004) [2.1]`. Before, Xcode merged them into one result.

### Documentation
- The README says `@retroactive` only for an Xcode app project: in a Swift package, the app and its tests are one package, and `@retroactive` is an error there
## [0.1.2] - 2026-11-10

### Added
- `TableValue.readingFields` reads a map cell field by field in a `TableValueDecodable` conversion, so a cell names only the fields it sets: `[rows: 4]` for a type whose other fields have defaults. A key that the conversion does not read fails the cell, and an error names the key: ``Cannot convert `x` to Int (at `rows`)``

### Documentation
- The README says that a conformance of an app type in the test target needs a `public` initialiser
- The README examples use cooking, which every reader knows, in place of wine-tasting terms
## [0.1.1] - 2026-11-10

### Added
- A map cell can leave out a list, set or map field of a `Decodable` struct, which is then empty: `[body: light]` for a struct with `var aromas: Set<Aroma> = []`

### Fixed
- A `@TableTest` in a type whose `init` throws or is `async` compiles; an `init` that throws fails the row, as it fails a Swift Testing test

## [0.1.0] - 2026-11-09

The first release: TableTest tables for Swift Testing. The table format is the one that
TableTest for the JVM uses, defined by `tabletest-spec`.

### Added
- `@TableTest`: runs a function once for each row of a table, as a Swift Testing test. Three forms: a table, a title and traits with a table, and traits with a table
- A scenario column names each row in the test results; value sets run a row once for each element, and a `Set` parameter takes the whole set
- A malformed table is a compile-time error at its row; a cell that does not convert fails only its own row, at its row's line
- Conversion of each cell to its parameter type: `Decodable` types, built-ins (`Decimal`, `URL`, `Date`, `ClosedRange`, `Range`, `Character`, `Duration`, `TimeZone`, `Locale`, `Locale.Currency`, `DateComponents`) and `LosslessStringConvertible` types
- Enums: a `String` raw value, else the case name; a `Codable` enum with associated values reads its Swift spelling, such as `month(year: 2025, month: 3)`
- `TableTextDecodable` and `TableValueDecodable` for a type's own conversion, and `TableValue.converted(to:)` to convert part of a cell
- `TableTestParser`, the parser, with no dependencies; it passes the parse and run fixtures of `tabletest-spec`
- `TableTestFormat` and the `tabletest-format` command line tool: align the tables in `.swift` and `.table` files, with indentation from `.editorconfig` or `.swift-format`; they pass the format fixtures of `tabletest-spec`
- The `tabletest-format` command plugin, for Swift packages and Xcode projects
