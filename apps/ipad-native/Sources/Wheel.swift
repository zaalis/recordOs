import SwiftUI

/// The application the wheel and the toolbar are shaped for.
enum CreativeApp: Hashable, Identifiable {
    case blender, houdini, maya, zbrush, photoshop, other
    /// A program the user added on the PC.
    case custom(RingProfile)

    /// Those with a ring of their own.
    static let builtIn: [CreativeApp] = [.blender, .houdini, .maya, .zbrush, .photoshop]

    /// The name used by the PC and in the settings.
    var rawValue: String {
        switch self {
        case .blender: return "blender"
        case .houdini: return "houdini"
        case .maya: return "maya"
        case .zbrush: return "zbrush"
        case .photoshop: return "photoshop"
        case .other: return "other"
        case .custom(let profile): return profile.id
        }
    }

    init?(rawValue: String) {
        if let known = (Self.builtIn + [.other]).first(where: { $0.rawValue == rawValue }) {
            self = known
        } else if let profile = RingProfiles.find(rawValue) {
            self = .custom(profile)
        } else {
            return nil
        }
    }

    var id: String { rawValue }
    var title: String {
        switch self {
        case .custom(let profile): return profile.name
        case .blender: return "Blender"
        case .houdini: return "Houdini"
        case .maya: return "Maya"
        case .zbrush: return "ZBrush"
        case .photoshop: return "Photoshop"
        case .other: return localized("Bureau", "Desktop")
        }
    }

    /// The application's own colour, behind the white icons of the ring.
    var tint: Color {
        switch self {
        case .custom(let profile): return profile.color
        case .blender: return Color(red: 0.91, green: 0.49, blue: 0.05)
        case .houdini: return .orange
        case .maya: return Color(red: 0.05, green: 0.55, blue: 0.64)
        case .zbrush: return Color(red: 0.50, green: 0.29, blue: 0.16)
        case .photoshop: return Color(red: 0.11, green: 0.42, blue: 0.78)
        case .other: return Color(white: 0.3)
        }
    }

    /// Symbols on the seats, and what marks the seat in use: a pale ring needs dark ones.
    var pale: Bool {
        if case .custom(let profile) = self { return RingProfile.pale(profile.tint) }
        return false
    }
    var ink: Color { pale ? .black : .white }
    var mark: Color { pale ? Theme.blue : .white }

    /// `choice` is the setting ("auto" or a forced application), `detected` what the PC reports.
    static func current(choice: String, detected: CreativeApp?) -> CreativeApp {
        CreativeApp(rawValue: choice) ?? detected ?? RingProfiles.everywhere().map(CreativeApp.custom) ?? .other
    }

    var frameKeys: [UInt16] {
        switch self {
        case .houdini, .maya, .zbrush: return [70]
        case .photoshop: return [17, 48]
        case .blender, .other, .custom: return [110]
        }
    }

    var undoKeys: [UInt16] { [17, 90] }
    var redoKeys: [UInt16] {
        switch self {
        case .blender, .zbrush, .photoshop: return [17, 16, 90]
        case .houdini, .maya, .other, .custom: return [17, 89]
        }
    }
}

/// What the Blender add-on reports.
struct AppContext: Equatable {
    var mode = ""
    var brush = ""
    var recent: [String] = []

    init(mode: String = "", brush: String = "", recent: [String] = []) {
        self.mode = mode
        self.brush = brush
        self.recent = recent
    }

    init?(message: [String: Any]) {
        guard let mode = message["mode"] as? String, !mode.isEmpty else { return nil }
        self.init(mode: mode, brush: message["brush"] as? String ?? "",
                  recent: message["recent"] as? [String] ?? [])
    }
}

enum WheelAction: Codable, Equatable {
    /// Key combinations pressed one after the other (ZBrush menus are typed letter by letter).
    case keys([[UInt16]])
    /// Handled by the add-on inside the application.
    case command(String, String)
    case undo, redo, eraser, nothing
}

struct WheelItem: Codable, Equatable {
    var label: String
    var symbol: String
    var action: WheelAction
    /// Section this seat leads to; `action` then runs on the way in.
    var opens: String? = nil

    static func key(_ label: String, _ symbol: String, _ keys: [UInt16]) -> WheelItem {
        WheelItem(label: label, symbol: symbol, action: .keys([keys]))
    }

    static func typed(_ label: String, _ symbol: String, _ letters: String) -> WheelItem {
        WheelItem(label: label, symbol: symbol, action: .keys(letters.utf8.map { [UInt16($0)] }))
    }

    static func menu(_ label: String, _ symbol: String, _ page: String,
                     _ action: WheelAction = .nothing) -> WheelItem {
        WheelItem(label: label, symbol: symbol, action: action, opens: page)
    }

    static func command(_ label: String, _ symbol: String, _ command: String, _ value: String) -> WheelItem {
        WheelItem(label: label, symbol: symbol, action: .command(command, value))
    }

    static func brush(_ name: String) -> WheelItem {
        let symbol: String
        switch name {
        case "Smooth": symbol = "drop"
        case "Grab", "Snake Hook": symbol = "hand.raised"
        case "Mask": symbol = "theatermasks"
        default: symbol = "paintbrush.pointed"
        }
        return command(name, symbol, "brush", name)
    }
}

struct WheelPage: Equatable {
    let id: String
    let title: String
    let items: [WheelItem]
    /// Runs when going back from this section, e.g. leaving Edit mode.
    var leave: WheelAction = .nothing
}

/// The sections of one application, and where the ring opens in the current context.
struct WheelMenu: Equatable {
    let pages: [String: WheelPage]
    let start: [String]
    /// Sections in the order they are listed in the settings.
    let order: [String]

    init(_ pages: [WheelPage], start: [String]) {
        order = pages.map(\.id)
        self.pages = Dictionary(uniqueKeysWithValues: pages.map { ($0.id, $0) })
        self.start = start
    }
}

/// Recently used brushes keep their place on the wheel: a new one takes the seat of the least
/// recently used, so the hand can rely on positions.
enum BrushSlots {
    static func merge(_ slots: [String], recent: [String], count: Int = 8) -> [String] {
        var result = Array(slots.prefix(count))
        for name in recent.prefix(count) where !result.contains(name) {
            if result.count < count {
                result.append(name)
                continue
            }
            func age(_ brush: String) -> Int { recent.firstIndex(of: brush) ?? Int.max }
            let ages = result.map(age)
            if let oldest = ages.indices.max(by: { ages[$0] < ages[$1] }) { result[oldest] = name }
        }
        return result
    }
}

/// Roots share the same seats everywhere, so the hand learns them once: sections at the top,
/// move on the right, rotate at the bottom, scale on the left, delete between the last two.
enum WheelCatalog {
    static let sculptBrushes = ["Draw", "Clay Strips", "Smooth", "Grab", "Inflate/Deflate",
                                "Crease Polish", "Flatten/Contrast", "Mask"]

    /// No ring outside the supported applications.
    static func menu(app: CreativeApp, context: AppContext?, brushes: [String]) -> WheelMenu? {
        switch app {
        case .blender: return blender(context, brushes)
        case .houdini:
            let scene = WheelPage(id: "houdini.scene", title: localized("Scène", "Scene"), items: [
                .key(localized("Sélection", "Select"), "cursorarrow", [83]),
                .key(localized("Déplacer", "Move"), "move.3d", [84]),
                .key(localized("Tourner", "Rotate"), "rotate.right", [82]),
                .key(localized("Échelle", "Scale"), "arrow.up.left.and.arrow.down.right", [69]),
                .key(localized("Cadrer", "Frame"), "viewfinder", [70]),
                .key(localized("Menu", "Menu"), "list.bullet", [9]),
                .key(localized("Supprimer", "Delete"), "trash", [46]),
                .key(localized("Accueil", "Home"), "house", [72])
            ])
            return WheelMenu([scene], start: [scene.id])
        case .maya: return maya
        case .zbrush: return zbrush
        case .photoshop: return photoshop
        case .custom(let profile): return menu(of: profile)
        case .other: return nil
        }
    }

