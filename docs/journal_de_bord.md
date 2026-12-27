# Journal de bord – groupe 01

## L1 – Modèle

**20/12/2026**
- Profilage des CSV : 200 inscriptions sur un atelier inexistant, 103 inscriptions après le début de l'atelier, 54 montants négatifs, 87 membres en double (même email à la casse près), 34 emails vides.
- MCD sur draw.io, puis script `01_L1_creation.sql` et `L1_modele.md`.

Décisions :
- Inscriptions non valides : rejet tracé dans `INSCRIPTION_REJET` avec un motif, rien n'est supprimé.
- Doublons de membres : on garde les deux lignes, le doublon pointe vers la ligne principale (`id_doublon_de`, association réflexive).
- Clé de `INSCRIPTION` = `id_inscription`, car le trio (membre, atelier, date) n'est pas unique (inscriptions 346888 et 346890).
- Rôle stocké en `SIEGE` / `SITE` sans accent.
- Capacité des ateliers (RG16) non imposée aux données existantes, contrôlée par la procédure du L4 pour les nouvelles inscriptions.

Erreurs, en relançant le script sur un Oracle neuf du kit :
- `SP2-0734: unknown command beginning "date_adhes..."` puis `ORA-00942: table or view "CLUB"."MEMBRE" does not exist`
  → lignes vides à l'intérieur des `CREATE TABLE` : SQL*Plus coupe la commande. Lignes vides supprimées.
- `ORA-54034: virtual columns not allowed in functional index expressions` sur `uq_membre_email_principal`
  → l'index utilisait la colonne virtuelle `email_normalise`. Remplacée par `LOWER(REPLACE(email, ' ', ''))` dans l'index.

Script relancé deux fois de suite sans erreur après correction.

## L2 – Chargement et requêtes

**21/12/2026**
- Chargement des CSV par tables externes (`ORACLE_LOADER`) dans `02_L2_chargement.sql`, puis contrôles C1 à C9 (`03_L2_controles.sql`) et requêtes R1 à R10 (`04_L2_requetes.sql`).

Décisions :
- Lecture des CSV en pur SQL par tables externes, sans outil à installer.
- Dossier `Data/` copié dans `scripts/` du kit, que le conteneur voit sous `/scripts/Data`.
- Inscriptions triées en une seule passe (`INSERT ALL`) : valides dans `INSCRIPTION`, non valides dans `INSCRIPTION_REJET` avec un seul motif chacune.
- Membre principal d'une adresse = plus petit `id_membre` parmi les doublons (`MIN(id) OVER (PARTITION BY email normalisé)`).
- Script relançable : les tables sont vidées avant d'être remplies, et il s'arrête à la première erreur (`WHENEVER SQLERROR EXIT FAILURE ROLLBACK`).

Problèmes rencontrés :
- `club` n'a pas le droit de créer un DIRECTORY
  → script `00_prerequis_system.sql`, lancé une fois avec `system`, qui crée `dir_csv` et donne la lecture à `club`.
- Le dossier `/scripts` est monté en lecture seule : Oracle ne peut pas y écrire ses fichiers log, bad et discard
  → `NOLOGFILE NOBADFILE NODISCARDFILE` sur les 4 tables externes.
- Fins de ligne Windows : un `\r` reste collé à la dernière colonne de chaque ligne
  → `RTRIM(..., CHR(13))` sur la dernière colonne de chaque CSV.
- Lignes vides dans les requêtes coupées par SQL*Plus → `SET SQLBLANKLINES ON`.
- R4 (division, double `NOT EXISTS`) : 8 min 42 s
  → hint `MATERIALIZE` sur la sous-requête `frequente` (couples personne–site), calculée une seule fois : 37 s. Résultat vérifié par un second calcul, par comptage des sites distincts (R4 bis).

Vérification : 4 médiathèques, 18 992 membres, 61 224 ateliers, 353 660 inscriptions valides et 357 rejetées (354 017 lignes). C1 à C9 identiques au calcul de référence fait à part sur les CSV ; captures en annexe du rapport.

## L4 – Fiabilité

**25/12/2026**
- Deux triggers sur `INSCRIPTION` : un journal d'audit (`JOURNAL_AUDIT`) sur chaque INSERT/UPDATE/DELETE, et une validation qui refuse une date postérieure au début de l'atelier (`05_L4_audit.sql`, `06_L4_triggers.sql`).
- Package `PKG_INSCRIPTION` : opération groupée multi-sites validée en tout ou rien, avec `SELECT … FOR UPDATE` par atelier (`07_L4_package_inscription.sql`).

Décisions :
- Contrôle de capacité placé dans le package et non dans un trigger ligne, pour éviter l'erreur de table mutante (`ORA-04091`) qu'un trigger relisant `INSCRIPTION` aurait provoquée.
- Démo de concurrence par une procédure naïve volontairement sans verrou, pour reproduire l'anomalie avant correction (`08_L4_concurrence.sql`).

Problèmes rencontrés :
- Démo à deux sessions : sans verrou, deux inscriptions simultanées prennent 10 places sur un atelier de 5 (sur-réservation). La version package sérialise les accès et refuse la seconde avec `ORA-20011`.

## L5 – Performance et sécurité

**25/12/2026 au 27/12/2026**
- Trois requêtes lourdes mesurées avant/après index, vue matérialisée `MV_CA_SITE`, vue de restriction, masquage et compte de test (`09` à `11`).

Décisions :
- Deux index créés en évitant ceux déjà posés en L1 : un index couvrant `(statut, id_atelier, nb_places, montant)` et un index `(date_inscription)`.
- Masquage (`V_MEMBRE_MASQUE`) retenu comme mécanisme de sécurité ; la sécurité par ligne (VPD) laissée de côté faute de privilèges.

Problèmes rencontrés :
- Chargement, `KUP-04040 fichier mediatheques.csv introuvable dans DIR_CSV` : le dossier `Data` n'était pas dans le dossier réellement monté par Docker. Résolu en le plaçant dans `C:\bdd-kit\1-oracle-mysql\scripts`, le vrai point de montage (repéré avec `docker inspect`).
- `ORA-00955 ce nom d'objet existe déjà` au second passage : les index existaient déjà ; le script les supprime désormais avant de les recréer.
- `ORA-01031 privilèges insuffisants` sur `CREATE ROLE` : le rôle `lecteur_stats` est maintenant créé par le compte `system` (`11_L5_securite_system.sql`), avec un compte de test `agent_stats`.
- Plans d'abord seulement estimés (EXPLAIN PLAN) : repris avec `gather_plan_statistics` et `dbms_xplan.display_cursor(… 'ALLSTATS LAST')` pour mesurer les blocs réellement lus (colonne `Buffers`). Fenêtre de dates `2 139 → 68`, CA par site `2 713 → 2 152`.
- Preuve de restriction : `agent_stats` voit les emails et téléphones masqués via `V_MEMBRE_MASQUE` mais la table `MEMBRE` en clair lui est refusée (`ORA-00942`).
