import XCTest
@testable import VisionPro

final class WheelTests: XCTestCase {
    func testTheForcedApplicationWinsOverTheDetectedOne() {
        XCTAssertEqual(CreativeApp.current(choice: "auto", detected: .zbrush), .zbrush)
        XCTAssertEqual(CreativeApp.current(choice: "maya", detected: .zbrush), .maya)
        XCTAssertEqual(CreativeApp.current(choice: "auto", detected: nil), .other)
    }

    private let apps: [CreativeApp] = [.blender, .houdini, .maya, .zbrush, .photoshop]

    func testThereIsNoRingOutsideTheSupportedApplications() {
        XCTAssertNil(WheelCatalog.menu(app: .other, context: nil, brushes: []))
    }

    func testEverySectionExistsAndRootsHaveEightSeats() throws {
        for app in apps {
            for context in [nil, AppContext(mode: "EDIT_MESH")] {
                let menu = try XCTUnwrap(WheelCatalog.menu(app: app, context: context, brushes: []))
                XCTAssertEqual(menu.pages[menu.start[0]]?.items.count, 8)
                for page in menu.pages.values {
                    XCTAssertLessThanOrEqual(page.items.count, 8, page.id)
                    for item in page.items where item.opens != nil {
                        XCTAssertNotNil(menu.pages[item.opens ?? ""], item.label)
                    }
                }
            }
        }
    }

    func testTransformAndDeleteKeepTheirSeats() throws {
        for (app, id) in [(CreativeApp.blender, "blender.edit"), (.maya, "maya.components"), (.zbrush, "zbrush.root")] {
            let menu = try XCTUnwrap(WheelCatalog.menu(app: app, context: nil, brushes: []))
            let root = try XCTUnwrap(menu.pages[menu.start[0]])
            let section = try XCTUnwrap(menu.pages[id])
            for seat in [2, 4, 6] { XCTAssertEqual(root.items[seat], section.items[seat], id) }
        }
    }

    func testBlenderRingFollowsTheModeAndGoesBack() throws {
        let menu = try XCTUnwrap(WheelCatalog.menu(app: .blender, context: AppContext(mode: "EDIT_MESH"), brushes: []))
        XCTAssertEqual(menu.start, ["blender.object", "blender.edit"])
        var wheel = WheelState(center: .zero, path: menu.start)
        XCTAssertEqual(wheel.back(in: menu), .command("mode", "OBJECT"))
        XCTAssertEqual(wheel.path, ["blender.object"])
        XCTAssertNil(wheel.back(in: menu))
        let sculpt = try XCTUnwrap(WheelCatalog.menu(app: .blender, context: AppContext(mode: "SCULPT"), brushes: ["Grab"]))
        XCTAssertEqual(sculpt.pages["blender.sculpt"]?.items, [WheelItem.brush("Grab")])
    }

    func testAModeReportDoesNotCloseASubSection() throws {
        let edit = try XCTUnwrap(WheelCatalog.menu(app: .blender, context: AppContext(mode: "EDIT_MESH"), brushes: []))
        var wheel = WheelState(center: .zero, path: ["blender.object", "blender.edit", "blender.model"])
        wheel.align(with: edit)
        XCTAssertEqual(wheel.path.last, "blender.model")
        let object = try XCTUnwrap(WheelCatalog.menu(app: .blender, context: AppContext(mode: "OBJECT"), brushes: []))
        wheel.align(with: object)
        XCTAssertEqual(wheel.path, ["blender.object"])
    }

    func testBrushesKeepTheirSeats() {
        XCTAssertEqual(BrushSlots.merge(["A", "B"], recent: ["C", "A"], count: 3), ["A", "B", "C"])
        // "B" has not been used for the longest time: the newcomer takes its seat.
        XCTAssertEqual(BrushSlots.merge(["A", "B", "C"], recent: ["D", "C", "A"], count: 3), ["A", "D", "C"])
    }

