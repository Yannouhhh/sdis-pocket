# Adaptive Coach

Coach de préparation physique **iPhone + Apple Watch** pour sapeur-pompier : analyse de récupération à partir d'Apple Santé,
séance quotidienne adaptée, programme périodisé sur plusieurs semaines, musculation suivie au poignet.
**100 % local**, sans abonnement ni IA externe.

> Les scores sont des estimations à visée d'entraînement, **pas des diagnostics médicaux**.

- Installation pas à pas : [GUIDE_INSTALLATION.md](GUIDE_INSTALLATION.md)
- Méthode de calcul et limites techniques : [METHODE.md](METHODE.md)
- Optimisations Apple Watch Ultra 3 (API, réglages, limites) : [APPLE_WATCH_ULTRA.md](APPLE_WATCH_ULTRA.md)

## Nouveautés V2 — Apple Watch Ultra

| Domaine | Contenu |
|---|---|
| Montre autonome | Le matin, la montre lit la nuit, calcule récupération et séance (même moteur que l'iPhone) et notifie, sans iPhone |
| Bouton Action | `StartWorkoutIntent` : « Séance du jour » ou « Course extérieure » ; pause / reprise pendant la séance |
| Contrôles, Smart Stack | Contrôle « Séance du jour » (watchOS 26) ; widget mis en avant le matin (RelevanceKit) |
| Course | GPS et tracé dans Santé, allure, distance, tours au km, puissance, foulée, contact au sol, oscillation, cadence |
| Interface | Fond noir, orange international, anneaux à dégradé, pages verticales, mode Toujours activé |
| Objectifs | Force, hypertrophie, endurance, VO2 max (méthode 4 × 4), préparation opérationnelle, composition corporelle |
| Adaptation | Bilans hebdomadaires et mensuels : assiduité, charge, récupération, 1RM, VO2 max → volume ±, plafond d'intensité, allègement anticipé, variante si stagnation, accent du mois |
| Surentraînement | 6 signaux (VFC, FC de repos, récupération, sommeil, ratio de charge, monotonie) → vigilance ou allègement automatique |
| Questionnaire | Expérience, 1RM connus (amorçage des charges), tractions, pompes, 5 km, zones fragiles |
| Import Santé | 12 mois d'historique : rythme, VO2 max, FC de repos, VFC, sommeil → niveau et sports suggérés |

## Fonctionnalités de la V1

| Domaine | Contenu |
|---|---|
| Données Santé | Sommeil et phases, VFC (SDNN), FC de repos, FC de marche, récupération FC 1 min, fréquence respiratoire, température poignet, SpO₂, VO2 max, entraînements (FC, distance, énergie, score d'effort Apple), énergie active, pas, minutes d'exercice, poids |
| Références | Moyenne ± écart-type sur 7, 28 et 90 jours (jour évalué exclu) |
| Indicateurs | Récupération /100 (avec composantes et poids affichés), énergie disponible, fatigue, charge (sRPE, EWMA aiguë/chronique, ratio A/C, monotonie), progression cardio (VO2 max, FC repos, efficacité de course), progression musculaire (1RM estimé, volume par groupe), records |
| Confiance | Niveau faible / moyen / élevé selon les données disponibles et l'ancienneté des références ; poids redistribués si une donnée manque |
| Coach | Règles explicites : maladie → repos ; douleur → exclusion des exercices de la zone ; garde (jour, veille, lendemain de nuit) ; récupération ; muscles sollicités < 48 h ; ratio de charge ; matériel ; temps disponible |
| Programme | Cycles de 12 semaines : Fondation → Développement → Intensification, 3 semaines progressives + 1 allégée ; modèle hebdomadaire de 2 à 6 séances |
| Séances | Endurance, fractionné, seuil, sortie longue (course / vélo / rameur), musculation full body / haut / bas, circuit opérationnel, escaliers lestés, préhension & gainage, mobilité, récupération active, repos |
| Musculation | Exercices, séries, répétitions, charge recommandée (double progression + RIR), récupération, RPE/RIR, alternatives ; saisie sur iPhone ou montre |
| Apple Watch | App autonome pendant la séance (HKWorkoutSession), Couronne digitale pour les charges, RIR, minuteur de récupération avec haptique, cardio guidé par zones, envoi vers l'app Exercice (WorkoutKit), complications |
| iPhone | Tableau de bord, bilan du matin, programme de la semaine, gardes, tendances (Swift Charts), records, historique, widgets, Activité en direct, raccourcis Siri |

## Architecture

```
AdaptiveCoach/
├── AdaptiveCoach.xcodeproj      4 cibles : app iPhone, app montre, widgets iPhone, complications
├── Package.swift                Tests du moteur hors Xcode (`swift test`)
├── Shared/
│   ├── Core/                    Moteur pur Swift (Foundation) : modèles, références, charge, récupération,
│   │                            progression, exercices, périodisation, coach, adaptation, import d'historique,
│   │                            pipeline commun iPhone / montre
│   ├── UI/                      Thème, anneau de score, instantané partagé (App Group)
│   ├── Platform/                HealthKit, WatchConnectivity, notifications, WorkoutKit
│   ├── LiveActivity/            Attributs ActivityKit
│   ├── Intents/                 Intent « Séance du jour » (contrôles iPhone et montre)
│   └── Widget/                  Widget / complication / contrôle partagés
├── iOS/                         App iPhone (SwiftUI, SwiftData, App Intents, tâches de fond)
├── Watch/                       App watchOS : coach autonome du matin, bouton Action, musculation, course GPS
├── Widgets/                     Extension WidgetKit iPhone + Activité en direct
├── WatchWidgets/                Extension complications watchOS
├── Config/                      Info.plist complémentaires et entitlements
├── tools/genproj.py             Générateur du projet Xcode (à relancer seulement pour ajouter un dossier ou une cible)
└── Tests/CoreTests/             39 tests unitaires du moteur
```

Les dossiers sont « synchronisés » (Xcode 16+) : tout fichier ajouté dans un dossier est compilé automatiquement par les cibles concernées.
