import SwiftUI

/// A ring of the user's own: for a program added on the PC, or for none. Its shortcuts are seats of
/// the ring document like any other: `<id>.main.<seat>`, and `<id>.f<seat>.<seat>` for the folder
/// behind a seat.
struct RingProfile: Codable, Hashable, Identifiable {
    let id: String
    var name: String
    /// `#rrggbb`, taken by the PC from the icon of the program.
    var tint: String
    /// `figma.exe`; empty for a ring of no program, `nil` when an older PC did not say.
    var exe: String? = nil

    static let folder = "folder"
    static let white = "#ffffff"

    static func color(_ tint: String) -> Color { Color(hex: UInt32(tint.dropFirst(), radix: 16) ?? 0x54545c) }

    /// Symbols are dark on a pale ring.
    static func pale(_ tint: String) -> Bool {
        let hex = UInt32(tint.dropFirst(), radix: 16) ?? 0
        func light(_ shift: UInt32) -> Double { pow(Double((hex >> shift) & 255) / 255, 2.2) }
        return 0.2126 * light(16) + 0.7152 * light(8) + 0.0722 * light(0) > 0.42
    }

    var color: Color { Self.color(tint) }
    var root: String { id + ".main" }
    func section(_ seat: Int) -> String { "\(id).f\(seat)" }

    static func goodName(_ name: String) -> Bool {
        (1...40).contains(name.unicodeScalars.count) && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !name.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    }

    static func goodTint(_ tint: String) -> Bool {
        tint.utf8.count == 7 && tint.hasPrefix("#") && tint.dropFirst().allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    var valid: Bool { Self.isID(id) && Self.goodName(name) && Self.goodTint(tint) }

    /// `x` and eight hexadecimal digits: never the name of a built-in application.
    static func isID(_ text: String) -> Bool {
        text.utf8.count == 9 && text.hasPrefix("x") && text.dropFirst().allSatisfy { $0.isASCII && $0.isHexDigit }
    }
}

/// The rings of each paired PC, kept here so that they can be made and edited without it.
///
/// What is made or removed on the iPad waits in an outbox until the PC says it has taken it.
enum RingProfiles {
    static let changed = Notification.Name("ringProfilesChanged")
    private static let limit = 40
    private static let lock = NSLock()
    /// The last list read, with the bytes it came from: the ring asks for it at every move.
    private static var last: (data: Data, list: [RingProfile])?

    static func list(_ pc: String? = nil) -> [RingProfile] {
        guard let data = UserDefaults.standard.data(forKey: WheelStore.key(pc, "ringProfiles")) else { return [] }
        lock.lock()
        defer { lock.unlock() }
        if let last, last.data == data { return last.list }
        let list = (try? JSONDecoder().decode([RingProfile].self, from: data)) ?? []
        last = (data, list)
        return list
    }

    static func find(_ id: String, pc: String? = nil) -> RingProfile? {
        guard RingProfile.isID(id) else { return nil }
        return list(pc).first { $0.id == id }
    }

    private static func save(_ profiles: [RingProfile], _ pc: String?) {
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(profiles), forKey: WheelStore.key(pc, "ringProfiles"))
        let ids = Set(profiles.map(\.id))
        defaults.set(icons(pc).filter { ids.contains($0.key) }, forKey: WheelStore.key(pc, "ringIcons"))
        NotificationCenter.default.post(name: changed, object: nil)
    }

    /// The whole list, as the PC has it now. What waits in the outbox is newer.
    static func receive(_ message: [String: Any]) {
        guard let entries = message["profiles"] as? [[String: Any]] else { return }
        let waiting = Set(outbox(nil))
        let mine = list().filter { waiting.contains($0.id) }
        var profiles = entries.prefix(limit).compactMap { entry -> RingProfile? in
            guard let id = entry["id"] as? String, let name = entry["name"] as? String,
                  let tint = entry["tint"] as? String else { return nil }
            let profile = RingProfile(id: id, name: name, tint: tint, exe: entry["exe"] as? String)
            guard profile.valid else { return nil }
            // Changed here, or removed here.
            return waiting.contains(id) ? mine.first { $0.id == id } : profile
        }
        profiles += mine.filter { own in !profiles.contains { $0.id == own.id } }
        if profiles != list() { save(profiles, nil) }
    }

    // MARK: Made on the iPad

    static func outbox(_ pc: String?) -> [String] {
        UserDefaults.standard.stringArray(forKey: WheelStore.key(pc, "ringOutbox")) ?? []
    }

    private static func post(_ id: String, _ pc: String?) {
        let waiting = outbox(pc)
        if !waiting.contains(id) { UserDefaults.standard.set(waiting + [id], forKey: WheelStore.key(pc, "ringOutbox")) }
    }

    /// What the PC has yet to learn. Its shortcuts travel before, with the ring document.
    static func messages() -> [[String: Any]] {
        outbox(nil).map { id in
            guard let profile = find(id) else { return ["t": "ring.forget", "id": id] }
            var message: [String: Any] = ["t": "ring.adopt", "id": id, "name": profile.name,
                                          "exe": profile.exe ?? "", "tint": profile.tint]
            if let icon = iconData(id) { message["icon"] = icon.base64EncodedString() }
            return message
        }
    }

    static func settled(_ id: String) {
        UserDefaults.standard.set(outbox(nil).filter { $0 != id }, forKey: WheelStore.key(nil, "ringOutbox"))
    }

    private static func newID(_ list: [RingProfile]) -> String {
        while true {
            let id = "x" + String(format: "%08x", UInt32.random(in: 0...UInt32.max))
            if !list.contains(where: { $0.id == id }) { return id }
        }
    }

