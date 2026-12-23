import Foundation

nonisolated enum PhotoDecision: String, Codable, Equatable, Sendable {
    case undecided
    case later
    case kept
    case trashed
}
