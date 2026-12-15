# Adaptive Coach — Méthode, sources de données et limites techniques

Ce document distingue **les faits** (ce que les API Apple permettent), **les hypothèses** (choix de modélisation)
et **les recommandations** d'usage.

## 1. Faits : ce que permettent les API Apple

| Besoin | API | Ce qui est possible | Limite réelle |
|---|---|---|---|
| Lire les données Santé | HealthKit | Lecture après autorisation par catégorie, historique complet | L'app ne sait jamais si une lecture a été refusée (la donnée paraît simplement absente) ; **base Santé illisible quand l'iPhone est verrouillé** |
| Être réveillé quand le sommeil arrive | `HKObserverQuery` + `enableBackgroundDelivery` (entitlement *background-delivery*) | iOS réveille l'app quand de nouvelles données (sommeil, VFC, FC repos) sont écrites | Fréquence et délai **non garantis** ; souvent quand la montre se synchronise au réveil, parfois plus tard |
| Calcul en arrière-plan | `BGAppRefreshTask` | Demande d'exécution « pas avant » une heure donnée | iOS choisit le moment réel (usage, batterie) ; peut ne pas s'exécuter |
| Notification au réveil | Notifications locales | Notification immédiate quand l'app est réveillée + **rappel de secours programmé** à l'heure choisie | Pas de déclencheur « au réveil » dans iOS ; pas de serveur push (choix de confidentialité) |
| Notification sur la montre | Relais automatique iPhone → montre | La notification iPhone s'affiche sur la montre si l'iPhone est verrouillé et la montre portée ; les actions de la catégorie ouvrent l'app montre | Si l'iPhone est déverrouillé et utilisé, elle s'affiche sur l'iPhone |
| Envoyer des séances à l'app Exercice | WorkoutKit (`CustomWorkout`, `WorkoutScheduler`) | Échauffement, blocs travail/récupération, alertes de zone cardiaque, séances programmées | Uniquement les activités acceptées par `CustomWorkout.supportsActivity` (course, vélo, rameur…) ; **pas de musculation détaillée** (séries/charges) → app dédiée sur la montre |
| Séance sur la montre | `HKWorkoutSession` + `HKLiveWorkoutBuilder` | App active poignet baissé, FC en direct, haptique, enregistrement dans Santé et anneaux | — |
| Synchronisation iPhone ⇄ montre | WatchConnectivity | Contexte (séance du jour) + file garantie (séances réalisées) | Pas de temps réel garanti si l'iPhone est hors de portée |
| Complications / widgets | WidgetKit | Score et séance du jour ; rechargés à chaque calcul | Rafraîchissement limité par le système (budget) |
| Activité en direct | ActivityKit | Série en cours et compte à rebours sur écran verrouillé / Dynamic Island / Smart Stack montre (watchOS 11) | Démarrage uniquement depuis l'app iPhone au premier plan (pas de push) |
| Score d'effort | `workoutEffortScore`, `estimatedWorkoutEffortScore` | Lus pour pondérer la charge | watchOS 11+ ; estimation Apple seulement pour certaines activités |

