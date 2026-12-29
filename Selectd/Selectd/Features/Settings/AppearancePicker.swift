import SwiftUI

/// 화면 모드를 내 사진이 놓인 작은 홈 화면으로 보여 준다.
struct AppearancePicker: View {
    @Environment(PhotoLibraryService.self) private var photos
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("appearance") private var appearance = AppAppearance.system

    var body: some View {
        let tiles = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(spacing: 16))
        VStack(alignment: .leading, spacing: 16) {
            Text("appearance.title").accessibilityAddTraits(.isHeader)
            tiles {
                tile("appearance.system", .system)
                tile("appearance.light", .light)
                tile("appearance.dark", .dark)
            }
        }
        .padding(.vertical, 6)
    }

    private func tile(_ title: LocalizedStringKey, _ mode: AppAppearance) -> some View {
        let on = appearance == mode
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge ? AnyLayout(HStackLayout(spacing: 18)) : AnyLayout(VStackLayout(spacing: 12))
        return Button { appearance = mode } label: {
            layout {
                preview(mode)
                    .clipShape(.rect(cornerRadius: 12))
                    .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.12)) }
                    .overlay { if on { RoundedRectangle(cornerRadius: 16).strokeBorder(.primary, lineWidth: 2.5).padding(-5) } }
                    .frame(maxWidth: isLarge ? 96 : 120)
                Text(title).font(.footnote.weight(.semibold)).foregroundStyle(on ? .primary : .secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func preview(_ mode: AppAppearance) -> some View {
        home.environment(\.colorScheme, mode == .dark ? .dark : .light)
            .overlay {
                if mode == .system {
                    home.environment(\.colorScheme, .dark).mask { HStack(spacing: 0) { Color.clear; Color.black } }
                }
            }
    }

    private var home: some View {
        let index = photos.index
        let ids = index.days.prefix(4).compactMap { index.rolls[$0]?.shots.first?.id }
        return VStack(alignment: .leading, spacing: 5) {
            Capsule().frame(width: 26, height: 4).padding(.vertical, 3)
            photo(ids.first).clipShape(.rect(cornerRadius: 6))
            HStack(spacing: 4) {
                ForEach(1..<4) { place in
                    photo(place < ids.count ? ids[place] : nil).clipShape(.rect(cornerRadius: 3))
                }
            }
            .frame(height: 25)
            Capsule().fill(.primary.opacity(0.12)).frame(height: 12).padding(.top, 2)
        }
        .padding(8)
        .aspectRatio(0.66, contentMode: .fit)
        .background(Color.canvas)
    }

    /// 작은 미리보기로 스친 사진은 본 것으로 치지 않는다.
    @ViewBuilder
    private func photo(_ id: String?) -> some View {
        if let id { ShotImage(id: id, size: .cell, fill: true, isShown: false) } else { Rectangle().fill(.primary.opacity(0.07)) }
    }
}
