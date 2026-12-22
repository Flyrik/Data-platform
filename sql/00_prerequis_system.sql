-- L2 - Prerequis, a lancer UNE FOIS avec le compte SYSTEM (pas club)
-- Declare le dossier ou Oracle lit les CSV, et donne a club le droit de le lire.
-- Avant : copier le dossier Data/ du depot dans 1-oracle-mysql/scripts/ du kit
--         (le conteneur Oracle voit ce dossier sous /scripts).

CREATE OR REPLACE DIRECTORY dir_csv AS '/scripts/Data';
GRANT READ ON DIRECTORY dir_csv TO club;
