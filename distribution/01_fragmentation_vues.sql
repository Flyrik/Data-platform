@'
-- L6 - Architecture Oracle distribuee (simulation multi-sites dans FREEPDB1)
-- Execution en tant que SYSTEM : 3 schemas autonomes (Lille, Nantes, Lyon) + federateur (CLUB)

SET ECHO ON
SET FEEDBACK ON
SET PAGESIZE 100
SET LINESIZE 160

-- 1. Nettoyage idempotent et creation des 3 schemas de sites
BEGIN
  FOR u IN (SELECT username FROM dba_users WHERE username IN ('SITE_LILLE','SITE_NANTES','SITE_LYON')) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
  END LOOP;
END;
/

CREATE USER site_lille  IDENTIFIED BY site_pwd QUOTA UNLIMITED ON USERS;
CREATE USER site_nantes IDENTIFIED BY site_pwd QUOTA UNLIMITED ON USERS;
CREATE USER site_lyon   IDENTIFIED BY site_pwd QUOTA UNLIMITED ON USERS;

GRANT CONNECT, RESOURCE TO site_lille, site_nantes, site_lyon;

-- 2. Replication des tables de reference (MEDIATHEQUE, CATEGORIE) sur les 3 sites
CREATE TABLE site_lille.mediatheque  AS SELECT * FROM club.mediatheque;
CREATE TABLE site_nantes.mediatheque AS SELECT * FROM club.mediatheque;
CREATE TABLE site_lyon.mediatheque   AS SELECT * FROM club.mediatheque;

CREATE TABLE site_lille.categorie    AS SELECT * FROM club.categorie;
CREATE TABLE site_nantes.categorie   AS SELECT * FROM club.categorie;
CREATE TABLE site_lyon.categorie     AS SELECT * FROM club.categorie;

-- 3. Fragmentation horizontale primaire de ATELIER par id_mediatheque (2=Lille, 3=Nantes, 4=Lyon)
CREATE TABLE site_lille.atelier  AS SELECT * FROM club.atelier WHERE id_mediatheque = 2;
CREATE TABLE site_nantes.atelier AS SELECT * FROM club.atelier WHERE id_mediatheque = 3;
CREATE TABLE site_lyon.atelier   AS SELECT * FROM club.atelier WHERE id_mediatheque = 4;

ALTER TABLE site_lille.atelier  ADD CONSTRAINT pk_atl_lille  PRIMARY KEY (id_atelier);
ALTER TABLE site_nantes.atelier ADD CONSTRAINT pk_atl_nantes PRIMARY KEY (id_atelier);
ALTER TABLE site_lyon.atelier   ADD CONSTRAINT pk_atl_lyon   PRIMARY KEY (id_atelier);

ALTER TABLE site_lille.atelier  ADD CONSTRAINT chk_site_lille  CHECK (id_mediatheque = 2);
ALTER TABLE site_nantes.atelier ADD CONSTRAINT chk_site_nantes CHECK (id_mediatheque = 3);
ALTER TABLE site_lyon.atelier   ADD CONSTRAINT chk_site_lyon   CHECK (id_mediatheque = 4);

-- 4. Fragmentation horizontale derivee de INSCRIPTION selon le site de l'atelier
CREATE TABLE site_lille.inscription AS
SELECT i.* FROM club.inscription i JOIN club.atelier a ON a.id_atelier = i.id_atelier WHERE a.id_mediatheque = 2;

CREATE TABLE site_nantes.inscription AS
SELECT i.* FROM club.inscription i JOIN club.atelier a ON a.id_atelier = i.id_atelier WHERE a.id_mediatheque = 3;

CREATE TABLE site_lyon.inscription AS
SELECT i.* FROM club.inscription i JOIN club.atelier a ON a.id_atelier = i.id_atelier WHERE a.id_mediatheque = 4;

ALTER TABLE site_lille.inscription  ADD CONSTRAINT pk_ins_lille  PRIMARY KEY (id_inscription);
ALTER TABLE site_nantes.inscription ADD CONSTRAINT pk_ins_nantes PRIMARY KEY (id_inscription);
ALTER TABLE site_lyon.inscription   ADD CONSTRAINT pk_ins_lyon   PRIMARY KEY (id_inscription);

-- 5. Droits accordes au noeud federateur du Siege (CLUB)
GRANT SELECT, INSERT, UPDATE, DELETE ON site_lille.atelier      TO club;
GRANT SELECT, INSERT, UPDATE, DELETE ON site_nantes.atelier     TO club;
GRANT SELECT, INSERT, UPDATE, DELETE ON site_lyon.atelier       TO club;
GRANT SELECT, INSERT, UPDATE, DELETE ON site_lille.inscription  TO club;
GRANT SELECT, INSERT, UPDATE, DELETE ON site_nantes.inscription TO club;
GRANT SELECT, INSERT, UPDATE, DELETE ON site_lyon.inscription   TO club;

-- 6. Vues globales de reconstruction au Siege (CLUB)
CREATE OR REPLACE VIEW club.v_global_atelier AS
SELECT 'LILLE'  AS noeud_source, a.* FROM site_lille.atelier  a
UNION ALL
SELECT 'NANTES' AS noeud_source, a.* FROM site_nantes.atelier a
UNION ALL
SELECT 'LYON'   AS noeud_source, a.* FROM site_lyon.atelier   a;

CREATE OR REPLACE VIEW club.v_global_inscription AS
SELECT 'LILLE'  AS noeud_source, i.* FROM site_lille.inscription  i
UNION ALL
SELECT 'NANTES' AS noeud_source, i.* FROM site_nantes.inscription i
UNION ALL
SELECT 'LYON'   AS noeud_source, i.* FROM site_lyon.inscription   i;

-- 7. Verification de completude, reconstruction et disjonction
SELECT noeud_source, COUNT(*) AS nb_ateliers
FROM club.v_global_atelier
GROUP BY ROLLUP(noeud_source);

SELECT noeud_source, COUNT(*) AS nb_inscriptions, SUM(montant) AS ca_brut
FROM club.v_global_inscription
GROUP BY ROLLUP(noeud_source);

SELECT (SELECT COUNT(*) FROM club.atelier)     - (SELECT COUNT(*) FROM club.v_global_atelier)     AS ecart_ateliers,
       (SELECT COUNT(*) FROM club.inscription) - (SELECT COUNT(*) FROM club.v_global_inscription) AS ecart_inscriptions
FROM dual;

EXIT;
'@ | Set-Content -Path distribution\01_fragmentation_vues.sql -Encoding UTF8