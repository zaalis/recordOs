import SwiftUI

/// The legal texts and the acceptance asked at the first launch.
enum Legal {
    static let key = "legalAccepted"
    /// Raise it when the terms or the privacy policy change in substance: they are asked again.
    static let version = 1
    /// Shown in « About » and in the legal notice. The law asks for the real name and a way to write.
    static let publisher = "zaalis"
    static let support = "https://github.com/zaalis/recordOs/issues"

    static var accepted: Bool { UserDefaults.standard.integer(forKey: key) >= version }
}

enum LegalDocument: CaseIterable, Hashable {
    case privacy, terms, notices

    var title: String {
        switch self {
        case .privacy: return localized("Politique de confidentialité", "Privacy policy")
        case .terms: return localized("Conditions d’utilisation", "Terms of use")
        case .notices: return localized("Mentions légales", "Legal notice")
        }
    }

    var symbol: String {
        switch self {
        case .privacy: return "hand.raised.fill"
        case .terms: return "doc.text.fill"
        case .notices: return "building.columns.fill"
        }
    }

    /// Headings and their paragraphs, in the language of the app.
    var sections: [(String, String)] {
        let language = UserDefaults.standard.string(forKey: "language") ?? "fr"
        switch self {
        case .privacy: return Self.privacy(language)
        case .terms: return Self.terms(language)
        case .notices: return Self.notices(language) + [(Self.openSource(language), Self.webRTCLicence)]
        }
    }

    private static func privacy(_ language: String) -> [(String, String)] {
        switch language {
        case "en": return [
            ("Summary", "Record OS collects no data. There is no account, no advertising, no analytics and no tracker. Nothing is sent to the publisher or to third parties."),
            ("Between your iPad and your PC", "Picture, Pencil, touch and keyboard travel directly between this iPad and your PC, by cable or over your local network, encrypted. They go through no server of the publisher."),
            ("Kept on this iPad", "The key of the device and the fingerprint of your PCs in the Keychain; your settings and your rings in the app’s preferences. « Forget this PC » erases its pairing; do it before deleting the app."),
            ("Kept on your PC", "Record OS for Windows keeps the name of the paired devices and a log of connections, on that PC only."),
            ("Permissions", "Local network: to find your PC and connect to it. Camera: only to read the pairing QR code; no picture is kept or sent. You can withdraw them in iPadOS Settings."),
            ("Files", "The app reads only the ring files you choose, and shares only what you export."),
            ("Your rights", "As the publisher holds no data about you, there is nothing to consult or erase on our side. Questions: see « About »."),
            ("Changes", "Any substantial change will be shown in the app for you to accept again. Last update: January 2027.")
        ]
        case "es": return [
            ("Resumen", "Record OS no recopila ningún dato. No hay cuenta, publicidad, analítica ni rastreadores. No se envía nada al editor ni a terceros."),
            ("Entre tu iPad y tu PC", "La imagen, el lápiz, el tacto y el teclado viajan directamente entre este iPad y tu PC, por cable o por tu red local, cifrados. No pasan por ningún servidor del editor."),
            ("Guardado en este iPad", "La clave del dispositivo y la huella de tus PC en el Llavero; tus ajustes y tus ruedas en las preferencias de la app. «Olvidar este PC» borra su vinculación; hazlo antes de eliminar la app."),
            ("Guardado en tu PC", "Record OS para Windows guarda el nombre de los dispositivos vinculados y un registro de conexiones, solo en ese PC."),
            ("Permisos", "Red local: para encontrar tu PC y conectarse. Cámara: solo para leer el código QR de vinculación; no se guarda ni se envía ninguna imagen. Puedes retirarlos en Ajustes de iPadOS."),
            ("Archivos", "La app solo lee los archivos de ruedas que eliges y solo comparte lo que exportas."),
            ("Tus derechos", "Como el editor no tiene datos sobre ti, no hay nada que consultar ni borrar por su parte. Preguntas: ver «Acerca de»."),
            ("Cambios", "Todo cambio importante se mostrará en la app para que lo aceptes de nuevo. Última actualización: enero de 2027.")
        ]
        case "de": return [
            ("Kurz gesagt", "Record OS erhebt keine Daten. Es gibt kein Konto, keine Werbung, keine Analyse und keine Tracker. Nichts wird an den Herausgeber oder an Dritte gesendet."),
            ("Zwischen iPad und PC", "Bild, Stift, Berührung und Tastatur laufen verschlüsselt direkt zwischen diesem iPad und deinem PC, per Kabel oder über dein lokales Netz. Kein Server des Herausgebers ist beteiligt."),
            ("Auf diesem iPad gespeichert", "Der Geräteschlüssel und der Fingerabdruck deiner PCs im Schlüsselbund; Einstellungen und Räder in den App-Einstellungen. „Diesen PC vergessen“ löscht die Kopplung; tu das vor dem Löschen der App."),
            ("Auf deinem PC gespeichert", "Record OS für Windows speichert die Namen der gekoppelten Geräte und ein Verbindungsprotokoll, nur auf diesem PC."),
            ("Berechtigungen", "Lokales Netzwerk: um deinen PC zu finden und zu verbinden. Kamera: nur zum Lesen des Kopplungs-QR-Codes; kein Bild wird gespeichert oder gesendet. Widerruf in den iPadOS-Einstellungen."),
            ("Dateien", "Die App liest nur die Raddateien, die du auswählst, und teilt nur, was du exportierst."),
            ("Deine Rechte", "Da der Herausgeber keine Daten über dich besitzt, gibt es dort nichts einzusehen oder zu löschen. Fragen: siehe „Über“."),
            ("Änderungen", "Wesentliche Änderungen werden in der App erneut zur Zustimmung angezeigt. Stand: Januar 2027.")
        ]
        default: return [
            ("En bref", "Record OS ne collecte aucune donnée. Il n’y a ni compte, ni publicité, ni mesure d’audience, ni traceur. Rien n’est envoyé à l’éditeur ni à des tiers."),
            ("Entre votre iPad et votre PC", "L’image, le stylet, le tactile et le clavier circulent directement entre cet iPad et votre PC, par le câble ou sur votre réseau local, chiffrés. Ils ne passent par aucun serveur de l’éditeur."),
            ("Conservé sur cet iPad", "La clé de l’appareil et l’empreinte de vos PC dans le trousseau ; vos réglages et vos roues dans les préférences de l’app. « Oublier ce PC » efface son jumelage : faites-le avant de supprimer l’app."),
            ("Conservé sur votre PC", "Record OS pour Windows garde le nom des appareils jumelés et un journal des connexions, sur ce PC uniquement."),
            ("Autorisations", "Réseau local : pour trouver votre PC et vous y connecter. Caméra : uniquement pour lire le QR code de jumelage ; aucune image n’est conservée ni envoyée. Vous pouvez les retirer dans les Réglages d’iPadOS."),
            ("Fichiers", "L’app ne lit que les fichiers de roue que vous choisissez et ne partage que ce que vous exportez."),
            ("Vos droits", "L’éditeur ne détenant aucune donnée vous concernant, il n’a rien à consulter ou effacer de son côté (RGPD). Pour toute question, voir « À propos »."),
            ("Évolutions", "Tout changement important vous sera présenté dans l’app, à accepter de nouveau. Dernière mise à jour : janvier 2027.")
        ]
        }
    }

