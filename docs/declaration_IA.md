# Déclaration d'usage de l'IA

Projet Data Storage Systems – groupe 01, Réseau de médiathèques.



## 1. Outils utilisés

| Outil | Utilisé par | Livrables |
|---|---|---|
| Claude Code (Anthropic, modèle Claude Opus 5.5) | **[À COMPLÉTER]** | L1 |
| Claude (Anthropic) | Younes | L4, L5, ADR-01 |
| **[À COMPLÉTER : autres outils, ou supprimer la ligne]** | | |

## 2. Pour quoi faire

| Date | Livrable | Usage |
|---|---|---|
| 20/12/2026 | L1 | Exécution du script de création sur un Oracle neuf du kit, et recherche des erreurs |
| 20/12/2026 | L1 | Correction des deux erreurs trouvées dans `sql/01_L1_creation.sql` |
| 20/12/2026 | L1 | Chargement d'essai des CSV pour vérifier les contraintes et les nombres de défauts annoncés |
| 20/12/2026 | L1 | Comparaison du schéma entité-association avec le script SQL |
| 20/12/2026 | – | Rédaction de la première version de cette déclaration |
| **[À COMPLÉTER]** | L1 | Rédaction des règles de gestion, du MCD et du script initial : préciser si une IA a été utilisée |
| 25/12/2026 | L4 | Première version des triggers, du package tout ou rien et de la démo de concurrence |
| 25-27/12/2026 | L5 | Scripts d'optimisation, vue matérialisée et sécurité ; aide à la mesure des blocs lus |
| 26/12/2026 | ADR-01 | Rédaction de l'ADR-01 à partir de nos mesures |

## 3. Ce que nous avons gardé et corrigé

| Proposition de l'IA | Décision | Raison |
|---|---|---|
| Supprimer les 4 lignes vides à l'intérieur des `CREATE TABLE` | Gardée | SQL*Plus interrompt la commande à la première ligne vide (`SP2-0734`, puis `ORA-00942`) |
| Dans l'index `uq_membre_email_principal`, remplacer `email_normalise` par `LOWER(REPLACE(email, ' ', ''))` | Gardée | Oracle refuse une colonne virtuelle dans un index basé sur une fonction (`ORA-54034`) |
| Ajouter un index unique pour n'autoriser qu'un seul siège (RG1) | **[À COMPLÉTER : gardée ou refusée]** | **[À COMPLÉTER]** |
| Noms de tables au pluriel (`inscriptions`, `ateliers`) dans les scripts L4/L5 | Corrigée | Notre schéma est au singulier ; échec de compilation (`ORA-00942`) |
| Index L5 identiques à ceux déjà créés en L1 | Corrigée | Remplacés par un index couvrant et un index de date réellement utiles |
| Rôle `lecteur_stats` créé par `club` | Corrigée | `club` n'a pas `CREATE ROLE` (`ORA-01031`) ; rôle créé par `system` |

## 4. Cas où l'IA s'est trompée

**Cas 1 (L1).** Le 20/12/2026, Claude a écrit un script d'essai pour charger les CSV dans le modèle du L1.

**Erreur.** Pour convertir le rôle des médiathèques, il a utilisé `role LIKE 'si%'` afin de repérer le siège. Or « site » commence aussi par « si » : les quatre médiathèques ont été enregistrées comme `SIEGE`.
**Détection.** L'erreur a été vue par l'IA elle-même, en relisant le contenu de la table `MEDIATHEQUE` affiché après le chargement : Lille, Nantes et Lyon y étaient notés `SIEGE`. Aucune contrainte ne l'avait signalée, car `SIEGE` est une valeur autorisée par `ck_mediatheque_role`.

**Correction.** La condition a été corrigée et le chargement relancé : un siège (Paris) et trois sites. L'erreur ne concernait que le script d'essai, qui n'est pas dans le dépôt.

**Ce que nous en retenons.** Un script qui s'exécute sans erreur peut quand même donner un résultat faux : il faut contrôler les données après chaque chargement.

**Cas 2 (L4/L5).** Le 25/12/2026, Claude a généré une première version des scripts L4 et L5.

**Erreur.** Les scripts utilisaient des noms de tables au pluriel (`inscriptions`, `ateliers`), alors que notre schéma L1 est au singulier.
**Détection.** Au lancement dans SQL Developer, échec de compilation et `ORA-00942: table or view does not exist`.
**Correction.** Les noms ont été alignés sur le schéma réel et les scripts relancés sans erreur.

**[À COMPLÉTER : ajouter si possible une erreur détectée pour chaque personne du grp]**