**Conséquence assumée :** la notification « au réveil » est *au mieux* immédiate après la synchronisation du sommeil, *au pire* au rappel de secours
(dont le contenu invite à ouvrir l'app pour le calcul complet). Aucune promesse d'horaire exact n'est faite.

## 2. Hypothèses de modélisation (transparentes et modifiables dans `Shared/Core`)

### Références individuelles
- Fenêtres 7, 28 et 90 jours, **jour évalué exclu**. Référence principale : 28 j si ≥ 10 valeurs, sinon 90 j.
- VFC transformée en logarithme (ln SDNN), pratique courante pour stabiliser la distribution.
- Écart-type plancher (VFC 0,06 ln ; FC repos 1,5 bpm ; sommeil 0,4 h…) pour éviter des z-scores extrêmes.

### Score de récupération (0–100)
| Composante | Poids | Sous-score |
|---|---|---|
| VFC nocturne vs référence | 30 % (15 % si moyenne 3 j faute de mesure) | 65 + 17 × z |
| Sommeil | 30 % | 60 % durée / besoin, 20 % efficacité, 20 % sommeil profond + paradoxal ; pénalité de dette sur 3 nuits |
| FC de repos vs référence | 20 % | 65 − 17 × z |
| Charge récente | 20 % | 90 si ratio A/C ≤ 1, décroissant au-delà ; −15 si séance d'hier > 2× la moyenne |

- Poids redistribués sur les composantes disponibles.
- Signaux inhabituels (FC repos z ≥ 2, fréquence respiratoire z ≥ 2, température poignet ≥ +0,6 °C) : −8 chacun (max −16) et alerte.
- Bilan du matin : 20 % du score. Maladie déclarée : plafond 25. Douleur ≥ 7/10 : plafond 40.
- Sortie de garde de nuit : plafond 65 (0 intervention), 55 (1–2), 45 (≥ 3).
- **Confiance** = 60 % couverture des données du jour + 30 % fiabilité des références + 10 % bilan rempli.

### Énergie disponible (inspirée du principe « réservoir », pas de Body Battery)
Matin = 60 % récupération + 40 % sommeil, puis −2,2/h d'éveil, −charge du jour/12, −énergie active hors séance/50.
Estimation volontairement simple : l'Apple Watch ne fournit pas de mesure de stress continue exploitable par une app tierce.

### Fatigue (0–100)
40 % rapport fatigue aiguë / forme de fond (EWMA 7 j / 42 j), 25 % dette de sommeil, 20 % tendance VFC 7 j, 15 % courbatures déclarées.

### Charge d'entraînement
- Séance : durée × intensité RPE (méthode sRPE de Foster). Intensité : RPE saisi > score d'effort Apple > % FC de réserve (Karvonen) > valeur par sport.
- Ratio aigu/chronique par EWMA 7/28 j (affiché seulement après 21 jours d'historique). Zones indicatives : < 0,8 sous-charge ; 0,8–1,3 progression ; > 1,5 pic.
  *Le ratio A/C est un repère discuté dans la littérature : il module la séance mais ne « prédit » pas les blessures.*

### Programme et coach
- Cycle de 12 semaines : Fondation (8–12 reps, endurance, seuil) → Développement (6–8 reps, intervalles 3 min Z4) → Intensification (4–6 reps, 30–60 s Z5, circuits).
- Chaque bloc : semaines 1–3 progressives, semaine 4 allégée. Exercices stables dans un bloc.
- Ordre des règles du coach : choix manuel → maladie → douleur ≥ 7 → récupération < 35 → données insuffisantes → disponibilité → garde du jour → lendemain de garde de nuit →
  semaine terminée → 3 jours chargés ou récupération limitée (si marge dans la semaine) → créneau prioritaire compatible (récupération, ratio de charge, garde le lendemain,
  muscles < 48 h, temps) → repli endurance facile.
- Modulation : récupération correcte → volume −20 %, RIR +1 ; limitée → volume −35 %, zone ≤ 2 ; veille de garde → volume ≤ 85 %.
- Charges : double progression avec RIR (toutes les séries au haut de la fourchette avec le RIR cible → +1 incrément ; série sous la fourchette → −5 % ; reprise après 21 j → −10 %).
- Zones cardio : % de FC de réserve (Z1 50–60, Z2 60–70, Z3 70–80, Z4 80–90, Z5 90–100). FC max saisie ou Tanaka (208 − 0,7 × âge).

## 3. Recommandations d'usage
1. Portez la montre la nuit : sans VFC ni FC de repos nocturnes, la confiance reste faible.
2. Faites le bilan du matin : c'est le seul moyen de signaler douleur, maladie et temps disponible.
3. Notez honnêtement RIR et RPE : ce sont eux qui pilotent la progression des charges.
4. Mesurez votre FC max réelle (test encadré) et saisissez-la : les zones seront plus justes qu'avec la formule.
5. Les tests d'aptitude et le suivi médical du SDIS restent la référence pour l'aptitude opérationnelle.

## 4. Pistes V2
- Calcul sur la montre (données de la nuit disponibles au poignet déverrouillé) pour une notification plus fiable au réveil.
- Écriture du RPE comme score d'effort Apple (`relateWorkoutEffortSample`).
- Tests physiques périodiques (Luc Léger, tractions, gainage) pour recalibrer le programme.
- Plan de semaine modifiable par glisser-déposer, export PDF.
