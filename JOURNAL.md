# Journal de bord — Livrables L6 (Distribution) & L7 (NoSQL)

**Auteur :** Reda (Groupe 01 — Réseau de médiathèques)

---

### 2026-12-20 — Neo4j (L7) : Dépassement mémoire sur la recommandation collaborative (prototype initial)
- **Contexte :** Premiers tests sur le graphe chargé depuis le prototype de prétraitement Python (`prepare_data.py`).
- **Erreur rencontrée :** La requête collaborative globale (croisant les 18 905 personnes entre elles) a échoué avec le message exact : `dbms.memory.transaction.total.max threshold reached` (plafond mémoire transactionnel de `716,8 MiB` atteint).
- **Cause :** Explosion combinatoire en mémoire lors de la traversée globale sans point d'ancrage filtré.
- **Résolution :** Ancrage de la requête sur un nœud `:Personne` unique via contrainte d'unicité (`id_personne: 'NO_EMAIL_10505'` sur ce prototype) et placement de `PROFILE` en tête de requête.
- **Mesure intermédiaire :** `100 ms`, `21 755 DbHits`, `664 792 octets` (~`649 Kio`) — résultat ensuite recalculé après alignement sur Oracle L2 (voir entrée du 24/12).

### 2026-12-20 — MongoDB (L6) : Ports des shards, Zone Sharding et `cleanupOrphaned` (prototype initial)
- **Décision technique :** Alignement des connexions sur les ports dédiés de chaque Replica Set : `shard1-rs` (Lille — `27018`), `shard2-rs` (Nantes — `27019`) et `shard3-rs` (Lyon — `27020`), pilotés par `mongos`.
- **Impasse rencontrée :** Sur ce premier jeu de données (`90,97 MiB`, inférieur à la taille de chunk par défaut de `128 MiB`), le sharding par défaut concentrait tous les documents sur un seul shard.
- **Résolution :** Activation du **Zone Sharding** par site (`01b_zones_sharding.js`) sur la clé composée `{ id_mediatheque: 1, id_atelier: 1 }`, forçant la distribution sur les 3 shards (`79 803` / `113 316` / `160 541` documents).
- **Incident de migration :** Des documents orphelins persistaient temporairement sur `shard2a` en attente du *range deleter* (sans fausser le `countDocuments()` logique via `mongos`, resté à `353 660`). Purge manuelle effectuée via `cleanupOrphaned`.

### 2026-12-22 — Oracle (L2) → Export NoSQL : Alignement sur la source de vérité unique
- **Décision d'architecture :** Abandon du prétraitement Python (`prepare_data.py`) afin d'éviter toute divergence de schéma ou d'identifiants entre le relationnel et le NoSQL. Oracle (`L2`) devient la source de vérité unique pour tous les moteurs.
- **Validation L1/L2 :** Exécution des scripts `00_prerequis_system.sql` à `04_L2_requetes.sql` confirmant `C1 = 18 905` personnes distinctes, `C2 = 357` rejets et `353 660` inscriptions valides dont `C3 = 326 369` confirmées.
- **Contrainte technique résolue :** Le dossier `/scripts` du conteneur Oracle étant monté en lecture seule, création de `nosql/export_from_oracle.sql` écrivant les 5 CSV anonymisés (sans nom, prénom, e-mail ni téléphone) dans `/tmp/`, puis récupération via `docker cp` vers `data_clean/oracle_export/`.

### 2026-12-23 — MongoDB (L6/L7) : Rechargement complet depuis Oracle L2 et mesures finales
- **Action :** Purge de l'ancienne base prototype et réimport direct via `mongoimport --ignoreBlanks` des exports Oracle (`ateliers.csv` : `61 224` docs, `inscriptions_valides.csv` : `353 660` docs).
- **Incidents résolus :**
  - Purge des documents orphelins sur `shard1-rs` après migration des chunks (`orphanCleanupDelaySecs: 0` + `cleanupOrphaned`) pour stabiliser le volume exact à `353 660` documents (`63,19 MiB`, chunks `3 / 1 / 1`).
  - Alignement des noms de champs dans `02_mesures_sharding.js` sur le schéma Oracle (`id_membre` → `id_personne`, `places_restantes` → `capacite`).
- **Résultat final (`nosql/mongodb/mesures_sortie.txt`) :** Répartition conforme à Oracle `R8`/`R10` (Lille `79 803` / `14,27 MiB`, Nantes `113 316` / `20,25 MiB`, Lyon `160 541` / `28,66 MiB`), plans `SINGLE_SHARD` (`IXSCAN`) et `SHARD_MERGE` (`COLLSCAN`) validés, recherche catalogue L7 vérifiée.

### 2026-12-24 — Neo4j (L7) : Rechargement depuis Oracle L2 et clôture de `l7-nosql`
- **Action :** Copie des 4 CSV propres d'Oracle dans `/donnees` et rechargement complet du graphe (`4` `:Mediatheque`, `5` `:Categorie`, `18 905` `:Personne`, `61 224` `:Atelier`, `326 369` relations `:A_RESERVE` confirmées `C3`). Retrait de l'ancien script `nosql/prepare_data.py` au profit de `nosql/export_from_oracle.sql` et mise à jour de `nosql/neo4j/README.md`.
- **Résultat final (`nosql/neo4j/resultats_neo4j.txt`) :** Recommandations collaboratives et locales validées sur `id_personne = 7058` avec plan `PROFILE` (`NodeUniqueIndexSeek` en `2 DbHits`, `10 506 DbHits` au total, `217 144 octets` / `~212 Kio`, `6 ms` à chaud).

### 2026-12-24 — Oracle distribué (L6), synthèse CAP/PACELC et consolidation ADR-02
- **Oracle distribué (`distribution/`) :** Mise en place de la fragmentation horizontale sur 3 schémas (`SITE_LILLE`, `SITE_NANTES`, `SITE_LYON`), réplication de `MEDIATHEQUE` et `CATEGORIE`, et vues globales `UNION ALL` au Siège (`CLUB`) vérifiant un écart de `0` sur les `61 224` ateliers et `353 660` inscriptions.
- **Test de panne et reprise (`02_panne_et_reprise.sql`) :** La coupure d'accès à `SITE_LYON` déclenche l'erreur attendue sur la vue fédérée (`ORA-04063: view "CLUB.V_GLOBAL_INSCRIPTION" has errors`), tout en maintenant l'autonomie locale de Lille (`79 803`) et Nantes (`113 316`). La file d'attente `FILE_ATTENTE_INSCRIPTIONS` absorbe l'opération inter-sites (`999999`), rejouée à la reprise (`353 661`, état `SYNCHRONISEE`) puis nettoyée pour restaurer `353 660` (`distribution/resultats_oracle_distribue.txt`).
- **Documentation & Git :** Rédaction de `docs/L6_CAP_PACELC.md`, mise en conformité de `docs/ADR-02.md` sur le modèle officiel en 8 rubriques (tableau critères `−−` à `++`, seuil de révision, volet RGPD complet), résolution des conflits de fusion (`add/add`) et intégration de `l7-nosql` et `l6-distribution` dans `main`.