    private static func transform(move: [UInt16], rotate: [UInt16], scale: [UInt16]) -> [WheelItem] {
        [.key(localized("Déplacer", "Move"), "arrow.up.and.down.and.arrow.left.and.right", move),
         .key(localized("Tourner", "Rotate"), "arrow.triangle.2.circlepath", rotate),
         .key(localized("Échelle", "Scale"), "arrow.up.left.and.arrow.down.right", scale)]
    }

    private static func delete(_ keys: [UInt16]) -> WheelItem {
        .key(localized("Supprimer", "Delete"), "trash", keys)
    }

    // MARK: Blender

    private static func blender(_ context: AppContext?, _ brushes: [String]) -> WheelMenu {
        // With the add-on the PC switches mode by itself; without it the keys do the same job.
        let linked = context != nil
        func mode(_ value: String) -> WheelAction {
            linked ? .command("mode", value) : .keys([[9]])
        }
        func select(_ label: String, _ symbol: String, _ value: String, _ key: UInt16) -> WheelItem {
            linked ? .command(label, symbol, "select", value) : .key(label, symbol, [key])
        }
        let t = transform(move: [71], rotate: [82], scale: [83])
        let frame = WheelItem.key(localized("Cadrer", "Frame"), "viewfinder", [110])

        let object = WheelPage(id: "blender.object", title: localized("Objet", "Object"), items: [
            .menu(localized("Édition", "Edit"), "point.3.connected.trianglepath.dotted", "blender.edit", mode("EDIT")),
            linked ? .menu("Sculpt", "hand.draw", "blender.sculpt", mode("SCULPT"))
                   : .menu(localized("Vue", "View"), "eye", "blender.view"),
            t[0],
            linked ? .menu(localized("Ajouter", "Add"), "plus", "blender.add")
                   : .key(localized("Ajouter", "Add"), "plus", [16, 65]),
            t[1], delete([88]), t[2],
            .menu(localized("Objet", "Object"), "cube", "blender.tools")
        ])
        let edit = WheelPage(id: "blender.edit", title: localized("Édition", "Edit"), items: [
            select("Edge", "line.diagonal", "EDGE", 50),
            select("Face", "square.fill", "FACE", 51),
            t[0],
            .menu(localized("Modéliser", "Model"), "hammer", "blender.model"),
            t[1], delete([88]), t[2],
            select("Vertex", "smallcircle.filled.circle", "VERT", 49)
        ], leave: mode("OBJECT"))
        let model = WheelPage(id: "blender.model", title: localized("Modéliser", "Model"), items: [
            .key("Extrude", "arrow.up.square", [69]),
            .key("Inset", "square.inset.filled", [73]),
            .key("Bevel", "app", [17, 66]),
            .key("Loop cut", "square.split.1x2", [17, 82]),
            .key("Knife", "scissors", [75]),
            .key("Merge", "arrow.triangle.merge", [77]),
            .key("Fill", "square.dashed", [70]),
            .key(localized("Tout", "All"), "square.grid.3x3", [65])
        ])
        let tools = WheelPage(id: "blender.tools", title: localized("Objet", "Object"), items: [
            .key(localized("Dupliquer", "Duplicate"), "plus.square.on.square", [16, 68]),
            frame,
            .key(localized("Joindre", "Join"), "link", [17, 74]),
            .key(localized("Appliquer", "Apply"), "checkmark", [17, 65]),
            .key(localized("Masquer", "Hide"), "eye.slash", [72]),
            .key(localized("Afficher", "Show"), "eye", [18, 72])
        ])
        let view = WheelPage(id: "blender.view", title: localized("Vue", "View"), items: [
            frame,
            .key(localized("Face", "Front"), "square", [97]),
            .key(localized("Droite", "Right"), "square.righthalf.filled", [99]),
            .key(localized("Dessus", "Top"), "square.tophalf.filled", [103]),
            .key(localized("Caméra", "Camera"), "camera", [96]),
            .key("Persp", "cube.transparent", [101])
        ])
        func add(_ label: String, _ symbol: String, _ value: String) -> WheelItem {
            .command(label, symbol, "add", value)
        }
        let primitives = WheelPage(id: "blender.add", title: localized("Ajouter", "Add"), items: [
            add("Cube", "cube", "CUBE"),
            add(localized("Sphère", "Sphere"), "globe", "UV_SPHERE"),
            add("Ico", "hexagon", "ICO_SPHERE"),
            add(localized("Cylindre", "Cylinder"), "cylinder", "CYLINDER"),
            add(localized("Plan", "Plane"), "square", "PLANE"),
            add(localized("Cône", "Cone"), "cone", "CONE"),
            add("Torus", "torus", "TORUS"),
            add(localized("Vide", "Empty"), "move.3d", "EMPTY")
        ])

        let current = context?.mode ?? "OBJECT"
        let painting = current == "SCULPT" || current.hasPrefix("PAINT")
        // Brush names belong to the mode they were used in.
        let sculpting = current == "SCULPT" && !brushes.isEmpty ? brushes : sculptBrushes
        let sculpt = WheelPage(id: "blender.sculpt", title: "Sculpt",
                               items: sculpting.map(WheelItem.brush), leave: mode("OBJECT"))
        let paint = WheelPage(id: "blender.paint", title: localized("Brosses", "Brushes"),
                              items: (painting && current != "SCULPT" ? brushes : []).map(WheelItem.brush),
                              leave: mode("OBJECT"))
        var path = ["blender.object"]
        if current == "EDIT_MESH" { path.append("blender.edit") }
        if current == "SCULPT" { path.append("blender.sculpt") }
        if current.hasPrefix("PAINT"), !paint.items.isEmpty { path.append("blender.paint") }
        return WheelMenu([object, edit, model, tools, view, primitives, sculpt, paint], start: path)
    }

    // MARK: Maya

    private static var maya: WheelMenu {
        let t = transform(move: [87], rotate: [69], scale: [82])
        let components = WheelItem.menu(localized("Composants", "Components"), "point.3.connected.trianglepath.dotted",
                                        "maya.components", .keys([[120]]))
        let object = WheelPage(id: "maya.object", title: localized("Objet", "Object"), items: [
            components,
            .menu(localized("Affichage", "Display"), "eye", "maya.display"),
            t[0],
            .menu(localized("Objet", "Object"), "cube", "maya.tools"),
            t[1], delete([46]), t[2],
            .key(localized("Sélection", "Select"), "cursorarrow", [81])
        ])
        let parts = WheelPage(id: "maya.components", title: localized("Composants", "Components"), items: [
            .key("Edge", "line.diagonal", [121]),
            .key("Face", "square.fill", [122]),
            t[0],
            .menu(localized("Modéliser", "Model"), "hammer", "maya.model"),
            t[1], delete([46]), t[2],
            .key("Vertex", "smallcircle.filled.circle", [120])
        ], leave: .keys([[119]]))
        let model = WheelPage(id: "maya.model", title: localized("Modéliser", "Model"), items: [
            .key("Extrude", "arrow.up.square", [17, 69]),
            .key("Bevel", "app", [17, 66]),
            .key(localized("Répéter", "Repeat"), "repeat", [71]),
            .key("Multi", "square.grid.3x3", [118])
        ])
        let tools = WheelPage(id: "maya.tools", title: localized("Objet", "Object"), items: [
            .key(localized("Dupliquer", "Duplicate"), "plus.square.on.square", [17, 68]),
            .key(localized("Grouper", "Group"), "square.stack", [17, 71]),
            .key(localized("Parenter", "Parent"), "link", [80]),
            .key(localized("Détacher", "Unparent"), "scissors", [16, 80]),
            .key(localized("Répéter", "Repeat"), "repeat", [71]),
            .key(localized("Masquer", "Hide"), "eye.slash", [17, 72])
        ])
        let display = WheelPage(id: "maya.display", title: localized("Affichage", "Display"), items: [
            .key(localized("Cadrer", "Frame"), "viewfinder", [70]),
            .key(localized("Filaire", "Wireframe"), "cube.transparent", [52]),
            .key(localized("Ombré", "Shaded"), "cube.fill", [53]),
            .key("Textures", "checkerboard.rectangle", [54]),
            .key(localized("Lumières", "Lights"), "lightbulb", [55]),
            .key("Smooth", "circle", [51]),
            .key("Cage", "square.grid.3x3", [49]),
            .key(localized("Tout", "All"), "arrow.up.left.and.down.right.magnifyingglass", [65])
        ])
        return WheelMenu([object, parts, model, tools, display], start: ["maya.object"])
    }

