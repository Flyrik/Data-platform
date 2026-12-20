-- L2 - Chargement des CSV (Oracle), compte  club
-- Reseau de mediatheques - groupe 01
-- A lancer apres 00_prerequis_system.sql et 01_L1_creation.sql.
-- Relancable : vide les tables avant de les remplir.
-- Le script s'arrete a la premiere erreur, sans laissé un chargement partiel valide.

WHENEVER SQLERROR EXIT FAILURE ROLLBACK
-- Autorise les lignes vides a l'interieur d'une commande (sinon SQL*Plus l'abandonne)
SET SQLBLANKLINES ON

-- 1. TABLES EXTERNES : Oracle lit chaque CSV comme une table.


BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name IN ('EXT_MEDIATHEQUE','EXT_MEMBRE','EXT_ATELIER','EXT_INSCRIPTION')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name;
  END LOOP;
END;
/

CREATE TABLE ext_mediatheque (
  id_mediatheque VARCHAR2(20), nom VARCHAR2(100), ville VARCHAR2(100), role VARCHAR2(20)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY dir_csv
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8 SKIP 1 NOLOGFILE NOBADFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' MISSING FIELD VALUES ARE NULL
  )

  LOCATION ('mediatheques.csv')
) REJECT LIMIT 0;

CREATE TABLE ext_membre (
  id_membre VARCHAR2(20), nom VARCHAR2(100), prenom VARCHAR2(100), email VARCHAR2(200),
  telephone VARCHAR2(30), ville VARCHAR2(100), id_mediatheque VARCHAR2(20), date_inscription VARCHAR2(30)
)


ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY dir_csv
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8 SKIP 1 NOLOGFILE NOBADFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('membres.csv')
) REJECT LIMIT 0;

CREATE TABLE ext_atelier (
  id_atelier VARCHAR2(20), libelle VARCHAR2(200), categorie VARCHAR2(50), id_mediatheque VARCHAR2(20),
  debut VARCHAR2(30), duree_minutes VARCHAR2(20), capacite VARCHAR2(20), prix_unitaire VARCHAR2(20)
)


ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY dir_csv

  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8 SKIP 1 NOLOGFILE NOBADFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('ateliers.csv')



) REJECT LIMIT 0;

CREATE TABLE ext_inscription (
  id_inscription VARCHAR2(20), id_membre VARCHAR2(20), id_atelier VARCHAR2(20), date_inscription VARCHAR2(30),
  nb_places VARCHAR2(10), montant VARCHAR2(20), statut VARCHAR2(20), id_groupe VARCHAR2(21)
)


ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER DEFAULT DIRECTORY dir_csv
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE CHARACTERSET AL32UTF8 SKIP 1 NOLOGFILE NOBADFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' MISSING FIELD VALUES ARE NULL
  )

  LOCATION ('inscriptions.csv')
) REJECT LIMIT 0;

-- 2. VIDAGE, des tables filles vers les tables meres

TRUNCATE TABLE inscription;
TRUNCATE TABLE inscription_rejet;
DELETE FROM atelier;
DELETE FROM membre;
DELETE FROM categorie;

DELETE FROM mediatheque;


-- 3 

INSERT INTO mediatheque ()