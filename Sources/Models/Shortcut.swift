import Carbon.HIToolbox
import Foundation

enum ShortcutKind {
    case brighten
    case dim
}

struct Shortcut: Codable, Equatable {
    let keyCode: UInt32
    let modifiers: UInt32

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
        return parts + Self.keyName(for: keyCode)
    }

    static func keyName(for keyCode: UInt32) -> String {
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
        default: return "Key \(keyCode)"
        }
    }
}
