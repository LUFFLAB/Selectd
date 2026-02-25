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
                Text("permission.title")
                    .font(.title2)
                    .fontWeight(.bold)

                Text("permission.description")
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
                        Text("permission.allow")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    VStack(spacing: 12) {
                        Text("permission.allowInSettings")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)

                        Button {
                            openSettings()
                        } label: {
                            Text("permission.goToSettings")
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
