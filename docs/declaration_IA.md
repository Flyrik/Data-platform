# Déclaration d'usage de l'IA

Projet Data Storage Systems – groupe 01, Réseau de médiathèques.

## 1. Outils utilisés

| Outil | Utilisé par | Livrables |
|---|---|---|
| Claude (Anthropic)| Florian | L1, L2, bonus, rapport |
| Gemini (Google) | Reda | L6, L7, L8 (ADR-02) |
| Claude (Anthropic) | Valery | L3 |
| Claude (Anthropic) | Younes | L4, L5, L8 (ADR-01) |

## 2. Pour quoi faire

| Date | Livrable | Usage |
|---|---|---|
| 20/12/2026 | L1 | Exécution du script de création sur un Oracle neuf du kit, et recherche des erreurs |
| 20/12/2026 | L1 | Correction des deux erreurs trouvées dans `sql/01_L1_creation.sql` |
| 20/12/2026 | L1 | Chargement d'essai des CSV pour vérifier les contraintes et les nombres de défauts annoncés |
| 20/12/2026 | L1 | Comparaison du schéma entité-association avec le script SQL |
| 20/12/2026 | – | Rédaction de la première version de cette déclaration |
| 20/12/2026 | L1 | Rédaction des règles de gestion, du schéma relationnel et de la première version du script de création ; retouches du MCD (ajout de `id_inscription` à S'INSCRIRE, fond blanc) |
| 21/12/2026 – 26/12/2026 | L2 | Écriture de l'étape 3 (remplissage des tables) de `sql/02_L2_chargement.sql`, relecture des scripts, vérification de C1 à C9 et de R1 à R10 par un recalcul séparé à partir des CSV, rédaction du journal de bord L2 |
| 21/12/2026 – 26/12/2026 | Rapport, README | Aide à l'écriture du README & Rapport|
| 20/12/2026 | L6, L7 | Aide au débogage sur mes scripts (dépassement mémoire Neo4j `dbms.memory.transaction.total.max` et purge des orphelins MongoDB `cleanupOrphaned`) |
| 22/12/2026 | L6, L7 | Correction d'une erreur d'écriture dans mon script `nosql/export_from_oracle.sql` (`/scripts` monté en lecture seule dans le conteneur Oracle) |
| 23/12/2026 | L6, L7 | Corrections mineures de noms de champs dans mes scripts `02_mesures_sharding.js` et `02_recommandations.cypher` après alignement sur Oracle L2 |
| 24/12/2026 | L6, L8 | Relecture et corrections syntaxiques sur mes scripts `distribution/`, puis vérification de conformité de `docs/ADR-02.md` par rapport au modèle imposé |
| 25/12/2026 | L3 | Rédaction du script `sql/04b_L3_normalisation.sql` 
| 25/12/2026 | L3 | report des mesures (coût des plans) et rédaction du journal de bord L3 |
| 25/12/2026 | L3 | Aide à la Rédaction de la sortie Oracle |
| 25/12/2026 – 27/12/2026 | L4, L5 | Première version du code (triggers, package tout ou rien, optimisation, sécurité), puis vérification et correction sur notre base |
| 26/12/2026 | L8 (ADR-01) | Rédaction de l'ADR-01 à partir de nos mesures |
| 28/12/2026 | Bonus | Écriture et test du script `sql/12_bonus_objet.sql` (type objet, héritage, méthode) |

## 3. Ce que nous avons gardé et corrigé

| Proposition de l'IA | Décision | Raison |
|---|---|---|
| Supprimer les 4 lignes vides à l'intérieur des `CREATE TABLE` | Gardée | SQL*Plus interrompt la commande à la première ligne vide (`SP2-0734`, puis `ORA-00942`) |
| Dans l'index `uq_membre_email_principal`, remplacer `email_normalise` par `LOWER(REPLACE(email, ' ', ''))` | Gardée | Oracle refuse une colonne virtuelle dans un index basé sur une fonction (`ORA-54034`) |
| Ajouter un index unique pour n'autoriser qu'un seul siège (RG1) | Refusée | Les données ne contiennent qu'un seul siège (Paris) et la liste des médiathèques ne change presque jamais : l'index ajouterait de la complexité sans corriger un défaut réel |
| Ancrer la requête collaborative Neo4j sur un nœud `:Personne` unique via l'index d'unicité | Gardée | Corrige le dépassement du plafond mémoire transactionnel (`716,8 MiB`) et ramène l'exécution à `6 ms` (`10 506 DbHits`) |
| Corriger `id_membre` / `places_restantes` en `id_personne` / `capacite` dans `02_mesures_sharding.js` | Gardée | Alignement nécessaire après le rechargement des collections depuis l'export Oracle L2 |
| Compléter `docs/ADR-02.md` (ordre des 8 rubriques, seuil de révision, sous-rubriques RGPD) | Gardée et adaptée | Mise en conformité avec le gabarit demandé tout en conservant nos propres mesures vérifiées |
| Recopier `id_mediatheque` sur l'inscription, avec une clé étrangère composite (L3) | Gardée | Évite une jointure pour le chiffre d'affaires par site : coût estimé de 1 234 à 637 sur notre Oracle |
| Noms de tables au pluriel dans les scripts L4/L5 | Corrigée | Notre schéma est au singulier ; échec de compilation (`ORA-00942`) |
| Rôle `lecteur_stats` créé par `club` | Corrigée | `club` n'a pas `CREATE ROLE` (`ORA-01031`) ; rôle créé par `system` |

## 4. Cas où l'IA s'est trompée

### Cas 1 — Chargement L1 (Claude Code)

**Contexte.** Le 20/12/2026, Claude a écrit un script d'essai pour charger les CSV dans le modèle du L1.

**Erreur.** Pour convertir le rôle des médiathèques, il a utilisé `role LIKE 'si%'` afin de repérer le siège. Or « site » commence aussi par « si » : les quatre médiathèques ont été enregistrées comme `SIEGE`.

**Détection.** L'erreur a été vue par l'IA elle-même, en relisant le contenu de la table `MEDIATHEQUE` affiché après le chargement : Lille, Nantes et Lyon y étaient notés `SIEGE`. Aucune contrainte ne l'avait signalée, car `SIEGE` est une valeur autorisée par `ck_mediatheque_role`.

**Correction.** La condition a été corrigée et le chargement relancé : un siège (Paris) et trois sites. L'erreur ne concernait que le script d'essai, qui n'est pas dans le dépôt.

**Ce que nous en retenons.** Un script qui s'exécute sans erreur peut quand même donner un résultat faux : il faut contrôler les données après chaque chargement.

### Cas 2 — Répartition des données en sharding MongoDB (Gemini, Reda)

**Contexte.** Le 20/12/2026, pour répartir la collection `mediatheques.inscriptions` sur les 3 shards (`Lille`, `Nantes`, `Lyon`), Gemini a suggéré une configuration de sharding standard sur la clé `{ id_mediatheque: 1, id_atelier: 1 }` sans définir de zones géographiques.

**Erreur.** L'IA supposait que l'activation du sharding répartirait automatiquement les 353 660 documents sur les trois shards. Or, le volume total de la collection (`63,19 MiB` après alignement Oracle) est inférieur à la taille de chunk par défaut de MongoDB (`128 MiB`) : le balancer ne découpe pas la collection et laisse 100 % des données sur un seul shard.

**Détection.** L'exécution de `db.inscriptions.getShardDistribution()` a montré que tous les documents restaient concentrés sur un seul shard, contredisant l'objectif de distribution par site.

**Correction.** Ajout du script `nosql/mongodb/01b_zones_sharding.js` configurant explicitement le **Zone Sharding** par plage d'`id_mediatheque` (`2` → `shard1-rs`, `3` → `shard2-rs`, `4` → `shard3-rs`), puis purge des orphelins (`cleanupOrphaned`), obtenant la répartition exacte (`79 803` / `113 316` / `160 541` documents).

**Ce que nous en retenons.** En bases distribuées, un mécanisme théoriquement actif (sharding) peut rester inopérant selon la volumétrie réelle ; seul le contrôle des métriques physiques du cluster valide la répartition.

### Cas 3 — Scripts L4/L5 (Claude, Younes)

**Contexte.** Le 25/12/2026, Claude a généré une première version des scripts L4 et L5.

**Erreur.** Les scripts utilisaient des noms de tables au pluriel (`inscriptions`, `ateliers`), alors que notre schéma est au singulier.

**Détection.** Au lancement dans SQL Developer, échec de compilation et `ORA-00942: table or view does not exist`.

**Correction.** Les noms ont été alignés sur le schéma réel et les scripts relancés sans erreur.