    // MARK: ZBrush

    private static var zbrush: WheelMenu {
        let t = transform(move: [87], rotate: [82], scale: [69])
        let root = WheelPage(id: "zbrush.root", title: "ZBrush", items: [
            .menu(localized("Brosses", "Brushes"), "paintbrush.pointed", "zbrush.brushes"),
            .menu(localized("Géométrie", "Geometry"), "square.3.layers.3d", "zbrush.geometry"),
            t[0],
            .menu(localized("Masque", "Mask"), "theatermasks", "zbrush.mask"),
            t[1],
            .key(localized("Symétrie", "Symmetry"), "arrow.left.and.right.righttriangle.left.righttriangle.right", [88]),
            t[2],
            .menu(localized("Vue", "View"), "eye", "zbrush.view")
        ])
        let brushes = WheelPage(id: "zbrush.brushes", title: localized("Brosses", "Brushes"), items: [
            .typed("Standard", "paintbrush.pointed", "BST"), .typed("ClayBuildup", "square.3.layers.3d", "BCB"),
            .typed("Move", "hand.raised", "BMV"), .typed("DamStandard", "scribble", "BDS"),
            .typed("hPolish", "wand.and.stars", "BHP"), .typed("TrimDynamic", "scissors", "BTD"),
            .typed("Inflate", "circle.fill", "BIN"), .typed("SnakeHook", "hand.draw", "BSH")
        ])
        let geometry = WheelPage(id: "zbrush.geometry", title: localized("Géométrie", "Geometry"), items: [
            .key(localized("Diviser", "Divide"), "square.grid.3x3", [17, 68]),
            .key(localized("Niveau +", "Level +"), "plus", [68]),
            .key(localized("Niveau −", "Level −"), "minus", [16, 68]),
            .key("Draw", "pencil.tip", [81])
        ])
        let mask = WheelPage(id: "zbrush.mask", title: localized("Masque", "Mask"), items: [
            .key(localized("Effacer", "Clear"), "xmark", [17, 16, 65]),
            .key(localized("Inverser", "Invert"), "circle.lefthalf.filled", [17, 73])
        ])
        let view = WheelPage(id: "zbrush.view", title: localized("Vue", "View"), items: [
            .key(localized("Cadrer", "Frame"), "viewfinder", [70]),
            .key("PolyFrame", "square.grid.3x3", [16, 70]),
            .key("Persp", "cube.transparent", [80]),
            .key("Solo", "circle.dashed", [17, 16, 83]),
            .key(localized("Sol", "Floor"), "square.bottomhalf.filled", [16, 80])
        ])
        return WheelMenu([root, brushes, geometry, mask, view], start: ["zbrush.root"])
    }

    // MARK: Photoshop

    private static var photoshop: WheelMenu {
        let root = WheelPage(id: "photoshop.root", title: "Photoshop", items: [
            .key(localized("Pinceau", "Brush"), "paintbrush.pointed", [66]),
            .key(localized("Gomme", "Eraser"), "eraser", [69]),
            .key(localized("Déplacer", "Move"), "arrow.up.and.down.and.arrow.left.and.right", [86]),
            .menu(localized("Sélection", "Select"), "lasso", "photoshop.select"),
            .key(localized("Transformer", "Transform"), "crop.rotate", [17, 84]),
            delete([46]),
            .key(localized("Pipette", "Eyedropper"), "eyedropper", [73]),
            .key(localized("Ajuster", "Fit"), "viewfinder", [17, 48])
        ])
        let select = WheelPage(id: "photoshop.select", title: localized("Sélection", "Select"), items: [
            .key("Lasso", "lasso", [76]),
            .key("Rectangle", "rectangle.dashed", [77]),
            .key(localized("Tout", "All"), "square.dashed", [17, 65]),
            .key(localized("Désélect.", "Deselect"), "xmark", [17, 68]),
            .key(localized("Inverser", "Invert"), "circle.lefthalf.filled", [17, 16, 73])
        ])
        return WheelMenu([root, select], start: ["photoshop.root"])
    }
}

/// One seat changed by the user: either keys, or another seat of the catalogue (tool or sub-menu).
struct Shortcut: Codable, Equatable {
    var label: String
    var keys: [UInt16]
    /// "section.seat" or "menu:section" in the catalogue of the same application.
    var use: String? = nil

    var valid: Bool {
        guard (1...24).contains(label.count),
              !label.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              keys.count <= 4, keys.allSatisfy({ (8...254).contains($0) }) else { return false }
        guard let use else { return !keys.isEmpty }
        return (1...40).contains(use.utf8.count)
            && use.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || ".-_:".contains($0)) }
    }
}

/// The user's changes to the ring, shared with the PC: the newest edit wins.
struct RingDocument: Codable, Equatable {
    /// The same limits as on the PC, which refuses anything larger.
    static let maxItems = 512
    static let maxBytes = 48 * 1024

    var updated: Int64 = 0
    var items: [String: Shortcut] = [:]

    var message: [String: Any] {
        ["t": "ring.save", "updated": updated,
         "items": items.mapValues { item -> [String: Any] in
             var fields: [String: Any] = ["label": item.label, "keys": item.keys.map(Int.init)]
             if let use = item.use { fields["use"] = use }
             return fields
         }]
    }

    init(updated: Int64 = 0, items: [String: Shortcut] = [:]) {
        self.updated = updated
        self.items = items
    }

    init?(message: [String: Any]) {
        var fields = message
        fields["t"] = nil
        guard JSONSerialization.isValidJSONObject(fields),
              let data = try? JSONSerialization.data(withJSONObject: fields),
              let document = try? JSONDecoder().decode(RingDocument.self, from: data) else { return nil }
        guard (0...9_000_000_000_000).contains(document.updated), document.items.count <= Self.maxItems,
              document.items.allSatisfy({ id, item in (1...40).contains(id.utf8.count) && item.valid })
        else { return nil }
        self = document
    }
}

/// What a seat can be replaced with.
struct WheelChoice: Identifiable, Equatable {
    let id: String
    let item: WheelItem
    let change: Shortcut
}

extension WheelCatalog {
    /// The catalogue that references point into: it does not depend on the current brushes.
    static func reference(app: CreativeApp, linked: Bool) -> WheelMenu? {
        menu(app: app, context: linked && app == .blender ? AppContext(mode: "OBJECT") : nil, brushes: [])
    }

