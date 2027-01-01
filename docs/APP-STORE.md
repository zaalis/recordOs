# Publier Record OS sur l’App Store

## Prêt dans le projet

- Acceptation des conditions au premier lancement, documents relisibles dans *Réglages → Légal*.
- *À propos* : version, éditeur, assistance, licence WebRTC.
- `PrivacyInfo.xcprivacy` : aucune collecte, aucun suivi.
- Textes d’autorisation (réseau local, caméra) en français, anglais, espagnol et allemand.
- Icône 1024 × 1024 sans transparence, écran de lancement, orientations iPad et iPhone.

## À faire par l’éditeur

1. S’inscrire à l’Apple Developer Program (99 $ par an).
2. Dans `Sources/Legal.swift` : mettre le vrai nom (ou la société) dans `publisher`, et un e-mail ou une page d’assistance publique dans `support`. En France, les mentions légales demandent aussi une adresse pour un éditeur professionnel.
3. Créer la fiche dans App Store Connect avec l’identifiant `com.zaalis.visionpro.native`.
4. Signer et envoyer la version (le workflow produit un `.ipa` **non signé** : il faut un certificat de distribution, ou Xcode sur un Mac récent).
5. URL de la politique de confidentialité : publier `docs/PRIVACY.md` à une adresse publique.
6. Confidentialité de l’app : « Aucune donnée collectée ».
7. Conformité à l’exportation (chiffrement) : répondre au questionnaire d’App Store Connect. L’app chiffre avec les algorithmes standard d’Apple et ceux de WebRTC.
8. Captures d’écran iPad 13 pouces et iPhone 6,9 pouces (l’app se déclare aussi pour iPhone).
9. Catégorie, description, mots-clés, classification par âge.

## Notes pour la relecture Apple (à coller, en anglais)

Apple ne peut pas essayer l’app sans PC : joindre une vidéo montrant le jumelage et une session sur du vrai matériel.

> Record OS is a companion app: it displays and controls the user’s own Windows PC running Record OS for Windows, over a USB cable or the local network. No account or server is involved. To test: install Record OS for Windows (https://github.com/zaalis/recordOs/releases), open Pairing on the PC, and enter the six-digit code on the iPad. Demo video: <link>.

## Points de vigilance

- **Marques** : l’app nomme Blender, Maya, Houdini, ZBrush et Photoshop, sans embarquer leurs logos ; les mentions légales disent qu’il n’y a aucune affiliation. Les captures d’écran de la fiche ne doivent pas mettre ces marques en avant comme un partenariat.
- Le PC et l’iPad doivent avoir la même version.
