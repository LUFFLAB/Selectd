//
//  MoveToAlbumSheet.swift
//  Selectd
//
//  Created by bishoe01 on 3/2/26.
//

import SwiftUI

struct MoveToAlbumSheet: View {
    let viewModel: HomeViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var showingNewAlbumAlert = false
    @State private var newAlbumName = ""
    @State private var albumToDelete: PhotoAlbum?

    // 사용자 생성 앨범만 필터링 (스마트 앨범 제외)
    private var movableAlbums: [PhotoAlbum] {
        viewModel.albums.filter { $0.canMovePhotosTo }
    }

    var body: some View {
        NavigationStack {
            contentView
                .navigationTitle("home.moveSheet.title")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("common.cancel") {
                            dismiss()
                        }
                    }
                }
        }
        .presentationDetents([.medium, .large])
        .alert("home.moveSheet.newAlbum", isPresented: $showingNewAlbumAlert) {
            TextField(String(localized: "home.moveSheet.albumName"), text: $newAlbumName)
            Button("common.cancel", role: .cancel) {
                newAlbumName = ""
            }
            Button("common.create") {
                if !newAlbumName.isEmpty {
                    viewModel.createAlbumAndMove(albumTitle: newAlbumName)
                    newAlbumName = ""
                }
            }
        } message: {
            Text("home.moveSheet.newAlbumMessage")
        }
        .alert("home.moveSheet.deleteAlbum", isPresented: Binding(
            get: { albumToDelete != nil },
            set: { if !$0 { albumToDelete = nil } }
        )) {
            Button("common.cancel", role: .cancel) {
                albumToDelete = nil
            }
            Button("common.delete", role: .destructive) {
                if let album = albumToDelete {
                    viewModel.deleteAlbum(album)
                    albumToDelete = nil
                }
            }
        } message: {
            if let album = albumToDelete {
                Text(String(format: String(localized: "home.moveSheet.deleteAlbumMessage"), album.title))
            }
        }
    }

    @ViewBuilder
    private var contentView: some View {
        if movableAlbums.isEmpty {
            VStack(spacing: 20) {
                ContentUnavailableView(
                    "home.moveSheet.noAlbums",
                    systemImage: "folder.badge.plus",
                    description: Text("home.moveSheet.noAlbumsDescription")
                )

                Button {
                    showingNewAlbumAlert = true
                } label: {
                    Label("home.moveSheet.newAlbum", systemImage: "folder.badge.plus")
                        .font(.headline)
                        .padding()
                        .frame(maxWidth: 200)
                        .background(Color.blue)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        } else {
            List {
                ForEach(movableAlbums) { album in
                    Button {
                        viewModel.handleMoveToAlbum(album)
                        dismiss()
                    } label: {
                        HStack {
                            Image(systemName: "folder.fill")
                                .foregroundStyle(.orange)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(album.title)
                                        .font(.body)
                                        .foregroundStyle(.primary)

                                    if album.type == .sharedAlbum {
                                        Image(systemName: "person.2.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.blue)
                                    }
                                }

                                Text(String(format: String(localized: "common.photoCount"), album.photoCount))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if album.id == viewModel.selectedAlbum.id {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        if album.canDelete {
                            Button(role: .destructive) {
                                albumToDelete = album
                            } label: {
                                Label("common.delete", systemImage: "trash")
                            }
                        }
                    }
                }

                // 새 앨범 만들기 버튼
                Section {
                    Button {
                        showingNewAlbumAlert = true
                    } label: {
                        HStack {
                            Image(systemName: "folder.badge.plus")
                                .foregroundStyle(.blue)
                            Text("home.moveSheet.newAlbum")
                                .foregroundStyle(.blue)
                        }
                    }
                }
            }
        }
    }
}
