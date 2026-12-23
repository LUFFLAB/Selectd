import Photos
import SwiftUI

extension MomentSelection {
    mutating func toggle(_ moment: PendingMoment) {
        toggle(moment.id, photos: moment.assets.map(\.localIdentifier))
    }

    func selected(in moments: [PendingMoment]) -> [PendingMoment] {
        let byID = Dictionary(uniqueKeysWithValues: moments.map { ($0.id, $0) })
        return order.compactMap { byID[$0] }
    }
}

struct MomentStack: View {
    let moment: PendingMoment
    let selecting: Bool
    let number: Int?
    private var selected: Bool { number != nil }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 12) {
            Color.clear
                .aspectRatio(1.05, contentMode: .fit)
                .overlay {
                    GeometryReader { box in
                        let width = box.size.width * 0.91
                        let height = box.size.height * 0.88
                        ZStack {
                            ForEach(Array(moment.assets.prefix(3).enumerated().reversed()), id: \.element.localIdentifier) { depth, asset in
                                printView(asset, depth: depth)
                                    .frame(width: width, height: height)
                                    .rotationEffect(.degrees(angle(depth)))
                                    .offset(x: depth == 0 ? -1 : depth == 1 ? 3 : -3,
                                            y: depth == 0 ? 7 : depth == 1 ? -1 : -5)
                            }
                        }
                        .frame(width: box.size.width, height: box.size.height)
                    }
                    .scaleEffect(selected && !reduceMotion ? 0.935 : 1)
                }
                .overlay(alignment: .bottomTrailing) {
                    if selecting {
                        Circle()
                            .fill(selected ? Color.accentColor : .black.opacity(0.38))
                            .frame(width: 30, height: 30)
                            .overlay {
                                if let number {
                                    Text(number.formatted()).font(.subheadline.bold()).foregroundStyle(Color.canvas)
                                }
                            }
                            .overlay { Circle().stroke(.white, lineWidth: 2.5) }
                            .shadow(color: .black.opacity(0.14), radius: 3, y: 2)
                            .padding(12)
                    }
                }

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if moment.source.screenshot { Image(systemName: "viewfinder") }
                Text(moment.title).font(.subheadline.bold())
                Spacer(minLength: 1)
                Text(photoCount(moment.assets.count)).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 7)
            .overlay(alignment: .bottom) {
                if moment.inProgress {
                    ProgressView(value: Double(moment.source.ids.count - moment.assets.count),
                                 total: Double(moment.source.ids.count))
                        .offset(y: 9)
                        .padding(.horizontal, 7)
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([moment.title, moment.time, photoCount(moment.assets.count)].filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityValue(number?.formatted() ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: selected)
    }

    private func angle(_ depth: Int) -> Double {
        switch depth {
        case 1: 7
        case 2: -6
        default: 0
        }
    }

    private func printView(_ asset: PHAsset, depth: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return LibraryImage(asset: asset, pixels: depth == 0 ? 640 : 200)
            .clipShape(.rect(cornerRadius: 13))
            .padding(3)
            .background(selected && depth == 0 ? Color.accentColor : .white, in: shape)
            .shadow(color: .black.opacity(depth == 0 ? 0.13 : 0.085), radius: 5, y: 3)
    }
}

struct BatchActions: View {
    let selected: [PendingMoment]
    let review: () -> Void
    let file: () -> Void
    let trash: () -> Void

    var body: some View {
        let photos = selected.reduce(0) { $0 + $1.assets.count }
        HStack(spacing: 16) {
            Button(action: review) {
                HStack(spacing: 9) {
                    ZStack {
                        ForEach(Array(selected.prefix(3).enumerated().reversed()), id: \.element.id) { index, moment in
                            if let cover = moment.assets.first {
                                LibraryImage(asset: cover, pixels: 140)
                                    .frame(width: 40, height: 43)
                                    .clipShape(.rect(cornerRadius: 7))
                                    .padding(2)
                                    .background(.white, in: .rect(cornerRadius: 9))
                                    .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                                    .rotationEffect(.degrees(Double(index) * 7 - 5))
                                    .offset(x: CGFloat(index) * 9)
                            }
                        }
                    }
                    .padding(.trailing, CGFloat(min(2, max(0, selected.count - 1))) * 9)
                    Image(systemName: "chevron.right").font(.footnote.bold()).foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("moments.selectedPhotos")
            .accessibilityValue(photoCount(photos))
            Button(action: file) {
                Label("library.add", systemImage: "folder.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ActionButtonStyle())
            Button(role: .destructive, action: trash) {
                Image(systemName: "trash")
                    .font(.title3.weight(.semibold))
                    .frame(width: 46, height: 46)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("common.delete")
            .accessibilityValue(photoCount(photos))
        }
        .padding(.leading, 10)
        .padding(10)
        .glassEffect(.regular, in: .rect(cornerRadius: 26))
        .frame(maxWidth: 490)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

struct MonthPicker: View {
    let moments: [PendingMoment]
    @Binding var selection: Date?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let months = Dictionary(grouping: moments, by: { $0.source.month })
        NavigationStack {
            List {
                row(nil, moments)
                ForEach(months.keys.compactMap { $0 }.sorted(by: >), id: \.self) { date in
                    row(date, months[date] ?? [])
                }
            }
            .navigationTitle("moments.dates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("common.done", systemImage: "xmark") { dismiss() } }
        }
    }

    private func row(_ date: Date?, _ groups: [PendingMoment]) -> some View {
        Button {
            selection = date
            dismiss()
        } label: {
            HStack(spacing: 12) {
                if let cover = groups.first?.assets.first {
                    LibraryImage(asset: cover, pixels: 170)
                        .frame(width: 48, height: 48)
                        .clipShape(.rect(cornerRadius: 10))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(date?.formatted(.dateTime.year().month(.wide)) ?? String(localized: "moments.all"))
                        .font(.headline)
                    Text(String(format: String(localized: "sort.groupCount"), groups.count, groups.reduce(0) { $0 + $1.assets.count }))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if date == selection { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
