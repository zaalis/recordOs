import SwiftUI
import WebRTC

private enum Page: Int, CaseIterable {
    case home, pair, settings
    var title: String {
        switch self {
        case .home: return localized("Accueil", "Home")
        case .pair: return localized("Jumelage", "Pairing")
        case .settings: return localized("Réglages", "Settings")
        }
    }
    var symbol: String { ["display", "plus.circle", "slider.horizontal.3"][rawValue] }
}

/// The screens reached from Settings and from the home tiles.
private enum SettingRoute: Hashable {
    case connection, ring, pencil, session, latency, privacy, terms, notices, about

    static let preferences: [SettingRoute] = [.connection, .ring, .pencil, .session, .latency]
    static let legal: [SettingRoute] = [.privacy, .terms, .notices]

    var title: String {
        switch self {
        case .connection: return localized("Connexion", "Connection")
        case .ring: return localized("Roue des outils", "Tool wheel")
        case .pencil: return "Apple Pencil"
        case .session: return localized("Session et affichage", "Session and display")
        case .latency: return localized("Latence", "Latency")
        case .privacy: return LegalDocument.privacy.title
        case .terms: return LegalDocument.terms.title
        case .notices: return LegalDocument.notices.title
        case .about: return localized("À propos", "About")
        }
    }
    var symbol: String {
        switch self {
        case .connection: return "cable.connector"
        case .ring: return "circle.grid.cross"
        case .pencil: return "applepencil"
        case .session: return "display"
        case .latency: return "stopwatch"
        case .privacy: return LegalDocument.privacy.symbol
        case .terms: return LegalDocument.terms.symbol
        case .notices: return LegalDocument.notices.symbol
        case .about: return "info"
        }
    }
    var color: Color {
        switch self {
        case .connection: return Color(hex: 0x30b14f)
        case .ring: return Color(hex: 0xbf5af2)
        case .pencil: return Color(hex: 0xff9f0a)
        case .session: return Theme.blue
        case .latency: return Color(hex: 0xff375f)
        case .privacy, .terms, .notices, .about: return Color(hex: 0x7c7c82)
        }
    }
}

struct Workspace: View {
    @EnvironmentObject private var model: ClientModel
    @AppStorage("language") private var language = "fr"
    @State private var page = Page.home
    @State private var path: [SettingRoute] = []
    /// The remote screen can be left for the home screen while the session stays open.
    @State private var showingScreen = true
    @Namespace private var lens

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Backdrop()
                switch page {
                case .home:
                    HomeView(addComputer: { page = .pair },
                             resume: { showingScreen = true },
                             open: { path = [$0] })
                case .pair: PairView()
                case .settings: SettingsView { path = [$0] }
                }
            }
            .clearingTabs()
            .id(language)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: SettingRoute.self) { route in
                SubPage(route: route).clearingTabs()
            }
        }
        .safeAreaInset(edge: .bottom) { tabs }
        .background(Color.black)
        .environment(\.locale, Locale(identifier: language))
        .tint(Theme.blue)
        .onReceive(NotificationCenter.default.publisher(for: WheelStore.changed)) { _ in model.sendRing() }
        .onReceive(NotificationCenter.default.publisher(for: RingProfiles.changed)) { _ in model.sendRings() }
        .onOpenURL { url in
            guard url.isFileURL else { return }
            // Over the remote screen there is no room for the question.
            showingScreen = false
            page = .settings
            path = [.ring]
            model.openRings([url], pc: (model.active ?? model.computers.first)?.fingerprint)
        }
        .sheet(item: $model.ringImport) { request in
            RingImportSheet(request: request) { model.ringShown = $0 }
        }
        .alert(model.ringError ?? "", isPresented: Binding(get: { model.ringError != nil },
                                                           set: { if !$0 { model.ringError = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .onReceive(NotificationCenter.default.publisher(for: Look.changed)) { _ in model.sendLook() }
        .onChange(of: model.pending) { _, value in if value != nil { path = []; page = .pair } }
        .onChange(of: model.inSession) { _, value in
            if value {
                showingScreen = true
                path = []
                page = .home
            }
        }
        .fullScreenCover(isPresented: Binding(get: { model.inSession && showingScreen }, set: { _ in })) {
            SessionScreen { showingScreen = false }.environmentObject(model)
        }
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(Page.allCases, id: \.self) { item in
                Button {
                    path = []
                    withAnimation(.snappy) { page = item }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: item.symbol).font(.title3.weight(.medium)).frame(height: 24)
                        Text(item.title).font(.caption2.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(page == item ? Color(hex: 0x4aa3ff) : .white)
                    .background {
                        if page == item {
                            Capsule().fill(.white.opacity(0.11)).matchedGeometryEffect(id: "lens", in: lens)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(page == item ? .isSelected : [])
            }
        }
        .padding(4).glass(Capsule()).frame(maxWidth: 360).padding(.horizontal).padding(.bottom, 8)
    }
}

private extension View {
    /// The tab bar floats over the pages, and iPadOS does not always pass its height on to the pages
    /// of a navigation stack: each one keeps that room at its foot, so the last row stays reachable.
    func clearingTabs() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 72).allowsHitTesting(false) }
    }
}

private struct PageTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.largeTitle.bold())
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct SubPage: View {
    let route: SettingRoute

    var body: some View {
        ZStack {
            Backdrop()
            ScrollView {
                VStack(spacing: 24) { content }
                    .frame(maxWidth: route == .ring ? 1100 : 700)
                    .frame(maxWidth: .infinity)
                    .padding(24)
            }
        }
        .navigationTitle(route.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(.hidden, for: .navigationBar)
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .connection: ConnectionSettings()
        case .ring:
            RingOpeningSettings()
            RingSettings()
        case .pencil: PencilSettings()
        case .session: SessionSettings()
        case .latency: LatencyView()
        case .privacy: LegalText(document: .privacy)
        case .terms: LegalText(document: .terms)
        case .notices: LegalText(document: .notices)
        case .about: AboutView()
        }
    }
}