    /// The seat that leads to a section, built when no seat of this catalogue does.
    static func opener(_ id: String, in menu: WheelMenu) -> WheelItem? {
        for section in menu.order {
            if let item = menu.pages[section]?.items.first(where: { $0.opens == id }) { return item }
        }
        guard let page = menu.pages[id], !page.items.isEmpty else { return nil }
        let symbol = id.hasSuffix(".view") ? "eye" : id.hasSuffix(".sculpt") ? "hand.draw" : "circle.grid.cross"
        return .menu(page.title, symbol, id)
    }

    static func item(_ use: String, in menu: WheelMenu) -> WheelItem? {
        if use.hasPrefix("menu:") { return opener(String(use.dropFirst(5)), in: menu) }
        let parts = use.split(separator: ".")
        guard parts.count > 1, let seat = Int(parts[parts.count - 1]),
              let page = menu.pages[parts.dropLast().joined(separator: ".")],
              page.items.indices.contains(seat) else { return nil }
        return page.items[seat]
    }

    static func menus(in menu: WheelMenu) -> [WheelChoice] {
        menu.order.filter { $0 != menu.start.first }.compactMap { id in
            opener(id, in: menu).map {
                WheelChoice(id: "menu:" + id, item: $0,
                            change: Shortcut(label: String($0.label.prefix(24)), keys: [], use: "menu:" + id))
            }
        }
    }

    static func tools(in menu: WheelMenu) -> [WheelChoice] {
        var result: [WheelChoice] = []
        for section in menu.order {
            for (seat, item) in (menu.pages[section]?.items ?? []).enumerated()
            where item.opens == nil && !result.contains(where: { $0.item == item }) {
                let use = "\(section).\(seat)"
                result.append(WheelChoice(id: use, item: item,
                                          change: Shortcut(label: String(item.label.prefix(24)), keys: [], use: use)))
            }
        }
        return result
    }

    static func shortcuts(app: CreativeApp) -> [WheelChoice] {
        if case .custom = app {
            return common.map { label, symbol, keys in
                WheelChoice(id: "keys:" + keys.map(String.init).joined(separator: "."), item: .key(label, symbol, keys),
                            change: Shortcut(label: String(label.prefix(24)), keys: keys))
            }
        }
        var list: [(String, String, [UInt16])] = [
            (localized("Annuler", "Undo"), "arrow.uturn.backward", app.undoKeys),
            (localized("Rétablir", "Redo"), "arrow.uturn.forward", app.redoKeys)
        ]
        // ZBrush saves through its own menus.
        if app != .zbrush { list.append((localized("Enregistrer", "Save"), "square.and.arrow.down", [17, 83])) }
        return list.map { title, symbol, keys in
            WheelChoice(id: "keys:" + symbol, item: .key(title, symbol, keys),
                        change: Shortcut(label: title, keys: keys))
        }
    }

    /// "Ctrl + Shift + Z" for the badge of a choice; nothing for add-on commands.
    static func badge(_ action: WheelAction) -> String? {
        guard case .keys(let steps) = action else { return nil }
        let names: [UInt16: String] = [8: "⌫", 9: "Tab", 13: "↩", 16: "Shift", 17: "Ctrl", 18: "Alt", 46: "Del",
                                       91: "Windows", 92: "Windows", 95: "Sleep", 160: "Shift", 161: "Shift", 162: "Ctrl",
                                       163: "Ctrl", 164: "Alt", 165: "Alt", 172: "Web", 180: "Mail", 181: "Media",
                                       182: "App 1", 183: "App 2", 188: ",", 190: "."]
            .merging(keys.filter { !(48...90).contains($0.code) }.map { ($0.code, $0.name) }) { known, _ in known }
        func name(_ code: UInt16) -> String {
            if let known = names[code] { return known }
            return String(UnicodeScalar(UInt8(clamping: code)))
        }
        return steps.map { $0.map(name).joined(separator: " + ") }.joined(separator: " ")
    }
}

/// The user's ring, one document for each paired PC.
enum WheelStore {
    static let changed = Notification.Name("ringChanged")

    /// `kind` is what is kept for each PC: its ring, its programs or their icons.
    static func key(_ pc: String?, _ kind: String = "ringDocument") -> String {
        let selected = UserDefaults.standard.string(forKey: "selectedRing") ?? "ringDocument"
        guard let pc else { return kind + selected.dropFirst("ringDocument".count) }
        return kind + "." + pc
    }

    static func selectPC(_ fingerprint: String) {
        let defaults = UserDefaults.standard
        let destination = "ringDocument." + fingerprint
        if defaults.string(forKey: "selectedRing") == nil, defaults.data(forKey: destination) == nil {
            // What was made before the first PC follows it.
            for kind in ["ringDocument", "ringProfiles", "ringIcons", "ringOutbox", "ringEverywhere"] {
                defaults.set(defaults.object(forKey: kind), forKey: kind + "." + fingerprint)
            }
        }
        defaults.set(destination, forKey: "selectedRing")
    }

    static func document(_ pc: String? = nil) -> RingDocument {
        let defaults = UserDefaults.standard
        var data = defaults.data(forKey: key(pc))
        if data == nil, defaults.string(forKey: "selectedRing") == nil { data = defaults.data(forKey: "ringDocument") }
        guard let data else { return RingDocument() }
        return (try? JSONDecoder().decode(RingDocument.self, from: data)) ?? RingDocument()
    }

    static func store(_ document: RingDocument, pc: String? = nil) {
        UserDefaults.standard.set(try? JSONEncoder().encode(document), forKey: key(pc))
    }

    /// `nil` puts the seat back as the application ships it.
    static func set(_ change: Shortcut?, page: String, seat: Int, pc: String? = nil) {
        var document = document(pc)
        document.items["\(page).\(seat)"] = change
        let owner = String(page.prefix { $0 != "." })
        if RingProfile.isID(owner), page == owner + ".main", change?.use != RingProfile.folder {
            // What a folder held goes with it.
            document.items = document.items.filter { id, _ in !id.hasPrefix("\(owner).f\(seat).") }
        }
        commit(document, pc)
    }

    /// Puts the built-in applications back as they ship. The programs added on the PC keep their
    /// shortcuts: they have no original to go back to.
    static func reset(pc: String? = nil) {
        var document = document(pc)
        document.items = document.items.filter { id, _ in RingProfile.isID(String(id.prefix { $0 != "." })) }
        commit(document, pc)
    }

    /// Whether one ring has any shortcut of the user's.
    static func holds(_ owner: String, pc: String?) -> Bool {
        document(pc).items.keys.contains { $0.hasPrefix(owner + ".") }
    }

    /// Replaces every shortcut of one ring. `false` when there is no room for them.
    @discardableResult
    static func place(_ items: [String: Shortcut], owner: String, pc: String?) -> Bool {
        var document = document(pc)
        document.items = document.items.filter { !$0.key.hasPrefix(owner + ".") }
        for (id, item) in items { document.items["\(owner).\(id)"] = item }
        return commit(document, pc)
    }

    @discardableResult
    private static func commit(_ edited: RingDocument, _ pc: String?) -> Bool {
        var document = edited
        document.updated = max(Int64(Date().timeIntervalSince1970 * 1000), document.updated + 1)
        guard document.items.count <= RingDocument.maxItems,
              let size = try? JSONEncoder().encode(document).count, size <= RingDocument.maxBytes else { return false }
        store(document, pc: pc)
        NotificationCenter.default.post(name: changed, object: nil)
        return true
    }

