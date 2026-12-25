# L3 – Normalisation

Script : `sql/04b_L3_normalisation.sql` (compte `club`, après `02_L2_chargement.sql`). Il ne modifie aucune table du L1 : tout est créé dans des tables `L3_*`.

## 1. Fichier des opérations à plat

`L3_OPERATION_PLAT` : une ligne par inscription valide, avec tout l'usager, tout l'atelier et leurs médiathèques. **353 660 lignes, 30 colonnes, clé `id_inscription`.**

| Anomalie | Exemple mesuré |
|---|---|
| Insertion | le siège (Paris) n'a ni membre ni atelier : il n'existe pas dans le fichier |
| Mise à jour | changer la capacité d'un atelier : jusqu'à 17 lignes ; le téléphone d'un membre : jusqu'à 38 ; le nom du site de Lyon : au moins 160 541 |
| Suppression | supprimer la seule inscription d'un atelier fait disparaître l'atelier |

## 2. Dépendances fonctionnelles

Test : X → Y est vérifiée si (nombre de couples (X, Y) distincts) − (nombre de X distincts) = 0.

| N° | Dépendance | Écart |
|---|---|---|
| DF1 | `id_inscription` → toutes les autres colonnes | 0 (clé primaire) |
| DF2 | `id_membre` → nom, prénom, email, téléphone, ville, date d'adhésion, `id_personne`, médiathèque de rattachement | 0 |
| DF3 | `id_atelier` → libellé, catégorie, médiathèque, début, durée, capacité, prix unitaire | 0 |
| DF4 | `code_categorie` → libellé de la catégorie | 0 |
| DF5 | `id_mediatheque` → nom, ville, rôle | 0 |
| DF6 | (`id_atelier`, `nb_places`) → `montant` (RG12) | 0 |
| DF7 | `id_groupe` → `id_personne` (un panier appartient à une personne) | 0 |

`id_personne` est la ligne principale du membre : `NVL(id_doublon_de, id_membre)`.

**Dépendances écartées, contredites par les données :**

- (`id_membre`, `id_atelier`, `date_inscription`) → `id_inscription` : 1 écart (inscriptions 346888 et 346890). La clé reste donc `id_inscription`.
- `id_groupe` → `id_membre` : 18 écarts. Dans ces 18 groupes, la même personne apparaît sous ses deux lignes de membre.

**Dépendances écartées, vraies dans les données mais sans règle de gestion :**

- `ville` du membre → médiathèque de rattachement : aucune règle n'oblige un Lillois à s'inscrire à Lille.
- `id_groupe` → `statut` et `id_groupe` → `nb_places` : rien n'interdit d'annuler un seul atelier du groupe.

## 3. Décomposition

| Forme | Fichier à plat |
|---|---|
| 1NF | Oui : valeurs atomiques, une clé |
| 2NF | Oui : la clé n'a qu'une colonne, donc aucune dépendance partielle |
| 3NF | **Non** : DF2 à DF6 partent de colonnes qui ne sont pas clés (ex. `id_inscription` → `id_atelier` → `capacite`) |

On sort une table par dépendance transitive :

- **L3_MEDIATHEQUE** (<u>id_mediatheque</u>, nom, ville, role) – DF5
- **L3_CATEGORIE** (<u>code_categorie</u>, libelle) – DF4
- **L3_MEMBRE** (<u>id_membre</u>, nom, prenom, email, telephone, ville, date_adhesion, id_personne, #id_mediatheque) – DF2
- **L3_ATELIER** (<u>id_atelier</u>, libelle, #code_categorie, #id_mediatheque, debut, duree_minutes, capacite, prix_unitaire) – DF3
- **L3_INSCRIPTION** (<u>id_inscription</u>, #id_membre, #id_atelier, date_inscription, nb_places, statut, id_groupe) – DF1

`montant` disparaît : il se recalcule par `nb_places × prix_unitaire` (DF6).

**Forme atteinte.** L3_MEDIATHEQUE, L3_CATEGORIE, L3_ATELIER et L3_INSCRIPTION sont en BCNF pour les dépendances retenues : tout déterminant y est une clé. L3_MEMBRE garde un écart : `id_personne` → nom, prénom, téléphone, alors que `id_personne` n'est pas une clé à cause des 87 doublons. Une 3NF stricte demanderait une table PERSONNE séparée. Nous gardons les deux lignes, comme décidé au L1, pour conserver les données d'origine : la redondance se limite à 87 lignes sur 18 992.

**Preuves :**

- Les clés primaires sont posées après le remplissage : Oracle les refuserait si une dépendance était fausse.
- Sans perte : la jointure des 5 tables redonne le fichier à plat (`MINUS` dans les deux sens : 0 et 0).
- Volume : 10 609 800 valeurs à plat contre 3 136 362 après décomposition, soit 3,4 fois moins. Sur disque : 11 144 blocs à plat contre 2 791 pour les 5 tables, soit 4 fois moins.

**Comparaison avec le L1.** On retrouve les tables du L1. Seule différence : `INSCRIPTION` du L1 contient `montant`, donc n'est pas en 3NF stricte (voir § 4).

## 4. Dénormalisation assumée

**Décision : recopier `id_mediatheque` (le site de l'atelier) sur l'inscription**, dans `L3_INSCRIPTION_SITE`. La table n'est plus en 3NF, car `id_atelier` → `id_mediatheque`.

**Pourquoi :**

- Le site d'une opération est demandé par C5, C6, C8, R8, R10 et la vue `mv_ca_site` : chaque fois, il faut joindre 353 660 inscriptions à 61 224 ateliers.
- C'est le critère de distribution du L6 : la fragmentation Oracle fait cette jointure, et `export_from_oracle.sql` ajoute déjà `id_mediatheque` aux inscriptions pour la clé de sharding MongoDB.
- Un atelier change rarement de site : la copie est lue souvent et modifiée presque jamais.

**Coût :** avec le site et le montant, une ligne passe de 36 à 42 octets en moyenne et la table de 2 014 à 2 313 blocs (+ 15 %). Il y a aussi une colonne de plus à renseigner à chaque insertion.

**Garantie de cohérence :** clé étrangère composite (`id_atelier`, `id_mediatheque`) vers ATELIER. Un site différent de celui de l'atelier est refusé (`ORA-02291`), sans trigger. Elle est `DEFERRABLE`, pour pouvoir déplacer un atelier et ses inscriptions dans une même transaction.

**Le montant**, déjà présent dans `INSCRIPTION` depuis le L1, est lui aussi une redondance assumée : il garde le prix payé. Si le prix d'un atelier change, un montant recalculé fausserait le chiffre d'affaires passé.

**Mesures** (chiffre d'affaires par site, C5) :

| | 3NF | Dénormalisé |
|---|---|---|
| Tables lues | 2 (jointure) | 1 |
| Lignes des tables lues | 414 884 | 353 660 |
| Résultat Lille / Nantes / Lyon | 799 072 / 1 138 560 / 1 631 584 | identique |
| Blocs des tables lues (`user_tables`) | 2 548 (2 014 + 534) | 2 313 (− 9 %) |
| Coût estimé du plan (`DBMS_XPLAN`) | 1 234 | 637 (− 48 %) |

Mesures du 25/12/2026 sur l'Oracle du kit (23.26.3). Le gain vient surtout de la jointure évitée : le nombre de blocs baisse peu, mais le coût estimé est presque divisé par deux.
