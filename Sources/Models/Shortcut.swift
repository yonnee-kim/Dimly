import Carbon.HIToolbox
import Foundation

enum ShortcutKind {
    case brighten
    case dim
}

struct Shortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    /// 녹화 시점에 캡처한 문자. 키코드 표만으로는 대부분의 키를 이름 지을 수 없다.
    /// 기존에 저장된 값과의 호환을 위해 옵셔널이다.
    let character: String?

    init(keyCode: UInt32, modifiers: UInt32, character: String? = nil) {
        self.keyCode = keyCode
        self.modifiers = modifiers
        self.character = character
    }

    /// ⌃⌥⌘] — 기본 밝게
    static let defaultBrighten = Shortcut(
        keyCode: UInt32(kVK_ANSI_RightBracket),
        modifiers: UInt32(controlKey | optionKey | cmdKey)
    )

    /// ⌃⌥⌘[ — 기본 어둡게
    static let defaultDim = Shortcut(
        keyCode: UInt32(kVK_ANSI_LeftBracket),
        modifiers: UInt32(controlKey | optionKey | cmdKey)
    )

    var displayString: String {
        var parts = ""
        if modifiers & UInt32(controlKey) != 0 { parts += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { parts += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { parts += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { parts += "⌘" }
        return parts + (Self.keyName(for: keyCode) ?? character ?? "Key \(keyCode)")
    }

    /// 표에 있는 키만 이름을 준다. Home/End 등 charactersIgnoringModifiers가
    /// 출력 불가능한 유니코드를 주는 키들이 여기 있으므로, displayString은
    /// 이 결과를 character보다 항상 우선해야 한다.
    static func keyName(for keyCode: UInt32) -> String? {
        switch Int(keyCode) {
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_Home: return "↖"
        case kVK_End: return "↘"
        case kVK_PageUp: return "⇞"
        case kVK_PageDown: return "⇟"
        case kVK_ForwardDelete: return "⌦"
        case kVK_F13: return "F13"
        case kVK_F14: return "F14"
        case kVK_F15: return "F15"
        default: return nil
        }
    }
}
