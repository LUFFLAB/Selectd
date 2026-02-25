//
//  OnboardingView.swift
//  Selectd
//
//  Created by bishoe01 on 2/6/26.
//

import SwiftUI

struct OnboardingView: View {
    @Environment(PermissionManager.self) private var permissionManager
    @Binding var isOnboardingComplete: Bool
    
    @State private var currentStep = 0
    @State private var cardOffset: CGSize = .zero
    @State private var hasCompletedAction = false
    
    private let steps = OnboardingStep.steps
    
    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()
            
            VStack(spacing: 0) {
                // 진행 인디케이터
                HStack(spacing: 8) {
                    ForEach(0..<steps.count, id: \.self) { index in
                        Capsule()
                            .fill(currentStep >= index ? Color.accentColor : Color.gray.opacity(0.3))
                            .frame(width: currentStep == index ? 32 : 8, height: 8)
                            .animation(.spring(response: 0.3), value: currentStep)
                    }
                }
                .padding(.top, 60)
                .padding(.bottom, 20)
                
                // 현재 단계 콘텐츠
                if currentStep < steps.count {
                    OnboardingStepView(
                        step: steps[currentStep],
                        cardOffset: $cardOffset,
                        hasCompletedAction: $hasCompletedAction,
                        onComplete: {
                            advanceToNextStep()
                        }
                    )
                    .id(currentStep)
                }
            }
        }
    }
    
    private func advanceToNextStep() {
        if currentStep < steps.count - 1 {
            withAnimation {
                currentStep += 1
                hasCompletedAction = false
                cardOffset = .zero
            }
        } else {
            // 마지막 단계 완료 - 권한 요청
            Task {
                await requestPermissionAndComplete()
            }
        }
    }
    
    private func requestPermissionAndComplete() async {
        await permissionManager.requestPhotoAccess()
        UserDefaults.standard.set(true, forKey: "hasCompletedOnboarding")
        
        withAnimation {
            isOnboardingComplete = true
        }
    }
}

struct OnboardingStepView: View {
    let step: OnboardingStep
    @Binding var cardOffset: CGSize
    @Binding var hasCompletedAction: Bool
    let onComplete: () -> Void
    
    @State private var showSuccess = false
    
    var body: some View {
        VStack(spacing: 20) {
            // 제목과 설명
            VStack(spacing: 12) {
                Text(step.title)
                    .font(.system(size: 28, weight: .bold))
                
                Text(step.instruction)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(6)
                    .padding(.horizontal, 32)
            }
            .padding(.top, 20)
            
            Spacer()
            
            // 인터랙티브 카드 영역
            if step.type == .permission {
                permissionView
            } else if showSuccess {
                successView
            } else {
                practiceCardArea
            }
            
            Spacer()
            
            // 하단 버튼/액션 영역
            actionArea
                .padding(.horizontal, 32)
                .padding(.bottom, 40)
        }
    }
    
    // MARK: - Practice Card Area
    
    @ViewBuilder
    private var practiceCardArea: some View {
        ZStack {
            // 배경 카드들
            ForEach(0..<3, id: \.self) { index in
                if index > 0 {
                    demoCardBackground
                        .scaleEffect(1.0 - Double(index) * 0.05)
                        .offset(y: Double(index) * 8)
                        .opacity(0.5)
                }
            }
            
            // 메인 카드
            demoCard
                .offset(cardOffset)
                .rotationEffect(.degrees(Double(cardOffset.width / 20)))
                .gesture(
                    DragGesture()
                        .onChanged { value in
                            cardOffset = value.translation
                        }
                        .onEnded { value in
                            handleSwipeEnd(value.translation)
                        }
                )
            
            // 스와이프 인디케이터
            if abs(cardOffset.width) > 20 {
                swipeIndicator
            }
        }
        .frame(height: 450)
        .padding(.horizontal, 24)
    }
    
