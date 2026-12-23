import Photos
import SwiftUI

struct CompareView: View {
    private let assets: [String: PHAsset]
    @State private var groups: [Comparison]
    @State private var index = 0
    @State private var history = DecisionManager.ComparisonHistory()
    @State private var arrangement = PhotoArrangement.automatic
    @State private var overlay: Overlay?
    @State private var fromSheet: [String: PhotoDecision]?
    @State private var pending: [String: PhotoDecision]?
    @State private var feedback: [String: PhotoDecision] = [:]
    @Environment(DecisionManager.self) private var decisions
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss
    @AppStorage("haptic_enabled") private var hapticEnabled = true

    private enum Overlay: Int, Identifiable {
        case wipe, multiple
        var id: Int { rawValue }
    }

    init(batch: ComparisonBatch) {
        assets = batch.assets
        _groups = State(initialValue: batch.groups.compactMap { group in
            let photos = group.ids.compactMap { batch.assets[$0] }
            guard photos.count == group.ids.count else { return nil }
            return Comparison(ids: group.ids, suggested: group.suggestedID,
                              favorites: Set(photos.filter(\.isFavorite).map(\.localIdentifier)))
        })
    }

    private var current: Comparison? {
        groups.indices.contains(index) ? groups[index] : nil
    }

    private var canUndo: Bool {
        current?.canStepBack == true || (index > 0 && history.canUndo(in: decisions))
    }

    var body: some View {
        NavigationStack {
            Group {
                if let group = current, let first = assets[group.pair.first], let second = assets[group.pair.second] {
                    comparison(group, first: first, second: second)
                        .id(index)
                        .transition(.opacity)
                } else {
                    completion
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if let current, let asset = assets[current.suggested] {
                    ReviewBackdrop(asset: asset)
                } else {
                    Color.canvas.ignoresSafeArea()
                }
            }
            .navigationTitle(current == nil ? "" : "compare.pick")
            .navigationBarTitleDisplayMode(.inline)
            .navigationSubtitle(current == nil || groups.count < 2 ? "" : "\(index + 1) / \(groups.count)")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.done", systemImage: "xmark") { dismiss() }
                        .disabled(!feedback.isEmpty)
                }
                if current != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Picker("compare.arrangement", selection: $arrangement) {
                                ForEach(PhotoArrangement.allCases) { option in
                                    Label(option.title, systemImage: option.symbol).tag(option)
                                }
                            }
                            Button("compare.wipe", systemImage: "slider.horizontal.below.rectangle") { overlay = .wipe }
                        } label: {
                            Image(systemName: arrangement.symbol)
                        }
                        .accessibilityLabel("compare.arrangement")
                        .disabled(!feedback.isEmpty)
                    }
                }
            }
            .allowsHitTesting(feedback.isEmpty)
            .sheet(item: $overlay, onDismiss: {
                if let selection = fromSheet {
                    fromSheet = nil
                    confirm(selection)
                }
            }) { content in
                if let current {
                    switch content {
                    case .wipe:
                        if let first = assets[current.pair.first], let second = assets[current.pair.second] {
                            NavigationStack {
                                WipeView(pair: WipePair(left: first, right: second))
                                    .padding(20)
                                    .background(Color.canvas)
                                    .navigationTitle("compare.wipe")
                                    .navigationBarTitleDisplayMode(.inline)
                                    .toolbar { Button("common.done") { overlay = nil } }
                            }
                        }
                    case .multiple:
                        MultiplePicks(group: current, assets: assets) { selection in
                            fromSheet = selection
                            overlay = nil
                        }
                    }
                }
            }
            .confirmationDialog("compare.favoriteWarning", isPresented: Binding(
                get: { pending != nil && overlay == nil },
                set: { if !$0 { pending = nil } }
            ), titleVisibility: .visible, presenting: pending) { selection in
                Button("common.delete", role: .destructive) { finish(selection) }
                Button("common.cancel", role: .cancel) {}
            }
            .sensoryFeedback(.selection, trigger: feedback.isEmpty) { _, empty in !empty && hapticEnabled }
        }
    }

    private func comparison(_ group: Comparison, first: PHAsset, second: PHAsset) -> some View {
        VStack(spacing: 14) {
            ComparisonPhotos(first: first, second: second, arrangement: arrangement, feedback: feedback) { selected in
                if let final = group.finalDecision(keeping: selected) {
                    confirm(final)
                } else {
                    show([selected: .kept]) {
                        groups[index].advance(keeping: selected)
                    }
                }
            }
            if group.ids.count > 2 {
                HStack(spacing: 5) {
                    ForEach(group.ids, id: \.self) { id in
                        Capsule().fill(group.pair.contains(id) ? Color.accentColor : Color.secondary.opacity(0.2))
                            .frame(width: 12, height: 4)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(group.shown) / \(group.ids.count)")
            }
            HStack(spacing: 12) {
                Button("home.action.undo", systemImage: "arrow.uturn.backward", action: undo)
                    .disabled(!canUndo)
                Button {
                    if group.ids.count == 2 { finish(group.keepAll) }
                    else { overlay = .multiple }
                } label: {
                    Text(group.ids.count == 2 ? "compare.both" : "compare.several")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(ActionButtonStyle(tone: .tinted))
                Button {
                    guard feedback.isEmpty else { return }
                    save(.later(group.group))
                } label: {
                    Image(systemName: "forward.end")
                }
                .accessibilityLabel(Text("later", tableName: "Wipe"))
            }
            .labelStyle(.iconOnly)
            .buttonStyle(ComparisonToolStyle())
            .frame(maxWidth: 440)
            .padding(.horizontal, 9)
        }
        .padding(.horizontal, 9)
        .padding(.top, 6)
        .padding(.bottom, 14)
    }

    private var completion: some View {
        VStack(spacing: 24) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 54)).foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("compare.finished").font(.title2.bold())
            Button { dismiss() } label: {
                Text("common.done").frame(maxWidth: .infinity)
            }
            .buttonStyle(ActionButtonStyle())
            if canUndo {
                Button("home.action.undo", systemImage: "arrow.uturn.backward", action: undo)
                    .font(.headline)
            }
        }
        .frame(maxWidth: 300)
        .padding(.horizontal, 24)
    }

    private func confirm(_ selection: [String: PhotoDecision]) {
        if selection.contains(where: { $0.value == .trashed && assets[$0.key]?.isFavorite == true }) {
            pending = selection
        } else {
            finish(selection)
        }
    }

    private func finish(_ selection: [String: PhotoDecision]) {
        guard !selection.isEmpty else { return }
        show(selection) { save(.decide(selection)) }
    }

    private func show(_ result: [String: PhotoDecision], then action: @escaping () -> Void) {
        guard feedback.isEmpty, current != nil else { return }
        withAnimation(.easeIn(duration: 0.12)) { feedback = result }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
                feedback = [:]
                action()
            }
        }
    }

    private func save(_ action: DecisionManager.ComparisonAction) {
        guard current != nil else { return }
        history.record(action, in: decisions)
        index += 1
    }

    private func undo() {
        guard feedback.isEmpty else { return }
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) {
            if current?.canStepBack == true {
                groups[index].stepBack()
            } else if index > 0, history.undo(in: decisions) {
                index -= 1
            }
        }
    }
}

private struct ComparisonToolStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.medium))
            .foregroundStyle(.primary)
            .frame(width: 52, height: 52)
            .background(.primary.opacity(configuration.isPressed ? 0.10 : 0.045), in: .rect(cornerRadius: 16))
            .opacity(enabled ? 1 : 0.35)
            .contentShape(Rectangle())
    }
}
