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

ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

INSERT INTO mediatheque ()

-- 3. REMPLISSAGE DES TABLES DU MODELE

-- Les montants du CSV ont un point decimal : on l'impose, quelle que soit la langue du client
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

-- 3.1 Mediatheques : 'siège' / 'site' du CSV -> 'SIEGE' / 'SITE' (pas d'accent dans la contrainte)
INSERT INTO mediatheque (id_mediatheque, nom, ville, role)
SELECT TO_NUMBER(id_mediatheque), nom, ville,
       CASE WHEN LOWER(role) = 'site' THEN 'SITE'
            WHEN LOWER(role) LIKE 'si_ge' THEN 'SIEGE' END   -- autre valeur -> NULL -> refusee
FROM ext_mediatheque;

-- 3.2 Categories : tirees des ateliers
INSERT INTO categorie (code_categorie, libelle)

SELECT DISTINCT categorie, categorie FROM ext_atelier;
-- 3.3 Membres, en deux temps a cause de l'index unique sur l'email principal :
--     d'abord une ligne par personne (le plus petit id de chaque  email normalise, et les membres sans email),
--       puis les doublons, qui pointent vers cette ligne principale.

INSERT INTO membre (id_membre, ,nom, prenom, email, telephone, ville, date_adhesion, id_mediateche, id_doublon_de)
SELECT TO_NUMBER(id_membre), nom, prenom, email, telephone, ville,
       TO_DATE(date_inscription, 'YYYY-MM-DD'), TO_NUMBER(id_mediatheque), NULL
FROM (SELECT e.*, MIN(TO_NUMBER(id_membre)) OVER (PARTITION BY LOWER(REPLACE(email, ' ', ''))) AS id_principal
      FROM ext_membre e)
WHERE email IS NULL OR TO_NUMBER(id_membre) = id_principal;


INSERT INTO membre (id_membre, nom, prenom, email, telephone, ville, date_adhesion, id_mediatheque, id_doublon_de)
SELECT TO_NUMBER(id_membre), nom, prenom, email, telephone, ville,
       TO_DATE(date_inscription, 'YYYY-MM-DD'), TO_NUMBER(id_mediatheque), id_principal
FROM (SELECT e.*, MIN(TO_NUMBER(id_membre)) OVER (PARTITION BY LOWER(REPLACE(email, ' ', ''))) AS id_principal
      FROM ext_membre e)
      
WHERE email IS NOT NULL AND TO_NUMBER(id_membre) <> id_principal;