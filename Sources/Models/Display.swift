import CoreGraphics

struct Display: Equatable {
    let id: CGDirectDisplayID
    let key: DisplayKey
    let name: String
    let isBuiltin: Bool
    let frame: CGRect
}