    private static func terms(_ language: String) -> [(String, String)] {
        switch language {
        case "en": return [
            ("Purpose", "Record OS turns an iPad into a screen, a pen tablet and a tool wheel for your Windows PC."),
            ("Permitted use", "Use it with computers that belong to you or that you are allowed to control. Do not use it to access a computer without permission."),
            ("Your work", "Save your work regularly and check your shortcuts and imported rings. You remain responsible for what is done on your PC."),
            ("Warranty and liability", "The app is provided as is, without a promise of uninterrupted or error-free operation. To the extent the law allows, the publisher is not liable for indirect damage or loss of data. Your legal rights as a consumer remain."),
            ("Licence and law", "If you got the app from the App Store, Apple’s standard licence agreement also applies. These terms are governed by French law, without prejudice to the protections of your country of residence.")
        ]
        case "es": return [
            ("Objeto", "Record OS convierte un iPad en pantalla, tableta gráfica y rueda de herramientas para tu PC con Windows."),
            ("Uso permitido", "Úsala con ordenadores que te pertenezcan o que estés autorizado a controlar. No la uses para acceder a un ordenador sin permiso."),
            ("Tu trabajo", "Guarda tu trabajo con regularidad y revisa tus atajos y las ruedas importadas. Eres responsable de lo que se hace en tu PC."),
            ("Garantía y responsabilidad", "La app se ofrece tal cual, sin promesa de funcionamiento ininterrumpido o sin errores. En la medida que permita la ley, el editor no responde de daños indirectos ni de pérdida de datos. Tus derechos como consumidor se mantienen."),
            ("Licencia y ley", "Si obtuviste la app en el App Store, se aplica además el contrato de licencia estándar de Apple. Estas condiciones se rigen por el derecho francés, sin perjuicio de las protecciones de tu país de residencia.")
        ]
        case "de": return [
            ("Zweck", "Record OS macht aus einem iPad einen Bildschirm, ein Grafiktablett und ein Werkzeugrad für deinen Windows-PC."),
            ("Erlaubte Nutzung", "Nutze die App mit Computern, die dir gehören oder die du steuern darfst. Nutze sie nicht, um ohne Erlaubnis auf einen Computer zuzugreifen."),
            ("Deine Arbeit", "Speichere regelmäßig und prüfe deine Kurzbefehle und importierten Räder. Du bleibst verantwortlich für das, was auf deinem PC geschieht."),
            ("Gewährleistung und Haftung", "Die App wird wie besehen bereitgestellt, ohne Zusage eines ununterbrochenen oder fehlerfreien Betriebs. Soweit gesetzlich zulässig, haftet der Herausgeber nicht für indirekte Schäden oder Datenverlust. Deine Verbraucherrechte bleiben bestehen."),
            ("Lizenz und Recht", "Bei Bezug über den App Store gilt zusätzlich Apples Standard-Lizenzvertrag. Es gilt französisches Recht, unbeschadet der Schutzrechte deines Wohnsitzlandes.")
        ]
        default: return [
            ("Objet", "Record OS fait d’un iPad un écran, une tablette graphique et une roue des outils pour votre PC Windows."),
            ("Usage autorisé", "Utilisez-la avec des ordinateurs qui vous appartiennent ou que vous êtes autorisé à commander. Ne l’utilisez pas pour accéder à un ordinateur sans permission."),
            ("Votre travail", "Enregistrez régulièrement et vérifiez vos raccourcis et les roues importées. Vous restez responsable de ce qui est fait sur votre PC."),
            ("Garantie et responsabilité", "L’app est fournie en l’état, sans promesse de fonctionnement ininterrompu ou exempt d’erreurs. Dans les limites permises par la loi, l’éditeur n’est pas responsable des dommages indirects ni des pertes de données. Vos droits légaux de consommateur demeurent."),
            ("Licence et droit applicable", "Si vous avez obtenu l’app sur l’App Store, le contrat de licence standard d’Apple s’applique également. Ces conditions sont régies par le droit français, sans priver des protections de votre pays de résidence.")
        ]
        }
    }

