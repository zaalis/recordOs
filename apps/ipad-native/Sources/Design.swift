import SwiftUI

// MARK: Languages

/// French and English are written where they are used; Spanish and German are looked up by the French text.
func localized(_ fr: String, _ en: String) -> String {
    switch UserDefaults.standard.string(forKey: "language") {
    case "en": return en
    case "es": return Translations.table[fr]?.es ?? en
    case "de": return Translations.table[fr]?.de ?? en
    default: return fr
    }
}

enum Translations {
    static let languages = [("fr", "Français"), ("en", "English"), ("es", "Español"), ("de", "Deutsch")]

    static let table: [String: (es: String, de: String)] = rows.split(separator: "\n")
        .reduce(into: [:]) { result, row in
            let parts = row.split(separator: "|").map(String.init)
            if parts.count == 3 { result[parts[0]] = (parts[1], parts[2]) }
        }

    private static let rows = """
    Accueil|Inicio|Start
    À propos|Acerca de|Über
    Légal|Legal|Rechtliches
    Politique de confidentialité|Política de privacidad|Datenschutzerklärung
    Conditions d’utilisation|Condiciones de uso|Nutzungsbedingungen
    Mentions légales|Aviso legal|Impressum
    Version|Versión|Version
    Éditeur|Editor|Herausgeber
    Assistance|Asistencia|Support
    Accepter et continuer|Aceptar y continuar|Akzeptieren und fortfahren
    Avant de commencer, prenez connaissance de ces documents.|Antes de empezar, consulta estos documentos.|Lies vor dem Start diese Dokumente.
    En touchant « Accepter et continuer », vous acceptez les conditions d’utilisation et la politique de confidentialité.|Al tocar «Aceptar y continuar», aceptas las condiciones de uso y la política de privacidad.|Mit „Akzeptieren und fortfahren“ stimmst du den Nutzungsbedingungen und der Datenschutzerklärung zu.
    Jumelage|Vinculación|Koppeln
    Réglages|Ajustes|Einstellungen
    Câble USB|Cable USB|USB-Kabel
    Wi‑Fi local|Wi‑Fi local|Lokales WLAN
    En attente du PC|Esperando al PC|Warten auf den PC
    Prêt|Listo|Bereit
    À jumeler|Por vincular|Nicht gekoppelt
    Connecté|Conectado|Verbunden
    Se connecter|Conectar|Verbinden
    Déconnecter|Desconectar|Trennen
    Jumeler|Vincular|Koppeln
    Écran|Pantalla|Bildschirm
    Connexion…|Conectando…|Verbinden…
    Annuler|Cancelar|Abbrechen
    Fermer|Cerrar|Schließen
    Ajouter un PC|Añadir un PC|PC hinzufügen
    Outils|Herramientas|Werkzeuge
    Ouvrir les sous-menus|Abrir submenús|Untermenüs öffnen
    En restant dessus|Manteniéndose encima|Durch Verweilen
    Au toucher seulement|Solo al tocar|Nur durch Antippen
    Temps à rester dessus|Tiempo de espera|Verweildauer
    Roue des outils|Rueda de herramientas|Werkzeugrad
    Latence|Latencia|Latenz
    Connexion|Conexión|Verbindung
    Apple Pencil|Apple Pencil|Apple Pencil
    Session et affichage|Sesión y pantalla|Sitzung und Anzeige
    Langue|Idioma|Sprache
    Oublier ce PC|Olvidar este PC|Diesen PC vergessen
    Code du PC|Código del PC|PC-Code
    Connecter|Conectar|Verbinden
    Connexion au PC…|Conectando con el PC…|Verbindung zum PC…
    Autorisez la connexion sur le PC.|Autoriza la conexión en el PC.|Erlaube die Verbindung am PC.
    Recherche de PC…|Buscando PC…|PCs werden gesucht…
    Liaison|Enlace|Verbindungsart
    Automatique|Automática|Automatisch
    Câble seulement|Solo cable|Nur Kabel
    Wi‑Fi seulement|Solo Wi‑Fi|Nur WLAN
    Se connecter dès que le câble est branché|Conectar al enchufar el cable|Beim Einstecken des Kabels verbinden
    Sans vidéo (tablette graphique)|Sin imagen (tableta gráfica)|Ohne Bild (Grafiktablett)
    Stylet détecté|Lápiz detectado|Erkannter Stift
    Fonctions vues|Funciones detectadas|Erkannte Funktionen
    Double toucher|Doble toque|Doppeltippen
    Serrage (Pencil Pro)|Apretar (Pencil Pro)|Drücken (Pencil Pro)
    Ignorer la paume pendant le dessin|Ignorar la palma al dibujar|Handballen beim Zeichnen ignorieren
    Refaire la détection|Detectar de nuevo|Erneut erkennen
    Retour haptique|Respuesta háptica|Haptisches Feedback
    Tester la vibration|Probar la vibración|Vibration testen
    Qualité|Calidad|Qualität
    Latence minimale|Latencia mínima|Geringe Latenz
    Équilibrée|Equilibrada|Ausgewogen
    Qualité maximale|Máxima calidad|Beste Qualität
    Économie d’énergie|Ahorro de energía|Energiesparen
    Application|Programa|Programm
    Barre d’outils à droite (gaucher)|Barra a la derecha (zurdo)|Leiste rechts (Linkshänder)
    Actuel|Actual|Aktuell
    Médiane|Mediana|Median
    Reconnexion…|Reconectando…|Neu verbinden…
    Quitter|Salir|Beenden
    Roue|Rueda|Rad
    Rétablir|Rehacer|Wiederholen
    Échap|Esc|Esc
    Gomme|Goma|Radierer
    Clavier|Teclado|Tastatur
    Cadrer|Encuadrar|Einpassen
    Sans vidéo|Sin imagen|Ohne Bild
    Bureau|Escritorio|Desktop
    Gomme / stylet|Goma / lápiz|Radierer / Stift
    Clic droit|Clic derecho|Rechtsklick
    Annuler (Ctrl+Z)|Deshacer (Ctrl+Z)|Rückgängig (Strg+Z)
    Rien|Nada|Nichts
    Apple Pencil (2e génération) ou Pro|Apple Pencil (2.ª gen.) o Pro|Apple Pencil (2. Gen.) oder Pro
    Apple Pencil avec pression|Apple Pencil con presión|Apple Pencil mit Druck
    Apple Pencil (pression non détectée, USB-C probable)|Apple Pencil (sin presión, quizá USB-C)|Apple Pencil (kein Druck, wohl USB-C)
    Pas encore utilisé|Aún no usado|Noch nicht benutzt
    pression|presión|Druck
    survol|flotación|Schweben
    double toucher|doble toque|Doppeltippen
    serrage|apretón|Drücken
    rotation|rotación|Drehung
    Rechercher|Buscar|Suchen
    Menus|Menús|Menüs
    Raccourcis|Atajos|Kurzbefehle
    Rétablir par défaut|Restaurar|Zurücksetzen
    Tout réinitialiser|Restablecer todo|Alles zurücksetzen
    Effacer les personnalisations de ce PC ?|¿Borrar los cambios de este PC?|Anpassungen dieses PCs löschen?
    Ordinateur|Ordenador|Computer
    Scène|Escena|Szene
    Menu|Menú|Menü
    Logiciel|Programa|Programm
    Enregistrer|Guardar|Speichern
    Déplacer|Mover|Verschieben
    Tourner|Rotar|Drehen
    Échelle|Escala|Skalieren
    Supprimer|Eliminar|Löschen
    Édition|Edición|Bearbeiten
    Vue|Vista|Ansicht
    Ajouter|Añadir|Hinzufügen
    Objet|Objeto|Objekt
    Modéliser|Modelar|Modellieren
    Tout|Todo|Alles
    Dupliquer|Duplicar|Duplizieren
    Joindre|Unir|Verbinden
    Appliquer|Aplicar|Anwenden
    Masquer|Ocultar|Ausblenden
    Afficher|Mostrar|Einblenden
    Face|Frontal|Vorne
    Droite|Derecha|Rechts
    Dessus|Superior|Oben
    Caméra|Cámara|Kamera
    Sphère|Esfera|Kugel
    Cylindre|Cilindro|Zylinder
    Plan|Plano|Ebene
    Cône|Cono|Kegel
    Vide|Vacío|Leer
    Brosses|Pinceles|Pinsel
    Composants|Componentes|Komponenten
    Affichage|Visualización|Anzeige
    Sélection|Selección|Auswahl
    Répéter|Repetir|Wiederholen
    Grouper|Agrupar|Gruppieren
    Parenter|Emparentar|Parenten
    Détacher|Desemparentar|Lösen
    Filaire|Alambre|Drahtgitter
    Ombré|Sombreado|Schattiert
    Lumières|Luces|Lichter
    Géométrie|Geometría|Geometrie
    Masque|Máscara|Maske
    Symétrie|Simetría|Symmetrie
    Diviser|Dividir|Unterteilen
    Niveau +|Nivel +|Stufe +
    Niveau −|Nivel −|Stufe −
    Effacer|Borrar|Leeren
    Inverser|Invertir|Umkehren
    Sol|Suelo|Boden
    Pinceau|Pincel|Pinsel
    Transformer|Transformar|Transformieren
    Pipette|Cuentagotas|Pipette
    Ajuster|Ajustar|Anpassen
    Désélect.|Deseleccionar|Abwählen
    Caméra indisponible ou QR invalide.|Cámara no disponible o QR no válido.|Kamera nicht verfügbar oder QR ungültig.
    Code incorrect. Relancez le jumelage sur l’iPad.|Código incorrecto. Vuelve a vincular en el iPad.|Falscher Code. Kopplung am iPad neu starten.
    Entrez les six chiffres du PC.|Introduce las seis cifras del PC.|Gib die sechs Ziffern des PCs ein.
    Version incompatible.|Versión incompatible.|Version nicht kompatibel.
    Code à saisir|Código|Code eingeben
    Même nombre sur le PC ?|¿El mismo número en el PC?|Gleiche Zahl am PC?
    Scanner le QR code|Escanear el código QR|QR-Code scannen
    PC introuvable. Mettez-le sur le même Wi‑Fi ou branchez le câble.|PC no encontrado. Usa la misma Wi‑Fi o conecta el cable.|PC nicht gefunden. Gleiches WLAN nutzen oder Kabel einstecken.
    Place libre|Lugar libre|Freier Platz
    Vider cette place|Vaciar este lugar|Platz leeren
    Dossier|Carpeta|Ordner
    Ma roue|Mi rueda|Mein Rad
    Nouvelle roue|Nueva rueda|Neues Rad
    Utiliser dans les autres applications|Usar en las demás aplicaciones|In anderen Programmen verwenden
    Importer un fichier|Importar un archivo|Datei importieren
    Importer un dossier|Importar una carpeta|Ordner importieren
    Importer une roue|Importar una rueda|Rad importieren
    Importer|Importar|Importieren
    Remplacer|Reemplazar|Ersetzen
    Remplace la roue|Reemplaza la rueda|Ersetzt das Rad
    Exporter|Exportar|Exportieren
    Supprimer la roue|Eliminar la rueda|Rad löschen
    Supprimer cette roue ?|¿Eliminar esta rueda?|Dieses Rad löschen?
    Roues trouvées|Ruedas encontradas|Gefundene Räder
    Raccourcis dangereux retirés|Atajos peligrosos eliminados|Gefährliche Kürzel entfernt
    Ce fichier n’est pas une roue Record OS.|Este archivo no es una rueda de Record OS.|Diese Datei ist kein Record-OS-Rad.
    Cette roue vient d’une version plus récente de Record OS.|Esta rueda viene de una versión más reciente de Record OS.|Dieses Rad stammt aus einer neueren Version von Record OS.
    Fichier abîmé.|Archivo dañado.|Beschädigte Datei.
    Aucune roue dans ce dossier.|Ninguna rueda en esta carpeta.|Kein Rad in diesem Ordner.
    Quarante roues au plus.|Cuarenta ruedas como máximo.|Höchstens vierzig Räder.
    Supprimer le dossier|Eliminar la carpeta|Ordner löschen
    Personnalisé|Personalizado|Eigener
    Nom|Nombre|Name
    Touche|Tecla|Taste
    Copier|Copiar|Kopieren
    Coller|Pegar|Einfügen
    Couper|Cortar|Ausschneiden
    Nouveau|Nuevo|Neu
    Ouvrir|Abrir|Öffnen
    Imprimer|Imprimir|Drucken
    Zoom avant|Acercar|Vergrößern
    Zoom arrière|Alejar|Verkleinern
    Onglet suivant|Pestaña siguiente|Nächster Tab
    Fermer l’onglet|Cerrar pestaña|Tab schließen
    Plein écran|Pantalla completa|Vollbild
    Scannez le QR code du PC|Escanea el código QR del PC|QR-Code am PC scannen
    Style des icônes|Estilo de los iconos|Symbolstil
    Teinte|Tono|Farbton
    Couleur|Color|Farbe
    Sombre|Oscuro|Dunkel
    Transparent|Transparente|Transparent
    Teinté|Con tinte|Getönt
    Trop de tentatives. Patientez.|Demasiados intentos. Espera.|Zu viele Versuche. Bitte warten.
    Accès temporairement bloqué.|Acceso bloqueado temporalmente.|Zugang vorübergehend gesperrt.
    Appareil inconnu. Refaire le jumelage.|Dispositivo desconocido. Vincula de nuevo.|Unbekanntes Gerät. Neu koppeln.
    Accès révoqué.|Acceso revocado.|Zugang widerrufen.
    Signature du PC invalide.|Firma del PC no válida.|Ungültige PC-Signatur.
    Activez le jumelage sur le PC.|Activa la vinculación en el PC.|Kopplung am PC aktivieren.
    Jumelage déjà en cours.|Ya hay una vinculación en curso.|Kopplung läuft bereits.
    Jumelage refusé.|Vinculación rechazada.|Kopplung abgelehnt.
    Session ou code expiré.|Sesión o código caducado.|Sitzung oder Code abgelaufen.
    Utilisez le réseau local du PC.|Usa la red local del PC.|Nutze das lokale Netz des PCs.
    Erreur interne du PC.|Error interno del PC.|Interner PC-Fehler.
    Empreinte du PC ou de l’autorité invalide.|Huella del PC o de la autoridad no válida.|Ungültiger Fingerabdruck.
    Trousseau indisponible.|Llavero no disponible.|Schlüsselbund nicht verfügbar.
    Connexion impossible. Vérifiez le réseau et le certificat.|No se puede conectar. Revisa la red y el certificado.|Keine Verbindung. Netz und Zertifikat prüfen.
    Liaison par câble indisponible. Ouvrez Record OS sur le PC et rebranchez le câble.|Cable no disponible. Abre Record OS en el PC y vuelve a enchufarlo.|Kabel nicht verfügbar. Record OS am PC öffnen und neu einstecken.
    Vidéo indisponible.|Vídeo no disponible.|Video nicht verfügbar.
    Données du protocole invalides.|Datos de protocolo no válidos.|Ungültige Protokolldaten.
    Échec de l’authentification.|Error de autenticación.|Authentifizierung fehlgeschlagen.
    Trame répétée ou hors séquence.|Trama repetida o fuera de orden.|Doppelter oder falscher Rahmen.
    Trame trop grande.|Trama demasiado grande.|Rahmen zu groß.
    Message de protocole invalide.|Mensaje de protocolo no válido.|Ungültige Protokollnachricht.
    """
}

