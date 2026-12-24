# ADR-02 · Distribuer les inscriptions par site dans MongoDB et calculer les recommandations dans Neo4j

- **Statut :** Accepté le 24/12/2026
- **Auteur :** Reda (Groupe 01 — Réseau de médiathèques)
- **Périmètre :** Livrables L6 (Distribution), L7 (NoSQL)

---

## 1. Contexte

Le réseau de médiathèques regroupe **4 sites** (`Siège` à Paris, `Lille`, `Nantes`, `Lyon`) pour un socle nettoyé sous Oracle (`L2`) de **18 905 personnes distinctes** (`C1`), **61 224 ateliers** (`13 665` à Lille, `19 592` à Nantes, `27 967` à Lyon) et **353 660 inscriptions valides** (`357` rejets `C2`), dont **326 369 confirmées** (`C3`). L'analyse métier révèle trois réalités : un pic brutal de **15 524 opérations le 08/06/2026** (`C4`/`R9`) avec **26 ateliers en sur-réservation** (`C7`), une localité supérieure à **92,7 % par site** (`R10` : `92,7 %` Lille, `93,4 %` Nantes, `94,3 %` Lyon) coexistant avec **11 561 usagers multi-sites** (`C6`) et **1 937 groupes multi-sites** (`C8`), ainsi qu'un besoin de recommandation collaborative multi-sauts.

**Contrainte de confidentialité et de localisation retenue :** les données nominatives des usagers (nom, prénom, e-mail, téléphone) ne doivent jamais quitter la base relationnelle de référence Oracle, et chaque site doit conserver l'autonomie opérationnelle de ses ateliers et inscriptions.

---

## 2. Options envisagées

- **A · Tout en Oracle distribué :** 3 schémas par site (`SITE_LILLE`, `SITE_NANTES`, `SITE_LYON`) avec vues globales `UNION ALL` et vues matérialisées pour le catalogue et les recommandations par auto-jointures SQL.
- **B · Architecture polyglotte auto-hébergée (Oracle + MongoDB Zone Sharding + Neo4j) :** Oracle garantit les transactions ACID et les données nominatives ; MongoDB 8.0 distribue les inscriptions par site (`{ id_mediatheque: 1, id_atelier: 1 }`) et sert le catalogue ; Neo4j 5.26 calcule les recommandations collaboratives sur des identifiants pseudonymisés.
- **C · Architecture polyglotte cloud managée (Oracle + MongoDB Atlas + Neo4j AuraDB) :** même séparation fonctionnelle que B, mais déléguée à des services managés hébergés en région UE (coût récurrent, moindre maîtrise physique et dépendance fournisseur).

---

## 3. Critères

| Critère | A · Oracle distribué seul | B · Oracle + MongoDB Zones + Neo4j (auto-hébergé) | C · Oracle + MongoDB Atlas + Neo4j AuraDB (cloud) |
| :--- | :---: | :---: | :---: |
| **Cohérence** | `++` (ACID natif, écart `0` sur vues globales) | `++` (ACID dans Oracle pour réservations ; `CP` par shard MongoDB) | `++` (identique à B) |
| **Disponibilité** | `+` (Lille/Nantes autonomes si Lyon tombe, vue globale en erreur `ORA-04063`) | `++` (Replica Sets par shard + autonomie catalogue/recommandations) | `++` (SLA managé multi-AZ) |
| **Latence (catalogue & reco)** | `−` (auto-jointures coûteuses sur `326 369` lignes) | `++` (`SINGLE_SHARD` + `IXSCAN` ; `6 ms` et `10 506 DbHits` dans Neo4j) | `+` (latence réseau WAN vers le cloud) |
| **Volumétrie & extensibilité** | `+` (fragmentation manuelle par schéma) | `++` (ajout de shards/zones sur `63,19 MiB` et croissance future) | `++` (élasticité automatique) |
| **Coût & dépendance** | `++` (un seul moteur déjà en place) | `+` (3 moteurs à administrer et synchroniser en interne) | `−−` (abonnements cloud + forte dépendance éditeur) |
| **Sécurité (chiffrement repos/transit)** | `++` (VPD, audit unifié, TDE/TLS natifs) | `+` (RBAC, TLS et chiffrement disque à activer hors TP) | `++` (TLS et chiffrement au repos natifs, mais sous-traitants RGPD) |

---

## 4. Mesures