    /// Takes the PC's copy when it is newer. Returns the local one when the PC must take it instead.
    static func merge(_ remote: RingDocument) -> RingDocument? {
        let local = document()
        if remote.updated > local.updated {
            // Rings made here that the PC has not taken yet are not in its copy.
            let waiting = Set(RingProfiles.outbox(nil))
            let mine = local.items.filter { waiting.contains(String($0.key.prefix { $0 != "." })) }
            var merged = remote
            merged.items.merge(mine) { _, own in own }
            guard merged != remote else {
                store(remote)
                return nil
            }
            merged.updated = remote.updated + 1
            store(merged)
            return merged
        }
        return local.updated > remote.updated ? local : nil
    }

    static func applied(to page: WheelPage, linked: Bool = true, pc: String? = nil) -> WheelPage {
        let custom = document(pc).items
        let owner = String(page.id.prefix { $0 != "." })
        if RingProfile.isID(owner) { return WheelCatalog.filled(page, custom) }
        let app = CreativeApp(rawValue: owner) ?? .other
        let reference = WheelCatalog.reference(app: app, linked: linked)
        let items = page.items.enumerated().map { seat -> WheelItem in
            var item = seat.element
            guard let change = custom["\(page.id).\(seat.offset)"] else { return item }
            if let use = change.use {
                return reference.flatMap { WheelCatalog.item(use, in: $0) } ?? item
            }
            if let known = WheelCatalog.shortcuts(app: app).first(where: { $0.change.keys == change.keys }) {
                item.symbol = known.item.symbol
            } else if item.opens != nil {
                item.symbol = "keyboard"
            }
            item.label = change.label
            item.action = .keys([change.keys])
            item.opens = nil
            return item
        }
        return WheelPage(id: page.id, title: page.title, items: items, leave: page.leave)
    }
}

/// What the Pencil or finger is over.
enum WheelTarget: Equatable {
    case hub
    case seat(Int)
    case outside
}

/// Seats are spread on a circle, the first one at the top, clockwise.
enum WheelGeometry {
    static let radius: CGFloat = 132
    static let seat: CGFloat = 78
    static let hub: CGFloat = 52
    static var extent: CGFloat { radius + seat / 2 + 16 }

    static func offset(_ index: Int, of count: Int) -> CGSize {
        let angle = CGFloat(index) / CGFloat(max(1, count)) * 2 * .pi - .pi / 2
        return CGSize(width: cos(angle) * radius, height: sin(angle) * radius)
    }

    /// As in a marking menu, the direction chooses the seat: no need to reach the icon.
    static func target(at point: CGPoint, center: CGPoint, count: Int) -> WheelTarget {
        let x = point.x - center.x, y = point.y - center.y
        let distance = hypot(x, y)
        if distance <= hub { return .hub }
        if distance > radius + seat || count == 0 { return .outside }
        let turns = (atan2(y, x) + .pi / 2) / (2 * .pi)
        let index = Int((turns * CGFloat(count)).rounded())
        return .seat((index % count + count) % count)
    }

    /// What the pointer is really on. Opening by holding asks for the icon itself, not just its direction.
    static func resting(at point: CGPoint, center: CGPoint, count: Int) -> WheelTarget {
        let target = target(at: point, center: center, count: count)
        guard case .seat(let index) = target else { return target }
        let offset = offset(index, of: count)
        let distance = hypot(point.x - center.x - offset.width, point.y - center.y - offset.height)
        return distance <= seat / 2 + 6 ? target : .outside
    }

    /// Keeps the whole wheel on screen.
    static func clamp(_ point: CGPoint, in size: CGSize) -> CGPoint {
        func axis(_ value: CGFloat, _ length: CGFloat) -> CGFloat {
            length < extent * 2 ? length / 2 : min(max(value, extent), length - extent)
        }
        return CGPoint(x: axis(point.x, size.width), y: axis(point.y, size.height))
    }
}

/// How a section of the ring opens: by holding on it, or only by tapping it.
enum WheelOpening: String {
    case hold, tap

    static let key = "ringOpening"
    static let delayKey = "ringDelay"
    static let delays: [Double] = [0.5, 1, 1.5, 2, 3]
    static let defaultDelay = 2.0

    /// Seconds to hold before a section opens, or nil when only a tap opens it.
    static func delay(_ defaults: UserDefaults = .standard) -> Double? {
        if defaults.string(forKey: key) == WheelOpening.tap.rawValue { return nil }
        let stored = defaults.double(forKey: delayKey)
        return stored > 0 ? stored : defaultDelay
    }
}

/// Where the ring is and which section it shows.
struct WheelState: Equatable {
    var center: CGPoint
    var path: [String]
    /// End of the line drawn from the centre.
    var pointer: CGPoint?
    var highlight: Int?

    mutating func enter(_ page: String) {
        path.append(page)
        highlight = nil
    }

    /// Returns to the parent section and gives what leaving this one must do.
    mutating func back(in menu: WheelMenu) -> WheelAction? {
        guard path.count > 1, let left = path.popLast() else { return nil }
        highlight = nil
        return menu.pages[left]?.leave ?? .nothing
    }

    /// Follows a mode change made in the application, without pulling the user out of a sub-section.
    mutating func align(with menu: WheelMenu) {
        let extra = path.dropFirst(menu.start.count)
        let otherMode = extra.contains { menu.pages[$0]?.leave != .nothing }
        if !path.starts(with: menu.start) || otherMode { path = menu.start }
    }
}

private struct EditedSeat: Identifiable {
    let page: String
    let index: Int
    let item: WheelItem
    var id: String { "\(page).\(index)" }
}

struct WheelView: View {
    @ObservedObject var controller: InputController
    @State private var edited: EditedSeat?

    var body: some View {
        ZStack {
            if let wheel = controller.wheel, let page = controller.page {
                ring(wheel, page)
            }
        }
        .sheet(item: $edited) { seat in
            ChoiceSheet(title: seat.item.isFree ? localized("Place libre", "Free seat") : seat.item.label,
                        subtitle: controller.app.title, app: controller.app, page: seat.page,
                        linked: controller.app != .blender || controller.context != nil, current: seat.item,
                        changed: WheelStore.document().items[seat.id] != nil) { change in
                WheelStore.set(change, page: seat.page, seat: seat.index)
                controller.refresh()
            }
        }
    }

    private func ring(_ wheel: WheelState, _ page: WheelPage) -> some View {
        let tint = controller.app.tint
        return ZStack {
            // Nothing reaches the PC while the ring is up.
            Color.black.opacity(0.22)
            Circle()
                .stroke(tint.opacity(0.35), lineWidth: 2)
                .frame(width: WheelGeometry.radius * 2, height: WheelGeometry.radius * 2)
                .position(wheel.center)
            line(wheel, tint: tint)
            hub(wheel, page, tint: tint)
                .position(wheel.center)
            ForEach(Array(page.items.enumerated()), id: \.offset) { index, item in
                let offset = WheelGeometry.offset(index, of: page.items.count)
                seat(item, tint: tint, highlighted: wheel.highlight == index, current: isCurrent(item))
                    .position(x: wheel.center.x + offset.width, y: wheel.center.y + offset.height)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { controller.choose(item) }
            }
        }
        .overlay {
            RingSurface(controller: controller) { index in
                guard page.items.indices.contains(index) else { return }
                edited = EditedSeat(page: page.id, index: index, item: page.items[index])
            }
        }
        .ignoresSafeArea()
        .transition(.opacity)
    }

    private func isCurrent(_ item: WheelItem) -> Bool {
        if case .command("brush", let name) = item.action { return name == controller.context?.brush }
        return false
    }

