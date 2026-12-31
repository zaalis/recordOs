import UIKit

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

    /// One light tick, at this place in the window.
    static func tick(at point: CGPoint) {
        guard enabled, let window = keyWindow else { return }
        if UIDevice.current.userInterfaceIdiom == .phone {
            UISelectionFeedbackGenerator().selectionChanged()
        } else if #available(iOS 17.5, *) {
            canvas(on: window).alignmentOccurred(at: point)
        }
    }

    /// Two clicks in a row: a seat of the ring was pressed or entered.
    static func press(at point: CGPoint) {
        tick(at: point)
        Task {
            try? await Task.sleep(for: .milliseconds(90))
            tick(at: point)
        }
    }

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