private struct HomeView: View {
    @EnvironmentObject private var model: ClientModel
    @EnvironmentObject private var cable: CableBridge
    let addComputer: () -> Void
    let resume: () -> Void
    let open: (SettingRoute) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                hero
                if let error = model.error { notice(error) }
                Group_ {
                    ForEach(model.computers) { computer($0) }
                    Button(action: addComputer) {
                        SettingRow(title: localized("Ajouter un PC", "Add a PC"), symbol: "plus", color: Color(hex: 0x30b14f), last: true) { Chevron() }
                    }
                    .buttonStyle(RowButton())
                }
                Group_ {
                    ForEach([SettingRoute.ring, .latency], id: \.self) { route in
                        Button { open(route) } label: {
                            SettingRow(title: route.title, symbol: route.symbol, color: route.color, last: route == .latency) { Chevron() }
                        }
                        .buttonStyle(RowButton())
                    }
                }
            }
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }

    /// What the cable or the session is doing, and the actions that go with it.
    private var hero: some View {
        let connected = model.inSession
        let peer = cable.peer
        let paired = peer.map { pc in model.computers.contains { $0.id == pc.id } } ?? false
        let state: String
        if connected { state = localized("Connecté", "Connected") }
        else if model.busy { state = localized("Connexion…", "Connecting…") }
        else if peer == nil { state = localized("En attente du PC", "Waiting for the PC") }
        else { state = paired ? localized("Prêt", "Ready") : localized("À jumeler", "Not paired yet") }

        return VStack(spacing: 0) {
            Duo(connected: connected)
            Text("Record OS").font(.system(size: 40, weight: .bold)).padding(.top, 26)
                .accessibilityAddTraits(.isHeader)
            Text(state).font(.title3).foregroundStyle(connected ? Theme.ok : Theme.muted)
                .contentTransition(.opacity).padding(.top, 2)
            HStack(spacing: 12) {
                if connected {
                    Button(localized("Écran", "Screen"), action: resume).buttonStyle(PrimaryButton())
                    Button(localized("Déconnecter", "Disconnect")) { model.disconnect() }.buttonStyle(PrimaryButton(quiet: true))
                } else if model.busy {
                    Button(localized("Annuler", "Cancel")) { model.disconnect() }.buttonStyle(PrimaryButton(quiet: true))
                } else if let peer {
                    Button(paired ? localized("Se connecter", "Connect") : localized("Jumeler", "Pair")) {
                        if paired { model.connect(peer) } else { addComputer() }
                    }
                    .buttonStyle(PrimaryButton())
                }
            }
            .padding(.top, 18)
        }
        .padding(.vertical, 16)
        .animation(.smooth, value: state)
    }

    private func notice(_ text: String) -> some View {
        Group_ {
            SettingRow(title: text, symbol: "exclamationmark.triangle.fill", color: Color(hex: 0xff9f0a), last: true) {
                Button { model.error = nil } label: { Image(systemName: "xmark").foregroundStyle(Theme.muted).frame(width: 44, height: 44) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(localized("Fermer", "Dismiss"))
            }
        }
    }

    private func computer(_ pc: PC) -> some View {
        let connected = model.inSession && model.active?.id == pc.id
        let state = connected ? model.live ?? localized("Connecté", "Connected")
            : cable.peer?.id == pc.id ? localized("Câble USB", "USB cable") : localized("Wi‑Fi local", "Local Wi‑Fi")
        return Button { if connected { resume() } else { model.connect(pc) } } label: {
            SettingRow(title: pc.name, symbol: "desktopcomputer", color: Theme.blue) {
                HStack(spacing: 12) {
                    Text(state).monospacedDigit().lineLimit(1).foregroundStyle(connected ? Theme.ok : Theme.muted)
                    Chevron()
                }
            }
        }
        .buttonStyle(RowButton())
        .disabled(model.busy)
        .contextMenu {
            Button(role: .destructive) { model.forget(pc) } label: {
                Label(localized("Oublier ce PC", "Forget this PC"), systemImage: "trash")
            }
        }
    }
}