    /// The line from the centre to the Pencil, as in Maya.
    @ViewBuilder private func line(_ wheel: WheelState, tint: Color) -> some View {
        if let end = wheel.pointer {
            let x = end.x - wheel.center.x, y = end.y - wheel.center.y
            let distance = hypot(x, y)
            if distance > WheelGeometry.hub {
                let start = CGPoint(x: wheel.center.x + x / distance * WheelGeometry.hub,
                                    y: wheel.center.y + y / distance * WheelGeometry.hub)
                Path { path in
                    path.move(to: start)
                    path.addLine(to: end)
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                Circle().fill(Color.white).frame(width: 10, height: 10).position(end)
            }
        }
    }

    private func hub(_ wheel: WheelState, _ page: WheelPage, tint: Color) -> some View {
        VStack(spacing: 3) {
            if wheel.path.count > 1 {
                Image(systemName: "chevron.backward").font(.title3.weight(.bold))
                Text(page.title).font(.caption.weight(.semibold))
            } else {
                ProgramIcon(app: controller.app)
                Text(controller.app.title).font(.headline)
                Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(6)
        .foregroundStyle(.white)
        .frame(width: WheelGeometry.hub * 2, height: WheelGeometry.hub * 2)
        .background(Color(white: 0.09), in: Circle())
        .overlay(Circle().strokeBorder(tint, lineWidth: 3))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { controller.hubTapped() }
    }

    private func seat(_ item: WheelItem, tint: Color, highlighted: Bool, current: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: item.symbol).font(.title3.weight(.semibold))
            if !item.isFree {
                Text(item.label)
                    .font(.caption2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.65)
            }
        }
        .padding(6)
        .frame(width: WheelGeometry.seat, height: WheelGeometry.seat)
        .foregroundStyle(item.isFree ? Color.white.opacity(0.5) : controller.app.ink)
        .background { if item.isFree { FreePlate(tint: tint) } else { SeatPlate(tint: tint) } }
        .brightness(highlighted ? 0.12 : 0)
        .overlay(Circle().strokeBorder(highlighted || current ? controller.app.mark : Color.white.opacity(0.14),
                                       lineWidth: highlighted || current ? 3 : 1))
        .overlay(alignment: .bottom) {
            if item.opens != nil {
                Image(systemName: "chevron.compact.down").font(.caption.weight(.bold)).padding(.bottom, 3)
                    .foregroundStyle(controller.app.ink.opacity(0.75))
            }
        }
        .scaleEffect(highlighted ? 1.14 : 1)
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
        .animation(.snappy(duration: 0.12), value: highlighted)
    }
}

/// The colour of the application, lit from above.
private struct SeatPlate: View {
    let tint: Color
    var body: some View {
        ZStack {
            Circle().fill(tint)
            Circle().fill(LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center))
        }
    }
}

/// A seat with nothing in it.
private struct FreePlate: View {
    let tint: Color
    var body: some View {
        ZStack {
            Circle().fill(Theme.cell)
            Circle().fill(tint.opacity(0.14))
        }
    }
}

