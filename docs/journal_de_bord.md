# Journal de bord – groupe 01

## L1 – Modèle

**20/12/2026**
- Profilage des CSV : 200 inscriptions sur un atelier inexistant, 103 inscriptions après le début de l'atelier, 54 montants négatifs, 87 membres en double (même email à la casse près), 34 emails vides.
- MCD sur draw.io, puis script `01_L1_creation.sql` et `L1_modele.md`.

Décisions :
- Inscriptions non valides : rejet tracé dans `INSCRIPTION_REJET` avec un motif, rien n'est supprimé.
- Doublons de membres : on garde les deux lignes, le doublon pointe vers la ligne principale (`id_doublon_de`, association réflexive).
- Clé de `INSCRIPTION` = `id_inscription`, car le trio (membre, atelier, date) n'est pas unique (inscriptions 346888 et 346890).
- Rôle stocké en `SIEGE` / `SITE` sans accent.
- Capacité des ateliers (RG16) non imposée aux données existantes, contrôlée par la procédure du L4 pour les nouvelles inscriptions.

Erreurs, en relançant le script sur un Oracle neuf du kit :
- `SP2-0734: unknown command beginning "date_adhes..."` puis `ORA-00942: table or view "CLUB"."MEMBRE" does not exist`
  → lignes vides à l'intérieur des `CREATE TABLE` : SQL*Plus coupe la commande. Lignes vides supprimées.
- `ORA-54034: virtual columns not allowed in functional index expressions` sur `uq_membre_email_principal`
  → l'index utilisait la colonne virtuelle `email_normalise`. Remplacée par `LOWER(REPLACE(email, ' ', ''))` dans l'index.

Script relancé deux fois de suite sans erreur après correction.

## L2 – Chargement et requêtes

**21/12/2026**
- Chargement des CSV par tables externes (`ORACLE_LOADER`) dans `02_L2_chargement.sql`, puis contrôles C1 à C9 (`03_L2_controles.sql`) et requêtes R1 à R10 (`04_L2_requetes.sql`).

Décisions :
- Lecture des CSV en pur SQL par tables externes, sans outil à installer.
- Dossier `Data/` copié dans `scripts/` du kit, que le conteneur voit sous `/scripts/Data`.
- Inscriptions triées en une seule passe (`INSERT ALL`) : valides dans `INSCRIPTION`, non valides dans `INSCRIPTION_REJET` avec un seul motif chacune.
- Membre principal d'une adresse = plus petit `id_membre` parmi les doublons (`MIN(id) OVER (PARTITION BY email normalisé)`).
- Script relançable : les tables sont vidées avant d'être remplies, et il s'arrête à la première erreur (`WHENEVER SQLERROR EXIT FAILURE ROLLBACK`).

Problèmes rencontrés :
- `club` n'a pas le droit de créer un DIRECTORY
  → script `00_prerequis_system.sql`, lancé une fois avec `system`, qui crée `dir_csv` et donne la lecture à `club`.
- Le dossier `/scripts` est monté en lecture seule : Oracle ne peut pas y écrire ses fichiers log, bad et discard
  → `NOLOGFILE NOBADFILE NODISCARDFILE` sur les 4 tables externes.
- Fins de ligne Windows : un `\r` reste collé à la dernière colonne de chaque ligne
  → `RTRIM(..., CHR(13))` sur la dernière colonne de chaque CSV.
- Lignes vides dans les requêtes coupées par SQL*Plus → `SET SQLBLANKLINES ON`.
- R4 (division, double `NOT EXISTS`) : 8 min 42 s
  → hint `MATERIALIZE` sur la sous-requête `frequente` (couples personne–site), calculée une seule fois : 37 s. Résultat vérifié par un second calcul, par comptage des sites distincts (R4 bis).

Vérification : 4 médiathèques, 18 992 membres, 61 224 ateliers, 353 660 inscriptions valides et 357 rejetées (354 017 lignes). C1 à C9 identiques au calcul de référence fait à part sur les CSV ; captures en annexe du rapport.

