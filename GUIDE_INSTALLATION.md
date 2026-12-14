# SDIS Pocket — Guide d'installation sur iPhone

Ce guide part de zéro : aucune connaissance en développement n'est nécessaire.
Durée estimée : 45 min à 1 h 30 la première fois (surtout le téléchargement de Xcode).

---

## 0. Ce qu'il vous faut

| Élément | Détail |
|---|---|
| Un **Mac** | Indispensable : une app iPhone ne peut être compilée que sur Mac. macOS récent (Sequoia 15.6 ou Tahoe 26). |
| **Xcode 26** (ou plus récent) | Gratuit sur le Mac App Store (~15 Go). |
| Un **identifiant Apple** | Celui de votre iPhone convient. |
| Votre **iPhone** sous **iOS 26** ou plus | + son câble USB (USB-C ou Lightning). |
| (Facultatif) Compte **Apple Developer** payant | 99 €/an. Voir l'étape 7. |

> Pour l'IA facultative (Apple Intelligence) : iPhone 15 Pro ou plus récent, avec Apple Intelligence activé. Sans cela, **toute l'application fonctionne**, seule l'IA est indisponible.

---

## 1. Installer Xcode

1. Sur le Mac, ouvrez l'**App Store**, cherchez **Xcode**, cliquez **Obtenir**.
2. Ouvrez Xcode une première fois et acceptez l'installation des composants.
3. Si Xcode propose de télécharger la plateforme **iOS**, acceptez.

## 2. Ajouter votre identifiant Apple à Xcode

1. Xcode › menu **Xcode › Réglages… (Settings)** › onglet **Comptes (Accounts)**.
2. Cliquez **+** › **Apple Account** › connectez-vous.
3. Une équipe « *Votre nom (Personal Team)* » apparaît : c'est suffisant.

## 3. Ouvrir le projet

1. Décompressez `SDISPocket.zip` (double-clic), par exemple dans **Documents**.
2. Ouvrez le dossier `SDISPocket` et **double-cliquez sur `SDISPocket.xcodeproj`**.
3. Patientez quelques secondes que Xcode indexe le projet.

## 4. Configurer la signature (une seule fois)

1. Dans la colonne de gauche, cliquez sur l'icône bleue **SDISPocket** (tout en haut).
2. Au centre, sélectionnez la cible **SDISPocket** sous *TARGETS*, puis l'onglet **Signing & Capabilities**.
3. Cochez **Automatically manage signing**.
4. Dans **Team**, choisissez votre équipe (*Personal Team*).
5. **Bundle Identifier** : laissez `fr.yannouh.sdispocket`. Si Xcode affiche une erreur
   « *not available* », remplacez-le par un identifiant unique, ex. `fr.votrenom.sdispocket2`.

## 5. Préparer l'iPhone

1. Branchez l'iPhone au Mac avec le câble, déverrouillez-le, touchez **Se fier à cet ordinateur**.
2. Activez le **mode développeur** : iPhone › **Réglages › Confidentialité et sécurité › Mode développeur** › activer, puis redémarrez l'iPhone et confirmez.
   *(L'option n'apparaît qu'après avoir branché l'iPhone à Xcode une première fois.)*

## 6. Compiler et installer

1. En haut de la fenêtre Xcode, à côté de *SDISPocket*, cliquez sur la destination et choisissez **votre iPhone** (pas un simulateur).
2. Cliquez sur le bouton **▶︎ (Run)** ou faites **⌘R**.
3. Première fois seulement : si l'iPhone affiche « *Développeur non approuvé* » :
   iPhone › **Réglages › Général › VPN et gestion de l'appareil** › votre identifiant › **Faire confiance**.
4. Relancez ▶︎. L'application s'ouvre sur l'iPhone. Vous pouvez ensuite débrancher le câble.

> **Tester sans iPhone** : choisissez un simulateur (ex. *iPhone 17 Pro*) comme destination. Le scanner et Face ID ne fonctionnent pas dans le simulateur.

### En cas d'erreur de compilation
Le code n'a pas pu être compilé dans mon environnement de travail (il faut un Mac). Si Xcode affiche des erreurs rouges :
1. Cliquez sur l'icône ⚠️ / ❌ dans la colonne de gauche (*Issue navigator*, ⌘5).
2. Faites une **capture d'écran** ou copiez le message (clic droit › *Copy*) avec le nom du fichier et la ligne.
3. Envoyez-le moi : je vous fournis la correction exacte.

## 7. Durée de validité de l'installation

| Compte | Validité de l'app sur l'iPhone |
|---|---|
| Identifiant Apple gratuit | **7 jours** : rebranchez l'iPhone et refaites ▶︎ (vos données sont conservées). |
| Apple Developer (99 €/an) | **1 an**, + TestFlight possible, + iCloud et widgets (V2). |

> Vos données restent dans l'iPhone tant que vous ne **supprimez pas** l'application. Exportez régulièrement une sauvegarde (Profil › Exporter une sauvegarde complète).

---

## 8. Premiers pas dans l'application

1. **Profil** : saisissez votre prénom, le nom de votre SDIS, son logo ; activez **Face ID** et les **rappels**.
2. **Bibliothèque › +** : *Importer des fichiers* (PDF, Word, Excel, images…) ou *Scanner un document*.
   Depuis une autre app (Mail, Fichiers, Safari…) : **Partager › SDIS Pocket**.
3. Appui long ou balayage sur un document : favori, infos (catégorie, statut, version, mots-clés), révisions, suppression.
4. Ouvrez un PDF : recherche 🔍, surlignage (sélectionnez du texte par appui long puis touchez le surligneur), notes, gomme.
5. Menu **•••** d'un document › **Générer des révisions** : flashcards, QCM et fiche, à **vérifier** avant usage.
6. **Révisions** : flashcards (répétition espacée), QCM, examen blanc chronométré, « Mes erreurs », fiches personnelles.
7. **Assistant** : posez une question ; il cite le document, la version et la page. Sans IA, il affiche les extraits exacts.

---

## 9. Architecture du projet (pour les évolutions)

```
SDISPocket/
├── SDISPocket.xcodeproj        Projet Xcode (dossiers synchronisés : tout fichier ajouté est compilé)
├── Config/Info.plist           Types de documents (menu Partager), chiffrement
└── SDISPocket/
    ├── App/                    Point d'entrée, onglets, navigation, réglages, haptique
    ├── Models/                 SwiftData : documents, dossiers, catégories, paquets, cartes, QCM, séances, fiches
    ├── Services/               Stockage, import, OCR (Vision), recherche, génération, IA embarquée,
    │                           sauvegarde, notifications, Face ID, impression
    ├── ViewModels/             Logique MVVM (bibliothèque, lecteur PDF, séances, assistant)
    ├── Views/                  Écrans SwiftUI par onglet + composants réutilisables (Theme.swift)
    └── Assets.xcassets         Icône et couleur d'accent
```

**Confidentialité** : base SwiftData locale avec CloudKit explicitement désactivé, fichiers chiffrés par iOS
(*Data Protection complete*), aucune requête réseau dans le code, IA uniquement embarquée et désactivée par défaut.
