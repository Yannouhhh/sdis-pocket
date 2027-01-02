# Adaptive Coach — Installation sur iPhone et Apple Watch

## 0. Choisir sa méthode

| | **A. Avec un Mac (Xcode)** | **B. Sans Mac, gratuit (Sideloadly)** | **B bis. Sans Mac, payant (TestFlight)** |
|---|---|---|---|
| Matériel | Mac avec Xcode 26 | **Un PC Windows** (ou un Mac sans Xcode) + câble USB | Aucun ordinateur obligatoire |
| Compilation | Sur votre Mac | **Par GitHub Actions** (Mac hébergé, gratuit pour ce dépôt public) | Par GitHub Actions |
| Compte Apple | Identifiant Apple gratuit possible | **Identifiant Apple gratuit** | Apple Developer Program (99 €/an) |
| Validité | 7 jours (gratuit) | **7 jours, à re-signer** (données conservées) | 90 jours par build |
| App montre | Fiable | **Probable mais non garantie** (voir B6) | Fiable |

> **Recommandation :** sans Mac et sans payer, suivez la **méthode B**. Ses limites viennent d'Apple et de l'outil tiers, pas de l'app : relisez **B6** avant de commencer.
> SideStore / AltStore restent déconseillés : ils n'installent pas les apps Apple Watch.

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

## B. Installation sans Mac et gratuite (GitHub Actions + Sideloadly)

Principe : un Mac de GitHub compile l'app à chaque modification et publie deux fichiers `.ipa` ; **Sideloadly**, sur un PC Windows,
les signe avec **votre identifiant Apple gratuit** et les installe sur l'iPhone par câble ; l'app montre suit automatiquement.

### B1. Récupérer le fichier IPA (sur le PC)
1. Ouvrez la page GitHub du dépôt › **Releases** › **Adaptive Coach — installation sans Mac** (tag `adaptive-coach-sideload`).
2. Téléchargez **`AdaptiveCoach-gratuit.ipa`** (app iPhone + app montre, sans widgets ni complications).
   - Pourquoi « gratuit » : un identifiant Apple gratuit n'autorise que **3 apps actives** par appareil, **extensions comprises**.
     La version complète en contient 4 (iPhone, montre, widgets, complications) et serait refusée.
   - `AdaptiveCoach-complet.ipa` n'est utile qu'avec un compte payant.
3. Si la Release n'existe pas encore : onglet **Actions › Adaptive Coach** › dernière exécution réussie › section *Artifacts* › `adaptive-coach-ipa` (ZIP à décompresser).

### B2. Préparer le PC Windows (une seule fois)
1. Installez **iTunes** et **iCloud** depuis le **site d'Apple** (versions « Windows sans Microsoft Store » ; les versions du Microsoft Store ne fonctionnent pas avec Sideloadly).
2. Installez **Sideloadly** depuis son site officiel, `sideloadly.io` (gratuit ; méfiez-vous des sites copies).
3. Conseillé : créez un **identifiant Apple secondaire** dédié à la signature (Sideloadly se connecte aux serveurs d'Apple avec ; l'authentification à deux facteurs est gérée).

### B3. Préparer l'iPhone et la montre
1. Branchez l'iPhone en USB, déverrouillez-le, touchez **Se fier à cet ordinateur**. Il doit apparaître dans iTunes.
2. Apple Watch jumelée, déverrouillée, au poignet, Bluetooth actif.

### B4. Installer
1. Sideloadly : glissez `AdaptiveCoach-gratuit.ipa` dans la fenêtre, choisissez votre iPhone, saisissez votre identifiant Apple, **Start**.
   Saisissez le code à deux facteurs si demandé. En fin d'opération : « Done ».
