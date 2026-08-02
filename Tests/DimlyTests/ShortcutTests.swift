import Carbon.HIToolbox
import XCTest
@testable import Dimly

final class ShortcutTests: XCTestCase {
    func testDefaultBrightenDisplayString() {
        XCTAssertEqual(Shortcut.defaultBrighten.displayString, "⌃⌥⌘]")
    }

    func testDefaultDimDisplayString() {
        XCTAssertEqual(Shortcut.defaultDim.displayString, "⌃⌥⌘[")
    }

    /// 표에 없는 키코드는 녹화 시점에 캡처한 문자로 대체한다.
    func testCharacterFallbackForUntabledKey() {
        let shortcut = Shortcut(
            keyCode: UInt32(kVK_ANSI_B),
            modifiers: UInt32(controlKey | optionKey | cmdKey),
            character: "B"
        )
        XCTAssertEqual(shortcut.displayString, "⌃⌥⌘B")
    }

    /// Fix 1을 고정한다: 키코드가 표에 있으면 character가 있어도 표를 우선한다.
    /// charactersIgnoringModifiers는 Home 등에서 출력 불가능한 유니코드를 주므로,
    /// 표가 있는 키에서는 항상 표 이름이 이겨야 한다.
    func testTableTakesPriorityOverCharacterForTabledKey() {
        let shortcut = Shortcut(
            keyCode: UInt32(kVK_Home),
            modifiers: 0,
            character: "\u{F729}"
        )
        XCTAssertEqual(shortcut.displayString, "↖")
    }

    func testModifierOrderingIsControlOptionShiftCommand() {
        let shortcut = Shortcut(
            keyCode: UInt32(kVK_ANSI_B),
            modifiers: UInt32(controlKey | optionKey | shiftKey | cmdKey),
            character: "B"
        )
        XCTAssertEqual(shortcut.displayString, "⌃⌥⇧⌘B")
    }

    func testCodableRoundTripPreservesCharacter() throws {
        let original = Shortcut(
            keyCode: UInt32(kVK_ANSI_B),
            modifiers: UInt32(controlKey),
            character: "B"
        )
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(Shortcut.self, from: data)
        XCTAssertEqual(original, decoded)
    }

    /// round 1 이전에 저장된 값에는 character 필드가 없다. 이런 값도 계속 읽혀야 한다.
    func testDecodingWithoutCharacterFieldStillWorks() throws {
        let json = Data(#"{"keyCode":30,"modifiers":6400}"#.utf8)
        let decoded = try JSONDecoder().decode(Shortcut.self, from: json)

        XCTAssertEqual(decoded.keyCode, 30)
        XCTAssertEqual(decoded.modifiers, 6400)
        XCTAssertNil(decoded.character)
        XCTAssertEqual(decoded.displayString, "⌃⌥⌘]")
    }
}