## L3 – Normalisation

**25/12/2026**
- Fichier des opérations à plat, dépendances fonctionnelles, décomposition et dénormalisation dans `sql/04b_L3_normalisation.sql`, expliqués dans `docs/L3_normalisation.md`.

Décisions :
- Tout est créé dans des tables `L3_*` : les tables du L1 ne sont pas modifiées.
- `montant` retiré de l'inscription en 3NF stricte, car il se déduit de `nb_places` et du prix de l'atelier.
- Les 87 doublons de membres sont gardés, comme au L1 : c'est un écart assumé à la 3NF stricte.
- Dénormalisation : le site de l'atelier est recopié sur l'inscription, avec une clé étrangère composite pour qu'il ne puisse pas diverger.

Erreur, en chargeant les données sur un Oracle du kit encore vide :
- `ORA-06564: Object DIR_CSV does not exist or is not accessible to the user.` au lancement de `02_L2_chargement.sql`
  → le DIRECTORY `dir_csv` n'avait pas encore été créé avec `system`. CSV copiés dans le conteneur par `docker cp` sous `/tmp/Data`, puis `CREATE OR REPLACE DIRECTORY dir_csv AS '/tmp/Data'` et `GRANT READ ON DIRECTORY dir_csv TO club`. Chargement relancé sans erreur (353 660 inscriptions, 357 rejets).

Vérification : script L3 exécuté sans erreur. Écart 0 sur les dépendances retenues, 0 ligne perdue et 0 en trop après recomposition, C5 identique avant et après dénormalisation. Coût estimé du plan : 1 234 en 3NF, 637 dénormalisé.

## L4 – Fiabilité

**25/12/2026**
- Deux triggers sur `INSCRIPTION` : un journal d'audit (`JOURNAL_AUDIT`) sur chaque INSERT/UPDATE/DELETE, et une validation qui refuse une date postérieure au début de l'atelier (`05_L4_audit.sql`, `06_L4_triggers.sql`).
- Package `PKG_INSCRIPTION` : opération groupée multi-sites validée en tout ou rien, avec `SELECT … FOR UPDATE` par atelier (`07_L4_package_inscription.sql`).

Décisions :
- Contrôle de capacité placé dans le package et non dans un trigger ligne, pour éviter l'erreur de table mutante (`ORA-04091`) qu'un trigger relisant `INSCRIPTION` aurait provoquée.
- Démo de concurrence par une procédure naïve volontairement sans verrou, pour reproduire l'anomalie avant correction (`08_L4_concurrence.sql`).

Problèmes rencontrés :
- Démo à deux sessions : sans verrou, deux inscriptions simultanées prennent 10 places sur un atelier de 5 (sur-réservation). La version package sérialise les accès et refuse la seconde avec `ORA-20011`.

## L5 – Performance et sécurité

**25/12/2026 au 27/12/2026**
- Trois requêtes lourdes mesurées avant/après index, vue matérialisée `MV_CA_SITE`, vue de restriction, masquage et compte de test (`09` à `11`).

Décisions :
- Deux index créés en évitant ceux déjà posés en L1 : un index couvrant `(statut, id_atelier, nb_places, montant)` et un index `(date_inscription)`.
- Masquage (`V_MEMBRE_MASQUE`) retenu comme mécanisme de sécurité ; la sécurité par ligne (VPD) laissée de côté faute de privilèges.

Problèmes rencontrés :
- Chargement, `KUP-04040 fichier mediatheques.csv introuvable dans DIR_CSV` : le dossier `Data` n'était pas dans le dossier réellement monté par Docker. Résolu en le plaçant dans `C:\bdd-kit\1-oracle-mysql\scripts`, le vrai point de montage (repéré avec `docker inspect`).
- `ORA-00955 ce nom d'objet existe déjà` au second passage : les index existaient déjà ; le script les supprime désormais avant de les recréer.
- `ORA-01031 privilèges insuffisants` sur `CREATE ROLE` : le rôle `lecteur_stats` est maintenant créé par le compte `system` (`11_L5_securite_system.sql`), avec un compte de test `agent_stats`.
- Plans d'abord seulement estimés (EXPLAIN PLAN) : repris avec `gather_plan_statistics` et `dbms_xplan.display_cursor(… 'ALLSTATS LAST')` pour mesurer les blocs réellement lus (colonne `Buffers`). Fenêtre de dates `2 139 → 68`, CA par site `2 713 → 2 152`.
- Preuve de restriction : `agent_stats` voit les emails et téléphones masqués via `V_MEMBRE_MASQUE` mais la table `MEMBRE` en clair lui est refusée (`ORA-00942`).