2. iPhone › **Réglages › Confidentialité et sécurité › Mode développeur** › activer › redémarrer › confirmer
   (l'option apparaît après la première installation).
3. iPhone › **Réglages › Général › VPN et gestion de l'appareil** › votre identifiant › **Faire confiance**.
4. Montre › **Réglages › Confidentialité et sécurité › Mode développeur** › activer › redémarrer (nécessaire pour lancer une app signée par un compte de développement).
5. Si l'app n'est pas sur la montre : app **Watch** de l'iPhone › **Mon Apple Watch** › *Apps disponibles* › **Adaptive Coach › Installer**.
6. Lancez l'app sur l'iPhone et suivez la partie **C**. Vérifiez **Réglages › Santé › Accès aux données › Adaptive Coach** : toutes les catégories doivent apparaître.

### B5. Tous les 7 jours
L'app cesse de s'ouvrir quand la signature expire. Rebranchez l'iPhone et refaites **B4 étape 1** avec le même identifiant Apple
(dans Sideloadly, l'option de rafraîchissement automatique peut le faire tant que le PC et l'iPhone sont sur le même réseau).
**Vos données sont conservées** si vous réinstallez par-dessus, sans supprimer l'app.

### B6. Limites à connaître (faits, puis incertitudes)
**Faits (règles Apple pour un identifiant gratuit) :** validité 7 jours ; 3 apps actives par appareil, extensions comprises ;
nombre limité d'identifiants d'app créés par semaine ; pas de TestFlight. Dans la version « gratuit », pas de widgets iPhone,
pas de complications, pas de commande (Centre de contrôle / Smart Stack) ; la Live Activity ne s'affiche pas. Le bouton Action,
le suivi GPS, la récupération du matin calculée sur la montre et les notifications restent présents dans l'app.

**Incertitudes (non vérifiables sans essai sur vos appareils) :**
- **App montre** : selon les versions, Sideloadly conserve et re-signe l'app montre, ou la retire. Si elle manque après B4 étape 5,
  essayez une autre version de Sideloadly (des retours indiquent que la 0.70.x la conserve et que la 0.72 la retire).
- **HealthKit** : la documentation Apple ne permet pas de confirmer publiquement que les comptes gratuits obtiennent HealthKit hors Xcode.
  Le fichier IPA embarque les droits HealthKit ; si Adaptive Coach n'apparaît pas dans **Réglages › Santé › Accès aux données**,
  l'app fonctionnera seulement en mode « données insuffisantes » (recommandations prudentes, check-in manuel).
  Dans ce cas, seules les méthodes A ou B bis permettent HealthKit.
- **Livraison en arrière-plan** HealthKit : si le droit est retiré à la signature, la notification du matin arrivera
  au plus tard à l'heure de secours choisie.

### B7. Si Adaptive Coach n'apparaît pas dans Réglages › Santé : réinstaller avec xcross
Cause (constatée) : Sideloadly signe l'app **sans demander à Apple d'activer HealthKit** sur l'identifiant d'app ; iOS bloque alors toute lecture Santé.
**xcross** (gratuit, Windows/Linux, sans Mac) lit les droits embarqués dans l'IPA (HealthKit, App Group) et les **active** sur l'identifiant d'app avant de signer ; un essai publié sur iPhone réel avec un identifiant Apple gratuit confirme que HealthKit fonctionne.

1. Désinstallez la version Sideloadly (appui long › Supprimer l'app) : les identifiants d'app seront différents.
2. PowerShell (sans droits administrateur) :
   `irm https://raw.githubusercontent.com/arxdeus/xcross/main/install.ps1 | iex` — puis fermez et rouvrez PowerShell.
3. `xcross setup` : installe les outils manquants (il demande avant). iTunes et iCloud du site d'Apple restent nécessaires.
4. `xcross auth --apple-id votre@adresse` : mot de passe puis code à deux facteurs (identifiant Apple secondaire conseillé ;
   xcross utilise un service tiers « anisette » pour simuler un appareil Apple — votre mot de passe n'y est pas envoyé selon sa documentation).
5. iPhone branché et déverrouillé. Sous iOS 17 ou plus, dans un PowerShell **administrateur** : `xcross tunnel` (laissez-le ouvert).
6. Dans un autre PowerShell : `xcross install C:\Users\VOUS\Downloads\AdaptiveCoach-iphone.ipa`
   (choix de l'identifiant : **1**, préfixé). xcross ne sait pas signer une app Apple Watch intégrée
   (« unsupported nested code directory "Watch" ») : utilisez la version **iPhone seule** de la Release.
   Si le serveur anisette par défaut renvoie une erreur 502 : testez les serveurs de la liste SideStore
   (github.com/SideStore/anisette-servers) et ajoutez `--anisette-url https://…` à `xcross auth`, puis
   `$env:XCROSS_ANISETTE_URL = "https://…"` avant `xcross install`.
7. Ouvrez l'app › étape Apple Santé › « Autoriser et importer » : **la fenêtre Santé doit s'afficher**.

**Constaté (décembre 2026) :** xcross refuse l'app Apple Watch intégrée ; Sideloadly, avec un identifiant Apple gratuit,
la retire volontairement (« Watch apps are currently supported for paid developer accounts only »). **Avec un compte gratuit
et sans Mac, l'app Adaptive Coach ne peut donc pas être installée sur la montre.** La notification du matin est alors calculée
par l'iPhone et relayée sur la montre ; le cardio guidé passe par l'app Exercice (WorkoutKit).

**Renouvellement (tous les 7 jours) : utilisez xcross, pas Sideloadly.** Constaté (janvier 2027) : après expiration,
l'identifiant d'app gratuit est recréé **sans HealthKit** et une réinstallation Sideloadly donne « droit HealthKit ABSENT ».
`xcross install …\AdaptiveCoach-iphone.ipa` (choix **1**) réactive HealthKit à chaque fois et met à jour l'app en place
(même identifiant : données conservées, pas besoin de désinstaller). Vérifiez ensuite Profil › *Diagnostic Apple Santé*.

**Procédure de renouvellement qui a fonctionné (janvier 2027) :**
1. iPhone branché, déverrouillé, « Se fier » accepté. Nouveau PowerShell **normal** :
   `Remove-Item Env:XCROSS_ANISETTE_URL -ErrorAction SilentlyContinue` puis
   `xcross install C:\Users\VOUS\Downloads\AdaptiveCoach-iphone.ipa` (choix **1**).
   Le tunnel (`xcross tunnel`) n'a pas été nécessaire.
2. Attendu : « Enabled the HEALTHKIT capability » puis « Launched ».
3. Si xcross signale une session expirée ou « Apple Developer services are unreachable » :
   `xcross update`, puis `xcross auth clean` et `xcross auth --apple-id votre@adresse` **avec le serveur par défaut**
   (mac-ani.jkcoxson.com), puis relancer l'étape 1.
4. Serveurs anisette publics instables : un serveur peut casser la connexion (`HandshakeException`,
   `StartProvisioningError`, HTTP 401). Ne multipliez pas les tentatives de connexion dans la même soirée
   (risque de verrouillage du compte Apple) ; un seul autre serveur, sinon réessayez plus tard.


---

## B bis. Installation sans Mac, payante (TestFlight)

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

## C. Premier lancement (toutes les méthodes)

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
| Sideloadly : « Maximum number of apps » / limite d'apps | Utilisez `AdaptiveCoach-gratuit.ipa` ; supprimez les autres apps installées avec le même identifiant Apple gratuit |
| Sideloadly : erreur de connexion / 2FA | Mettez Sideloadly à jour, vérifiez que iTunes et iCloud viennent du site d'Apple, réessayez avec un identifiant Apple secondaire |
| Adaptive Coach absent de Réglages › Santé, aucune fenêtre Santé | Droit HealthKit retiré par la signature (Sideloadly) : réinstallez avec xcross (B7) |
| L'app ne s'ouvre plus (après 7 jours) | Signature expirée : refaites B4 étape 1, sans supprimer l'app |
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
- **Sideloadly** : téléchargez le nouvel IPA de la Release et refaites B4 étape 1 (données conservées).
- **TestFlight** : relancez le workflow ; TestFlight propose la mise à jour.