/// Picks what a seat does: a sub-menu, a tool or a shortcut.
private struct ChoiceSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let subtitle: String
    let app: CreativeApp
    let page: String
    let linked: Bool
    let current: WheelItem
    let changed: Bool
    let pick: (Shortcut?) -> Void
    @State private var search = ""

    var body: some View {
        let menu = WheelCatalog.reference(app: app, linked: linked)
        NavigationStack {
            List {
                if case .custom(let profile) = app {
                    if current.opens != nil {
                        FolderName(current: current, save: choose)
                    } else {
                        ShortcutComposer(current: current, save: choose)
                        if page == profile.root {
                            let title = localized("Dossier", "Folder")
                            section(title, [WheelChoice(id: "folder", item: .menu(title, "folder", ""),
                                                        change: Shortcut(label: title, keys: [], use: RingProfile.folder))])
                        }
                        section(localized("Raccourcis", "Shortcuts"), WheelCatalog.shortcuts(app: app))
                    }
                } else if let menu {
                    ShortcutComposer(current: current, save: choose)
                    section(localized("Menus", "Menus"), WheelCatalog.menus(in: menu))
                    section(localized("Outils", "Tools"), WheelCatalog.tools(in: menu))
                    section(localized("Raccourcis", "Shortcuts"), WheelCatalog.shortcuts(app: app))
                }
                if changed {
                    Button(restore) {
                        pick(nil)
                        dismiss()
                    }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: localized("Rechercher", "Search"))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(title).font(.headline)
                        Text(subtitle).font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button(localized("Fermer", "Close")) { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private var restore: String {
        if case .custom = app {
            return current.opens == nil ? localized("Vider cette place", "Empty this seat")
                : localized("Supprimer le dossier", "Delete the folder")
        }
        return localized("Rétablir par défaut", "Restore default")
    }

    private func choose(_ change: Shortcut) {
        pick(change)
        dismiss()
    }

    @ViewBuilder private func section(_ header: String, _ choices: [WheelChoice]) -> some View {
        let found = choices.filter { search.isEmpty || $0.item.label.localizedCaseInsensitiveContains(search) }
        if !found.isEmpty {
            Section(header) {
                ForEach(found) { choice in
                    Button {
                        pick(choice.change)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: choice.item.symbol)
                                .foregroundStyle(app.ink)
                                .frame(width: 34, height: 34)
                                .background(app.tint, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text(choice.item.label)
                            Spacer()
                            if choice.item.opens != nil {
                                Image(systemName: "circle.grid.cross").foregroundStyle(Theme.muted)
                            } else if let badge = WheelCatalog.badge(choice.item.action) {
                                Text(badge).font(.caption.monospaced()).foregroundStyle(Theme.muted)
                            }
                            if choice.item.label == current.label && choice.item.action == current.action {
                                Image(systemName: "checkmark").foregroundStyle(Theme.ok)
                            }
                        }
                        .foregroundStyle(.white)
                    }
                }
            }
        }
    }
}

/// The ring of one application, edited from the settings: sub-menus open as linked circles.
struct RingSettings: View {
    private struct Seat: Identifiable {
        let page: String
        let index: Int
        let item: WheelItem
        var id: String { "\(page).\(index)" }
    }

    /// A circle opened from a seat of the circle before it.
    private struct Child: Equatable {
        let seat: Int
        let page: String
    }

    @EnvironmentObject private var model: ClientModel
    @State private var app = CreativeApp.blender
    @State private var pc: String?
    @State private var children: [Child] = []
    @State private var edited: Seat?
    @State private var revision = 0
    @State private var resetting = false
    @State private var removing = false
    @State private var choosing = false
    @State private var folder = false
    @State private var name = ""
    @FocusState private var naming: Bool
    @State private var width: CGFloat = 0

    private let gap: CGFloat = 36
    private let node: CGFloat = 76

    private var computer: PC? {
        model.computers.first { $0.id == pc } ?? model.active ?? model.computers.first
    }

    var body: some View {
        let menu = WheelCatalog.reference(app: app, linked: true)
        VStack(spacing: 18) {
            toolbar
            if let menu { stage(menu) }
            details
        }
        .onAppear(perform: reveal)
        .onChange(of: model.ringShown) { _, _ in reveal() }
        .fileImporter(isPresented: $choosing, allowedContentTypes: folder ? [.folder] : [.recordRing],
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): model.openRings(urls, pc: computer?.fingerprint, from: app.rawValue)
            case .failure(let failure): model.ringError = failure.localizedDescription
            }
        }
        .confirmationDialog(localized("Supprimer cette roue ?", "Delete this ring?"), isPresented: $removing,
                            titleVisibility: .visible) {
            Button(localized("Supprimer la roue", "Delete the ring"), role: .destructive) {
                let id = app.rawValue
                show(.blender)
                RingProfiles.remove(id, pc: computer?.fingerprint)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: WheelStore.changed)) { _ in revision += 1 }
        .onReceive(NotificationCenter.default.publisher(for: RingProfiles.changed)) { _ in
            // The program may have been renamed or removed on the PC.
            if case .custom(let profile) = app, !programs.contains(profile) {
                show(programs.first { $0.id == profile.id }.map(CreativeApp.custom) ?? .blender)
            }
            revision += 1
        }
        .confirmationDialog(localized("Effacer les personnalisations de ce PC ?", "Erase the changes for this PC?"),
                            isPresented: $resetting, titleVisibility: .visible) {
            Button(localized("Tout réinitialiser", "Reset everything"), role: .destructive) {
                children = []
                WheelStore.reset(pc: computer?.fingerprint)
            }
        }
        .sheet(item: $edited) { seat in
            let id = seat.id
            ChoiceSheet(title: seat.item.isFree ? localized("Place libre", "Free seat") : seat.item.label,
                        subtitle: [app.title, computer?.name].compactMap { $0 }.joined(separator: " · "),
                        app: app, page: seat.page, linked: true, current: seat.item,
                        changed: WheelStore.document(computer?.fingerprint).items[id] != nil) { change in
                // The circles opened from this seat no longer exist.
                if let level = levels.firstIndex(of: seat.page), children.indices.contains(level),
                   children[level].seat == seat.index {
                    children.removeSubrange(level...)
                }
                WheelStore.set(change, page: seat.page, seat: seat.index, pc: computer?.fingerprint)
            }
        }
    }

    private var programs: [RingProfile] { RingProfiles.list(computer?.fingerprint) }

    private func show(_ item: CreativeApp) {
        app = item
        children = []
        name = item.title
    }

    /// The ring that was just imported.
    private func reveal() {
        guard let id = model.ringShown else { return }
        model.ringShown = nil
        if let profile = programs.first(where: { $0.id == id }) {
            show(.custom(profile))
        } else if let known = CreativeApp.builtIn.first(where: { $0.rawValue == id }) {
            show(known)
        }
    }

    private func create() {
        do {
            show(.custom(try RingProfiles.create(pc: computer?.fingerprint)))
        } catch {
            model.ringError = error.localizedDescription
        }
    }

    /// The user's own ring on screen, unless an older PC did not say what it is for.
    private var own: RingProfile? {
        if case .custom(let profile) = app, profile.exe != nil { return profile }
        return nil
    }

    /// Its name and where it serves, then its removal.
    private var details: some View {
        VStack(spacing: 24) {
            if let own { identity(own) }
            if own != nil {
                Group_ {
                    Button { removing = true } label: {
                        SettingRow(title: localized("Supprimer la roue", "Delete the ring"), symbol: "trash",
                                   color: Color(hex: 0xff453a), last: true) { EmptyView() }
                    }
                    .buttonStyle(RowButton())
                }
            }
        }
        .frame(maxWidth: 700)
    }

    private func identity(_ profile: RingProfile) -> some View {
        let pc = computer?.fingerprint
        let everywhere = Binding<Bool>(get: { RingProfiles.everywhere(pc)?.id == profile.id },
                                       set: { RingProfiles.setEverywhere($0 ? profile.id : nil, pc) })
        return Group_ {
            SettingRow(title: localized("Nom", "Name"), last: profile.exe != "") {
                TextField(localized("Nom", "Name"), text: $name)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(Theme.muted)
                    .focused($naming)
                    .submitLabel(.done)
                    .onChange(of: naming) { _, editing in if !editing { rename(profile, pc) } }
            }
            if profile.exe == "" {
                SwitchRow(title: localized("Utiliser dans les autres applications", "Use in other applications"),
                          last: true, isOn: everywhere)
            }
        }
    }

    private func choose(folder: Bool) {
        self.folder = folder
        choosing = true
    }

    private func rename(_ profile: RingProfile, _ pc: String?) {
        RingProfiles.rename(profile.id, name, pc: pc)
        // Refused or trimmed: what is kept is what is shown.
        if app.id == profile.id { name = RingProfiles.find(profile.id, pc: pc)?.name ?? name }
    }

    private var levels: [String] {
        let root = WheelCatalog.reference(app: app, linked: true)?.start.first ?? ""
        return [root] + children.map(\.page)
    }

    /// What the ring is for on the first line, the ring files on the second.
    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            pickers
            files
        }
    }

    private var files: some View {
        HStack(spacing: 10) {
            Menu {
                Button { choose(folder: false) } label: {
                    Label(localized("Importer un fichier", "Import a file"), systemImage: "doc")
                }
                Button { choose(folder: true) } label: {
                    Label(localized("Importer un dossier", "Import a folder"), systemImage: "folder")
                }
            } label: { chip("square.and.arrow.down", localized("Importer", "Import")) }
            if let package = RingPackage(exporting: app, pc: computer?.fingerprint) {
                ShareLink(item: RingFile(package: package), preview: SharePreview(package.fileName)) {
                    chip("square.and.arrow.up", localized("Exporter", "Export"), menu: false)
                }
            }
            Spacer()
        }
    }

    private var pickers: some View {
        HStack(spacing: 10) {
            if let computer {
                Menu {
                    ForEach(model.computers) { item in
                        Button(item.name) {
                            pc = item.id
                            // Each PC has its own programs.
                            if case .custom = app { show(.blender) }
                        }
                    }
                } label: { chip("desktopcomputer", computer.name) }
            }
            Menu {
                ForEach(CreativeApp.builtIn) { item in
                    Button(item.title) { show(item) }
                }
                if !programs.isEmpty {
                    Divider()
                    ForEach(programs) { profile in
                        Button(profile.name) { show(.custom(profile)) }
                    }
                }
                Divider()
                Button(action: create) { Label(localized("Nouvelle roue", "New ring"), systemImage: "plus") }
            } label: { chip("square.grid.2x2", app.title) }
            Spacer()
            if CreativeApp.builtIn.contains(app) {
                Button { resetting = true } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 44, height: 44).surface(22)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(localized("Tout réinitialiser", "Reset everything"))
            }
        }
    }

    private func chip(_ symbol: String, _ title: String, menu: Bool = true) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
            Text(title).lineLimit(1)
            if menu { Image(systemName: "chevron.up.chevron.down").font(.caption) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 16)
        .frame(height: 44)
        .surface(22)
    }

    /// Side by side when the screen is wide enough, stacked otherwise.
    private func stage(_ menu: WheelMenu) -> some View {
        let pages = levels
        let count = CGFloat(pages.count)
        let wide = width >= 300 * count + gap * (count - 1)
        let size = max(280, min(340, wide ? (width - gap * (count - 1)) / count : width))
        let total = size * count + gap * (count - 1)
        let radius = (size - node) / 2 - 6
        func center(_ level: Int) -> CGPoint {
            let along = size / 2 + CGFloat(level) * (size + gap)
            return wide ? CGPoint(x: along + max(0, width - total) / 2, y: size / 2) : CGPoint(x: width / 2, y: along)
        }
        func point(_ level: Int, _ angle: CGFloat, _ distance: CGFloat) -> CGPoint {
            CGPoint(x: center(level).x + sin(angle) * distance, y: center(level).y - cos(angle) * distance)
        }

        return ZStack {
            Canvas { context, _ in
                for level in pages.indices {
                    let c = center(level)
                    context.stroke(Path(ellipseIn: CGRect(x: c.x - radius, y: c.y - radius,
                                                          width: radius * 2, height: radius * 2)),
                                   with: .color(app.tint.opacity(0.35)), lineWidth: 2)
                }
                // Each link leaves its seat outwards and lands in a gap between two seats of the child.
                for (level, child) in children.enumerated() {
                    let parentCount = WheelStore.applied(to: menu.pages[pages[level]]!, pc: computer?.fingerprint).items.count
                    let angle = CGFloat(child.seat) / CGFloat(max(1, parentCount)) * 2 * .pi
                    let childCount = CGFloat(max(1, menu.pages[child.page]?.items.count ?? 8))
                    let towards: CGFloat = wide ? 1.5 * .pi : 0
                    let landing = (towards / (2 * .pi) * childCount).rounded(.down) / childCount * 2 * .pi + .pi / childCount
                    let start = point(level, angle, radius)
                    let end = point(level + 1, landing, radius)
                    var link = Path()
                    link.move(to: start)
                    link.addCurve(to: end, control1: point(level, angle, radius + 90),
                                  control2: point(level + 1, landing, radius + 80))
                    context.stroke(link, with: .color(app.tint), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    context.fill(Path(ellipseIn: CGRect(x: end.x - 6, y: end.y - 6, width: 12, height: 12)),
                                 with: .color(app.tint))
                }
            }
            ForEach(Array(pages.enumerated()), id: \.offset) { level, id in
                if let original = menu.pages[id] {
                    let page = WheelStore.applied(to: original, pc: computer?.fingerprint)
                    hub(level: level, title: level == 0 ? app.title : page.title)
                        .position(center(level))
                    ForEach(Array(page.items.enumerated()), id: \.offset) { index, item in
                        let angle = CGFloat(index) / CGFloat(page.items.count) * 2 * .pi
                        let open = children.indices.contains(level) && children[level].seat == index
                        seat(item, open: open)
                            .position(point(level, angle, radius))
                            .onTapGesture { tapped(Seat(page: id, index: index, item: item), level: level, open: open) }
                            .onLongPressGesture { edited = Seat(page: id, index: index, item: item) }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
        }
        .id(revision)
        .frame(maxWidth: .infinity)
        .frame(height: wide ? size : total)
        .background(GeometryReader { proxy in
            Color.clear.onAppear { width = proxy.size.width }
                .onChange(of: proxy.size.width) { _, value in width = value }
        })
        .animation(.snappy, value: children)
    }

    private func tapped(_ seat: Seat, level: Int, open: Bool) {
        // Three circles at most, and never a section that is already on screen.
        if let target = seat.item.opens, !open, level < 2, !levels.prefix(level + 1).contains(target) {
            children = Array(children.prefix(level)) + [Child(seat: seat.index, page: target)]
        } else {
            edited = seat
        }
    }

    @ViewBuilder private func hub(level: Int, title: String) -> some View {
        let label = VStack(spacing: 3) {
            if level == 0 { ProgramIcon(app: app, pc: computer?.fingerprint) }
            Text(title).font(.headline).lineLimit(1).minimumScaleFactor(0.6)
            if level > 0 { Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(Theme.muted) }
        }
        .padding(8)
        .frame(width: 96, height: 96)
        .background(Color(white: 0.09), in: Circle())
        .overlay(Circle().strokeBorder(app.tint, lineWidth: 3))

        if level > 0 {
            Button { children = Array(children.prefix(level - 1)) } label: { label }
                .buttonStyle(.plain)
                .accessibilityLabel(localized("Fermer", "Close") + " " + title)
        } else {
            label
        }
    }

    private func seat(_ item: WheelItem, open: Bool) -> some View {
        VStack(spacing: 3) {
            Image(systemName: item.symbol).font(.title3.weight(.semibold))
            if !item.isFree {
                Text(item.label).font(.caption2.weight(.semibold)).lineLimit(2)
                    .multilineTextAlignment(.center).minimumScaleFactor(0.65)
            }
        }
        .padding(6)
        .frame(width: node, height: node)
        .foregroundStyle(item.isFree ? Color.white.opacity(0.5) : app.ink)
        .background { if item.isFree { FreePlate(tint: app.tint) } else { SeatPlate(tint: app.tint) } }
        .overlay(Circle().strokeBorder(open ? app.mark : Color.white.opacity(0.14), lineWidth: open ? 3 : 1))
        .overlay {
            if item.opens != nil { Circle().stroke(app.tint.opacity(0.7), lineWidth: 2).padding(-5) }
        }
        .overlay(alignment: .topTrailing) {
            if open {
                Image(systemName: "pencil").font(.caption2.weight(.bold)).foregroundStyle(.black)
                    .frame(width: 24, height: 24).background(.white, in: Circle()).offset(x: 4, y: -4)
            }
        }
        .contentShape(Circle())
        .shadow(color: .black.opacity(0.35), radius: 8, y: 3)
    }
}

/// Takes the Pencil and the fingers while the ring is up, and clicks under the Pencil.
/// iPadOS only plays a Pencil haptic for the view the Pencil is on, so this one view does both.
private struct RingSurface: UIViewRepresentable {
    let controller: InputController
    /// A seat was held still: its shortcut is to be edited.
    let edit: (Int) -> Void

    func makeUIView(context: Context) -> RingPad { RingPad(controller) }
    func updateUIView(_ uiView: RingPad, context: Context) { uiView.edit = edit }
}

private final class RingPad: UIView {
    private let controller: InputController
    var edit: ((Int) -> Void)?
    private var feedback: UIFeedbackGenerator?
    private var start: (point: CGPoint, time: TimeInterval)?

    init(_ controller: InputController) {
        self.controller = controller
        super.init(frame: .zero)
        backgroundColor = .clear
        addGestureRecognizer(UIHoverGestureRecognizer(target: self, action: #selector(hover)))
        controller.onTick = { [weak self] point in self?.click(at: point) }
        controller.onPress = { [weak self] point in
            // Two clicks. The ring may be closing: it stays on screen long enough for the second.
            self?.click(at: point)
            Task {
                try? await Task.sleep(for: .milliseconds(90))
                self?.click(at: point)
            }
        }
    }

    required init?(coder: NSCoder) { return nil }

    private func click(at point: CGPoint) {
        guard PencilHaptics.enabled else { return }
        if UIDevice.current.userInterfaceIdiom == .phone {
            UISelectionFeedbackGenerator().selectionChanged()
        } else if #available(iOS 17.5, *) {
            let generator = feedback as? UICanvasFeedbackGenerator ?? UICanvasFeedbackGenerator(view: self)
            feedback = generator
            generator.alignmentOccurred(at: point)
            generator.prepare()
        }
    }

    @objc private func hover(_ event: UIHoverGestureRecognizer) {
        if event.state == .began || event.state == .changed {
            controller.point(at: event.location(in: self))
        } else {
            controller.disarm()
        }
    }

    // Tap a seat, or slide from the centre towards it. Holding a tool edits its shortcut.
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard start == nil, let touch = touches.first else { return }
        let point = touch.location(in: self)
        start = (point, touch.timestamp)
        // Landing is the start of a press, which clicks on its own when the tip lifts.
        controller.point(at: point, silent: true)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { controller.point(at: touch.location(in: self)) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let start, let touch = touches.first else { return }
        self.start = nil
        let point = touch.location(in: self)
        let held = touch.timestamp - start.time > 0.6
        let still = hypot(point.x - start.point.x, point.y - start.point.y) < 10
        let under = controller.target(at: point)
        if case .seat(let index) = under, (held && still) || controller.isFree(index) {
            controller.disarm()
            edit?(index)
        } else {
            controller.lift(at: point)
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        start = nil
        controller.disarm()
    }
}
