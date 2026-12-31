import SwiftUI

/// A program the user gave a ring to on the PC. Its shortcuts are seats of the ring document like
/// any other: `<id>.main.<seat>`, and `<id>.f<seat>.<seat>` for the folder behind a seat.
struct RingProfile: Codable, Hashable, Identifiable {
    let id: String
    let name: String
    /// `#rrggbb`, taken by the PC from the icon of the program.
    let tint: String

    static let folder = "folder"

    var color: Color { Color(hex: UInt32(tint.dropFirst(), radix: 16) ?? 0x54545c) }
    var root: String { id + ".main" }
    func section(_ seat: Int) -> String { "\(id).f\(seat)" }

    var valid: Bool {
        Self.isID(id) && (1...40).contains(name.count)
            && !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
            && tint.utf8.count == 7 && tint.hasPrefix("#") && tint.dropFirst().allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    /// `x` and eight hexadecimal digits: never the name of a built-in application.
    static func isID(_ text: String) -> Bool {
        text.utf8.count == 9 && text.hasPrefix("x") && text.dropFirst().allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}

/// The programs added on each paired PC, kept here so that their rings can be edited without it.
enum RingProfiles {
    static let changed = Notification.Name("ringProfilesChanged")
    private static let limit = 40

    static func list(_ pc: String? = nil) -> [RingProfile] {
        guard let data = UserDefaults.standard.data(forKey: WheelStore.key(pc, "ringProfiles")) else { return [] }
        return (try? JSONDecoder().decode([RingProfile].self, from: data)) ?? []
    }

    static func find(_ id: String, pc: String? = nil) -> RingProfile? {
        list(pc).first { $0.id == id }
    }

    /// The whole list, as the PC has it now.
    static func receive(_ message: [String: Any]) {
        guard let entries = message["profiles"] as? [[String: Any]] else { return }
        let profiles = entries.prefix(limit).compactMap { entry -> RingProfile? in
            guard let id = entry["id"] as? String, let name = entry["name"] as? String,
                  let tint = entry["tint"] as? String else { return nil }
            let profile = RingProfile(id: id, name: name, tint: tint)
            return profile.valid ? profile : nil
        }
        guard profiles != list() else { return }
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(profiles), forKey: WheelStore.key(nil, "ringProfiles"))
        let ids = Set(profiles.map(\.id))
        defaults.set(icons(nil).filter { ids.contains($0.key) }, forKey: WheelStore.key(nil, "ringIcons"))
        NotificationCenter.default.post(name: changed, object: nil)
    }

    // MARK: Icons

    private static let images = NSCache<NSData, UIImage>()

    private static func icons(_ pc: String?) -> [String: Data] {
        UserDefaults.standard.dictionary(forKey: WheelStore.key(pc, "ringIcons")) as? [String: Data] ?? [:]
    }

    static func receiveIcon(_ message: [String: Any]) {
        guard let id = message["id"] as? String, find(id) != nil, let text = message["png"] as? String,
              text.utf8.count <= 32 * 1024, let data = Data(base64Encoded: text), UIImage(data: data) != nil else { return }
        var icons = icons(nil)
        guard icons[id] != data else { return }
        icons[id] = data
        UserDefaults.standard.set(icons, forKey: WheelStore.key(nil, "ringIcons"))
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static func icon(_ id: String, pc: String? = nil) -> UIImage? {
        guard let data = icons(pc)[id] else { return nil }
        if let image = images.object(forKey: data as NSData) { return image }
        guard let image = UIImage(data: data) else { return nil }
        images.setObject(image, forKey: data as NSData)
        return image
    }
}

/// The icon of a program added on the PC; nothing for the applications that ship with Record OS.
struct ProgramIcon: View {
    let app: CreativeApp
    var pc: String? = nil
    var size: CGFloat = 30

    var body: some View {
        if case .custom(let profile) = app, let image = RingProfiles.icon(profile.id, pc: pc) {
            Image(uiImage: image).resizable().scaledToFit()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}

extension WheelCatalog {
    /// Eight free seats, and a folder behind each one: what is in them is the user's.
    static func menu(of profile: RingProfile) -> WheelMenu {
        func page(_ id: String, _ title: String) -> WheelPage {
            WheelPage(id: id, title: title, items: Array(repeating: .free, count: 8))
        }
        let folders = (0..<8).map { page(profile.section($0), localized("Dossier", "Folder")) }
        return WheelMenu([page(profile.root, profile.name)] + folders, start: [profile.root])
    }

    /// The seats of a program the user added, as filled in the ring document.
    static func filled(_ page: WheelPage, _ items: [String: Shortcut]) -> WheelPage {
        let owner = String(page.id.prefix { $0 != "." })
        let isRoot = page.id == owner + ".main"
        let seats = page.items.indices.map { seat -> WheelItem in
            guard let own = items["\(page.id).\(seat)"] else { return .free }
            if own.use == RingProfile.folder {
                return isRoot ? .menu(own.label, "folder", "\(owner).f\(seat)") : .free
            }
            return .key(own.label, symbol(own.keys), own.keys)
        }
        let parent = page.id.last.flatMap { items["\(owner).main.\($0)"] }
        return WheelPage(id: page.id, title: isRoot ? page.title : parent?.label ?? page.title, items: seats)
    }

    /// The shortcuts nearly every Windows program shares.
    static var common: [(label: String, symbol: String, keys: [UInt16])] {
        [(localized("Copier", "Copy"), "doc.on.doc", [17, 67]),
         (localized("Coller", "Paste"), "doc.on.clipboard", [17, 86]),
         (localized("Couper", "Cut"), "scissors", [17, 88]),
         (localized("Annuler", "Undo"), "arrow.uturn.backward", [17, 90]),
         (localized("Rétablir", "Redo"), "arrow.uturn.forward", [17, 89]),
         (localized("Rétablir", "Redo"), "arrow.uturn.forward", [17, 16, 90]),
         (localized("Enregistrer", "Save"), "square.and.arrow.down", [17, 83]),
         (localized("Tout", "All"), "square.dashed", [17, 65]),
         (localized("Rechercher", "Search"), "magnifyingglass", [17, 70]),
         (localized("Nouveau", "New"), "doc.badge.plus", [17, 78]),
         (localized("Ouvrir", "Open"), "folder", [17, 79]),
         (localized("Imprimer", "Print"), "printer", [17, 80]),
         (localized("Supprimer", "Delete"), "trash", [46]),
         (localized("Zoom avant", "Zoom in"), "plus.magnifyingglass", [17, 107]),
         (localized("Zoom arrière", "Zoom out"), "minus.magnifyingglass", [17, 109]),
         (localized("Onglet suivant", "Next tab"), "arrow.right.square", [17, 9]),
         (localized("Fermer l’onglet", "Close tab"), "xmark.square", [17, 87]),
         (localized("Plein écran", "Full screen"), "arrow.up.left.and.arrow.down.right", [122])]
    }

    static func symbol(_ keys: [UInt16]) -> String {
        common.first { $0.keys == keys }?.symbol ?? "keyboard"
    }

    /// Keys that end a shortcut, with the name printed on them.
    static let keys: [(code: UInt16, name: String)] = {
        let letters = (65...90).map { (UInt16($0), String(UnicodeScalar(UInt8($0)))) }
        let digits = (48...57).map { (UInt16($0), String(UnicodeScalar(UInt8($0)))) }
        let functions = (1...12).map { (UInt16(111 + $0), "F\($0)") }
        let pad = (0...9).map { (UInt16(96 + $0), "Num \($0)") }
        let others: [(UInt16, String)] = [(32, "Space"), (9, "Tab"), (13, "Enter"), (27, "Esc"), (8, "Backspace"), (46, "Del"),
                                          (45, "Ins"), (36, "Home"), (35, "End"), (33, "Page ↑"), (34, "Page ↓"),
                                          (37, "←"), (38, "↑"), (39, "→"), (40, "↓"),
                                          (107, "Num +"), (109, "Num −"), (106, "Num *"), (111, "Num /"), (110, "Num .")]
        return [letters, digits, functions, others, pad].joined().map { (code: $0.0, name: $0.1) }
    }()
}

extension WheelItem {
    static let free = WheelItem(label: "", symbol: "plus", action: .nothing)
    var isFree: Bool { self == .free }
}

/// Composes any shortcut: a name, the modifiers and one key.
struct ShortcutComposer: View {
    let save: (Shortcut) -> Void
    @State private var name: String
    @State private var modifiers: Set<UInt16>
    @State private var key: UInt16?
    private static let order: [(UInt16, String)] = [(17, "Ctrl"), (16, "Shift"), (18, "Alt"), (91, "Win")]

    init(current: WheelItem, save: @escaping (Shortcut) -> Void) {
        self.save = save
        var keys: [UInt16] = []
        if case .keys(let steps) = current.action, steps.count == 1 { keys = steps[0] }
        let held = Set(Self.order.map(\.0))
        _name = State(initialValue: String(current.label.prefix(24)))
        _modifiers = State(initialValue: held.intersection(keys))
        _key = State(initialValue: keys.last.flatMap { last in WheelCatalog.keys.contains { $0.code == last } ? last : nil })
    }

    private var result: Shortcut? {
        guard let key else { return nil }
        let keys = Self.order.map(\.0).filter(modifiers.contains) + [key]
        let typed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = typed.isEmpty ? WheelCatalog.common.first { $0.keys == keys }?.label
            ?? WheelCatalog.badge(.keys([keys])) ?? "" : typed
        let shortcut = Shortcut(label: String(label.prefix(24)), keys: keys)
        return shortcut.valid ? shortcut : nil
    }

    var body: some View {
        Section(localized("Personnalisé", "Custom")) {
            TextField(localized("Nom", "Name"), text: $name)
            HStack(spacing: 8) {
                ForEach(Self.order, id: \.0) { code, title in
                    let on = modifiers.contains(code)
                    Button(title) { if on { modifiers.remove(code) } else { modifiers.insert(code) } }
                        .buttonStyle(.plain)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14).frame(height: 36)
                        .foregroundStyle(on ? .black : .white)
                        .background(on ? Color.white : Color(white: 0.23), in: Capsule())
                        .accessibilityAddTraits(on ? .isSelected : [])
                }
                Spacer(minLength: 8)
                Picker(localized("Touche", "Key"), selection: $key) {
                    Text(localized("Touche", "Key")).tag(UInt16?.none)
                    ForEach(WheelCatalog.keys, id: \.code) { Text($0.name).tag(UInt16?.some($0.code)) }
                }
                .labelsHidden()
            }
            Button(localized("Enregistrer", "Save")) { if let result { save(result) } }
                .disabled(result == nil)
        }
    }
}

/// The name of a folder; its tools are edited in its own circle.
struct FolderName: View {
    let save: (Shortcut) -> Void
    @State private var name: String

    init(current: WheelItem, save: @escaping (Shortcut) -> Void) {
        self.save = save
        _name = State(initialValue: current.label)
    }

    var body: some View {
        let typed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24))
        let shortcut = Shortcut(label: typed, keys: [], use: RingProfile.folder)
        Section(localized("Dossier", "Folder")) {
            TextField(localized("Nom", "Name"), text: $name)
            Button(localized("Enregistrer", "Save")) { save(shortcut) }.disabled(!shortcut.valid)
        }
    }
}
