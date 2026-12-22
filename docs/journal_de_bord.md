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
