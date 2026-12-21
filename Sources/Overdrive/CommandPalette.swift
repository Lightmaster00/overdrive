import AppKit
import Carbon
import SwiftUI

/// Finds tools by what is typed: accents and case don't matter, every word must be found.
enum PaletteSearch {
    struct Entry: Equatable {
        var id: String
        var title: String
        var detail: String
        var category: String
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
    }

    /// How well `entry` answers `query`; nil when it doesn't.
    static func score(_ entry: Entry, query: String) -> Int? {
        let words = fold(query).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return 0 }
        let title = fold(entry.title)
        let everything = "\(title) \(fold(entry.detail)) \(fold(entry.category))"
        let whole = words.joined(separator: " ")
        if title.hasPrefix(whole) { return 100 }
        if title.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(whole) }) { return 80 }
        if title.contains(whole) { return 60 }
        if words.allSatisfy({ title.contains($0) }) { return 50 }
        if words.allSatisfy({ everything.contains($0) }) { return 30 }
        // Letters in order in the title ("hdn" finds "hidden"), for a single short word.
        if words.count == 1, isSubsequence(whole, of: title) { return 10 }
        return nil
    }

    static func rank(_ entries: [Entry], query: String) -> [Entry] {
        var scored: [(entry: Entry, score: Int)] = []
        for entry in entries {
            if let value = score(entry, query: query) { scored.append((entry, value)) }
        }
        scored.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            return a.entry.title.localizedStandardCompare(b.entry.title) == .orderedAscending
        }
        return scored.map { $0.entry }
    }

    private static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        var rest = Substring(haystack)
        for ch in needle {
            guard let i = rest.firstIndex(of: ch) else { return false }
            rest = rest[rest.index(after: i)...]
        }
        return true
    }
}

/// Every tool and app shortcut at hand: a shortcut, a few letters, Return.
@MainActor
final class CommandPalette {
    static let shared = CommandPalette()
    static let shortcutID = "palette"
    private var panel: PalettePanel?

    func toggle() {
        if let panel, panel.isVisible { close(); return }
        show()
    }

    func show() {
        let model = PaletteModel()
        model.onRun = { [weak self] item in
            self?.close()
            item.run()
        }
        model.onClose = { [weak self] in self?.close() }
        let panel = PalettePanel(model: model)
        self.panel = panel
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            panel.setFrameTopLeftPoint(CGPoint(x: f.midX - panel.frame.width / 2, y: f.maxY - f.height * 0.2))
        }
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
    }
}

struct PaletteItem: Identifiable {
    let id: String
    let title: String
    let detail: String
    let category: String
    let symbol: String
    let badge: String?
    let run: @MainActor () -> Void
}

@MainActor
final class PaletteModel: ObservableObject {
    @Published var query = "" { didSet { selected = 0 } }
    @Published var selected = 0
    var onRun: ((PaletteItem) -> Void)?
    var onClose: (() -> Void)?

    let items: [PaletteItem]

    init() {
        let manager = ToolManager.shared
        let tools = manager.tools.map { tool in
            PaletteItem(id: tool.id, title: tool.title, detail: tool.detail, category: tool.category.title, symbol: tool.symbol,
                        badge: tool.kind == .tweak ? (manager.isOn(tool) ? S.on : S.off) : nil) { manager.run(tool) }
        }
        let apps = AppLaunchers.all.map { launcher in
            PaletteItem(id: launcher.shortcutID, title: launcher.name, detail: S.shortcutsApp, category: S.shortcutsApp,
                        symbol: "app", badge: nil) { AppLaunchers.toggle(launcher) }
        }
        items = tools + apps
    }

    var results: [PaletteItem] {
        let byID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let entries = items.map { PaletteSearch.Entry(id: $0.id, title: $0.title, detail: $0.detail, category: $0.category) }
        return PaletteSearch.rank(entries, query: query).prefix(12).compactMap { byID[$0.id] }
    }

    func move(_ delta: Int) {
        let count = results.count
        guard count > 0 else { return }
        selected = (selected + delta + count) % count
    }

    func runSelected() {
        let list = results
        guard list.indices.contains(selected) else { return }
        onRun?(list[selected])
    }
}

private final class PalettePanel: NSPanel {
    private let model: PaletteModel

    init(model: PaletteModel) {
        self.model = model
        super.init(contentRect: CGRect(x: 0, y: 0, width: 620, height: 420), styleMask: [.titled, .fullSizeContentView],
                   backing: .buffered, defer: false)
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        level = .modalPanel
        hidesOnDeactivate = true
        isReleasedWhenClosed = false
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true
        contentView = NSHostingView(rootView: PaletteView(model: model))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) { model.onClose?() }

    override func resignKey() {
        super.resignKey()
        model.onClose?()
    }
}

private struct PaletteView: View {
    @ObservedObject var model: PaletteModel
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField(S.paletteSearch, text: $model.query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20))
                    .focused($focused)
                    .onSubmit { model.runSelected() }
                    .onKeyPress(.downArrow) { model.move(1); return .handled }
                    .onKeyPress(.upArrow) { model.move(-1); return .handled }
            }
            .padding(16)
            Divider()
            let results = model.results
            if results.isEmpty {
                Text(S.paletteNothing).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                                row(item, selected: index == model.selected)
                                    .id(item.id)
                                    .onTapGesture { model.selected = index; model.runSelected() }
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: model.selected) { _, i in
                        if results.indices.contains(i) { proxy.scrollTo(results[i].id) }
                    }
                }
            }
        }
        .frame(width: 620, height: 420)
        .onAppear { focused = true }
    }

    private func row(_ item: PaletteItem, selected: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.symbol).frame(width: 22).foregroundStyle(selected ? Color.white : Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text("\(item.category) · \(item.detail)").font(.system(size: 11)).lineLimit(1)
                    .foregroundStyle(selected ? Color.white.opacity(0.8) : Color.secondary)
            }
            Spacer()
            if let badge = item.badge {
                Text(badge).font(.system(size: 10, weight: .bold)).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(Color.primary.opacity(0.12)))
            }
        }
        .foregroundStyle(selected ? Color.white : Color.primary)
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 7).fill(selected ? Color.accentColor : Color.clear))
        .contentShape(Rectangle())
    }
}