    @ViewBuilder
    private var demoCard: some View {
        VStack(spacing: 0) {
            // 상단 메타데이터 영역
            HStack {
                Label("onboarding.samplePhoto", systemImage: "calendar")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Label("onboarding.sampleLocation", systemImage: "location.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.systemBackground).opacity(0.95))
            
            // 카드 메인 영역
            ZStack {
                Color(.systemBackground)
                
                // 실제 이미지
                if step.type == .swipeLeft {
                    Image("onboardingCat")
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                } else if step.type == .swipeRight {
                    Image("onboardingTrash")
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                }
                
                // 스와이프 오버레이
                if abs(cardOffset.width) > 0 {
                    Rectangle()
                        .fill(cardOffset.width < 0 ? Color.green.opacity(0.1) : Color.red.opacity(0.1))
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(borderColor, lineWidth: borderWidth)
        )
        .shadow(color: .black.opacity(0.1), radius: 4)
    }
    
    @ViewBuilder
    private var demoCardBackground: some View {
        RoundedRectangle(cornerRadius: 20)
            .fill(Color(.systemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(Color(.separator).opacity(0.3), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.05), radius: 2)
    }
    
    @ViewBuilder
    private var swipeIndicator: some View {
        VStack {
            HStack {
                Spacer()
                
                if cardOffset.width < 0 {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.green)
                        .padding(.top, 80)
                        .opacity(min(abs(cardOffset.width) / 100.0, 1.0))
                } else if cardOffset.width > 0 {
                    Image(systemName: "trash.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.red)
                        .padding(.top, 80)
                        .opacity(min(abs(cardOffset.width) / 100.0, 1.0))
                }
                
                Spacer()
            }
            Spacer()
        }
    }
    
    // MARK: - Permission View
    
    @ViewBuilder
    private var permissionView: some View {
        VStack(spacing: 32) {
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.15))
                    .frame(width: 160, height: 160)
                
                Image(systemName: step.cardIcon)
                    .font(.system(size: 72))
                    .foregroundStyle(.orange)
            }
        }
    }
    
    // MARK: - Success View
    
    @ViewBuilder
    private var successView: some View {
        VStack(spacing: 32) {
            ZStack {
                Circle()
                    .fill(Color.green.opacity(0.15))
                    .frame(width: 160, height: 160)
                
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 72))
                    .foregroundStyle(.green)
            }
            
            Text("onboarding.success")
                .font(.system(size: 24, weight: .bold))
            
            Button {
                onComplete()
            } label: {
                Text("common.next")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 200)
                    .frame(height: 56)
                    .background(Color.accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        }
        .frame(height: 450)
    }
    
    // MARK: - Action Area
    
    @ViewBuilder
    private var actionArea: some View {
        if step.type == .permission {
            Button {
                onComplete()
            } label: {
                Text("onboarding.allowAndStart")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                    .background(Color.accentColor)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
        } else {
            EmptyView()
        }
    }
    
    // MARK: - Helpers
    
    private var cardIconColor: Color {
        switch step.cardColor {
        case "pink": return .pink
        case "gray": return .gray
        case "blue": return .blue
        case "orange": return .orange
        default: return .accentColor
        }
    }
    
    private var borderColor: Color {
        if abs(cardOffset.width) > 20 {
            return cardOffset.width < 0 ? .green : .red
        }
        return Color(.separator).opacity(0.5)
    }
    
    private var borderWidth: CGFloat {
        if abs(cardOffset.width) > 20 {
            let progress = min(abs(cardOffset.width) / 100.0, 1.0)
            return progress * 4.0
        }
        return 1.0
    }
    
    private func handleSwipeEnd(_ translation: CGSize) {
        let swipeThreshold: CGFloat = 100
        
        if step.type == .swipeLeft && translation.width < -swipeThreshold {
            completeSwipe(translation)
        } else if step.type == .swipeRight && translation.width > swipeThreshold {
            completeSwipe(translation)
        } else {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                cardOffset = .zero
            }
        }
    }
    
    private func completeSwipe(_ translation: CGSize) {
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
            cardOffset = CGSize(
                width: translation.width > 0 ? 500 : -500,
                height: translation.height
            )
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            withAnimation {
                showSuccess = true
            }
        }
    }
}

#Preview {
    OnboardingView(isOnboardingComplete: .constant(false))
        .environment(PermissionManager())
}
