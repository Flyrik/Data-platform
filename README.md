# Plateforme de données d'un réseau de médiathèques

Projet Data Storage Systems (SQL & NoSQL) – EFREI, groupe 01.
Sujet n°1 : un siège (Paris) et trois sites (Lille, Nantes, Lyon) qui proposent des ateliers.

## Contenu du dépôt

| Dossier | Contenu |
|---|---|
| `Data/` | Les 4 CSV fournis (médiathèques, membres, ateliers, inscriptions) |
| `sql/` | Les scripts Oracle, à lancer dans l'ordre de leur numéro |
| `docs/L1_modele/` | MCD (draw.io + PNG) et `L1_modele.md` : défauts des données, 17 règles de gestion, schéma relationnel |
| `docs/journal_de_bord.md` | Journal de bord du groupe |
| `docs/declaration_IA.md` | Déclaration d'usage de l'IA |

## Prérequis

Oracle Free tourne dans Docker avec le kit du cours `bdd-kit` (conteneur `oracle-bdd`, service `FREEPDB1`).

Avant de lancer les scripts, copier le dossier `Data/` de ce dépôt dans `1-oracle-mysql/scripts/` du kit. Le conteneur le voit alors sous `/scripts/Data`. Respecter la majuscule : Linux distingue `Data` et `data`.

## Ordre d'exécution

| # | Script | Compte | Rôle |
|---|---|---|---|
| 1 | `sql/00_prerequis_system.sql` | `system` | Crée le DIRECTORY `dir_csv` vers `/scripts/Data` et donne le droit de lecture à `club`. Une seule fois. |
| 2 | `sql/01_L1_creation.sql` | `club` | Crée les 6 tables et leurs 45 contraintes nommées. Relançable. |
| 3 | `sql/02_L2_chargement.sql` | `club` | Charge les CSV par tables externes ; les inscriptions non valides vont dans `INSCRIPTION_REJET` avec leur motif. Relançable. |
| 4 | `sql/03_L2_controles.sql` | `club` | Calcule les valeurs de contrôle C1 à C9. |
| 5 | `sql/04_L2_requetes.sql` | `club` | Les 10 requêtes métier R1 à R10 (et R4 bis). |

Ouvrir chaque script dans SQL Developer, sur une connexion `localhost:1521`, service `FREEPDB1`, puis F5 (« Exécuter le script »). Mots de passe du kit : `club/club` et `system/oracle`.

## Résultats attendus

Après le chargement : 4 médiathèques, 18 992 membres, 61 224 ateliers, 353 660 inscriptions valides et 357 rejetées (354 017 lignes au total).

| Contrôle | Valeur |
|---|---|
| C1 – personnes distinctes | 18 905 |
| C2 – opérations non valides | 357 (200 atelier inexistant, 103 date après le début, 54 montant négatif) |
| C3 – opérations valides confirmées | 326 369 |
| C4 – jour avec le plus d'opérations valides | 08/06/2026 (15 524) |
| C5 – chiffre d'affaires par site | Lille 799 072 · Nantes 1 138 560 · Lyon 1 631 584 |
| C6 – personnes actives sur au moins 2 sites | 11 561 |
| C7 – ateliers en sur-réservation | 26 |
| C8 – opérations groupées sur au moins 2 sites | 1 937 |
| C9 – places confirmées par catégorie | écriture 94 155 · jeux 96 209 · lecture 95 822 · musique 95 283 · numérique 94 439 |

## Avancement

| Livrable | Branche | État |
|---|---|---|
| L1 – Modèle | `L1` | Fait |
| L2 – Chargement et requêtes | `L2` | Fait |
| L3 à L8 | | À faire |
