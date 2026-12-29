import UIKit

enum Haptic {
    case pass, check, drop, armed, undo

    func play() {
        guard UserDefaults.standard.object(forKey: "haptic_enabled") as? Bool ?? true else { return }
        switch self {
        case .pass: Self.soft.impactOccurred(intensity: 0.55)
        case .check, .armed: Self.selection.selectionChanged()
        case .drop: Self.medium.impactOccurred(intensity: 0.8)
        case .undo: Self.soft.impactOccurred(intensity: 0.9)
        }
    }

    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let selection = UISelectionFeedbackGenerator()
}
