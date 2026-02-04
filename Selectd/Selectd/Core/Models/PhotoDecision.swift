//
//  PhotoDecision.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Foundation

/// 사진에 대한 유저의 결정 상태
enum PhotoDecision: String, Codable, Equatable {
    case pending // 보류 (아직 결정 안 함)
    case trashed // 임시 삭제 (복구 가능)
    case kept // 보관 (미래 확장용)
}
