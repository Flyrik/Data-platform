@'
-- L6 - Architecture Oracle distribuee (3 schemas de sites + 3 DATABASE LINK + vues globales)
-- Execution initiale en tant que SYSTEM, puis bascule sur le Siege (CLUB)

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
GRANT CREATE DATABASE LINK, CREATE VIEW TO club;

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

-- 5. Connexion au Siege (CLUB) et creation des 3 DATABASE LINK vers les sites
CONNECT club/club@//localhost:1521/FREEPDB1

BEGIN
  FOR l IN (SELECT db_link FROM user_db_links WHERE db_link LIKE 'LIEN_%') LOOP
    EXECUTE IMMEDIATE 'DROP DATABASE LINK "' || l.db_link || '"';
  END LOOP;
END;
/

CREATE DATABASE LINK lien_lille
  CONNECT TO site_lille IDENTIFIED BY site_pwd
  USING 'localhost:1521/FREEPDB1';

CREATE DATABASE LINK lien_nantes
  CONNECT TO site_nantes IDENTIFIED BY site_pwd
  USING 'localhost:1521/FREEPDB1';

CREATE DATABASE LINK lien_lyon
  CONNECT TO site_lyon IDENTIFIED BY site_pwd
  USING 'localhost:1521/FREEPDB1';

-- 6. Vues par site et vues globales de reconstruction au Siege via les DATABASE LINK
CREATE OR REPLACE VIEW v_site_lille_inscription  AS SELECT * FROM inscription@lien_lille;
CREATE OR REPLACE VIEW v_site_nantes_inscription AS SELECT * FROM inscription@lien_nantes;

CREATE OR REPLACE VIEW v_global_atelier AS
SELECT 'LILLE'  AS noeud_source, a.* FROM atelier@lien_lille  a
UNION ALL
SELECT 'NANTES' AS noeud_source, a.* FROM atelier@lien_nantes a
UNION ALL
SELECT 'LYON'   AS noeud_source, a.* FROM atelier@lien_lyon   a;

CREATE OR REPLACE VIEW v_global_inscription AS
SELECT 'LILLE'  AS noeud_source, i.* FROM inscription@lien_lille  i
UNION ALL
SELECT 'NANTES' AS noeud_source, i.* FROM inscription@lien_nantes i
UNION ALL
SELECT 'LYON'   AS noeud_source, i.* FROM inscription@lien_lyon   i;

-- 7. Verification de completude, reconstruction et disjonction
SELECT noeud_source, COUNT(*) AS nb_ateliers
FROM v_global_atelier
GROUP BY ROLLUP(noeud_source);

SELECT noeud_source, COUNT(*) AS nb_inscriptions, SUM(montant) AS ca_brut
FROM v_global_inscription
GROUP BY ROLLUP(noeud_source);

SELECT (SELECT COUNT(*) FROM atelier)     - (SELECT COUNT(*) FROM v_global_atelier)     AS ecart_ateliers,
       (SELECT COUNT(*) FROM inscription) - (SELECT COUNT(*) FROM v_global_inscription) AS ecart_inscriptions
FROM dual;

EXIT;
'@ | Set-Content -Path distribution\01_fragmentation_vues.sql -Encoding UTF8