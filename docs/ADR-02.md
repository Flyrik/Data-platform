# ADR-02 : Architecture polyglotte (MongoDB shardé + Neo4j) pour la distribution et le moteur de recommandation

* **Statut :** Accepté
* **Date :** Décembre 2026
* **Auteur :** Reda (Groupe 01 — Réseau de médiathèques)
* **Périmètre :** Livrables L6 (Distribution), L7 (NoSQL)

---

## 1. Contexte

Le réseau de médiathèques regroupe **4 sites** (`Siège` à Paris, `Lille`, `Nantes`, `Lyon`) pour un jeu de données nettoyé comprenant **18 905 personnes distinctes** (`C1`), **61 224 ateliers** et **353 660 inscriptions valides** (`357` inscriptions invalides rejetées — `C2`), dont **326 369 inscriptions confirmées** (`C3`).

Un seul moteur relationnel (Oracle) reste adapté pour la cohérence transactionnelle forte et la gestion administrative de référence, mais montre ses limites sur deux besoins précis :
1. **Répartir physiquement les données par site** tout en conservant une recherche rapide dans le catalogue des ateliers (`L6` / `L7`).
2. **Calculer des recommandations d'ateliers** basées sur les comportements croisés des usagers (filtrage collaboratif à plusieurs sauts), coûteuses en jointures SQL (`L7`).

---

## 2. Décision

Adopter une **architecture polyglotte** complémentaire au socle relationnel :

1. **MongoDB 8.0 en cluster shardé (avec Zone Sharding)** pour :
   * le catalogue enrichi des ateliers (avec pré-calcul des `places_confirmees` et `places_restantes`) ;
   * la distribution géographique des inscriptions sur 3 shards Replica Sets (`shard1-rs` pour Lille, `shard2-rs` pour Nantes, `shard3-rs` pour Lyon) pilotés par un config server (`configsvr1`) et un routeur (`mongos`).
   * **Clé de sharding choisie :** clé composée `{ id_mediatheque: 1, id_atelier: 1 }`, alignée sur les accès opérationnels locaux par site.
2. **Neo4j 5** pour le graphe de recommandations d'ateliers :
   * nœuds `:Mediatheque`, `:Atelier`, `:Categorie`, `:Personne` ;
   * relations `:SE_DEROULE_A`, `:APPARTIENT_A` et `:A_RESERVE` (chargées uniquement à partir des `326 369` inscriptions confirmées).

---

## 3. Alternatives considérées

| Option | Avantages | Limites / Raison du rejet |
| :--- | :--- | :--- |
| **Tout en relationnel (Oracle seul)** | Cohérence ACID native, un seul moteur à administrer | Requêtes collaboratives à plusieurs sauts lourdes en jointures ; catalogue moins flexible |
| **MongoDB seul (avec sharding par défaut)** | Un seul moteur NoSQL | Pas adapté aux traversées de graphe ; avec un volume de `90,97 MiB` (< taille de chunk par défaut de `128 MiB`), MongoDB concentre tout sur un seul shard sans Zone Sharding |
| **MongoDB (Zone Sharding) + Neo4j (retenue)** | Chaque moteur est utilisé sur son point fort : localisation par site + catalogue, et recommandation par graphe | Deux moteurs supplémentaires à exploiter, synchroniser et superviser |

---

## 4. Conséquences et preuves mesurées

### 4.1. MongoDB — Distribution par site (`L6`)

Après activation du **Zone Sharding** par site (`01b_zones_sharding.js`) et purge des documents orphelins (`cleanupOrphaned` sur `shard2a`), la collection `mediatheques.inscriptions` (`353 660` documents, `90,97 MiB`, taille moyenne `269 B`) est répartie comme suit :

| Shard / Site | Documents | Part des documents | Volume | Part des données | Chunks |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `shard1-rs` (Lille — `27018`) | `79 803` | `22,56 %` | `20,54 MiB` | `22,58 %` | `1` |
| `shard2-rs` (Nantes — `27019`) | `113 316` | `32,04 %` | `29,14 MiB` | `32,03 %` | `3` |
| `shard3-rs` (Lyon — `27020`) | `160 541` | `45,39 %` | `41,28 MiB` | `45,38 %` | `1` |
| **Total cluster** | **`353 660`** | **`100 %`** | **`90,97 MiB`** | **`100 %`** | **`5`** |

