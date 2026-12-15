# Adaptive Coach — Installation sur iPhone et Apple Watch

## 0. Choisir sa méthode

| | **A. Avec un Mac (Xcode)** | **B. Sans Mac (GitHub Actions + TestFlight)** |
|---|---|---|
| Matériel | Mac récent avec Xcode 26 | Aucun Mac : compilation sur un Mac hébergé par GitHub |
| Compte Apple | Identifiant Apple gratuit possible (voir limites) ou Apple Developer | **Apple Developer Program obligatoire (99 €/an)** |
| Durée de validité | 7 jours (gratuit) / 1 an (payant) | 90 jours par build TestFlight, renouvelable en un clic |
| App montre | Installée depuis Xcode | Installée automatiquement par TestFlight |

> ⚠️ **SideStore / AltStore ne conviennent pas** pour cette app (contrairement à SDIS Pocket) : ils n'installent pas les apps Apple Watch et ne conservent pas de façon fiable les autorisations HealthKit.

Prérequis communs : **iPhone sous iOS 18 ou plus**, **Apple Watch sous watchOS 26** (Apple Watch Ultra 3 visée ; iPhone sous iOS 26 pour l'appairage), montre jumelée à l'iPhone.

---

## A. Installation avec un Mac

### A1. Préparer Xcode
1. Installez **Xcode 26** (Mac App Store), ouvrez-le une fois et acceptez les composants **iOS** et **watchOS**.
2. Xcode › Réglages › **Comptes** › **+** › Apple Account : connectez-vous. Une équipe « *Votre nom (Personal Team)* » apparaît.

### A2. Récupérer le projet
Téléchargez le dépôt (bouton **Code › Download ZIP** sur GitHub, branche de travail), décompressez-le et ouvrez
`AdaptiveCoach/AdaptiveCoach.xcodeproj`.

### A3. Signature (une seule fois)
Les identifiants `fr.yannouh.adaptivecoach…` sont peut-être déjà pris chez Apple. Pour éviter tout conflit, remplacez-les par les vôtres :

1. Menu **Find › Find and Replace in Project** (⇧⌘F, puis « Replace ») :
   remplacez `fr.yannouh.adaptivecoach` par `fr.VOTRENOM.adaptivecoach` (sans accent ni espace), puis **Replace All**.
   Cela met à jour les 4 identifiants, l'App Group et le lien montre → iPhone en même temps.
2. Cliquez sur le projet (icône bleue) › pour **chacune des 4 cibles** (`AdaptiveCoach`, `AdaptiveCoachWatch`,
   `AdaptiveCoachWidgets`, `AdaptiveCoachComplications`) › onglet **Signing & Capabilities** :
   cochez **Automatically manage signing** et choisissez votre **Team**.
3. Les capacités HealthKit, *HealthKit Background Delivery* et App Groups sont déclarées dans `Config/*.entitlements` :
   Xcode les active tout seul. Si une capacité est signalée en rouge, cliquez sur **Try Again** ; si votre compte gratuit
   la refuse, voir *Dépannage*.

### A4. Préparer les appareils
1. Branchez l'iPhone, déverrouillez-le, touchez **Se fier à cet ordinateur**.
2. iPhone : **Réglages › Confidentialité et sécurité › Mode développeur** › activer, redémarrer, confirmer.
3. Apple Watch (déverrouillée, au poignet, iPhone à proximité) : **Réglages › Confidentialité et sécurité › Mode développeur** › activer, redémarrer.
   L'option apparaît après la première connexion de l'iPhone à Xcode (menu **Window › Devices and Simulators** : attendre que la montre soit « prête »).

### A5. Compiler et installer
1. En haut de Xcode, schéma **AdaptiveCoach**, destination **votre iPhone** › **▶︎ (⌘R)**.
2. Première fois : iPhone › **Réglages › Général › VPN et gestion de l'appareil** › votre identifiant › **Faire confiance**, puis relancez ▶︎.
3. L'app montre est intégrée : elle s'installe automatiquement. Sinon : app **Watch** de l'iPhone › **Mon Apple Watch** ›
   section *Apps disponibles* › **Adaptive Coach › Installer**.
   Pour déboguer la montre : schéma **AdaptiveCoachWatch**, destination **votre Apple Watch**, ▶︎.

**Compte gratuit :** l'app expire au bout de **7 jours** (rebranchez et refaites ▶︎ : vos données sont conservées). Apple limite aussi le nombre
d'identifiants d'app créés par semaine (cette app en utilise 4).

---

## B. Installation sans Mac (TestFlight)

Le dépôt contient le workflow `.github/workflows/adaptive-coach.yml`, qui compile et signe l'app sur un Mac de GitHub.

1. **Adhérez à l'Apple Developer Program** (developer.apple.com › Account), 99 €/an. Attendez la validation (souvent 24–48 h).
2. **App Store Connect › Utilisateurs et accès › Intégrations › Clés API App Store Connect** : créez une clé avec le rôle **Admin**
   (nécessaire pour créer automatiquement les identifiants et activer HealthKit). Téléchargez le fichier `.p8` (une seule fois possible),
   notez le **Key ID** et l'**Issuer ID**.
3. **Team ID** : developer.apple.com › Account › Membership details.
4. GitHub › dépôt › **Settings › Secrets and variables › Actions** : créez (ou réutilisez s'ils existent déjà pour SDIS Pocket)
   `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (contenu complet du `.p8`), `APPLE_TEAM_ID`.
5. **App Store Connect › Apps › +** › Nouvelle app : plateforme iOS, nom « Adaptive Coach » (ou un nom libre), langue Français,
   identifiant de lot `fr.yannouh.adaptivecoach`. S'il n'apparaît pas dans la liste, lancez d'abord une fois l'étape 6 (elle crée les identifiants), puis revenez.
6. GitHub › onglet **Actions › Adaptive Coach › Run workflow** › cochez *Envoyer sur TestFlight* › **Run workflow** (≈ 20 min).
7. Sur l'iPhone, installez **TestFlight** (App Store), acceptez l'invitation (testeur interne = votre compte) et installez Adaptive Coach.
   L'app montre s'installe automatiquement (ou via l'app Watch › *Apps disponibles*).

---

## C. Premier lancement (les deux méthodes)

1. Ouvrez **Adaptive Coach** sur l'iPhone. Le questionnaire compte 6 étapes : avertissement, **Apple Santé** (autorisation et import de 12 mois d'historique, avec un résumé et un niveau suggéré), profil et objectifs (force, hypertrophie, endurance, VO2 max, opérationnel), **expérience** (1RM connus, tractions, pompes, 5 km, zones fragiles), matériel et disponibilités, **Apple Watch**.
2. **Autorisations** : dans la fiche Santé, touchez **Tout activer** (vous pouvez restreindre ensuite dans Réglages › Santé › Accès aux données).
   Acceptez les **notifications** et les **entraînements programmés** (WorkoutKit).
2 bis. **Apple Watch Ultra** : ouvrez l'app sur la montre et autorisez Santé, notifications et localisation. Réglez ensuite le **bouton Action** (Réglages › Bouton Action › Exercice › Adaptive Coach) :
   tout le détail est dans [APPLE_WATCH_ULTRA.md](APPLE_WATCH_ULTRA.md), section 3.
3. **Sommeil** : sur l'iPhone, app **Santé › Sommeil** : définissez un horaire de sommeil et activez *Suivi du sommeil* avec l'Apple Watch.
   Portez la montre la nuit (indispensable pour la VFC, la FC de repos nocturne, la respiration et la température).
4. **Notification du matin** : par défaut (*Profil › La montre calcule ma séance du matin*), c'est **la montre** qui calcule et notifie, même sans iPhone.
   **Démarrer la séance** ouvre la séance au poignet. Si vous désactivez l'option, l'iPhone calcule et iOS relaie la notification sur la montre.
5. **Complications** : appui long sur le cadran › **Modifier** › Complications › **Adaptive Coach** (score circulaire, rectangulaire avec la séance, coin, ligne).
6. **Widgets iPhone** : appui long sur l'écran d'accueil ou l'écran verrouillé › **+** › Adaptive Coach.
7. **Gardes** : onglet **Gardes** › ajoutez vos prochaines gardes (12 h jour, 12 h nuit, 24 h). Après une garde de nuit, renseignez le nombre
   d'interventions : la récupération du lendemain en tient compte.
8. **Chaque matin** : faites le **bilan du matin** (20 s : ressenti, courbatures, douleurs, maladie, temps disponible).
9. **Siri / Raccourcis** : « Ma récupération dans Adaptive Coach », « Ma séance du jour dans Adaptive Coach », « Démarrer ma séance Adaptive Coach ».

### Période de calibration
| Ancienneté des données | Comportement |
|---|---|
| < 3 nuits | Pas de référence : score basé sur le sommeil, la charge et le bilan ; **confiance faible**, séances prudentes |
| 3 à 10 nuits | Références provisoires (souvent tirées de votre historique Santé existant) ; confiance moyenne |
| ≥ 28 jours | Références complètes 7/28/90 jours ; confiance élevée si la montre est portée la nuit |

Si votre Apple Watch est portée depuis longtemps, l'historique Santé des 90 derniers jours est lu dès le premier lancement : la calibration est alors immédiate.

---

## D. Utilisation quotidienne

- **Matin** : notification (récupération, séance, durée, intensité, raison) → **Démarrer** sur la montre, ou ouvrez l'app.
- **Musculation sur la montre** : Couronne digitale = charge ; ± = répétitions ; *Série faite* → RIR (répétitions en réserve) → minuteur de récupération
  (vibration à 10 s de la fin et à la fin, vibration distincte au changement d'exercice). Balayez vers le haut pour la FC et les commandes.
- **Cardio** : *Ouvrir dans Exercice* (guidage natif par zones, GPS) ou *Démarrer avec Adaptive Coach* (étapes, FC, alertes).
  Les séances cardio sont aussi programmées automatiquement dans l'app Exercice (section *Programmées*) si l'option est active.
- **Fin de séance** : notez l'effort ressenti (RPE). La séance est enregistrée dans Santé et envoyée à l'iPhone (même hors de portée : transfert différé).
- **Autre séance** : « Proposer une autre séance » sur l'écran Aujourd'hui.

---

## E. Dépannage

| Problème | Solution |
|---|---|
| *Failed to register bundle identifier* | Identifiant déjà pris : refaites l'étape A3 (rechercher-remplacer) avec un autre nom |
| Capacité HealthKit / App Groups refusée (compte gratuit) | Essayez **Try Again** ; si Xcode refuse, l'adhésion Apple Developer est nécessaire pour cette capacité |
| Pas de score / « Données inaccessibles » | Réglages › Santé › Accès aux données › Adaptive Coach › tout activer ; déverrouillez l'iPhone et ouvrez l'app |
| Pas de notification à l'heure du réveil | Normal par moments : iOS décide quand l'app peut tourner en arrière-plan. Le rappel de secours arrive à l'heure choisie (Profil) |
| La montre demande d'ouvrir l'iPhone | Le contexte (profil, 90 jours de mesures) vient de l'iPhone : ouvrez l'app iPhone une fois (Bluetooth activé), patientez une minute, puis touchez ↻ sur la montre |
| Adaptive Coach absent des réglages du bouton Action | Ouvrez l'app une fois sur la montre, redémarrez la montre ; l'app doit être installée sur la montre (pas seulement l'iPhone) |
| Notification du matin tardive sur la montre | Normal par moments : watchOS limite les réveils en arrière-plan. Ajoutez une complication Adaptive Coach sur votre cadran (budget accru) ; le rappel de secours arrive à l'heure choisie |
| L'app montre n'apparaît pas | App Watch de l'iPhone › Mon Apple Watch › Apps disponibles › Installer |
| Erreur de compilation | Copiez le message (fichier + ligne) depuis l'onglet ⚠️/❌ de Xcode ou le journal GitHub Actions et envoyez-le moi |

---

## F. Mettre à jour
- **Mac** : récupérez la nouvelle version du dossier et refaites ▶︎ (les données sont conservées).
- **TestFlight** : relancez le workflow ; TestFlight propose la mise à jour.