- **Oracle distribué (`distribution/resultats_oracle_distribue.txt`) :** `01_fragmentation_vues.sql` répartit `61 224` ateliers et `353 660` inscriptions (`79 803` Lille, `113 316` Nantes, `160 541` Lyon) avec un écart de `0`. Dans `02_panne_et_reprise.sql`, la coupure de Lyon déclenche `ORA-04063` sur `CLUB.V_GLOBAL_INSCRIPTION`, Lille et Nantes restent disponibles, et `FILE_ATTENTE_INSCRIPTIONS` réconcilie l'écriture différée (`353 661` puis retour à `353 660`).
- **MongoDB 8.0 (`nosql/mongodb/mesures_sortie.txt`) :** après Zone Sharding (`01b_zones_sharding.js`) et purge des orphelins (`cleanupOrphaned`), `mediatheques.inscriptions` (`353 660` docs, `63,19 MiB`) se répartit exactement comme Oracle (`22,56 %` / `32,04 %` / `45,39 %`). La requête `{ id_mediatheque: 4, id_atelier: 2 }` s'exécute en **`SINGLE_SHARD`** (`shard3-rs`, `IXSCAN`), tandis que `{ id_personne: 7058 }` déclenche un **`SHARD_MERGE`** sur les 3 shards (`COLLSCAN`).
- **Neo4j 5.26 (`nosql/neo4j/resultats_neo4j.txt`) :** une recommandation globale non ancrée dépasse la limite mémoire (`dbms.memory.transaction.total.max threshold reached` à `715 MiB`). Avec l'index unique sur `id_personne: 7058`, `PROFILE` mesure **`NodeUniqueIndexSeek` (`2 DbHits`)**, **`10 506 DbHits` au total**, **`217 144 octets` (~`212 Kio`)** et **`6 ms` à chaud** (`122 ms` à froid) pour 5 recommandations.

---

## 5. Décision

Nous choisissons **l'option B (Oracle + MongoDB Zone Sharding + Neo4j auto-hébergé)** parce qu'Oracle protège l'intégrité transactionnelle lors des pics (`C4`, `C7`), MongoDB exploite la localité de plus de 92,7 % par site (`R10`) en `SINGLE_SHARD`, et Neo4j répond aux recommandations multi-sauts en quelques millisecondes sans exposer de données nominatives ni créer de dépendance cloud.

---

## 6. Conséquences et risques

- **Facile :** routage local par site (`SINGLE_SHARD`), recherche catalogue multi-critères (`{ ville: 1, categorie: 1, debut: 1 }`), calcul de recommandations collaboratives en `6 ms` sans charger Oracle.
- **Difficile :** maintenir la synchronisation Oracle → MongoDB/Neo4j (`export_from_oracle.sql`) et traiter les requêtes transversales multi-sites (`SHARD_MERGE` pour les `11 561` usagers `C6`).
- **Risques et parades :**
  - *Dérive entre Oracle et NoSQL :* parade par export différentiel planifié (ou CDC) et contrôles automatiques des totaux `C1`/`C3`.
  - *Scan complet sur l'historique d'un usager multi-sites dans MongoDB :* parade par ajout d'un index secondaire local `{ id_personne: 1 }` sur chaque shard.
  - *Sécurité locale désactivée en TP (`Access control is not enabled`, `NEO4J_AUTH: none`) :* activation obligatoire de RBAC, mTLS/keyFile et chiffrement au repos avant mise en production.
- **Seuil de révision :** si la part des inscriptions multi-sites dépasse **25 %** (dégradant le bénéfice du Zone Sharding) ou si la volumétrie annuelle reste sous **100 000 inscriptions**, l'option A (Oracle seul) sera réévaluée pour réduire le coût d'exploitation.

---

## 7. Volet RGPD

- **Données personnelles concernées :** identifiant technique pseudonymisé `id_personne`, ville/site de rattachement et historique d'ateliers réservés. Aucune donnée nominative directe (nom, prénom, e-mail, téléphone) n'est exportée hors d'Oracle.
- **Minimisation (qui voit quoi) :** seul Oracle (accès restreint par rôles/vues) détient l'identité civile ; MongoDB et Neo4j ne manipulent que `id_personne` et les faits d'activité ; chaque site n'interroge que son fragment local par défaut.
- **Durée de conservation et mécanisme :** conservation des inscriptions actives et de l'historique de recommandation pendant **3 ans après la dernière activité** (au-delà, purge annuelle automatisée dans Oracle et Neo4j, et index **TTL** MongoDB sur le champ date d'expiration des documents d'historique).
- **Droit à l'effacement (copies, répliques et sauvegardes comprises) :** toute demande d'effacement déclenche une procédure coordonnée : suppression/anonymisation dans Oracle, `deleteMany({ id_personne })` dans MongoDB (propagé par oplog aux secondaires des Replica Sets avec `w: "majority"`), `MATCH (p:Personne {id_personne}) DETACH DELETE p` dans Neo4j, et purge des fichiers CSV d'export temporaires. Les sauvegardes chiffrées (snapshots) sont conservées **30 jours glissants** puis purgées automatiquement, ce délai figurant au registre des traitements.
- **Localisation et transferts :** hébergement auto-géré sur les serveurs du réseau en France (Union européenne), aucun transfert hors UE ; chiffrement TLS en transit et chiffrement disque au repos exigés en production.

---

## 8. Liens

Livrables `L6` (`distribution/`, `docs/L6_CAP_PACELC.md`, `nosql/mongodb/`), `L7` (`nosql/export_from_oracle.sql`, `nosql/neo4j/`), `JOURNAL.md` et `ADR-01` (décisions relationnelles `L1`–`L5`).