import SwiftUI

/// What a double-tap or a squeeze on the Apple Pencil does on the PC.
enum PencilAction: String, CaseIterable, Identifiable {
    case wheel, eraser, rightClick = "right-click", undo, redo, none

    var id: String { rawValue }
    var title: String {
        switch self {
        case .wheel: return localized("Roue des outils", "Tool wheel")
        case .eraser: return localized("Gomme / stylet", "Eraser / pen")
        case .rightClick: return localized("Clic droit", "Right click")
        case .undo: return localized("Annuler (Ctrl+Z)", "Undo (Ctrl+Z)")
        case .redo: return localized("Rétablir", "Redo")
        case .none: return localized("Rien", "Nothing")
        }
    }
}

/// iPadOS never tells an app which Pencil is paired. The model is deduced from what the Pencil
/// actually does on this screen: each capability is recorded the first time it is seen.
struct PencilTraits: OptionSet, Codable {
    let rawValue: Int
    static let used = PencilTraits(rawValue: 1)
    static let pressure = PencilTraits(rawValue: 2)
    static let hover = PencilTraits(rawValue: 4)
    static let doubleTap = PencilTraits(rawValue: 8)
    static let squeeze = PencilTraits(rawValue: 16)
    static let roll = PencilTraits(rawValue: 32)

    var model: String {
        if contains(.squeeze) || contains(.roll) { return "Apple Pencil Pro" }
        if contains(.doubleTap) { return localized("Apple Pencil (2e génération) ou Pro", "Apple Pencil (2nd generation) or Pro") }
        if contains(.pressure) { return localized("Apple Pencil avec pression", "Apple Pencil with pressure") }
        if contains(.used) { return localized("Apple Pencil (pression non détectée, USB-C probable)", "Apple Pencil (no pressure seen, probably USB-C)") }
        return localized("Pas encore utilisé", "Not used yet")
    }

    var capabilities: String {
        let names: [(PencilTraits, String)] = [
            (.pressure, localized("pression", "pressure")), (.hover, localized("survol", "hover")),
            (.doubleTap, localized("double toucher", "double tap")), (.squeeze, localized("serrage", "squeeze")),
            (.roll, localized("rotation", "barrel roll"))
        ]
        return names.filter { contains($0.0) }.map(\.1).joined(separator: ", ")
    }
}

@MainActor
final class PencilMonitor: ObservableObject {
    static let shared = PencilMonitor()
    private static let key = "pencilTraits"
    @Published private(set) var traits = PencilTraits(rawValue: UserDefaults.standard.integer(forKey: key))

    func saw(_ trait: PencilTraits) {
        guard !traits.isSuperset(of: trait) else { return }
        traits.formUnion(trait)
        UserDefaults.standard.set(traits.rawValue, forKey: Self.key)
    }

    func reset() {
        traits = []
        UserDefaults.standard.removeObject(forKey: Self.key)
    }
}

/// The little vibration of an Apple Pencil Pro. An iPad has none of its own; an iPhone does.
@MainActor
enum PencilHaptics {
    static let key = "pencilHaptics"
    static var enabled: Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? true }
    private static var generator: UIFeedbackGenerator?
    private static weak var host: UIWindow?

    /// A firmer one, to feel that haptics are on.
    static func confirm() {
        guard enabled, let window = keyWindow else { return }
        if UIDevice.current.userInterfaceIdiom == .phone {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else if #available(iOS 17.5, *) {
            canvas(on: window).pathCompleted(at: CGPoint(x: window.bounds.midX, y: window.bounds.midY))
        }
    }

    /// The generator sits on the window: the ring and the settings are drawn over the
    /// drawing surface, so the Pencil is on them and not on it.
    @available(iOS 17.5, *)
    private static func canvas(on window: UIWindow) -> UICanvasFeedbackGenerator {
        if host === window, let existing = generator as? UICanvasFeedbackGenerator { return existing }
        let created = UICanvasFeedbackGenerator(view: window)
        created.prepare()
        generator = created
        host = window
        return created
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }
}

/// The kinds of click iPadOS offers. Apple does not say which of them it plays while the Pencil
/// only hovers, so the one used there can be chosen and tried in the settings.
enum HoverClick: String, CaseIterable {
    case alignment, path, selection, impact

