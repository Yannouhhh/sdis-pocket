# Adaptive Coach sur Apple Watch Ultra 3

Ce document liste ce que l'app exploite sur l'Ultra 3, l'API Apple utilisée pour chaque fonction et sa limite réelle.
Il sépare trois choses : les **faits vérifiés** (documentation Apple et forums développeurs Apple), les **choix d'implémentation** et les **limites** à connaître.

Version minimale : **watchOS 26** (installé d'origine sur l'Ultra 3), avec un iPhone sous iOS 26 pour l'appairage. L'app iPhone fonctionne à partir d'iOS 18.

## 1. Fonctions et API

| Fonction | API Apple | Ce que fait l'app | Limite vérifiée |
|---|---|---|---|
| **Séance du matin calculée sur la montre** | HealthKit sur watchOS : `HKObserverQuery` + `enableBackgroundDelivery` (entitlement *background-delivery*), `WKApplicationRefreshBackgroundTask` | Quand la nuit est enregistrée, la montre lit le sommeil, la VFC, la FC de repos, la température et la respiration. Elle calcule la récupération et la séance avec le même moteur que l'iPhone, puis publie la notification sur la montre, sans l'iPhone. | Sur watchOS, la plupart des types sont livrés **au mieux toutes les heures**, et ces réveils partagent un **budget d'environ 4 par heure** (avec une complication sur le cadran actif). L'heure n'est donc **pas garantie**. Une notification de secours est programmée à l'heure choisie. |
| **Contexte complet sur la montre** | WatchConnectivity `transferFile` | L'iPhone envoie à la montre : profil, 90 jours de mesures et de séances, gardes, bilans d'adaptation. Ensuite, la montre fonctionne seule. | La montre ne garde qu'un historique Santé court. Les références sur 90 jours viennent donc de l'iPhone, qui doit avoir été ouvert au moins une fois. |
| **Bouton Action, 1er appui** | App Intents `StartWorkoutIntent` (styles « Séance du jour » et « Course extérieure ») | Démarre directement la séance recommandée, ou une course libre GPS. | Cette API ne sert **qu'au bouton Action de l'Ultra** : ni Siri, ni Raccourcis. Elle nécessite le mode d'arrière-plan `workout-processing`. Vous devez choisir l'app dans Réglages. |
| **Bouton Action pendant la séance** | `PauseWorkoutIntent`, `ResumeWorkoutIntent` | Appuyer sur Action et le bouton latéral met en pause ou reprend la séance (minuteurs inclus). | — |
| **Contrôle « Séance du jour »** | `ControlWidget` (watchOS 26) | Disponible dans le Centre de contrôle, dans la Smart Stack et sur le bouton Action (et dans le Centre de contrôle de l'iPhone). | Nouvelle API watchOS 26. Un dysfonctionnement d'affichage ou de clic est signalé sur les forums Apple. |
| **Smart Stack** | RelevanceKit : `relevance()` + `RelevantContext.date(interval:kind:)` | Le widget « Récupération et séance » est signalé comme pertinent chaque matin, de 5 h à 10 h 30. | C'est une **indication** : watchOS décide seul de l'affichage. RelevanceKit ne fonctionne que sur watchOS. |
| **Complications** | WidgetKit (circulaire, rectangulaire, coin, ligne) | Score avec jauge colorée, séance du jour, durée et intensité. | Rafraîchissement soumis au budget du système. L'app recharge à chaque calcul. |
| **GPS et course** | `HKWorkoutSession`, `HKLiveWorkoutBuilder`, `HKWorkoutRouteBuilder`, CoreLocation | Distance, allure, tours automatiques au km (vibration) et tours manuels. Le tracé est enregistré dans Santé. | Précision selon le ciel dégagé. Le GPS n'est activé qu'en séance extérieure. |
| **Dynamique de course** | `runningPower`, `runningSpeed`, `runningStrideLength`, `runningGroundContactTime`, `runningVerticalOscillation` | Puissance, foulée, contact au sol, oscillation, cadence, en direct. | Données produites par watchOS uniquement en course extérieure. Elles peuvent manquer les premières minutes. |
| **Capteurs cardiaques** | `HKLiveWorkoutBuilder` (FC), zones de Karvonen | FC en direct, couleur selon la zone, vibration si la FC sort nettement de la zone. | — |
| **Écran toujours activé** | `isLuminanceReduced` (SwiftUI) | Poignet baissé : affichage sobre (minutes au lieu des secondes, couleurs atténuées), mise à jour réduite. | Le système limite la fréquence de rafraîchissement en mode atténué. |
| **Haptique** | `WKInterfaceDevice.play` | Début et fin d'étape, préavis 10 s, fin de récupération, changement d'exercice, tour au km, alerte de zone. | — |
| **Grand écran** | SwiftUI adaptatif (`GeometryReader`) | Anneau de récupération dimensionné sur la largeur, deux jauges en arc, pages verticales (Couronne). | — |
| **Bilan du matin au poignet** | SwiftUI + `transferUserInfo` | Forme, courbatures, sommeil ressenti, maladie, douleur avec intensité réglée à la Couronne. Recalcul immédiat, puis envoi à l'iPhone. | — |
| **Score de sommeil Apple (watchOS 26)** | — | **Non utilisé** : Apple ne fournit **aucune API** pour le lire (réponse d'un ingénieur Apple sur les forums développeurs). L'app calcule sa propre évaluation du sommeil (durée, efficacité, phases, dette sur 3 nuits). | — |

## 2. Déroulé d'un matin type

1. Vous vous réveillez. La montre enregistre la nuit dans Santé.
2. watchOS réveille Adaptive Coach : livraison HealthKit « sommeil » ou rafraîchissement programmé toutes les ~20 min entre 4 h 30 et 12 h.
3. Si la nuit est terminée (au moins 3 h de sommeil, fin aujourd'hui), la montre calcule et notifie : *« Récupération 74/100 · Musculation bas du corps — 50 min, intensité modérée (RPE 7). VFC au-dessus de votre normale… »*.
4. Vous touchez **Démarrer la séance**, ou vous appuyez sur le **bouton Action**.
5. Si watchOS n'a pas réveillé l'app à temps, la notification de secours arrive à l'heure choisie. L'ouvrir déclenche le calcul complet.
6. La montre envoie le résultat à l'iPhone. L'iPhone adopte la même séance et n'envoie pas de seconde notification.

## 3. Réglages à faire sur la montre (une fois)

1. **Ouvrir l'app sur la montre**, puis autoriser Santé, les notifications et la localisation (« Lorsque l'app est active »).
2. **Bouton Action** : Réglages de la montre › **Bouton Action** › Action : **Exercice** › App : **Adaptive Coach** › choisir « Séance du jour ».
   Autre possibilité : Action **Raccourci/Contrôle** › « Séance du jour ».
3. **Complication** : ajoutez une complication Adaptive Coach sur le cadran que vous portez le plus. Cela augmente le budget de réveils en arrière-plan accordé par watchOS.
4. **Smart Stack** : tournez la Couronne depuis le cadran. Le widget remonte le matin, sinon épinglez-le.
5. **Centre de contrôle** : bouton latéral › Modifier › ajoutez « Séance du jour ».
6. **Sommeil** : définissez un horaire de sommeil dans Santé et portez la montre la nuit.
7. Sur l'iPhone : Profil › **« La montre calcule ma séance du matin »** est activé par défaut.

## 4. Ce qui reste sur l'iPhone

- L'import de l'historique Santé (12 mois) et les références sur 90 jours.
- Le calcul des bilans d'adaptation hebdomadaires et mensuels (le résultat est transmis à la montre).
- Les graphiques de progression, les gardes, le questionnaire et les réglages.
- L'envoi des séances cardio à l'app Exercice via WorkoutKit, sur l'iPhone. Sur la montre : « Ouvrir dans Exercice ».

## 5. Sources consultées

- [Apple — Responding to the Action button on Apple Watch Ultra](https://developer.apple.com/documentation/appintents/actionbuttonarticle) ; [StartWorkoutIntent](https://developer.apple.com/documentation/appintents/startworkoutintent) ; [ResumeWorkoutIntent](https://developer.apple.com/documentation/appintents/resumeworkoutintent)
- [Forum Apple — StartWorkoutIntent et Siri (portée limitée au bouton Action)](https://developer.apple.com/forums/thread/798123) ; [Forum Apple — watchOS 26.5 et donation d'intent](https://developer.apple.com/forums/thread/826465) ; [Exemple KhaosT/WatchActionButtonExample](https://github.com/KhaosT/WatchActionButtonExample)
- [Apple — What's new in watchOS 26 (Controls)](https://developer.apple.com/watchos/whats-new) ; [ControlWidget](https://developer.apple.com/documentation/swiftui/controlwidget) ; [Forum Apple — ControlWidget watchOS 26](https://developer.apple.com/forums/thread/789802)
- [Apple — RelevanceKit](https://developer.apple.com/documentation/relevancekit) ; [RelevantContext](https://developer.apple.com/documentation/relevancekit/relevantcontext) ; [TimelineProvider.relevance()](https://developer.apple.com/documentation/widgetkit/timelineprovider/relevance()-7036j) ; [WWDC25 session 334](https://developer.apple.com/videos/play/wwdc2025/334/)
- [Apple — enableBackgroundDelivery](https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery(for:frequency:withcompletion:)) ; [Forum Apple — fréquence de livraison sleepAnalysis](https://developer.apple.com/forums/thread/790004) ; [Forum Apple — budget sur watchOS](https://developer.apple.com/forums/thread/814914)
- [Apple — Running workout sessions](https://developer.apple.com/documentation/healthkit/running-workout-sessions) ; [Creating a workout route](https://developer.apple.com/documentation/healthkit/creating-a-workout-route) ; [runningPower](https://developer.apple.com/documentation/healthkit/hkquantitytypeidentifier/runningpower)
- [Forum Apple — Sleep Score API](https://developer.apple.com/forums/thread/800403) ; [Forum Apple — obtenir le score de sommeil](https://developer.apple.com/forums/thread/799857)
