import Testing
import Foundation
@testable import KeyCast

@Suite("KeyCast Core Tests")
struct KeyCastTests {
    @Test("Calculator evaluates math, percentages, hex, units, colors, and dates")
    func calculator() {
        let calc = CalculatorService.shared
        #expect(calc.evaluate("2 + 3 * 4")?.formattedResult == "14")
        #expect(calc.evaluate("sqrt(144)")?.formattedResult == "12")
        #expect(calc.evaluate("20% of 150")?.formattedResult == "30")
        #expect(calc.evaluate("0xff")?.formattedResult == "255")
        #expect(calc.evaluate("100 c to f")?.formattedResult == "212 F")
        #expect(calc.evaluate("10 km to m")?.formattedResult == "10,000 m")
        #expect(calc.evaluate("#ff5500")?.color != nil)
        #expect(calc.evaluate("5 days from now") != nil)
        #expect(calc.evaluate("time in tokyo") != nil)
    }

    @Test("Free-tier limits match Raycast Free plan")
    func freePlanLimits() {
        #expect(KeyCastFreeLimits.maxFreeNotes == 5)
        #expect(KeyCastFreeLimits.allowedRetentionDays == [.oneWeek, .oneMonth, .threeMonths])
    }

    @Test("SearchEngine ranks exact, prefix, and initials matches")
    func searchEngineRanking() {
        let engine = SearchEngine.shared
        let item1 = RootCommandItem(id: "t1", title: "Safari", subtitle: "Application", category: .application, action: {})
        let item2 = RootCommandItem(id: "t2", title: "System Settings", subtitle: "System", category: .systemSetting, action: {})
        #expect(engine.score(query: "saf", item: item1, alias: nil, isFavorite: false) != nil)
        #expect(engine.score(query: "saf", item: item2, alias: nil, isFavorite: false) == nil)
        #expect(engine.score(query: "ss", item: item2, alias: nil, isFavorite: false) != nil)
    }

    @Test("Snippets expand dynamic placeholders")
    func snippetExpansion() {
        let expanded = SnippetsManager.shared.expandPlaceholders(in: "ID: {uuid} on {date}")
        #expect(!expanded.contains("{uuid}"))
        #expect(!expanded.contains("{date}"))
    }

    @Test("ScriptCommandsService parses Raycast metadata headers")
    func scriptParsing() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("test_cmd.sh")
        let script = """
        #!/bin/zsh
        # @raycast.title Hello KeyCast
        # @raycast.mode compact
        # @raycast.packageName Testing
        echo "ok"
        """
        try script.write(to: tmp, atomically: true, encoding: .utf8)
        let parsed = ScriptCommandsService.parseScript(at: tmp.path)
        #expect(parsed?.title == "Hello KeyCast")
        #expect(parsed?.mode == "compact")
        #expect(parsed?.packageName == "Testing")
        try? FileManager.default.removeItem(at: tmp)
    }
}