    static let key = "hoverClick"
    static var current: HoverClick {
        HoverClick(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .alignment
    }

    var title: String {
        switch self {
        case .alignment: return localized("Tic", "Tick")
        case .path: return localized("Tracé terminé", "Path completed")
        case .selection: return localized("Sélection", "Selection")
        case .impact: return localized("Impact", "Impact")
        }
    }
}

/// The generators of one view: iPadOS plays a Pencil haptic for the view the Pencil is on.
@MainActor
final class PencilClicker {
    private weak var view: UIView?
    private var generators: [HoverClick: UIFeedbackGenerator] = [:]
    private var readied = Date.distantPast

    init(_ view: UIView) { self.view = view }

    private func generator(_ kind: HoverClick) -> UIFeedbackGenerator? {
        guard #available(iOS 17.5, *), let view else { return nil }
        if let existing = generators[kind] { return existing }
        let created: UIFeedbackGenerator
        switch kind {
        case .alignment, .path: created = UICanvasFeedbackGenerator(view: view)
        case .selection: created = UISelectionFeedbackGenerator(view: view)
        case .impact: created = UIImpactFeedbackGenerator(style: .rigid, view: view)
        }
        generators[kind] = created
        return created
    }

    /// Wakes the haptic engine ahead of a click: it goes back to sleep within seconds.
    func ready(_ kind: HoverClick) {
        guard PencilHaptics.enabled, Date().timeIntervalSince(readied) > 0.5 else { return }
        readied = Date()
        generator(kind)?.prepare()
    }

    /// Whether a click was asked for. Nothing tells an app whether it was felt.
    @discardableResult
    func click(_ kind: HoverClick, at point: CGPoint) -> Bool {
        guard PencilHaptics.enabled else { return false }
        if UIDevice.current.userInterfaceIdiom == .phone {
            UISelectionFeedbackGenerator().selectionChanged()
            return true
        }
        guard #available(iOS 17.5, *), let generator = generator(kind) else { return false }
        switch kind {
        case .alignment: (generator as? UICanvasFeedbackGenerator)?.alignmentOccurred(at: point)
        case .path: (generator as? UICanvasFeedbackGenerator)?.pathCompleted(at: point)
        case .selection: (generator as? UISelectionFeedbackGenerator)?.selectionChanged(at: point)
        case .impact: (generator as? UIImpactFeedbackGenerator)?.impactOccurred(at: point)
        }
        generator.prepare()
        return true
    }
}

/// Five squares to hover over, to find the click this iPad plays with the Pencil in the air.
struct HoverClickTest: UIViewRepresentable {
    let kind: HoverClick

    func makeUIView(context: Context) -> HoverClickPad { HoverClickPad(frame: .zero) }
    func updateUIView(_ uiView: HoverClickPad, context: Context) { uiView.kind = kind }
}

final class HoverClickPad: UIView {
    var kind = HoverClick.alignment
    private lazy var clicker = PencilClicker(self)
    private let report = UILabel()
    private let squares = (0..<5).map { _ in UIView() }
    private var current: Int?
    private var hovers = 0
    private var clicks = 0

    override init(frame: CGRect) {
        super.init(frame: frame)
        report.font = .preferredFont(forTextStyle: .footnote)
        report.textColor = .secondaryLabel
        report.textAlignment = .center
        addSubview(report)
        for square in squares {
            square.isUserInteractionEnabled = false
            square.layer.cornerRadius = 12
            addSubview(square)
        }
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hover)))
        show()
    }

    required init?(coder: NSCoder) { return nil }

    override func layoutSubviews() {
        super.layoutSubviews()
        report.frame = CGRect(x: 0, y: bounds.height - 30, width: bounds.width, height: 22)
        let width = (bounds.width - 24) / CGFloat(squares.count)
        for (index, square) in squares.enumerated() {
            square.frame = CGRect(x: 12 + CGFloat(index) * width + 5, y: 12,
                                  width: width - 10, height: max(0, bounds.height - 50))
        }
    }

    @objc private func hover(_ event: UIHoverGestureRecognizer) {
        guard event.state == .began || event.state == .changed else {
            current = nil
            return show()
        }
        let point = event.location(in: self)
        hovers += 1
        clicker.ready(kind)
        let found = squares.firstIndex { $0.frame.contains(point) }
        if found != current {
            current = found
            if found != nil, clicker.click(kind, at: point) { clicks += 1 }
        }
        show()
    }

    private func show() {
        for (index, square) in squares.enumerated() {
            square.backgroundColor = index == current ? .systemBlue : .tertiarySystemFill
        }
        report.text = localized("Survols reçus", "Hovers received") + " : \(hovers)   ·   "
            + localized("Clics demandés", "Clicks asked") + " : \(clicks)"
    }
}
