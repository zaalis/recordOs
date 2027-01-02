import ImageIO
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    /// `.recordring`: a ring to give to someone else, the same file as on Windows.
    static let recordRing = UTType(exportedAs: "com.zaalis.recordos.ring")
}

enum RingFileError: LocalizedError, Equatable {
    case foreign, newer, damaged, empty, full

    var errorDescription: String? {
        switch self {
        case .foreign: return localized("Ce fichier n’est pas une roue Record OS.", "This file is not a Record OS ring.")
        case .newer: return localized("Cette roue vient d’une version plus récente de Record OS.",
                                      "This ring comes from a newer version of Record OS.")
        case .damaged: return localized("Fichier abîmé.", "Damaged file.")
        case .empty: return localized("Aucune roue dans ce dossier.", "No ring in this folder.")
        case .full: return localized("Quarante roues au plus.", "Forty rings at most.")
        }
    }
}

extension Shortcut {
    /// Keys that act on Windows itself, close programs or erase for good. The user may still choose
    /// them by hand, but a file made by someone else never brings them in. Same rule as
    /// `ring::harmful` on the PC, checked against the same cases.
    static func harmful(_ keys: [UInt16]) -> Bool {
        let shift = !Set<UInt16>([16, 160, 161]).isDisjoint(with: keys)
        let ctrl = !Set<UInt16>([17, 162, 163]).isDisjoint(with: keys)
        let alt = !Set<UInt16>([18, 164, 165]).isDisjoint(with: keys)
        // The Windows key opens and runs everything.
        if keys.contains(91) || keys.contains(92) { return true }
        let others = keys.filter { !(16...18).contains($0) && !(160...165).contains($0) }
        guard let main = others.first else { return false }
        // Two plain keys could erase and confirm at once.
        if others.count > 1 { return true }
        switch main {
        // Delete, for good or through the security screen.
        case 46: return shift || alt
        // F4, Tab, Space: close the program, leave it, open its window menu.
        case 115, 9, 32: return alt
        // Escape: Start menu, Task Manager.
        case 27: return ctrl || alt
        // Sleep, home page, mail, media and program launchers.
        case 95, 172, 180...183: return true
        default: return false
        }
    }
}

/// A shared ring, read and written exactly as the PC does.
struct RingPackage: Codable, Equatable {
    static let format = "record-os-ring"
    static let maxBytes = 256 * 1024
    private static let programs: Set<String> = [
        "blender.exe", "blender-launcher.exe", "maya.exe", "mayabatch.exe", "zbrush.exe", "zbrushcore.exe",
        "houdini.exe", "houdinifx.exe", "houdiniapprentice.exe", "photoshop.exe"
    ]

    var format = RingPackage.format
    var version = 1
    /// `figma.exe`, the name of a built-in application, or nothing for a ring of no program.
    var app: String
    var name: String
    var tint: String?
    /// PNG, base64.
    var icon: String?
    /// Seats without their owner: `main.0`, `f3.1`, or `object.2` for a built-in application.
    var items: [String: Shortcut]

    var builtIn: CreativeApp? { CreativeApp.builtIn.first { $0.rawValue == app } }

    init(app: String, name: String, tint: String? = nil, icon: String? = nil, items: [String: Shortcut]) {
        self.app = app
        self.name = name
        self.tint = tint
        self.icon = icon
        self.items = items
    }

    /// The ring of a program, or the changes made to a built-in application.
    init?(exporting app: CreativeApp, pc: String?) {
        let prefix = app.rawValue + "."
        var items: [String: Shortcut] = [:]
        for (id, item) in WheelStore.document(pc).items where id.hasPrefix(prefix) {
            items[String(id.dropFirst(prefix.count))] = item
        }
        self.init(app: app.rawValue, name: app.title, items: items)
        if case .custom(let profile) = app {
            // A list written by an older PC does not say which program it is.
            guard let exe = profile.exe else { return nil }
            self.app = exe
            tint = profile.tint
            icon = RingProfiles.iconData(profile.id, pc: pc)?.base64EncodedString()
        } else if items.isEmpty {
            return nil
        }
        guard sound else { return nil }
    }

    /// Read from a file that someone else wrote: nothing is taken on trust.
    static func parse(_ data: Data) throws -> RingPackage {
        struct Header: Decodable {
            let format: String
            let version: Int
        }
        guard data.count <= maxBytes, let header = try? JSONDecoder().decode(Header.self, from: data),
              header.format == format else { throw RingFileError.foreign }
        guard header.version == 1 else { throw RingFileError.newer }
        guard let package = try? JSONDecoder().decode(RingPackage.self, from: data), package.sound else {
            throw RingFileError.damaged
        }
        return package
    }

