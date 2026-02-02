//
//  PermissionRequestView.swift
//  Selectd
//
//  Created by bishoe01 on 2/2/26.
//

import Photos
import SwiftUI

struct PermissionRequestView: View {
    @Environment(PermissionManager.self) private var permissionManager

    var body: some View {
        VStack(spacing: 32) {
            Spacer()

            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 80))
                .foregroundStyle(.accent)

            VStack(spacing: 12) {
                Text("사진 접근 권한이 필요합니다")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("Selectd는 사진을 정리하고 관리하기 위해\n사진 라이브러리에 접근해야 합니다.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            Spacer()

            VStack(spacing: 12) {
                if permissionManager.photoStatus == .notDetermined {
                    Button {
                        Task {
                            await permissionManager.requestPhotoAccess()
                        }
                    } label: {
                        Text("사진 접근 허용")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    VStack(spacing: 12) {
                        Text("설정에서 사진 접근을 허용해주세요")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Button {
                            openSettings()
                        } label: {
                            Text("설정으로 이동")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.glassProminent)
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 48)
        }
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }
}

#Preview("Not Determined") {
    PermissionRequestView()
        .environment(PermissionManager())
}
