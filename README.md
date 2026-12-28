# Plateforme de données d'un réseau de médiathèques
 
Projet Data Storage Systems (SQL & NoSQL) – EFREI, groupe 01.
Sujet n°1 : un siège (Paris) et trois sites (Lille, Nantes, Lyon) qui proposent des ateliers.
 
## Contenu du dépôt
 
| Dossier | Contenu |
|---|---|
| `Data/` | Les 4 CSV fournis (médiathèques, membres, ateliers, inscriptions) |
| `sql/` | Les scripts Oracle, à lancer dans l'ordre de leur numéro |
| `distribution/` | L6 : Oracle distribué (3 schémas de site, liens, vues globales, panne et reprise) |
| `nosql/` | L6 et L7 : export depuis Oracle, MongoDB shardé et Neo4j |
| `docs/L1_modele/` | MCD (draw.io + PNG) et `L1_modele.md` : défauts des données, 17 règles de gestion, schéma relationnel |
| `docs/L3_normalisation.md` | Explication du L3 : dépendances, décomposition, dénormalisation |
| `docs/ADR-01.md`, `docs/ADR-02.md` | Décisions d'architecture (L8) |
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
| 6 | `sql/04b_L3_normalisation.sql` | `club` | Fichier à plat, vérification des dépendances, décomposition et dénormalisation, dans des tables `L3_*`. |
| 7 | `sql/05_L4_audit.sql` | `club` | Table `JOURNAL_AUDIT` et trigger d'audit sur `INSCRIPTION`. |
| 8 | `sql/06_L4_triggers.sql` | `club` | Trigger de validation : refuse une date d'inscription postérieure au début de l'atelier. |
| 9 | `sql/07_L4_package_inscription.sql` | `club` | Package `PKG_INSCRIPTION` : inscription groupée multi-sites en tout ou rien (`SELECT … FOR UPDATE`). |
| 10 | `sql/08_L4_concurrence.sql` | `club` | Procédure naïve et requête de contrôle pour la démo de sur-réservation (2 sessions). |
| 11 | `sql/09_L5_performance.sql` | `club` | 3 requêtes mesurées avant/après index ; blocs lus mesurés (`gather_plan_statistics`, `ALLSTATS LAST`). |
| 12 | `sql/10_L5_vue_materialisee.sql` | `club` | Vue matérialisée `MV_CA_SITE` (chiffre d'affaires par site). |
| 13 | `sql/11_L5_securite_system.sql` | `system` | Crée le rôle `lecteur_stats` et le compte de test `agent_stats`. |
| 14 | `sql/11_L5_securite.sql` | `club` | Vue de restriction, vue de masquage, droits au rôle, preuve clair / masqué. |
| 15 | `sql/11_L5_securite_agent.sql` | `agent_stats` | Preuve : le compte voit les données masquées mais pas la table `MEMBRE` en clair (`ORA-00942`). |
| 16 | `distribution/01_fragmentation_vues.sql` | `system` | Crée les 3 schémas de site, les 3 `DATABASE LINK` et les vues globales. Écarts attendus : 0. |
| 17 | `distribution/02_panne_et_reprise.sql` | `system` | Simule la panne de Lyon (`ORA-28000` attendue), puis la reprise. |
| 18 | `sql/12_bonus_objet.sql` | `club` | Bonus : type objet `T_MEMBRE` qui hérite de `T_PERSONNE`, méthode `anciennete`, 2 requêtes. Ne modifie aucune table. Relançable. |
 
Ouvrir chaque script dans SQL Developer, sur une connexion `localhost:1521`, service `FREEPDB1`, puis F5 (« Exécuter le script »). Mots de passe du kit : `club/club` et `system/oracle`. Pour le script 15, créer une connexion `agent_stats` (mot de passe `agent_stats`, même service).
 
Certaines erreurs `ORA-…` sont voulues, car elles prouvent un refus ou une panne : `ORA-02291` (script 6), `ORA-00942` (script 15) et `ORA-28000` (script 17).
 
### MongoDB et Neo4j (L6, L7)
 
À faire après les scripts Oracle. Les commandes se lancent dans PowerShell, depuis la racine du dépôt ; le kit est supposé installé dans `C:\bdd-kit`.
 
**1. Exporter les données d'Oracle et les copier dans le kit**
 
```powershell
Get-Content nosql/export_from_oracle.sql -Raw | docker exec -i -e NLS_LANG=.AL32UTF8 oracle-bdd sqlplus -S club/club@//localhost:1521/FREEPDB1
foreach ($f in 'mediatheques','ateliers','personnes','inscriptions_valides','inscriptions_confirmees') { docker cp "oracle-bdd:/tmp/$f.csv" C:\bdd-kit\donnees\aeroports\ }
```
 
**2. Démarrer le cluster MongoDB**
 
```powershell
docker compose -f C:\bdd-kit\2-mongodb-cluster\docker-compose.yml up -d
docker compose -f C:\bdd-kit\2-mongodb-cluster\docker-compose.yml run --rm init
```
 
**3. Préparer le sharding, importer les CSV, puis répartir par site**
 
```powershell
Get-Content nosql/mongodb/01_init_sharding.js -Raw | docker exec -i mongos mongosh --quiet
docker exec mongos mongoimport -d mediatheques -c ateliers --type csv --headerline --ignoreBlanks --file /donnees/aeroports/ateliers.csv
docker exec mongos mongoimport -d mediatheques -c inscriptions --type csv --headerline --ignoreBlanks --file /donnees/aeroports/inscriptions_valides.csv
Get-Content nosql/mongodb/01b_zones_sharding.js -Raw | docker exec -i mongos mongosh --quiet
```
 
Ne lancer l'import qu'une fois : le relancer ajouterait les documents en double.
 
**4. Attendre environ 15 minutes, puis mesurer**
 
```powershell
Get-Content nosql/mongodb/02_mesures_sharding.js -Raw | docker exec -i mongos mongosh --quiet
```
 
Après la répartition, MongoDB garde environ 15 minutes les anciennes copies des documents déplacés (délai par défaut). Pendant ce temps, `shard1-rs` (Lille) affiche 353 660 documents au lieu de 79 803. Ces copies sont ensuite supprimées automatiquement.
 
Répartition attendue : Lille 79 803, Nantes 113 316, Lyon 160 541 (353 660 au total).
 
**5. Neo4j** : suivre `nosql/neo4j/README.md`. Les CSV sont déjà en place depuis l'étape 1.
 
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
| L3 – Normalisation | `L3` | Fait |
| L4 – Fiabilité | `14-fiabilite` | Fait |
| L5 – Performance et sécurité | `14-fiabilite` | Fait |
| L6 – Distribution | `l6-distribution` | Fait |
| L7 – NoSQL | `l7-nosql` | Fait |
| L8 – ADR-01 et ADR-02 | `main` | Fait |
| Bonus – Objet-relationnel | `main` | Fait |
 