    func testTheDirectionChoosesTheSeat() {
        let center = CGPoint(x: 500, y: 400)
        for index in 0..<8 {
            let offset = WheelGeometry.offset(index, of: 8)
            let near = CGPoint(x: center.x + offset.width * 0.6, y: center.y + offset.height * 0.6)
            XCTAssertEqual(WheelGeometry.target(at: near, center: center, count: 8), .seat(index))
        }
        XCTAssertEqual(WheelGeometry.target(at: center, center: center, count: 8), .hub)
        XCTAssertEqual(WheelGeometry.target(at: .zero, center: center, count: 8), .outside)
        XCTAssertEqual(WheelGeometry.clamp(.zero, in: CGSize(width: 1000, height: 800)),
                       CGPoint(x: WheelGeometry.extent, y: WheelGeometry.extent))
    }

    func testHoldingAsksForTheIconItself() {
        let center = CGPoint(x: 400, y: 400)
        let onIcon = CGPoint(x: 400, y: 400 - WheelGeometry.radius)
        let onTheWay = CGPoint(x: 400, y: 400 - WheelGeometry.hub - 10)
        XCTAssertEqual(WheelGeometry.resting(at: onIcon, center: center, count: 8), .seat(0))
        XCTAssertEqual(WheelGeometry.target(at: onTheWay, center: center, count: 8), .seat(0))
        XCTAssertEqual(WheelGeometry.resting(at: onTheWay, center: center, count: 8), .outside)
        XCTAssertEqual(WheelGeometry.resting(at: center, center: center, count: 8), .hub)
    }