    private static func notices(_ language: String) -> [(String, String)] {
        let publisher = Legal.publisher, support = Legal.support
        switch language {
        case "en": return [
            ("Publisher", "Record OS is published by \(publisher). Contact: \(support)"),
            ("Trademarks", "Apple, iPad and Apple Pencil are trademarks of Apple Inc. Windows is a trademark of Microsoft. Blender, Maya, Houdini, ZBrush and Photoshop belong to their respective owners. Record OS is not affiliated with or endorsed by any of them.")
        ]
        case "es": return [
            ("Editor", "Record OS está editada por \(publisher). Contacto: \(support)"),
            ("Marcas", "Apple, iPad y Apple Pencil son marcas de Apple Inc. Windows es una marca de Microsoft. Blender, Maya, Houdini, ZBrush y Photoshop pertenecen a sus propietarios. Record OS no está afiliada a ninguno de ellos ni cuenta con su aprobación.")
        ]
        case "de": return [
            ("Herausgeber", "Record OS wird von \(publisher) herausgegeben. Kontakt: \(support)"),
            ("Marken", "Apple, iPad und Apple Pencil sind Marken von Apple Inc. Windows ist eine Marke von Microsoft. Blender, Maya, Houdini, ZBrush und Photoshop gehören ihren jeweiligen Inhabern. Record OS ist mit keinem von ihnen verbunden und wird von ihnen nicht unterstützt.")
        ]
        default: return [
            ("Éditeur", "Record OS est éditée par \(publisher). Contact : \(support)"),
            ("Marques", "Apple, iPad et Apple Pencil sont des marques d’Apple Inc. Windows est une marque de Microsoft. Blender, Maya, Houdini, ZBrush et Photoshop appartiennent à leurs propriétaires respectifs. Record OS n’est ni affiliée à eux ni approuvée par eux.")
        ]
        }
    }

    private static func openSource(_ language: String) -> String {
        switch language {
        case "en": return "Open-source software"
        case "es": return "Software de código abierto"
        case "de": return "Open-Source-Software"
        default: return "Logiciels libres"
        }
    }