*Note d'exploitation :* le `countDocuments()` vu par `mongos` est resté exact (`353 660`) même avant la purge manuelle des orphelins laissés temporairement par le *range deleter*.

### 4.2. MongoDB — Plans d'exécution et recherche catalogue (`L6` / `L7`)

* **Requête ciblée** (avec la clé `id_mediatheque: 4` et `id_atelier: 2`) : plan **`SINGLE_SHARD`** routé uniquement vers `shard3-rs` (Lyon), avec accès indexé **`IXSCAN`** (`id_mediatheque_1_id_atelier_1`).
* **Requête transversale** (sans la clé, filtre sur `id_membre: 7058`) : plan **`SHARD_MERGE`** interrogeant les **3 shards en parallèle** (`COLLSCAN` + `SHARDING_FILTER`). Cela met en évidence le compromis clé : une requête sans la clé de sharding perd le bénéfice du routage ciblé.
* **Recherche catalogue (`L7`) :** l'index composé `{ ville: 1, categorie: 1, debut: 1 }` répond aux filtres multi-critères (ex. ateliers d'été à Nantes en catégorie `jeux` avec `places_restantes`).

### 4.3. Neo4j — Recommandations et performance mémoire (`L7`)

Le chargement via `LOAD CSV` par lots de `5 000` lignes (`01_load_neo4j.cypher`) a intégré **`18 905` personnes**, **`326 369` réservations confirmées** et **`61 155` ateliers réservés**.

* **Limite observée (requête globale non ancrée) :** une recommandation collaborative croisant toutes les personnes entre elles a atteint le plafond mémoire du conteneur (`dbms.memory.transaction.total.max threshold reached` : `715,0 MiB` utilisés sur `716,8 MiB`).
* **Correctif appliqué :** ancrage sur un seul nœud de départ via l'index unique (`{ id_personne: 'NO_EMAIL_10505' }`).
* **Résultat mesuré (`PROFILE`) :**
  * Temps d'exécution : **`100 ms`**
  * Accès base (`DbHits`) : **`21 755`**
  * Mémoire consommée : **`664 792 octets` (~`649 Kio`)**
  * Résultats retournés : **`5` recommandations** (score = `2` usagers communs)

---

## 5. Sécurité et conformité RGPD

* **Minimisation des données :** aucune donnée nominative directe (nom, prénom, e-mail, téléphone) n'a été chargée dans MongoDB ni dans Neo4j. Les deux moteurs manipulent uniquement des identifiants techniques (`id_membre`, `id_personne`) et des données d'activité (ateliers, catégories, dates, places).
* **Point d'attention avant production :** l'environnement Docker local fonctionne sans authentification (avertissement MongoDB `Access control is not enabled`). En production, l'activation du contrôle d'accès (RBAC + TLS interne entre shards et `mongos`) et de l'authentification Neo4j est obligatoire.
* **Droits des personnes :** en cas de demande de suppression (droit à l'effacement), la purge devra être propagée de façon coordonnée depuis la base de référence vers les collections MongoDB et le nœud `:Personne` correspondant dans Neo4j (ou par pseudonymisation irréversible de `id_personne`).

---

## 6. Points de vigilance et suites

1. **Coût de la double écriture / synchronisation :** définir un pipeline ETL rejouable (batch périodique ou flux d'événements) pour maintenir MongoDB et Neo4j cohérents avec Oracle.
2. **Requêtes transversales MongoDB :** ajouter un index secondaire sur `id_membre` si l'historique multi-sites d'un usager devient une requête fréquente (tout en acceptant le `SHARD_MERGE`).
3. **Autonomie Docker :** documenter et fournir un `docker-compose.yml` autonome pour Neo4j dans `nosql/neo4j/` afin de ne plus dépendre du dossier externe `bdd-kit`.