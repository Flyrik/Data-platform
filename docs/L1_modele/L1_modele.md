# L1 – Modèle

Réseau de médiathèques (groupe 01) : un siège (Paris) et trois sites (Lille, Nantes, Lyon).

## 1. Défauts relevés dans les CSV

Mesurés sur les fichiers de `Data/` (profilage du 20/12/2026). Ils décident des contraintes du script.

| Fichier | Défaut | Nombre | Traitement dans le modèle |
|---|---|---|---|
| inscriptions | atelier inexistant | 200 | rejet tracé dans `INSCRIPTION_REJET` (refusé par `fk_inscription_atelier`) |
| inscriptions | date d'inscription après le début de l'atelier | 103 | rejet tracé (motif `DATE_APRES_DEBUT`) |
| inscriptions | montant négatif | 54 | rejet tracé (refusé par `ck_inscription_montant`) |
| inscriptions | deux lignes identiques (346888 et 346890 : membre 805, atelier 56972, même seconde, groupe G00413) | 1 paire | conservées : la clé est `id_inscription`, et la définition d'une opération valide ne les exclut pas |
| membres | même adresse à la casse près (ex. 451 / 18974) | 87 paires | la ligne la plus récente pointe vers l'autre via `id_doublon_de` (association réflexive) |
| membres | adresse vide | 34 | acceptées : `email` est facultatif, chaque ligne compte pour une personne |
| ateliers | prix unitaire à 0 | 2 095 | pas un défaut : atelier gratuit, `prix_unitaire >= 0` |

Les trois motifs de rejet ne se recouvrent pas (357 opérations non valides au total).

## 2. Règles de gestion

| N° | Règle | Mise en œuvre |
|---|---|---|
| RG1 | Le réseau comprend un siège et des sites ; chaque médiathèque a un rôle, `SIEGE` ou `SITE`. | `ck_mediatheque_role` |
| RG2 | Le nom d'une médiathèque est unique. | `uq_mediatheque_nom` |
| RG3 | Un membre est rattaché à une et une seule médiathèque ; une médiathèque peut avoir 0 ou plusieurs membres. | `fk_membre_mediatheque` + `NOT NULL` |
| RG4 | Un membre a un nom, un prénom et une date d'adhésion ; l'adresse électronique et le téléphone sont facultatifs. | `nn_membre_*` |
| RG5 | Deux membres désignent la même personne si leurs adresses sont identiques après mise en minuscules et suppression des espaces ; une seule ligne principale par adresse. | colonne virtuelle `email_normalise` + index unique `uq_membre_email_principal` |
| RG6 | Une ligne doublon désigne une autre ligne membre (sa ligne principale), jamais elle-même. | `fk_membre_doublon`, `ck_membre_doublon_soi` |
| RG7 | Un atelier appartient à une et une seule catégorie (jeux, lecture, musique, numérique, écriture). | `fk_atelier_categorie` + `NOT NULL` |
| RG8 | Un atelier est organisé par une et une seule médiathèque ; c'est le site de toutes ses inscriptions. | `fk_atelier_mediatheque` + `NOT NULL` |
| RG9 | Un atelier a une durée et une capacité strictement positives et un prix unitaire positif ou nul (gratuit possible). | `ck_atelier_duree`, `ck_atelier_capacite`, `ck_atelier_prix` |
| RG10 | Une inscription relie un membre, un atelier et un instant ; un membre peut s'inscrire plusieurs fois au même atelier. | `fk_inscription_membre`, `fk_inscription_atelier`, clé `id_inscription` |
| RG11 | Une inscription réserve au moins une place. | `ck_inscription_places` |
| RG12 | Le montant d'une inscription est positif ou nul et vaut nb_places × prix unitaire. | `ck_inscription_montant` ; le montant est calculé par le package du L4 pour les inscriptions groupées |
| RG13 | Le statut d'une inscription est `CONFIRMEE` ou `ANNULEE`. | `ck_inscription_statut` |
| RG14 | On ne s'inscrit pas après le début de l'atelier. | rejet au chargement (L2), trigger pour les nouvelles inscriptions (L4) |
| RG15 | Les inscriptions passées en une fois portent le même `id_groupe` et peuvent engager plusieurs sites. | colonne `id_groupe` + index ; procédure tout-ou-rien (L4) |
| RG16 | Les places confirmées d'un atelier ne dépassent pas sa capacité. | non imposée à l'historique (C7 mesure les dépassements) ; refusée pour les nouvelles inscriptions par la procédure du L4 |
| RG17 | Une opération non valide n'est pas supprimée : elle est conservée avec son motif. | table `INSCRIPTION_REJET`, `ck_rejet_motif` |

## 3. Schéma entité-association

![MCD](L1_MCD_Image.png)

Source : [L1_MCD_mediatheques.drawio](L1_MCD_mediatheques.drawio).

- **Association ternaire porteuse** : S'INSCRIRE (MEMBRE × ATELIER × INSTANT) porte `id_inscription`, `nb_places`, `montant`, `statut` et `id_groupe`.
- **Association réflexive** : EST_DOUBLON_DE (MEMBRE → MEMBRE).

## 4. Schéma relationnel

Clés primaires soulignées, clés étrangères précédées de `#`.

- **MEDIATHEQUE** (<u>id_mediatheque</u>, nom, ville, role)
- **CATEGORIE** (<u>code_categorie</u>, libelle)
- **MEMBRE** (<u>id_membre</u>, nom, prenom, email, email_normalise, telephone, ville, date_adhesion, #id_mediatheque, #id_doublon_de)
- **ATELIER** (<u>id_atelier</u>, libelle, #code_categorie, #id_mediatheque, debut, duree_minutes, capacite, prix_unitaire)
- **INSCRIPTION** (<u>id_inscription</u>, #id_membre, #id_atelier, date_inscription, nb_places, montant, statut, id_groupe)
- **INSCRIPTION_REJET** (<u>id_inscription</u>, id_membre, id_atelier, date_inscription, nb_places, montant, statut, id_groupe, motif, date_rejet)

Passage du MCD au relationnel :

- Les associations 1,1 (APPARTENIR, ORGANISER, RATTACHER) deviennent des clés étrangères dans la table côté 1,1.
- EST_DOUBLON_DE (0,1 côté doublon) devient la clé étrangère facultative `id_doublon_de` dans MEMBRE.
- S'INSCRIRE devient la table INSCRIPTION. L'entité INSTANT ne donne pas de table : sa seule propriété devient la colonne `date_inscription`. La clé est `id_inscription` et non le trio (membre, atelier, date), qui n'est pas unique (voir §1).
- INSCRIPTION_REJET garde les valeurs brutes en texte, pour pouvoir y ranger des lignes qu'aucune contrainte n'accepte.

## 5. Script de création

[`sql/01_L1_creation.sql`](../../sql/01_L1_creation.sql) : toutes les contraintes sont nommées (`pk_`, `fk_`, `nn_`, `ck_`, `uq_`). Le script est relançable : il supprime d'abord les tables existantes.

Choix d'encodage : le rôle est stocké en `SIEGE` / `SITE` (sans accent) pour que la contrainte ne dépende pas du jeu de caractères du client SQL ; le chargement (L2) convertit `siège` / `site` du CSV.