    func testTheOpeningDelayFollowsTheSettings() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WheelOpeningTests"))
        defaults.removePersistentDomain(forName: "WheelOpeningTests")
        XCTAssertEqual(WheelOpening.delay(defaults), 2)
        defaults.set(0.5, forKey: WheelOpening.delayKey)
        XCTAssertEqual(WheelOpening.delay(defaults), 0.5)
        defaults.set(WheelOpening.tap.rawValue, forKey: WheelOpening.key)
        XCTAssertNil(WheelOpening.delay(defaults))
        defaults.removePersistentDomain(forName: "WheelOpeningTests")
    }

    func testCustomShortcutsSurviveEncoding() throws {
        let item = WheelItem.typed("Standard", "paintbrush.pointed", "BST")
        XCTAssertEqual(item.action, .keys([[66], [83], [84]]))
        let data = try JSONEncoder().encode(["zbrush.brushes.0": item])
        XCTAssertEqual(try JSONDecoder().decode([String: WheelItem].self, from: data)["zbrush.brushes.0"], item)
    }

    func testRedoMatchesTheApplication() {
        XCTAssertEqual(CreativeApp.blender.redoKeys, [17, 16, 90])
        XCTAssertEqual(CreativeApp.maya.redoKeys, [17, 89])
    }

    func testTheWindowsEditorListsTheSameSeats() throws {
        struct Seat: Decodable { let label: String; let keys: [UInt16]?; let section: Bool? }
        struct Page: Decodable { let id: String; let seats: [Seat] }
        UserDefaults.standard.removeObject(forKey: "language")
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "ring-catalog", withExtension: "json"))
        let catalogue = try JSONDecoder().decode([String: [Page]].self, from: Data(contentsOf: url))
        for (name, pages) in catalogue {
            let app = try XCTUnwrap(CreativeApp(rawValue: name))
            let context = app == .blender ? AppContext(mode: "OBJECT") : nil
            let menu = try XCTUnwrap(WheelCatalog.menu(app: app, context: context, brushes: []))
            for page in pages {
                let items = try XCTUnwrap(menu.pages[page.id], page.id).items
                XCTAssertEqual(items.map(\.label), page.seats.map(\.label), page.id)
                XCTAssertEqual(items.map { $0.opens != nil }, page.seats.map { $0.section ?? false }, page.id)
                for (item, seat) in zip(items, page.seats) {
                    if let keys = seat.keys { XCTAssertEqual(item.action, .keys([keys]), seat.label) }
                }
            }
        }
    }

    func testInvalidRingDataIsRejected() {
        for keys in [[], [0], [17, 16, 18, 87, 90]] {
            let item: [String: Any] = ["label": "Test", "keys": keys]
            XCTAssertNil(RingDocument(message: ["updated": 1, "items": ["maya.object.2": item]]))
        }
    }

    func testTheNewestRingWinsBetweenThePCAndTheIPad() throws {
        UserDefaults.standard.removeObject(forKey: "ringDocument")
        let remote = try XCTUnwrap(RingDocument(message: [
            "t": "ring.config", "updated": 5,
            "items": ["maya.object.2": ["label": "Go", "keys": [17, 87]]]]))
        XCTAssertNil(WheelStore.merge(remote))
        XCTAssertEqual(WheelStore.document(), remote)
        XCTAssertEqual(WheelStore.merge(RingDocument()), remote)
        let menu = try XCTUnwrap(WheelCatalog.menu(app: .maya, context: nil, brushes: []))
        let page = WheelStore.applied(to: try XCTUnwrap(menu.pages["maya.object"]))
        XCTAssertEqual(page.items[2].label, "Go")
        XCTAssertEqual(page.items[2].action, .keys([[17, 87]]))
        UserDefaults.standard.removeObject(forKey: "ringDocument")
    }

    func testAnySeatCanBecomeAnotherToolOrSubMenu() throws {
        UserDefaults.standard.removeObject(forKey: "ringDocument")
        let pc = "test-ring-pc"
        defer { UserDefaults.standard.removeObject(forKey: "ringDocument." + pc) }
        let menu = try XCTUnwrap(WheelCatalog.reference(app: .blender, linked: true))
        let root = try XCTUnwrap(menu.pages["blender.object"])
        let view = try XCTUnwrap(WheelCatalog.menus(in: menu).first { $0.id == "menu:blender.view" })
        WheelStore.set(view.change, page: root.id, seat: 0, pc: pc)
        let extrude = try XCTUnwrap(WheelCatalog.tools(in: menu).first { $0.item.label == "Extrude" })
        WheelStore.set(extrude.change, page: root.id, seat: 3, pc: pc)
        let page = WheelStore.applied(to: root, pc: pc)
        XCTAssertEqual(page.items[0].opens, "blender.view")
        XCTAssertNil(page.items[3].opens)
        XCTAssertEqual(page.items[3].action, .keys([[69]]))
        // What is sent to the PC is read back unchanged.
        XCTAssertEqual(RingDocument(message: WheelStore.document(pc).message), WheelStore.document(pc))
        WheelStore.set(nil, page: root.id, seat: 0, pc: pc)
        XCTAssertEqual(WheelStore.applied(to: root, pc: pc).items[0], root.items[0])
    }

    func testAnEmptyShortcutNeedsAReference() {
        let item: [String: Any] = ["label": "Test", "keys": [Int](), "use": "../x"]
        XCTAssertNil(RingDocument(message: ["updated": 1, "items": ["maya.object.2": item]]))
    }

    // MARK: Programs added on the PC

    /// Works on a PC of its own, then puts the settings back.
    private func withPC(_ body: () throws -> Void) rethrows {
        let defaults = UserDefaults.standard
        let selected = defaults.string(forKey: "selectedRing")
        let keys = ["ringDocument", "ringProfiles", "ringIcons"].map { $0 + ".profiles-test" }
        keys.forEach(defaults.removeObject)
        defaults.set(keys[0], forKey: "selectedRing")
        defer {
            keys.forEach(defaults.removeObject)
            defaults.set(selected, forKey: "selectedRing")
        }
        try body()
    }

    private let figma: [String: Any] = ["id": "x0a1b2c3d", "name": "Figma", "tint": "#a259ff"]

    func testAProgramOfThePCHasItsRing() throws {
        try withPC {
            XCTAssertNil(CreativeApp(rawValue: "x0a1b2c3d"))
            RingProfiles.receive(["t": "ring.profiles", "profiles": [figma]])
            let app = try XCTUnwrap(CreativeApp(rawValue: "x0a1b2c3d"))
            XCTAssertEqual(app.title, "Figma")
            XCTAssertEqual(CreativeApp.current(choice: "auto", detected: app), app)
            let items: [String: [String: Any]] = [
                "x0a1b2c3d.main.0": ["label": "Copier", "keys": [17, 67]],
                "x0a1b2c3d.main.2": ["label": "Vue", "keys": [Int](), "use": "folder"],
                "x0a1b2c3d.f2.1": ["label": "Zoom", "keys": [90]]
            ]
            let received = try XCTUnwrap(RingDocument(message: ["t": "ring.config", "updated": 5, "items": items]))
            XCTAssertNil(WheelStore.merge(received))

            let menu = try XCTUnwrap(WheelCatalog.menu(app: app, context: nil, brushes: []))
            XCTAssertEqual(menu.start, ["x0a1b2c3d.main"])
            let root = WheelStore.applied(to: try XCTUnwrap(menu.pages[menu.start[0]]))
            XCTAssertEqual(root.items.count, 8)
            XCTAssertEqual(root.items[0], .key("Copier", "doc.on.doc", [17, 67]))
            XCTAssertTrue(root.items[1].isFree)
            XCTAssertEqual(root.items[2].opens, "x0a1b2c3d.f2")
            let folder = WheelStore.applied(to: try XCTUnwrap(menu.pages["x0a1b2c3d.f2"]))
            XCTAssertEqual(folder.title, "Vue")
            XCTAssertEqual(folder.items[1].action, .keys([[90]]))

            // Resetting concerns the applications that have an original ring.
            WheelStore.set(Shortcut(label: "Go", keys: [17, 87]), page: "maya.object", seat: 2)
            WheelStore.reset()
            XCTAssertEqual(WheelStore.document().items.count, 3)
            // A folder goes with what it holds.
            WheelStore.set(nil, page: "x0a1b2c3d.main", seat: 2)
            XCTAssertEqual(Array(WheelStore.document().items.keys), ["x0a1b2c3d.main.0"])

            // Removed on the PC: no ring any more.
            RingProfiles.receive(["t": "ring.profiles", "profiles": [[String: Any]]()])
            XCTAssertNil(CreativeApp(rawValue: "x0a1b2c3d"))
        }
    }

    func testOnlySoundProgramsAreTaken() {
        withPC {
            var bad: [[String: Any]] = []
            for (field, value) in [("id", "blender"), ("id", "x0a1b2c3"), ("name", ""), ("name", "a\nb"), ("tint", "red")] {
                var entry = figma
                entry[field] = value
                bad.append(entry)
            }
            RingProfiles.receive(["profiles": bad + [figma]])
            XCTAssertEqual(RingProfiles.list().map(\.name), ["Figma"])
        }
    }

    func testTheIconOfAProgramIsKept() throws {
        try withPC {
            RingProfiles.receive(["profiles": [figma]])
            let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
                UIColor.red.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            }
            let png = try XCTUnwrap(image.pngData()).base64EncodedString()
            RingProfiles.receiveIcon(["id": "x0a1b2c3d", "png": "not a picture"])
            XCTAssertNil(RingProfiles.icon("x0a1b2c3d"))
            RingProfiles.receiveIcon(["id": "xffffffff", "png": png])
            XCTAssertNil(RingProfiles.icon("xffffffff"))
            RingProfiles.receiveIcon(["id": "x0a1b2c3d", "png": png])
            XCTAssertNotNil(RingProfiles.icon("x0a1b2c3d"))
        }
    }

    func testBadgesNameEveryKey() {
        XCTAssertEqual(WheelCatalog.badge(.keys([[17, 16, 90]])), "Ctrl + Shift + Z")
        XCTAssertEqual(WheelCatalog.badge(.keys([[122], [97], [46]])), "F11 Num 1 Del")
        for key in WheelCatalog.keys { XCTAssertTrue(Shortcut(label: key.name, keys: [key.code]).valid, key.name) }
    }
}
