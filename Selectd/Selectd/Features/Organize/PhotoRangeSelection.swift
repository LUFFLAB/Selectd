import SwiftUI

extension EnvironmentValues {
    @Entry var previewedPhotos: Set<String> = []
}

struct PhotoRangeSelection: ViewModifier {
    let ids: [String]
    let pitch: CGFloat
    let columns: Int
    var leading = 0
    @Binding var selection: Set<String>
    var settled = true

    @AppStorage("did_preview_photo_range") private var seen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.scenePhase) private var scene
    @State private var preview: Set<String> = []
    @State private var interrupted = false

    func body(content: Content) -> some View {
        let ready = settled && ids.count > 1 && selection.isEmpty
            && scene == .active && !voiceOver && !reduceMotion
        content
            .environment(\.previewedPhotos, ready ? preview : [])
            .gesture(PhotoRangeGesture(ids: ids, pitch: pitch, columns: columns, leading: leading,
                                       selection: $selection, onTouch: pause, onBegin: takeOver, onRelease: clear))
            .background {
                if ready && !interrupted && (!seen || !preview.isEmpty) {
                    GeometryReader { proxy in
                        let row = Self.row(in: proxy.bounds(of: .scrollView) ?? .zero, ids: ids,
                                           pitch: pitch, columns: columns, leading: leading)
                        Color.clear.task(id: row) { await play(row) }
                    }
                    .allowsHitTesting(false)
                }
            }
            .onChange(of: ids.isEmpty) { _, empty in
                if empty { interrupted = false }
            }
            .onChange(of: ready) { _, ready in
                if !ready {
                    if !selection.isEmpty { pause() }
                    clear()
                }
            }
            .onDisappear { clear() }
    }

    private func pause() {
        guard !seen || !preview.isEmpty else { return }
        interrupted = true
    }

    private func takeOver() -> Set<String> {
        let held = preview
        clear()
        if !seen { seen = true }
        return held
    }

    private func clear() {
        if !preview.isEmpty { preview.removeAll() }
    }

    private func play(_ row: [String]) async {
        guard row.count >= 2, !seen else { return }
        do {
            try await Task.sleep(for: .milliseconds(480))
            guard !seen, !interrupted, selection.isEmpty else { return }
            defer { if !interrupted { clear() } }
            seen = true
            for id in row {
                guard !Task.isCancelled, !interrupted else { return }
                withAnimation(.snappy(duration: 0.18)) { _ = preview.insert(id) }
                try await Task.sleep(for: .milliseconds(155))
            }
            try await Task.sleep(for: .milliseconds(170))
            for id in row.reversed() {
                guard !Task.isCancelled, !interrupted else { return }
                withAnimation(.snappy(duration: 0.18)) { _ = preview.remove(id) }
                if !preview.isEmpty { try await Task.sleep(for: .milliseconds(95)) }
            }
        } catch { return }
    }

    static func row(in viewport: CGRect, ids: [String], pitch: CGFloat, columns: Int, leading: Int) -> [String] {
        guard pitch > 0, columns >= 2, ids.count > 1 else { return [] }
        let first = max(0, Int(ceil(viewport.minY / pitch)))
        let last = min((leading + ids.count - 1) / columns,
                       Int(floor((viewport.maxY + PhotoGridLayout.gap) / pitch)) - 1)
        guard first <= last else { return [] }
        let center = min(last, max(first, Int(viewport.midY / pitch)))
        for row in [center, center - 1, center + 1] where (first...last).contains(row) {
            let lower = max(0, row * columns - leading)
            let upper = min(ids.count, (row + 1) * columns - leading)
            let count = min(3, upper - lower)
            guard count >= 2 else { continue }
            let start = lower + (upper - lower - count) / 2
            return Array(ids[start..<(start + count)])
        }
        return []
    }
}