    var sound: Bool {
        guard RingProfile.goodName(name), items.count <= RingDocument.maxItems,
              items.values.allSatisfy({ $0.valid }) else { return false }
        if builtIn != nil {
            return items.keys.allSatisfy { id in
                (1...40).contains(id.utf8.count) && id.contains(".")
                    && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || ".-_".contains($0)) }
            }
        }
        guard app.isEmpty || Self.goodProgram(app), let tint, RingProfile.goodTint(tint) else { return false }
        if let icon, !Self.goodIcon(icon) { return false }
        return items.allSatisfy { Self.ownSeat($0.key, $0.value) }
    }

    private static func goodProgram(_ exe: String) -> Bool {
        let refused = CharacterSet.controlCharacters.union(CharacterSet(charactersIn: "\\/:*?\"<>|"))
        return (5...80).contains(exe.utf8.count) && exe.hasSuffix(".exe") && exe == exe.lowercased()
            && !programs.contains(exe) && exe.rangeOfCharacter(from: refused) == nil
    }

    /// A small PNG: its size is read before anything is decoded.
    static func goodIcon(_ text: String) -> Bool {
        guard text.utf8.count <= 32 * 1024, let data = Data(base64Encoded: text),
              data.starts(with: [0x89, 0x50, 0x4e, 0x47]),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int,
              let height = info[kCGImagePropertyPixelHeight] as? Int else { return false }
        return (1...256).contains(width) && (1...256).contains(height)
    }

    /// `main.<seat>`, or `f<seat>.<seat>`; folders do not nest.
    private static func ownSeat(_ id: String, _ item: Shortcut) -> Bool {
        let parts = id.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        let digits = (0..<8).map { String($0) }
        guard parts.count == 2, digits.contains(parts[1]) else { return false }
        if parts[0] == "main" { return item.use == nil || item.use == RingProfile.folder }
        return item.use == nil && parts[0].hasPrefix("f") && digits.contains(String(parts[0].dropFirst()))
    }

    /// Takes out what could harm the PC and returns it, to be shown to the user.
    mutating func makeSafe() -> [Shortcut] {
        let blocked = items.filter { Shortcut.harmful($0.value.keys) }
        items = items.filter { blocked[$0.key] == nil }
        return blocked.sorted { $0.key < $1.key }.map { $0.value }
    }

    var fileName: String {
        String(name.map { "\\/:*?\"<>|".contains($0) ? "-" : $0 }) + ".recordring"
    }
}

/// What the share sheet hands over; the file is only written when it is asked for.
struct RingFile: Transferable {
    let package: RingPackage

    func write() throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(package.fileName)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(package).write(to: url)
        return url
    }

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .recordRing) { SentTransferredFile(try $0.write()) }
    }
}

/// A ring found in a file, without its harmful shortcuts.
struct RingOffer: Identifiable, Hashable {
    let id = UUID()
    let package: RingPackage
    let blocked: [Shortcut]

    init(_ package: RingPackage) {
        var safe = package
        blocked = safe.makeSafe()
        self.package = safe
    }

    static func == (a: RingOffer, b: RingOffer) -> Bool { a.id == b.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// Reads the files, and looks for rings inside the folders.
    static func read(_ urls: [URL]) async throws -> [RingOffer] {
        try await Task.detached(priority: .userInitiated) { try Self.scan(urls) }.value
    }

    private static func scan(_ urls: [URL]) throws -> [RingOffer] {
        var offers: [RingOffer] = []
        var failure: Error?
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            for file in files(in: url) {
                do {
                    offers.append(RingOffer(try RingPackage.parse(try contents(of: file))))
                } catch {
                    failure = failure ?? error
                }
            }
        }
        if offers.isEmpty { throw failure ?? RingFileError.empty }
        return offers.sorted { $0.package.name.localizedStandardCompare($1.package.name) == .orderedAscending }
    }

