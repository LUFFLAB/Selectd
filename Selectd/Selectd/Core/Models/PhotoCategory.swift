//
//  PhotoCategory.swift
//  Selectd
//
//  Created by bishoe01 on 2/7/26.
//

import Foundation
import SwiftUI

enum PhotoCategoryType {
    case today           // 오늘 찍은 사진
    case recent          // 최근 사진 (7일, 30일)
    case largeFiles      // 용량 큰 사진
}

struct PhotoCategory: Identifiable, Hashable {
    let id = UUID()
    let type: PhotoCategoryType
    let title: String
    let subtitle: String
    let icon: String
    let gradientColors: [Color]
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
    
    static func == (lhs: PhotoCategory, rhs: PhotoCategory) -> Bool {
        lhs.id == rhs.id
    }
    
    static func allCategories() -> [PhotoCategory] {
        return [
            PhotoCategory(
                type: .today,
                title: "오늘 찍은 사진",
                subtitle: "오늘 찍은 사진들을 정리해보세요",
                icon: "calendar.badge.clock",
                gradientColors: [Color.blue, Color.cyan]
            ),
            PhotoCategory(
                type: .recent,
                title: "최근 사진",
                subtitle: "최근 7일간의 사진",
                icon: "clock.arrow.circlepath",
                gradientColors: [Color.orange, Color.yellow]
            ),
            PhotoCategory(
                type: .largeFiles,
                title: "용량 큰 사진",
                subtitle: "용량이 많이 차지하는 사진들",
                icon: "arrow.up.doc.fill",
                gradientColors: [Color.red, Color.orange]
            )
        ]
    }
}