    /// The licence of the only library shipped with the app, which asks to be reproduced.
    private static let webRTCLicence = """
    WebRTC — Copyright (c) 2011, The WebRTC project authors. All rights reserved.

    Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

    • Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
    • Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.
    • Neither the name of Google nor the names of its contributors may be used to endorse or promote products derived from this software without specific prior written permission.

    THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
    """
}

/// One document, as cards.
struct LegalText: View {
    let document: LegalDocument

    var body: some View {
        VStack(spacing: 14) {
            ForEach(Array(document.sections.enumerated()), id: \.offset) { _, section in
                VStack(alignment: .leading, spacing: 8) {
                    Text(section.0).font(.headline).accessibilityAddTraits(.isHeader)
                    Text(section.1).foregroundStyle(Theme.muted).textSelection(.enabled)
                }
                .card()
            }
        }
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
    }
}

/// The first launch: the documents to read and one way forward, accepting them.
struct LegalWelcome: View {
    @AppStorage(Legal.key) private var accepted = 0
    @AppStorage("language") private var language = "fr"

    var body: some View {
        NavigationStack {
            ZStack {
                Backdrop()
                ScrollView {
                    VStack(spacing: 24) {
                        VStack(spacing: 10) {
                            IconTile(symbol: "display", color: Theme.blue, size: 72)
                            Text("Record OS").font(.system(size: 40, weight: .bold)).accessibilityAddTraits(.isHeader)
                            Text(localized("Avant de commencer, prenez connaissance de ces documents.",
                                           "Before you start, please read these documents."))
                                .foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                        }
                        .padding(.top, 32)
                        documents
                        Menu {
                            Picker("", selection: $language) {
                                ForEach(Translations.languages, id: \.0) { Text($0.1).tag($0.0) }
                            }
                        } label: {
                            Label(Translations.languages.first { $0.0 == language }?.1 ?? "", systemImage: "globe")
                                .foregroundStyle(Theme.muted).frame(minHeight: 44)
                        }
                    }
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                    .padding(24)
                }
            }
            .safeAreaInset(edge: .bottom) { agreement }
            .id(language)
        }
        .tint(Theme.blue)
        .onAppear(perform: followDevice)
    }

    private var documents: some View {
        Group_ {
            ForEach(LegalDocument.allCases, id: \.self) { document in
                NavigationLink {
                    ZStack {
                        Backdrop()
                        ScrollView { LegalText(document: document).padding(24) }
                    }
                    .navigationTitle(document.title)
                    .navigationBarTitleDisplayMode(.inline)
                } label: {
                    SettingRow(title: document.title, symbol: document.symbol, last: document == .notices) {
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.3))
                    }
                    .foregroundStyle(.white)
                }
                .buttonStyle(RowButton())
            }
        }
    }

    private var agreement: some View {
        VStack(spacing: 12) {
            Text(localized("En touchant « Accepter et continuer », vous acceptez les conditions d’utilisation et la politique de confidentialité.",
                           "By tapping “Accept and continue”, you accept the terms of use and the privacy policy."))
                .font(.footnote).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            Button(localized("Accepter et continuer", "Accept and continue")) { accepted = Legal.version }
                .buttonStyle(PrimaryButton())
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(.black)
    }

    /// Someone who has not chosen yet reads the terms in the language of the device.
    private func followDevice() {
        // The tests expect the French of a new installation.
        guard UserDefaults.standard.object(forKey: "language") == nil, NSClassFromString("XCTestCase") == nil else { return }
        let device = String(Locale.preferredLanguages.first?.prefix(2) ?? "en")
        language = Translations.languages.contains { $0.0 == device } ? device : "en"
    }
}

/// « About »: the name, the version and who publishes the app.
struct AboutView: View {
    var body: some View {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? ""
        let build = info?["CFBundleVersion"] as? String ?? ""
        VStack(spacing: 24) {
            VStack(spacing: 10) {
                IconTile(symbol: "display", color: Theme.blue, size: 72)
                Text("Record OS").font(.title.bold())
            }
            Group_ {
                SettingRow(title: localized("Version", "Version")) {
                    Text("\(version) (\(build))").monospacedDigit().foregroundStyle(Theme.muted)
                }
                SettingRow(title: localized("Éditeur", "Publisher")) {
                    Text(Legal.publisher).foregroundStyle(Theme.muted)
                }
                if let url = URL(string: Legal.support) {
                    Link(destination: url) {
                        SettingRow(title: localized("Assistance", "Support"), last: true) {
                            Image(systemName: "arrow.up.right").foregroundStyle(Theme.muted)
                        }
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(RowButton())
                }
            }
        }
        .frame(maxWidth: 700)
        .frame(maxWidth: .infinity)
    }
}
