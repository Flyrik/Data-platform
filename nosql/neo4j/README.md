# Neo4j (L7) — Graphe et moteur de recommandation d'ateliers

Ce dossier contient les scripts Cypher et les résultats mesurés pour le moteur de recommandation du réseau de médiathèques (livrable **L7 — NoSQL**).

## 1. Contenu du dossier

- `01_load_neo4j.cypher` : chargement des nœuds (`:Mediatheque`, `:Atelier`, `:Categorie`, `:Personne`) et des relations (`:SE_DEROULE_A`, `:APPARTIENT_A`, `:A_RESERVE`) via `LOAD CSV`.
- `02_recommandations.cypher` : vérifications des volumes, recommandation collaborative ciblée, recommandation par catégorie préférée et mesure `PROFILE`.
- `resultats_neo4j.txt` : sortie brute d'exécution et plan `PROFILE`.

## 2. Prérequis et mise en place des CSV

Les données sources propres sont exportées directement depuis la base Oracle de référence (`L2`) par `nosql/export_from_oracle.sql` (règles métier `C1`–`C3` validées et minimisation RGPD : aucune donnée nominative directe).

### Option A — Via le conteneur `bdd-kit` du cours (procédure utilisée)

Le conteneur Neo4j fourni par `bdd-kit` (`C:\bdd-kit\3-nosql`) monte par défaut le dossier `C:\bdd-kit\donnees\aeroports\` pour `LOAD CSV`.

1. Copier les 3 fichiers CSV préparés dans `C:\bdd-kit\donnees\aeroports\`.
2. Démarrer le conteneur Neo4j depuis `C:\bdd-kit\3-nosql` :

```powershell
docker compose --profile neo4j up -d
```

> **Note de portabilité :** cette dépendance à `C:\bdd-kit\donnees\aeroports\` sert uniquement à réutiliser le conteneur du cours sans le recréer. Pour un rendu entièrement autonome hors `bdd-kit`, un `docker-compose.yml` local montant directement les dossiers du dépôt peut être ajouté.

## 3. Exécution des scripts

Depuis la racine du dépôt `Data-platform` :

```powershell
# 1. Chargement du graphe
Get-Content nosql/neo4j/01_load_neo4j.cypher -Raw | docker exec -i neo4j cypher-shell

# 2. Exécution des recommandations et sauvegarde du plan PROFILE
Get-Content nosql/neo4j/02_recommandations.cypher -Raw | docker exec -i neo4j cypher-shell | Tee-Object nosql/neo4j/resultats_neo4j.txt
```

Pour arrêter le conteneur après les tests :

```powershell
cd C:\bdd-kit\3-nosql
docker compose --profile neo4j stop
```

## 4. Résultats validés

- **Volumes chargés** :
  - `4` médiathèques (`Siège` Paris, `Site Lille`, `Site Nantes`, `Site Lyon`)
  - `18 905` personnes (`C1`)
  - `326 369` réservations confirmées (`C3`)
  - `61 155` ateliers réservés
- **Performance (`PROFILE` sur la recommandation collaborative)** :
  - La requête globale non filtrée atteignait le plafond mémoire (`dbms.memory.transaction.total.max threshold reached` : `715,0 MiB` / `716,8 MiB`).
  - Après ancrage sur un usager cible via l'index unique (`{id_personne: 7058}`, opérateur `NodeUniqueIndexSeek` en `2 DbHits`) et placement de `PROFILE` en début de requête : **`6 ms` à chaud** (`122 ms` à froid), **`10 506 DbHits`**, **`217 144 octets` (~`212 Kio`)** pour `5` recommandations retournées.