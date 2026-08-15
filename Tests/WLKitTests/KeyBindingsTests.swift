import XCTest
@testable import WLKit

final class KeyBindingsTests: XCTestCase {

    private func parse(_ json: String) -> KeyBindings {
        KeyBindings.parse(Data(json.utf8))
    }

    func testMissingFileMeansDefaults() {
        let bindings = KeyBindings()
        XCTAssertEqual(bindings.text(for: 9), "Open PRs for all active GitButler branches")
        XCTAssertEqual(bindings.text(for: 12), "Run but pull")
        XCTAssertNil(bindings.text(for: 10), "the wide key defaults to voice, not text")
        XCTAssertNil(bindings.text(for: 11))
    }

    /// The defaults are meaningless on a key the pad does not route to a macro,
    /// so the two lists have to keep agreeing.
    func testDefaultsSitOnTheMacroKeys() {
        XCTAssertEqual(KeyBindings.defaults.keys.sorted(), Pad.macroKeyIDs.sorted())
        XCTAssertFalse(Pad.macroKeyIDs.contains(Pad.landKeyID),
                       "the land key answers before any macro on it would")
    }

    func testFileOverridesAKeyAndKeepsTheOtherDefault() {
        let bindings = parse(#"{"keys": {"9": "Ship it"}}"#)
        XCTAssertEqual(bindings.text(for: 9), "Ship it")
        XCTAssertEqual(bindings.text(for: 12), "Run but pull")
    }

    /// "10+11" is the wide key spoken of as one: both halves get the string.
    func testWideKeyBindsBothHalvesTogether() {
        let bindings = parse(#"{"keys": {"10+11": "Summarise your progress"}}"#)
        XCTAssertEqual(bindings.text(for: 10), "Summarise your progress")
        XCTAssertEqual(bindings.text(for: 11), "Summarise your progress")
    }

    func testWideKeyHalvesCanDiffer() {
        let bindings = parse(#"{"keys": {"10": "left half", "11": "right half"}}"#)
        XCTAssertEqual(bindings.text(for: 10), "left half")
        XCTAssertEqual(bindings.text(for: 11), "right half")
    }

    /// An empty string unbinds: the key goes dark rather than typing nothing.
    func testEmptyStringUnbindsADefault() {
        let bindings = parse(#"{"keys": {"12": ""}}"#)
        XCTAssertNil(bindings.text(for: 12))
        XCTAssertEqual(bindings.text(for: 9), "Open PRs for all active GitButler branches")
    }

    func testMalformedFileFallsBackToDefaults() {
        XCTAssertEqual(parse("not json"), KeyBindings())
        XCTAssertEqual(parse(#"{"keys": "nope"}"#), KeyBindings())
    }

    func testClaudeModelAndEffortListsHaveDefaults() {
        let bindings = KeyBindings()
        XCTAssertEqual(bindings.claudeModels, ["fable", "opus", "sonnet", "haiku"])
        XCTAssertEqual(bindings.claudeEfforts, ["low", "medium", "high", "xhigh", "max"])
    }

    func testClaudeListsAreOverridable() {
        let bindings = parse(#"{"claude": {"models": ["opus", "sonnet"], "efforts": ["low", "high"]}}"#)
        XCTAssertEqual(bindings.claudeModels, ["opus", "sonnet"])
        XCTAssertEqual(bindings.claudeEfforts, ["low", "high"])
        XCTAssertEqual(bindings.text(for: 9), "Open PRs for all active GitButler branches",
                       "key defaults survive a claude-only config")
    }

    func testEmptyClaudeListsFallBackToDefaults() {
        let bindings = parse(#"{"claude": {"models": []}}"#)
        XCTAssertEqual(bindings.claudeModels, KeyBindings.defaultClaudeModels)
    }

    /// Codex's list has no default to fall back on: it is a copy of what that
    /// TUI offers, and guessing it would put wrong names next to the numbers.
    func testCodexModelsAreEmptyUntilConfigured() {
        XCTAssertEqual(KeyBindings().codexModels, [])
        XCTAssertEqual(parse(#"{"codex": {"models": []}}"#).codexModels, [])
    }

    func testCodexModelsComeFromTheFile() {
        let bindings = parse(#"{"codex": {"models": ["gpt-5.6-sol", "gpt-5.6-codex"]}}"#)
        XCTAssertEqual(bindings.codexModels, ["gpt-5.6-sol", "gpt-5.6-codex"])
        XCTAssertEqual(bindings.claudeModels, KeyBindings.defaultClaudeModels,
                       "a codex-only config leaves the claude side alone")
    }

    // MARK: - Chords

    /// Unlike the text macros there is nothing sensible to default to: a chord
    /// presses keys in a live pane, so guessing one would act on its own.
    func testChordsAreEmptyUntilConfigured() {
        XCTAssertNil(KeyBindings().chord(for: 12))
        XCTAssertNil(parse(#"{"keys": {"9": "Ship it"}}"#).chord(for: 9))
    }

    func testASingleStringIsAOneKeyChord() {
        XCTAssertEqual(parse(#"{"chords": {"12": "enter"}}"#).chord(for: 12), ["enter"])
    }

    /// An array is a sequence pressed in order, which is how a chord can do
    /// something a single key cannot — clear the line, then submit it.
    func testAnArrayIsASequence() {
        let bindings = parse(#"{"chords": {"9": ["ctrl+a", "enter"]}}"#)
        XCTAssertEqual(bindings.chord(for: 9), ["ctrl+a", "enter"])
    }

    /// The text defaults are inherited rather than chosen, so an explicitly
    /// configured chord should not have to unbind them first.
    func testChordOutranksATextMacroOnTheSameKey() {
        let bindings = parse(#"{"chords": {"12": "enter"}}"#)
        XCTAssertEqual(bindings.chord(for: 12), ["enter"])
        XCTAssertEqual(bindings.text(for: 12), "Run but pull",
                       "the text is still there; precedence is the caller's job")
    }

    /// "10+11" means the wide key as one, exactly as it does for text.
    func testWideKeyChordBindsBothHalves() {
        let bindings = parse(#"{"chords": {"10+11": "esc"}}"#)
        XCTAssertEqual(bindings.chord(for: 10), ["esc"])
        XCTAssertEqual(bindings.chord(for: 11), ["esc"])
    }

    func testEmptyChordUnbinds() {
        XCTAssertNil(parse(#"{"chords": {"12": ""}}"#).chord(for: 12))
        XCTAssertNil(parse(#"{"chords": {"12": []}}"#).chord(for: 12))
        XCTAssertNil(parse(#"{"chords": {"12": ["", ""]}}"#).chord(for: 12))
    }

    /// A wrong shape is skipped rather than crashing or half-applying — the
    /// same contract the rest of the file has.
    func testMalformedChordsAreIgnored() {
        XCTAssertNil(parse(#"{"chords": {"12": 5}}"#).chord(for: 12))
        XCTAssertEqual(parse(#"{"chords": "nope"}"#), KeyBindings())
        XCTAssertEqual(parse(#"{"chords": {"12": "enter", "nonsense": "esc"}}"#).chord(for: 12),
                       ["enter"], "an unparseable key name drops that entry alone")
    }
}
