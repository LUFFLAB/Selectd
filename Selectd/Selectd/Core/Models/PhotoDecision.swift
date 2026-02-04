//
//  PhotoDecision.swift
//  Selectd
//
//  Created by bishoe01 on 2/4/26.
//

import Foundation

/// 사진에 대한 사용자의 결정 상태
enum PhotoDecision: String, Codable, Equatable {
    case undecided      // 아직 결정하지 않음 (초기 상태)
    case kept           // 보관함 (왼쪽 스와이프)
    case trashed        // 임시 삭제 (오른쪽 스와이프)
}
