//
//  OnboardingPage.swift
//  Selectd
//
//  Created by bishoe01 on 2/6/26.
//

import Foundation

enum OnboardingStepType {
    case swipeLeft
    case swipeRight
    case undo
    case permission
}

struct OnboardingStep: Identifiable {
    let id = UUID()
    let type: OnboardingStepType
    let title: String
    let instruction: String
    let cardIcon: String
    let cardColor: String
}

extension OnboardingStep {
    static let steps: [OnboardingStep] = [
        OnboardingStep(
            type: .swipeLeft,
            title: "보관하기",
            instruction: "좋은 사진이네요!\n왼쪽으로 스와이프해서 보관해보세요",
            cardIcon: "heart.fill",
            cardColor: "pink"
        ),
        OnboardingStep(
            type: .swipeRight,
            title: "삭제하기",
            instruction: "흐릿한 사진이에요\n오른쪽으로 스와이프해서 삭제해보세요",
            cardIcon: "xmark.circle.fill",
            cardColor: "gray"
        ),
        OnboardingStep(
            type: .permission,
            title: "사진 접근 권한",
            instruction: "이제 시작할 준비가 되었어요!\n사진 라이브러리 접근을 허용해주세요",
            cardIcon: "photo.on.rectangle.angled",
            cardColor: "orange"
        )
    ]
}