struct PairView: View {
    @EnvironmentObject private var model: ClientModel
    @EnvironmentObject private var cable: CableBridge
    @StateObject private var nearby = Nearby()
    @State private var selectedPC: PC?
    @State private var code = ""
    @State private var scanning = false
    /// A scanned PC that has not shown up on the network yet.
    @State private var search: Task<Void, Never>?
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                PageTitle(text: localized("Jumelage", "Pairing"))
                if let error = model.error { Text(error).foregroundStyle(.red).multilineTextAlignment(.center) }
                if model.busy || search != nil {
                    waiting
                } else if let pc = selectedPC {
                    entry(pc)
                } else {
                    list
                }
            }
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
            .padding(24)
        }
        .scrollDismissesKeyboard(.interactively)
        .sheet(isPresented: $scanning) { ScanSheet { scanned($0) } }
        .onAppear { nearby.start() }
        .onDisappear {
            nearby.stop()
            stopSearch()
            code = ""
        }
    }

    private var waiting: some View {
        VStack(spacing: 10) {
            if let sas = model.pending, !sas.isEmpty {
                Text(localized("Même nombre sur le PC ?", "Same number on the PC?")).foregroundStyle(Theme.muted)
                Text(sas).font(.system(size: 64, weight: .semibold)).monospacedDigit().privacySensitive()
            }
            ProgressView().padding(8)
            Text(model.pending == nil ? localized("Connexion au PC…", "Connecting to PC…")
                 : localized("Autorisez la connexion sur le PC.", "Allow the connection on the PC.")).foregroundStyle(Theme.muted)
            Button(localized("Annuler", "Cancel")) {
                if search != nil { stopSearch() } else { model.disconnect() }
            }
            .buttonStyle(PrimaryButton(quiet: true)).padding(.top, 14)
        }
        .padding(.top, 40)
    }

    private func entry(_ pc: PC) -> some View {
        VStack(spacing: 10) {
            IconTile(symbol: "desktopcomputer", color: Theme.blue, size: 56)
            Text(pc.name).font(.title3.weight(.semibold))
            Text(localized("Code à saisir", "Enter the code")).foregroundStyle(Theme.muted).padding(.top, 14)
            TextField("000000", text: $code)
                .font(.system(size: 60, weight: .semibold)).monospacedDigit()
                .multilineTextAlignment(.center)
                .keyboardType(.numberPad)
                .focused($typing)
                .frame(maxWidth: 340)
                .accessibilityLabel(localized("Code du PC", "PC code"))
                .onChange(of: code) { _, value in
                    code = String(decoding: value.utf8.filter { (48...57).contains($0) }.prefix(6), as: UTF8.self)
                }
            HStack(spacing: 12) {
                Button(localized("Annuler", "Cancel")) {
                    selectedPC = nil
                    code = ""
                }
                .buttonStyle(PrimaryButton(quiet: true))
                Button(localized("Connecter", "Connect")) {
                    let proof = PairProof(kind: .code, secret: code)
                    code = ""
                    model.connect(pc, proof: proof)
                }
                .buttonStyle(PrimaryButton())
                .disabled(code.count != 6)
            }
            .padding(.top, 14)
            Button(localized("Scanner le QR code", "Scan the QR code")) {
                typing = false
                scanning = true
            }
            .buttonStyle(.plain)
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.35))
            .frame(minHeight: 44)
            .padding(.top, 6)
        }
        .padding(.top, 10)
        .onAppear { typing = true }
    }

    private var list: some View {
        let others = nearby.computers.filter { $0.id != cable.peer?.id }
        return VStack(spacing: 24) {
            computers(others)
            // No PC to pick first: the QR code says which one it is.
            Group_ {
                Button {
                    model.error = nil
                    scanning = true
                } label: {
                    SettingRow(title: localized("Scanner le QR code", "Scan the QR code"), symbol: "qrcode.viewfinder",
                               color: Theme.blue, last: true) { Chevron() }
                }
                .buttonStyle(RowButton())
            }
        }
    }

    private func computers(_ others: [PC]) -> some View {
        Group_ {
            if let peer = cable.peer { row(peer, symbol: "cable.connector", state: localized("Câble USB", "USB cable")) }
            ForEach(others) { row($0, symbol: "wifi", state: localized("Wi‑Fi local", "Local Wi‑Fi")) }
            SettingRow(title: localized("Recherche de PC…", "Searching for PCs…"), last: true) { ProgressView() }
                .foregroundStyle(Theme.muted)
        }
    }

    private func row(_ pc: PC, symbol: String, state: String) -> some View {
        Button {
            model.error = nil
            if model.computers.contains(where: { $0.id == pc.id }) {
                model.connect(pc)
            } else {
                selectedPC = pc
                code = ""
            }
        } label: {
            SettingRow(title: pc.name, symbol: symbol, color: Color(hex: 0x30b14f)) {
                HStack(spacing: 12) {
                    Text(state).foregroundStyle(Theme.muted)
                    Chevron()
                }
            }
        }
        .buttonStyle(RowButton())
    }

    /// The QR code names a PC by its key: only one that is really here, with that key, is opened.
    private func scanned(_ raw: String?) {
        guard let raw, let link = try? PairLink(raw) else {
            model.report(SignalError("qr"))
            return
        }
        code = ""
        model.error = nil
        stopSearch()
        search = Task {
            // Just after the page opens, the PC may still be on its way.
            for _ in 0..<40 {
                let known = [selectedPC, cable.peer].compactMap { $0 } + nearby.computers
                if let pc = known.first(where: { $0.fingerprint == link.fingerprint }) {
                    search = nil
                    model.connect(pc, proof: PairProof(kind: .qr, secret: link.token))
                    return
                }
                try? await Task.sleep(for: .milliseconds(200))
                if Task.isCancelled { return }
            }
            search = nil
            model.report(SignalError("absent"))
        }
    }

    private func stopSearch() {
        search?.cancel()
        search = nil
    }
}

