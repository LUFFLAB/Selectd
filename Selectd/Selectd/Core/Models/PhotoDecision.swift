import Foundation

/// 기록이 없으면 아직 정하지 않은 사진이다.
nonisolated enum PhotoDecision: String, Equatable, Sendable {
    case kept, trashed
}
