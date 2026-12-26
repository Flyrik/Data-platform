# ADR-02 · Distribuer les inscriptions par site dans MongoDB et calculer les recommandations dans Neo4j

- **Statut :** Accepté le 24/12/2026
- **Auteur :** Reda (Groupe 01 — L6, L7)

**1. Contexte.** Le réseau compte 4 sites (Siège à Paris, Lille, Nantes, Lyon) sur un socle Oracle (`L2`) de **18 905 personnes** (`C1`), **61 224 ateliers** (`13 665` Lille, `19 592` Nantes, `27 967` Lyon) et **353 660 inscriptions valides** (`357` rejets `C2`, `326 369` confirmées `C3`). Trois contraintes structurent l'architecture : un pic de **15 524 opérations le 08/06/2026** (`C4`/`R9`) avec **26 ateliers sur-réservés** (`C7`), une localité > **92,7 %** (`R10` : `92,7 %` Lille, `93,4 %` Nantes, `94,3 %` Lyon) malgré **11 561 usagers** (`C6`) et **1 937 groupes** (`C8`) multi-sites, et des recommandations collaboratives multi-sauts. **Contrainte imposée :** les données nominatives (nom, prénom, e-mail, téléphone) ne quittent jamais Oracle et chaque site conserve son autonomie opérationnelle.

**2. Options envisagées.**
- **A · Oracle distribué seul :** 3 schémas par site (`SITE_LILLE`, `SITE_NANTES`, `SITE_LYON`), 3 `DATABASE LINK` (`lien_lille`, `lien_nantes`, `lien_lyon`), vues `UNION ALL` et vues matérialisées (recommandations par auto-jointures SQL).
- **B · Polyglotte auto-hébergé (Oracle + MongoDB Zone Sharding + Neo4j) :** Oracle pour l'ACID et les identités ; MongoDB 8.0 pour le catalogue et les inscriptions shardées par site (`{ id_mediatheque: 1, id_atelier: 1 }`) ; Neo4j 5.26 pour les recommandations sur `id_personne` pseudonymisé.
- **C · Polyglotte cloud managé (Oracle + MongoDB Atlas + Neo4j AuraDB) :** séparation identique à B sur services managés en région UE (coût récurrent et dépendance fournisseur).

**3. Critères.**

| Critère | A · Oracle seul | B · Oracle + MongoDB Zones + Neo4j | C · Oracle + Atlas + AuraDB |
| :--- | :--- | :--- | :--- |
| **Cohérence** | `++` (ACID, écart `0`) | `++` (ACID Oracle ; `CP` par shard) | `++` (identique à B) |
| **Disponibilité** | `+` (Lille/Nantes actifs si Lyon tombe, `ORA-28000` global) | `++` (Replica Sets par shard + autonomie NoSQL) | `++` (SLA multi-AZ) |
| **Latence (catalogue/reco)** | `−` (auto-jointures sur `326 369` lignes) | `++` (`SINGLE_SHARD`/`IXSCAN` ; `6 ms` et `10 506 DbHits` Neo4j) | `+` (latence WAN cloud) |
| **Volumétrie** | `+` (fragmentation manuelle) | `++` (extensible par zones sur `63,19 MiB`) | `++` (élasticité auto) |
| **Coût & dépendance** | `++` (1 moteur existant) | `+` (3 moteurs internes à synchroniser) | `−−` (abonnements + verrou éditeur) |
| **Sécurité (repos/transit)** | `++` (VPD, audit, TDE/TLS) | `+` (RBAC, TLS, chiffrement disque à activer hors TP) | `++` (natif, mais sous-traitants RGPD) |