## L6 – Distribution (Reda)

**20/12/2026**
- Prototypage initial du cluster shardé MongoDB sur les 3 Replica Sets (`shard1-rs` Lille sur `27018`, `shard2-rs` Nantes sur `27019`, `shard3-rs` Lyon sur `27020`) pilotés par `mongos`.

Problèmes rencontrés :
- Volume initial (`90,97 MiB`) inférieur à la taille de chunk par défaut (`128 MiB`) : le sharding standard laissait 100 % des documents sur un seul shard
  → activation du **Zone Sharding** par site (`nosql/mongodb/01b_zones_sharding.js`) sur la clé `{ id_mediatheque: 1, id_atelier: 1 }`.
- Documents orphelins résiduels sur `shard2a` après migration des chunks (sans fausser le `countDocuments()` logique via `mongos` à `353 660`)
  → purge manuelle via `cleanupOrphaned`.

**22/12/2026 – 23/12/2026**
- Alignement complet de la chaîne NoSQL sur la source de vérité Oracle (`L2`) et rechargement complet de MongoDB (`ateliers.csv` : `61 224` docs, `inscriptions_valides.csv` : `353 660` docs via `mongoimport --ignoreBlanks`).

Décisions :
- Abandon du prototype Python (`prepare_data.py`) au profit de `nosql/export_from_oracle.sql` pour garantir la stricte concordance avec Oracle (`C1 = 18 905`, `C2 = 357`, `353 660` inscriptions valides dont `C3 = 326 369` confirmées) et la minimisation RGPD (aucune donnée nominative exportée).

Problèmes rencontrés :
- Dossier `/scripts` du conteneur Oracle monté en lecture seule
  → export des 5 CSV dans `/tmp/` puis récupération via `docker cp` vers `data_clean/oracle_export/`.
- Orphelins sur `shard1-rs` après réimport et migration des chunks
  → `orphanCleanupDelaySecs: 0` + `cleanupOrphaned`, stabilisant le volume à `353 660` documents (`63,19 MiB`, chunks `3 / 1 / 1`).
- Anciens noms de champs dans `02_mesures_sharding.js` après passage à l'export Oracle
  → alignement `id_membre` → `id_personne` et `places_restantes` → `capacite`.

Vérification (`nosql/mongodb/mesures_sortie.txt`) : répartition identique à Oracle `R8`/`R10` (Lille `79 803` / `14,27 MiB`, Nantes `113 316` / `20,25 MiB`, Lyon `160 541` / `28,66 MiB`), plans `SINGLE_SHARD` (`IXSCAN`) et `SHARD_MERGE` (`COLLSCAN`) validés.

**24/12/2026**
- Oracle distribué (`distribution/`) : fragmentation horizontale sur 3 schémas (`SITE_LILLE`, `SITE_NANTES`, `SITE_LYON`), réplication de `MEDIATHEQUE` et `CATEGORIE`, vues globales `UNION ALL` au Siège (`CLUB`) et simulation de panne/reprise (`02_panne_et_reprise.sql`).
- Rédaction de la synthèse CAP/PACELC (`docs/L6_CAP_PACELC.md`) et mise en conformité de `docs/ADR-02.md` sur le modèle en 8 rubriques.

