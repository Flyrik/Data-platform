### Neo4j (L7) — Dépassement mémoire lors de la recommandation collaborative
- **Date :** 2026-12-20
- **Problème :** La requête collaborative globale (croisant les 18 905 personnes entre elles) a déclenché l'erreur `dbms.memory.transaction.total.max threshold reached` (dépassement du plafond mémoire transactionnel de `716,8 MiB`).
- **Cause :** Explosion combinatoire en mémoire lors de la jointure globale sans point de départ filtré.
- **Solution :** Ancrage de la requête sur un nœud `Personne` cible unique via son index d'unicité (`id_personne: 'NO_EMAIL_10505'`), et déplacement de `PROFILE` en tout début de requête.
- **Résultat mesuré (`PROFILE`) :** Temps d'exécution de **`100 ms`**, **`21 755` `DbHits`**, et consommation mémoire ramenée à **`664 792` octets (~`649 Kio`)**.


### MongoDB (L6) — Ports des shards, Zone Sharding et `cleanupOrphaned`
- **Date :** 2026-12-20
- **Ports des shards :** Identification et alignement des connexions sur les ports dédiés de chaque Replica Set : `shard1-rs` (Lille — `27018`), `shard2-rs` (Nantes — `27019`) et `shard3-rs` (Lyon — `27020`), pilotés via le routeur `mongos`.
- **Comportement du Zone Sharding :** Avec un volume de `90,97 MiB` (inférieur à la taille de chunk par défaut de `128 MiB`), le sharding par défaut concentrait toutes les données sur un seul shard. L'activation du **Zone Sharding** par site (`01b_zones_sharding.js`) avec la clé `{ id_mediatheque: 1, id_atelier: 1 }` a forcé la répartition sur les 3 shards :
  - `shard1-rs` (Lille) : `79 803` docs (`22,56 %`, `20,54 MiB`, `1` chunk)
  - `shard2-rs` (Nantes) : `113 316` docs (`32,04 %`, `29,14 MiB`, `3` chunks)
  - `shard3-rs` (Lyon) : `160 541` docs (`45,39 %`, `41,28 MiB`, `1` chunk)
- **Purge des orphelins (`cleanupOrphaned`) :** Après migration des chunks par le balancer, des documents orphelins restaient temporairement sur `shard2a` en attente du *range deleter* (sans fausser le `countDocuments()` vu par `mongos`, resté exact à `353 660`). Exécution manuelle de `cleanupOrphaned` sur `shard2a` pour libérer proprement les données migrées.



### Oracle (L2) -> Export NoSQL (L6/L7) — Alignement sur la source de verite Oracle
- **Date :** 2026-12-22
- **Validation L1/L2 :** Execution des scripts Oracle (`00_prerequis_system.sql` a `04_L2_requetes.sql`). Concordance exacte confirmee : `C1 = 18 905` personnes distinctes, `C2 = 357` rejets, `353 660` inscriptions valides dont `C3 = 326 369` confirmees.
- **Export RGPD :** Creation de `nosql/export_from_oracle.sql` (sortie dans `/tmp/` puis `docker cp` vers `data_clean/oracle_export/` car `/scripts` est monte en lecture seule). Les 5 CSV propres et sans donnees nominatives directes sont prets pour rejouer MongoDB et Neo4j.

### MongoDB (L6/L7) — Rechargement complet depuis l'export Oracle L2
- **Date :** 2026-12-23
- **Action :** Purge de l'ancienne base issue de Python et reimport direct via `mongoimport` des CSV exportes d'Oracle (`ateliers.csv` : `61 224` docs, `inscriptions_valides.csv` : `353 660` docs).
- **Incidents resolus :**
  - Purge des documents orphelins sur `shard1-rs` apres migration des chunks (`orphanCleanupDelaySecs: 0` + `cleanupOrphaned`) pour ramener le total cluster a exactement `353 660`.
  - Alignement des champs dans `02_mesures_sharding.js` (`id_membre` -> `id_personne`, `places_restantes` -> `capacite`).
- **Validation :** Repartition Zone Sharding conforme a Oracle `R8`/`R10` (Lille `79 803`, Nantes `113 316`, Lyon `160 541`), plans `SINGLE_SHARD` / `SHARD_MERGE` et recherche catalogue L7 sauvegardes dans `nosql/mongodb/mesures_sortie.txt`.

### Neo4j (L7) — Rechargement du graphe depuis Oracle L2 et cloture de la branche l7-nosql
- **Date :** 2026-12-24
- **Action :** Copie des 4 CSV propres d'Oracle dans le volume `/donnees` de Neo4j et rechargement complet (`18 905` noeuds `:Personne`, `61 224` `:Atelier`, `4` `:Mediatheque`, `5` `:Categorie` et `326 369` relations `:A_RESERVE` confirmees `C3`). Retrait de l'ancien script `nosql/prepare_data.py` remplace par `nosql/export_from_oracle.sql` et mise a jour de `nosql/neo4j/README.md`.
- **Validation :** Recommandations collaboratives et par categorie locale sur `id_personne = 7058` + plan `PROFILE` detaille (`NodeUniqueIndexSeek` en 2 DB Hits, `10 506` DB Hits au total, 6 ms a chaud) sauvegardes en UTF-8 dans `nosql/neo4j/resultats_neo4j.txt`.

### Distribution Oracle & Synthese CAP/PACELC (L6) — Cloture de la branche l6-distribution
- **Date :** 2026-12-25
- **Oracle distribue :** Mise en place dans `distribution/` de la fragmentation horizontale sur 3 schemas de sites (`SITE_LILLE`, `SITE_NANTES`, `SITE_LYON`), replication des referentiels (`MEDIATHEQUE`, `CATEGORIE`), vues globales `UNION ALL` (ecart = 0 sur `61 224` ateliers et `353 660` inscriptions) et validation du scenario de panne/reprise du site de Lyon avec file d'attente `FILE_ATTENTE_INSCRIPTIONS` (`353 661` apres reprise puis restauration a `353 660`).
- **Synthese architecturale :** Redaction de `docs/L6_CAP_PACELC.md` et consolidation finale de `docs/ADR-02.md` avec les indicateurs metier Oracle L2 (`C1` a `C8`, `R9`, `R10`) et les mesures reelles MongoDB/Neo4j.