**4. Mesures.**
- **Oracle distribué (`distribution/resultats_oracle_distribue.txt`) :** `01_fragmentation_vues.sql` répartit `61 224` ateliers et `353 660` inscriptions (`79 803` Lille, `113 316` Nantes, `160 541` Lyon, écart `0` via les 3 `DATABASE LINK`). Dans `02_panne_et_reprise.sql`, le verrouillage de `SITE_LYON` (`ACCOUNT LOCK`) lève `ORA-28000` via `@lien_lyon` sur `V_GLOBAL_INSCRIPTION`, Lille/Nantes restent autonomes et `FILE_ATTENTE_INSCRIPTIONS` réconcilie l'écriture (`353 661` → `353 660`).
- **MongoDB 8.0 (`nosql/mongodb/mesures_sortie.txt`) :** après Zone Sharding (`01b_zones_sharding.js`) et `cleanupOrphaned`, les `353 660` docs (`63,19 MiB`) suivent exactement Oracle (`22,56 %` / `32,04 %` / `45,39 %`). `{ id_mediatheque: 4, id_atelier: 2 }` passe en `SINGLE_SHARD` (`IXSCAN`) ; `{ id_personne: 7058 }` en `SHARD_MERGE` (`COLLSCAN`).
- **Neo4j 5.26 (`nosql/neo4j/resultats_neo4j.txt`) :** la requête globale échoue à `715 MiB` (`dbms.memory.transaction.total.max`). Ancrée sur `id_personne: 7058`, `PROFILE` mesure `NodeUniqueIndexSeek` (`2 DbHits`), `10 506 DbHits` au total, `212 Kio` et `6 ms` à chaud (`122 ms` à froid).

**5. Décision.** Nous choisissons **l'option B** parce qu'Oracle sécurise les transactions en pic (`C4`, `C7`), MongoDB exploite la localité > 92,7 % (`R10`) en `SINGLE_SHARD`, et Neo4j calcule les recommandations en `6 ms` sans exposer de données nominatives ni dépendance cloud.

**6. Conséquences et risques.**
- **Facile :** routage local `SINGLE_SHARD`, recherche catalogue (`{ ville: 1, categorie: 1, debut: 1 }`), recommandations en `6 ms` sans charger Oracle.
- **Difficile :** synchronisation Oracle → NoSQL (`export_from_oracle.sql`) et requêtes transversales `SHARD_MERGE` (`11 561` usagers `C6`).
- **Risques et parades :** dérive Oracle/NoSQL → export différentiel (ou CDC) et contrôle `C1`/`C3` ; `COLLSCAN` sur l'historique multi-sites → index local `{ id_personne: 1 }` par shard ; sécurité désactivée en TP (`Access control is not enabled`, `NEO4J_AUTH: none`) → activation obligatoire RBAC, mTLS/keyFile et chiffrement au repos en production.
- **Seuil de révision :** si la part d'inscriptions multi-sites dépasse **25 %** ou si le volume annuel reste sous **100 000 inscriptions**, nous reprendrons l'option A (Oracle seul).

**7. Volet RGPD.**
- **Données & minimisation :** seul `id_personne` pseudonymisé, le site et l'historique d'ateliers sortent d'Oracle (aucun nom, prénom, e-mail ou téléphone). Seul Oracle détient l'identité civile via rôles/vues ; chaque site lit son fragment local par défaut.
- **Conservation :** **3 ans** après la dernière activité, via purge annuelle (Oracle, Neo4j) et index **TTL** MongoDB sur la date d'expiration.
- **Effacement (copies, répliques, sauvegardes) :** procédure coordonnée : anonymisation Oracle, `deleteMany({ id_personne })` MongoDB (propagé par oplog avec `w: "majority"`), `MATCH (p:Personne {id_personne}) DETACH DELETE p` Neo4j et suppression des CSV temporaires. Snapshots chiffrés purgés après **30 jours glissants** (inscrit au registre des traitements).
- **Localisation & transferts :** hébergement auto-géré en France (UE), aucun transfert hors UE ; TLS en transit et chiffrement disque au repos en production.

**8. Liens.** Livrables `L6` (`distribution/`, `docs/L6_CAP_PACELC.md`, `nosql/mongodb/`), `L7` (`nosql/export_from_oracle.sql`, `nosql/neo4j/`), `docs/journal_de_bord.md`, `ADR-01`.