// MARK: Settings

/// A group of rows on one surface, separated by hairlines.
struct Group_<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(spacing: 0) { content }.frame(maxWidth: .infinity).surface()
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }
}

struct SettingRow<Trailing: View>: View {
    let title: String
    var symbol: String? = nil
    var color = Color(hex: 0x7c7c82)
    var last = false
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 14) {
            if let symbol { IconTile(symbol: symbol, color: color) }
            Text(title)
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 18)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if !last {
                Rectangle().fill(Color(hex: 0x545458).opacity(0.6)).frame(height: 0.5)
                    .padding(.leading, symbol == nil ? 18 : 66).padding(.trailing, 18)
            }
        }
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.3))
    }
}

/// A row lights up under the finger, as in Settings.
struct RowButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Color(hex: 0x3a3a3c) : .clear)
            .animation(configuration.isPressed ? nil : .easeOut(duration: 0.35), value: configuration.isPressed)
    }
}

/// A value chosen from a menu.
private struct ChoiceRow<Value: Hashable>: View {
    let title: String
    var symbol: String? = nil
    var last = false
    @Binding var selection: Value
    let options: [(Value, String)]

    var body: some View {
        SettingRow(title: title, symbol: symbol, last: last) {
            Menu {
                Picker(title, selection: $selection) {
                    ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(options.first { $0.0 == selection }?.1 ?? "")
                    Image(systemName: "chevron.up.chevron.down").font(.caption)
                }
                .foregroundStyle(Theme.muted)
            }
        }
    }
}

