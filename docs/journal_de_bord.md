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