// MARK: Surfaces

enum Theme {
    static let text = Color(red: 0.96, green: 0.96, blue: 0.97)
    static let muted = Color(red: 0.60, green: 0.60, blue: 0.62)
    static let blue = Color(hex: 0x0a84ff)
    static let cell = Color(hex: 0x1c1c1e)
    static let ok = Color(red: 0.19, green: 0.82, blue: 0.35)
}

extension View {
    @ViewBuilder func glass<S: Shape>(_ shape: S) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26, *) {
            self.glassEffect(.regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
        }
        #else
        self.background(.ultraThinMaterial, in: shape)
        #endif
    }

    /// Content is opaque: glass is kept for what floats above it.
    func surface(_ radius: CGFloat = 26) -> some View {
        background(Theme.cell, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    func card() -> some View {
        padding(20).frame(maxWidth: .infinity, alignment: .leading).surface()
    }
}

/// A capsule: blue for the main action, grey for the others.
struct PrimaryButton: ButtonStyle {
    var quiet = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 22)
            .frame(minHeight: 46)
            .background(quiet ? Color(hex: 0x2c2c2e) : Theme.blue, in: Capsule())
            .brightness(configuration.isPressed ? 0.08 : 0)
            .scaleEffect(configuration.isPressed ? 1.04 : 1)
            .opacity(enabled ? 1 : 0.4)
            .animation(.bouncy(duration: 0.3), value: configuration.isPressed)
    }
}

/// A still black background under one soft light.
struct Backdrop: View {
    var body: some View {
        ZStack {
            Color.black
            RadialGradient(colors: [Color(hex: 0x2b2d34), .clear], center: UnitPoint(x: 0.5, y: -0.08),
                           startRadius: 0, endRadius: 560)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}