Erreurs et vérification (`distribution/resultats_oracle_distribue.txt`) :
- Écart de `0` entre les vues globales `UNION ALL` et les tables de référence (`61 224` ateliers, `353 660` inscriptions).
- Coupure d'accès à `SITE_LYON` → erreur attendue sur la vue fédérée : `ORA-04063: view "CLUB.V_GLOBAL_INSCRIPTION" has errors`, autonomie maintenue sur Lille (`79 803`) et Nantes (`113 316`).
- Reprise : opération inter-sites (`999999`) mise en attente dans `FILE_ATTENTE_INSCRIPTIONS`, rejouée à la reconnexion (`353 661`, état `SYNCHRONISEE`), puis nettoyée pour restaurer `353 660`.

**26/12/2026**
- Mise à jour de `distribution/01_fragmentation_vues.sql` et `02_panne_et_reprise.sql` suite à la relecture croisée sur un conteneur Oracle neuf.

Modifications et vérification (`distribution/resultats_oracle_distribue.txt`) :
- Remplacement des accès directs inter-schémas par 3 `DATABASE LINK` explicites côté `CLUB` (`lien_lille`, `lien_nantes`, `lien_lyon`) utilisés dans `V_GLOBAL_ATELIER` et `V_GLOBAL_INSCRIPTION` (écart toujours égal à `0` sur `61 224` ateliers et `353 660` inscriptions).
- Simulation de la panne de Lyon par verrouillage du compte distant (`ALTER USER site_lyon ACCOUNT LOCK`) au lieu d'un `REVOKE` : la vue globale échoue avec `ORA-28000: The account is locked; login denied.` via `@lien_lyon`, Lille (`79 803`) et Nantes (`113 316`) restent accessibles, et la reprise (`ACCOUNT UNLOCK`) rejoue la file d'attente (`353 661` → `353 660`).

## L7 – NoSQL (Reda)

**20/12/2026**
- Prototypage initial du graphe de recommandations collaboratives sous Neo4j (à partir du jeu prototype `prepare_data.py`).

Erreur rencontrée :
- `dbms.memory.transaction.total.max threshold reached` (plafond mémoire transactionnel de `716,8 MiB` atteint) lors de la traversée collaborative globale sur les 18 905 personnes
  → ancrage de la requête sur un nœud `:Personne` unique via contrainte d'unicité (`'NO_EMAIL_10505'` sur ce prototype) et placement de `PROFILE` en tête de requête. Mesure intermédiaire : `100 ms`, `21 755 DbHits`, `664 792 octets` (~`649 Kio`).

**23/12/2026 – 24/12/2026**
- Validation de la recherche catalogue multi-critères sous MongoDB (`61 224` ateliers issus d'Oracle L2).
- Rechargement complet du graphe Neo4j depuis les 4 CSV propres d'Oracle copiés dans `/donnees` (`01_load_neo4j.cypher`), suppression définitive de `nosql/prepare_data.py` et mise à jour de `nosql/neo4j/README.md`.

Vérification (`nosql/neo4j/resultats_neo4j.txt`) : `4` `:Mediatheque`, `5` `:Categorie`, `18 905` `:Personne` (`C1`), `61 224` `:Atelier` et `326 369` relations `:A_RESERVE` confirmées (`C3`). Recommandations collaboratives et locales validées sur `id_personne = 7058` avec plan `PROFILE` : `NodeUniqueIndexSeek` (`2 DbHits`), `10 506 DbHits` au total, `217 144 octets` (~`212 Kio`) et `6 ms` à chaud.

## Bonus – Objet-relationnel

**28/12/2026**

- Type `T_PERSONNE`, type `T_MEMBRE` qui en hérite, et méthode `anciennete(date)` (`sql/12_bonus_objet.sql`).

Décisions :

- Passer par une vue objet (`V_MEMBRE_OBJET`) : les tables du L1 ne sont pas modifiées.
- Date donnée en paramètre à la méthode, au lieu de `SYSDATE` : le résultat reste le même quel que soit le jour où le script est relancé.

Vérification : script lancé deux fois de suite sans erreur sur un Oracle neuf du kit. Le total par ancienneté donne 18 905 personnes, comme C1.