struct SwitchRow: View {
    let title: String
    var last = false
    @Binding var isOn: Bool

    var body: some View {
        SettingRow(title: title, last: last) {
            Toggle(title, isOn: $isOn).labelsHidden().tint(Theme.ok)
        }
    }
}

private struct SettingsView: View {
    @EnvironmentObject private var model: ClientModel
    @AppStorage("language") private var language = "fr"
    @ObservedObject private var look = Look.shared
    let open: (SettingRoute) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                PageTitle(text: localized("Réglages", "Settings"))
                rows(SettingRoute.preferences)
                Group_ {
                    ChoiceRow(title: localized("Style des icônes", "Icon style"), symbol: "paintpalette.fill",
                              selection: $look.style, options: IconStyle.allCases.map { ($0, $0.title) })
                    if look.style == .tint {
                        SettingRow(title: localized("Teinte", "Tint")) { swatches }
                    }
                    ChoiceRow(title: localized("Langue", "Language"), symbol: "globe", last: true,
                              selection: $language, options: Translations.languages)
                }
                VStack(spacing: 8) {
                    Text(localized("Légal", "Legal")).font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18)
                        .accessibilityAddTraits(.isHeader)
                    rows(SettingRoute.legal)
                }
                rows([.about])
            }
            .frame(maxWidth: 700)
            .frame(maxWidth: .infinity)
            .padding(24)
            .animation(.smooth, value: look.style)
        }
    }

    private func rows(_ routes: [SettingRoute]) -> some View {
        Group_ {
            ForEach(routes, id: \.self) { route in
                Button { open(route) } label: {
                    SettingRow(title: route.title, symbol: route.symbol, color: route.color, last: route == routes.last) { Chevron() }
                }
                .buttonStyle(RowButton())
            }
        }
    }

    private var swatches: some View {
        HStack(spacing: 4) {
            ForEach(Look.tints, id: \.self) { tint in
                Button { look.tint = tint } label: {
                    Circle().fill(Color(hex: tint)).frame(width: 26, height: 26)
                        .overlay { if look.tint == tint { Circle().stroke(.white, lineWidth: 2).padding(-4) } }
                        .frame(width: 40, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(format: "#%06x", tint))
                .accessibilityAddTraits(look.tint == tint ? .isSelected : [])
            }
        }
    }
}

private struct ConnectionSettings: View {
    @AppStorage("connection") private var connection = ConnectionPreference.auto.rawValue
    @AppStorage("autoConnect") private var autoConnect = true
    @AppStorage("pictureless") private var pictureless = false

    var body: some View {
        Group_ {
            ChoiceRow(title: localized("Liaison", "Link"), selection: $connection,
                      options: ConnectionPreference.allCases.map { ($0.rawValue, $0.title) })
            SwitchRow(title: localized("Se connecter dès que le câble est branché", "Connect as soon as the cable is plugged in"),
                      isOn: $autoConnect)
            SwitchRow(title: localized("Sans vidéo (tablette graphique)", "No picture (drawing tablet)"),
                      last: true, isOn: $pictureless)
        }
    }
}

private struct RingOpeningSettings: View {
    @AppStorage(WheelOpening.key) private var opening = WheelOpening.hold.rawValue
    @AppStorage(WheelOpening.delayKey) private var delay = WheelOpening.defaultDelay