    private static func files(in url: URL) -> [URL] {
        guard (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else { return [url] }
        let walk = FileManager.default.enumerator(at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        var found: [URL] = []
        var seen = 0
        while seen < 5000, found.count < 100, let item = walk?.nextObject() as? URL {
            seen += 1
            if item.pathExtension.lowercased() == "recordring" { found.append(item) }
        }
        return found
    }

    /// Coordinated, so that a file still in iCloud is fetched first.
    private static func contents(of url: URL) throws -> Data {
        var result: Result<Data, Error> = .failure(RingFileError.damaged)
        var problem: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &problem) { place in
            result = Result {
                let handle = try FileHandle(forReadingFrom: place)
                defer { try? handle.close() }
                // One byte too many is enough to refuse it.
                return try handle.read(upToCount: RingPackage.maxBytes + 1) ?? Data()
            }
        }
        if let problem { throw problem }
        return try result.get()
    }
}

/// Rings waiting for the user's decision.
struct RingImport: Identifiable {
    let id = UUID()
    let offers: [RingOffer]
    let pc: String?
    /// The ring on screen: if it is still blank, the imported one takes its place.
    var from: String?
}

/// Shows what is in the files before anything is installed.
struct RingImportSheet: View {
    let request: RingImport
    let installed: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var path: [RingOffer] = []
    @State private var done: Set<UUID> = []
    @State private var error: String?

    var body: some View {
        NavigationStack(path: $path) {
            start
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(localized("Fermer", "Close")) { dismiss() }
                    }
                }
                .navigationDestination(for: RingOffer.self) { detail($0) }
        }
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var start: some View {
        if request.offers.count == 1 {
            detail(request.offers[0])
        } else {
            List(request.offers) { offer in
                NavigationLink(value: offer) {
                    HStack(spacing: 14) {
                        RingIcon(package: offer.package, size: 34)
                        Text(offer.package.name)
                        Spacer()
                        if done.contains(offer.id) { Image(systemName: "checkmark").foregroundStyle(Theme.ok) }
                    }
                }
            }
            .navigationTitle(localized("Roues trouvées", "Rings found"))
        }
    }

    private func detail(_ offer: RingOffer) -> some View {
        let package = offer.package
        let replaced = RingProfiles.replaced(by: package, pc: request.pc)
        let seats = package.items.sorted { $0.key < $1.key }
        return List {
            Section {
                VStack(spacing: 8) {
                    RingIcon(package: package, size: 64)
                    Text(package.name).font(.title2.bold()).foregroundStyle(.white)
                    if let error {
                        Text(error).foregroundStyle(.red)
                    } else if let replaced {
                        Text(localized("Remplace la roue", "Replaces the ring") + " « \(replaced) »")
                    } else if package.builtIn == nil, !package.app.isEmpty {
                        Text(package.app)
                    }
                }
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
            }
            if !offer.blocked.isEmpty {
                Section(localized("Raccourcis dangereux retirés", "Harmful shortcuts removed")) {
                    ForEach(offer.blocked.indices, id: \.self) { index in
                        row(offer.blocked[index], "xmark.shield.fill", .red)
                    }
                }
            }
            Section(localized("Raccourcis", "Shortcuts")) {
                ForEach(seats.indices, id: \.self) { index in
                    let item = seats[index].value
                    row(item, item.use == nil ? WheelCatalog.symbol(item.keys) : "folder", .white)
                }
            }
        }
        .navigationTitle(localized("Importer une roue", "Import a ring"))
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(replaced == nil ? localized("Importer", "Import") : localized("Remplacer", "Replace")) {
                    install(offer)
                }
                .disabled(done.contains(offer.id))
            }
        }
    }

    private func row(_ item: Shortcut, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 28)
            Text(item.label)
            Spacer()
            if !item.keys.isEmpty, let badge = WheelCatalog.badge(.keys([item.keys])) {
                Text(badge).font(.caption.monospaced()).foregroundStyle(Theme.muted)
            }
        }
    }

    private func install(_ offer: RingOffer) {
        do {
            let owner = try RingProfiles.install(offer.package, pc: request.pc, from: request.from)
            done.insert(offer.id)
            installed(owner)
            if request.offers.count == 1 { dismiss() } else { path = [] }
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// The picture in the file, or a plain ring of its colour.
private struct RingIcon: View {
    let package: RingPackage
    let size: CGFloat

    var body: some View {
        if let data = package.icon.flatMap({ Data(base64Encoded: $0) }), let image = UIImage(data: data) {
            Image(uiImage: image).resizable().scaledToFit().frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        } else {
            Image(systemName: "circle.grid.cross").font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(ink).frame(width: size, height: size)
                .background(color, in: RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        }
    }

    private var color: Color { package.builtIn?.tint ?? RingProfile.color(package.tint ?? "") }
    private var ink: Color { package.builtIn == nil && RingProfile.pale(package.tint ?? "") ? .black : .white }
}