    /// A white ring with eight free seats. The first one serves wherever there is no other ring.
    static func create(pc: String?) throws -> RingProfile {
        var profiles = list(pc)
        guard profiles.count < limit else { throw RingFileError.full }
        let base = localized("Ma roue", "My ring")
        let names = Set(profiles.map(\.name))
        var name = base
        var number = 2
        while names.contains(name) {
            name = "\(base) \(number)"
            number += 1
        }
        let profile = RingProfile(id: newID(profiles), name: name, tint: RingProfile.white, exe: "")
        profiles.append(profile)
        post(profile.id, pc)
        save(profiles, pc)
        if everywhere(pc) == nil { setEverywhere(profile.id, pc) }
        return profile
    }

    static func rename(_ id: String, _ name: String, pc: String?) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var profiles = list(pc)
        guard RingProfile.goodName(name), let at = profiles.firstIndex(where: { $0.id == id }),
              profiles[at].name != name, profiles[at].exe != nil else { return }
        profiles[at].name = name
        post(id, pc)
        save(profiles, pc)
    }

    static func remove(_ id: String, pc: String?) {
        let served = everywhere(pc)?.id == id
        post(id, pc)
        save(list(pc).filter { $0.id != id }, pc)
        WheelStore.place([:], owner: id, pc: pc)
        if served { setEverywhere(nil, pc) }
    }

    /// The ring an import takes the place of: the one of the same program, or of the same name when
    /// it belongs to none.
    private static func position(_ package: RingPackage, _ list: [RingProfile]) -> Int? {
        list.firstIndex { $0.exe == package.app && (!package.app.isEmpty || $0.name == package.name) }
    }

    static func replaced(by package: RingPackage, pc: String?) -> String? {
        if let app = package.builtIn {
            return WheelStore.holds(app.rawValue, pc: pc) ? app.title : nil
        }
        let profiles = list(pc)
        return position(package, profiles).map { profiles[$0].name }
    }

    /// Installs a shared ring and returns its owner. `from` is the ring on screen: a blank one gives way.
    static func install(_ shared: RingPackage, pc: String?, from: String? = nil) throws -> String {
        var package = shared
        guard package.sound else { throw RingFileError.damaged }
        _ = package.makeSafe()
        var blank: RingProfile?
        if let from, let ring = find(from, pc: pc), ring.exe == "", !WheelStore.holds(from, pc: pc) { blank = ring }
        let served = blank != nil && everywhere(pc)?.id == blank?.id
        let owner: String
        if let app = package.builtIn {
            guard WheelStore.place(package.items, owner: app.rawValue, pc: pc) else { throw RingFileError.full }
            owner = app.rawValue
        } else {
            var profiles = list(pc)
            let known = position(package, profiles)
            guard known != nil || profiles.count < limit else { throw RingFileError.full }
            let profile = RingProfile(id: known.map { profiles[$0].id } ?? newID(profiles), name: package.name,
                                      tint: package.tint ?? RingProfile.white, exe: package.app)
            owner = profile.id
            // In the outbox first, so that the copy of the PC never erases them.
            post(owner, pc)
            guard WheelStore.place(package.items, owner: owner, pc: pc) else {
                if known == nil { UserDefaults.standard.set(outbox(pc).filter { $0 != owner }, forKey: WheelStore.key(pc, "ringOutbox")) }
                throw RingFileError.full
            }
            var pictures = icons(pc)
            pictures[owner] = package.icon.flatMap { Data(base64Encoded: $0) }
            UserDefaults.standard.set(pictures, forKey: WheelStore.key(pc, "ringIcons"))
            if let known { profiles[known] = profile } else { profiles.append(profile) }
            save(profiles, pc)
        }
        if let blank, blank.id != owner { remove(blank.id, pc: pc) }
        if package.app.isEmpty, served || everywhere(pc) == nil { setEverywhere(owner, pc) }
        return owner
    }

    // MARK: Wherever there is no other ring

    static func everywhere(_ pc: String? = nil) -> RingProfile? {
        UserDefaults.standard.string(forKey: WheelStore.key(pc, "ringEverywhere")).flatMap { find($0, pc: pc) }
    }

    static func setEverywhere(_ id: String?, _ pc: String?) {
        UserDefaults.standard.set(id, forKey: WheelStore.key(pc, "ringEverywhere"))
        NotificationCenter.default.post(name: changed, object: nil)
    }

    // MARK: Icons

    private static let images = NSCache<NSData, UIImage>()

    private static func icons(_ pc: String?) -> [String: Data] {
        UserDefaults.standard.dictionary(forKey: WheelStore.key(pc, "ringIcons")) as? [String: Data] ?? [:]
    }

    static func receiveIcon(_ message: [String: Any]) {
        guard let id = message["id"] as? String, find(id) != nil, let text = message["png"] as? String,
              !outbox(nil).contains(id), RingPackage.goodIcon(text), let data = Data(base64Encoded: text) else { return }
        var icons = icons(nil)
        guard icons[id] != data else { return }
        icons[id] = data
        UserDefaults.standard.set(icons, forKey: WheelStore.key(nil, "ringIcons"))
        NotificationCenter.default.post(name: changed, object: nil)
    }

    static func iconData(_ id: String, pc: String? = nil) -> Data? { icons(pc)[id] }

    static func icon(_ id: String, pc: String? = nil) -> UIImage? {
        guard let data = iconData(id, pc: pc) else { return nil }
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