    var body: some View {
        let holding = opening == WheelOpening.hold.rawValue
        Group_ {
            ChoiceRow(title: localized("Ouvrir les sous-menus", "Open sub-menus"), last: !holding,
                      selection: $opening, options: [
                          (WheelOpening.hold.rawValue, localized("En restant dessus", "By holding on them")),
                          (WheelOpening.tap.rawValue, localized("Au toucher seulement", "By tapping only"))
                      ])
            if holding {
                ChoiceRow(title: localized("Temps à rester dessus", "Holding time"), last: true,
                          selection: $delay, options: WheelOpening.delays.map {
                              ($0, "\($0.formatted()) s")
                          })
            }
        }
    }
}

private struct PencilSettings: View {
    @AppStorage("palmRejection") private var palmRejection = true
    @AppStorage("pencilDoubleTap") private var doubleTap = PencilAction.eraser.rawValue
    @AppStorage("pencilSqueeze") private var squeeze = PencilAction.wheel.rawValue
    @AppStorage(PencilHaptics.key) private var haptics = true
    @ObservedObject private var pencil = PencilMonitor.shared

    var body: some View {
        let actions = PencilAction.allCases.map { ($0.rawValue, $0.title) }
        Group_ {
            SettingRow(title: localized("Stylet détecté", "Detected Pencil")) {
                Text(pencil.traits.model).foregroundStyle(Theme.muted).multilineTextAlignment(.trailing)
            }
            if !pencil.traits.capabilities.isEmpty {
                SettingRow(title: localized("Fonctions vues", "Features seen")) {
                    Text(pencil.traits.capabilities).foregroundStyle(Theme.muted).multilineTextAlignment(.trailing)
                }
            }
            ChoiceRow(title: localized("Double toucher", "Double tap"), selection: $doubleTap, options: actions)
            ChoiceRow(title: localized("Serrage (Pencil Pro)", "Squeeze (Pencil Pro)"), selection: $squeeze, options: actions)
            SwitchRow(title: localized("Retour haptique", "Haptic feedback"), isOn: $haptics)
                .onChange(of: haptics) { _, on in
                    if on { PencilHaptics.confirm() }
                }
            if haptics {
                Button { PencilHaptics.confirm() } label: {
                    SettingRow(title: localized("Tester la vibration", "Test the vibration")) {
                        Image(systemName: "waveform").foregroundStyle(Theme.muted)
                    }
                }
                .buttonStyle(.plain)
            }
            SwitchRow(title: localized("Ignorer la paume pendant le dessin", "Ignore the palm while drawing"),
                      isOn: $palmRejection)
            Button { pencil.reset() } label: {
                SettingRow(title: localized("Refaire la détection", "Detect again"), last: true) {
                    Image(systemName: "arrow.clockwise").foregroundStyle(Theme.muted)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

private struct SessionSettings: View {
    @AppStorage("quality") private var quality = "low-latency"
    @AppStorage("appProfile") private var profile = "auto"
    @AppStorage("toolbarRight") private var toolbarRight = false

    var body: some View {
        Group_ {
            ChoiceRow(title: localized("Qualité", "Quality"), selection: $quality, options: [
                ("low-latency", localized("Latence minimale", "Low latency")),
                ("balanced", localized("Équilibrée", "Balanced")),
                ("max-quality", localized("Qualité maximale", "Maximum quality")),
                ("battery-saver", localized("Économie d’énergie", "Battery saver"))
            ])
            ChoiceRow(title: localized("Application", "Application"), selection: $profile,
                      options: [("auto", localized("Automatique", "Automatic"))]
                        + (CreativeApp.builtIn + RingProfiles.list().map(CreativeApp.custom)).map { ($0.rawValue, $0.title) })
            SwitchRow(title: localized("Barre d’outils à droite (gaucher)", "Toolbar on the right (left-handed)"),
                      last: true, isOn: $toolbarRight)
        }
    }
}

/// Milliseconds measured on the running session, once a second.
private struct LatencyView: View {
    @EnvironmentObject private var model: ClientModel

    var body: some View {
        let recent = Array(model.samples.suffix(60))
        VStack(spacing: 24) {
            Group_ {
                stat(localized("Actuel", "Current"), model.latency.map { "\($0) ms" } ?? "—")
                stat(localized("Médiane", "Median"), model.percentile(0.5), last: true)
            }
            GeometryReader { proxy in
                let top = CGFloat(max(20, recent.max() ?? 0))
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<60, id: \.self) { index in
                        let offset = index - (60 - recent.count)
                        let value = offset >= 0 ? CGFloat(recent[offset]) : 0
                        Capsule()
                            .fill(LinearGradient(colors: [Color(hex: 0xff375f), Color(hex: 0xff375f).opacity(0.4)],
                                                 startPoint: .top, endPoint: .bottom))
                            .frame(maxWidth: .infinity)
                            .frame(height: max(3, proxy.size.height * value / top))
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 200)
            .card()
            .accessibilityHidden(true)
        }
    }

    private func stat(_ title: String, _ value: String, last: Bool = false) -> some View {
        SettingRow(title: title, last: last) { Text(value).monospacedDigit().foregroundStyle(Theme.muted) }
    }
}

/// Full-screen session. It stays up while the app moves between cable and Wi-Fi.
private struct SessionScreen: View {
    @EnvironmentObject private var model: ClientModel
    let home: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let session = model.media {
                SessionView(session: session, home: home).id(session.id)
                if model.recovering { Reconnecting(after: .milliseconds(1500)) }
            } else {
                Reconnecting(after: .zero)
            }
        }
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
    }
}

/// Shown over the last picture, and only when the connection takes more than a moment to return.
private struct Reconnecting: View {
    @EnvironmentObject private var model: ClientModel
    let after: Duration
    @State private var shown = false

    var body: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text(localized("Reconnexion…", "Reconnecting…"))
            Button(localized("Quitter", "Exit")) { model.disconnect() }
        }
        .padding(28)
        .background(Color.black.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .opacity(shown ? 1 : 0)
        .allowsHitTesting(shown)
        .task {
            try? await Task.sleep(for: after)
            if !Task.isCancelled { shown = true }
        }
    }
}

private struct SessionView: View {
    @EnvironmentObject private var model: ClientModel
    @AppStorage("appProfile") private var profile = "auto"
    @AppStorage("pictureless") private var pictureless = false
    @AppStorage("toolbarRight") private var toolbarRight = false
    let session: LiveSession
    let home: () -> Void
    @StateObject private var controller: InputController
    @AppStorage("toolbarShown") private var shown = true
    /// The handle left behind by the hidden toolbar is noticeable for a second, then all but vanishes.
    @State private var glow = false

    init(session: LiveSession, home: @escaping () -> Void) {
        self.session = session
        self.home = home
        _controller = StateObject(wrappedValue: InputController(media: session.link))
    }

    var body: some View {
        picture
            .overlay {
                InputSurface(controller: controller, media: session.link, size: model.display, keyboard: controller.keyboard,
                             edge: shown ? nil : toolbarRight ? .right : .left,
                             reveal: { withAnimation(.smooth) { shown = true } })
            }
            .background(.black)
            .ignoresSafeArea()
            // While the toolbar is hidden, a slide from its side is ours before it is iPadOS's.
            .defersSystemGestures(on: shown ? [] : toolbarRight ? .trailing : .leading)
            .overlay(alignment: .top) { status }
            .overlay(alignment: toolbarRight ? .trailing : .leading) {
                if shown { toolbar.transition(.move(edge: toolbarRight ? .trailing : .leading).combined(with: .opacity)) }
                else { handle }
            }
            .overlay { WheelView(controller: controller) }
            .animation(.snappy(duration: 0.18), value: controller.wheel == nil)
            .onAppear { controller.follow(model.detected, model.appContext) }
            .onDisappear {
                // Nothing may stay pressed on the PC once the screen is left.
                controller.closeWheel()
                controller.release()
            }
            // The PC let go of every key when the session broke.
            .onChange(of: model.recovering) { _, value in if value { controller.release() } }
            .onChange(of: model.detected) { _, value in controller.follow(value, model.appContext) }
            .onChange(of: model.appContext) { _, value in controller.follow(model.detected, value) }
            .onChange(of: profile) { _, _ in controller.follow(model.detected, model.appContext) }
            .onReceive(NotificationCenter.default.publisher(for: WheelStore.changed)) { _ in
                controller.refresh()
            }
            .onReceive(NotificationCenter.default.publisher(for: RingProfiles.changed)) { _ in
                controller.refresh()
            }
    }

    @ViewBuilder private var picture: some View {
        if model.pictureless {
            // Drawing tablet: the outline is the PC screen.
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(white: 0.06))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.16)))
                .aspectRatio(model.display, contentMode: .fit)
        } else if let track = session.track {
            VideoSurface(track: track)
        } else if let cable = session.cable {
            CableVideoView(stream: cable)
        }
    }

    /// The application in front and the milliseconds, nothing else.
    @ViewBuilder private var status: some View {
        if shown, controller.app != .other || model.latency != nil {
            HStack(spacing: 8) {
                if controller.app != .other {
                    Text(controller.app.title).foregroundStyle(controller.app.tint)
                }
                if let latency = model.latency { Text("\(latency) ms").monospacedDigit() }
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .glass(Capsule())
            .padding(.top, 8)
            .allowsHitTesting(false)
        }
    }

    private var toolbar: some View {
        VStack(spacing: 6) {
            key(toolbarRight ? "sidebar.right" : "sidebar.left", localized("Masquer", "Hide"), action: hide)
            Group {
                key("house", localized("Accueil", "Home"), action: home)
                key("circle.grid.cross", localized("Roue", "Wheel")) { controller.openWheel(at: nil) }
                    .disabled(controller.app == .other)
                    .opacity(controller.app == .other ? 0.35 : 1)
                key("arrow.uturn.backward", localized("Annuler", "Undo")) { controller.combo(controller.app.undoKeys) }
                key("arrow.uturn.forward", localized("Rétablir", "Redo")) { controller.combo(controller.app.redoKeys) }
                latch("shift", "Shift", 16)
                latch("control", "Ctrl", 17)
                latch("alt", "Alt", 18)
                key("escape", localized("Échap", "Escape")) { controller.tap(27) }
                key("eraser", localized("Gomme", "Eraser"), active: controller.eraser) {
                    controller.perform(.eraser, at: nil)
                }
                key("keyboard", localized("Clavier", "Keyboard"), active: controller.keyboard) {
                    controller.keyboard.toggle()
                }
                key("viewfinder", localized("Cadrer", "Frame")) { controller.frameSelection() }
                key(model.pictureless ? "rectangle.slash" : "rectangle.on.rectangle",
                    localized("Sans vidéo", "No picture"), active: model.pictureless) {
                    pictureless = !model.pictureless
                    model.restartVideo()
                }
                key("xmark", localized("Quitter", "Exit")) { model.disconnect() }
            }
        }
        .padding(6)
        .glass(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .padding(10)
        .contentShape(Rectangle())
        // Sliding it back towards its edge puts it away, as sliding it in brought it.
        .highPriorityGesture(DragGesture(minimumDistance: 16).onChanged { value in
            let outward = toolbarRight ? value.translation.width : -value.translation.width
            if shown, outward > 24, outward > abs(value.translation.height) { hide() }
        })
    }

    private func hide() {
        glow = true
        withAnimation(.smooth) { shown = false }
    }

    /// All that remains of the hidden toolbar: a sliver on the edge of the screen, almost invisible.
    private var handle: some View {
        Button { withAnimation(.smooth) { shown = true } } label: {
            Capsule().fill(.white)
                .frame(width: 4, height: 44)
                .opacity(glow ? 0.5 : 0.06)
                .padding(toolbarRight ? .trailing : .leading, 3)
                .frame(width: 24, height: 88, alignment: toolbarRight ? .trailing : .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Sliding from the sliver itself opens too: it covers that part of the edge.
        .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { value in
            if (toolbarRight ? -value.translation.width : value.translation.width) > 24 {
                withAnimation(.smooth) { shown = true }
            }
        })
        .accessibilityLabel(localized("Outils", "Tools"))
        .task {
            try? await Task.sleep(for: .seconds(1))
            withAnimation(.easeOut(duration: 0.6)) { glow = false }
        }
    }

    private func latch(_ symbol: String, _ name: String, _ code: UInt16) -> some View {
        key(symbol, name, active: controller.held.contains(code)) { controller.toggle(code) }
    }

    private func key(_ symbol: String, _ name: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 46, height: 46)
                .foregroundStyle(active ? Color.black : Color.white)
                .background(active ? Color.white : Color.clear, in: Circle())
        }
        .accessibilityLabel(name)
    }
}
