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
            title: String(localized: "onboarding.step.keep.title"),
            instruction: String(localized: "onboarding.step.keep.instruction"),
            cardIcon: "heart.fill",
            cardColor: "pink"
        ),
        OnboardingStep(
            type: .swipeRight,
            title: String(localized: "onboarding.step.trash.title"),
            instruction: String(localized: "onboarding.step.trash.instruction"),
            cardIcon: "xmark.circle.fill",
            cardColor: "gray"
        ),
        OnboardingStep(
            type: .permission,
            title: String(localized: "onboarding.step.permission.title"),
            instruction: String(localized: "onboarding.step.permission.instruction"),
            cardIcon: "photo.on.rectangle.angled",
            cardColor: "orange"
        )
    ]
}
