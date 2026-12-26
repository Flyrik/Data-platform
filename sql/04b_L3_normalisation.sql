-- L3 - Normalisation (Oracle), compte club
-- Reseau de mediatheques - groupe 01
-- A lancer apres 02_L2_chargement.sql. Relancable.
-- Ne modifie aucune table du L1 : tout est cree dans des tables L3_*.
-- Explications : docs/L3_normalisation.md

WHENEVER SQLERROR EXIT FAILURE ROLLBACK
SET SQLBLANKLINES ON
SET SERVEROUTPUT ON

BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name IN ('L3_INSCRIPTION_SITE','L3_INSCRIPTION','L3_ATELIER','L3_MEMBRE',
                                 'L3_CATEGORIE','L3_MEDIATHEQUE','L3_OPERATION_PLAT')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
  END LOOP;
END;
/

-- 1. FICHIER A PLAT : une ligne par operation valide, avec tout l'usager et toute la ressource

CREATE TABLE l3_operation_plat AS
SELECT i.id_inscription, i.date_inscription, i.nb_places, i.montant, i.statut, i.id_groupe,
       mb.id_membre, mb.nom AS nom_membre, mb.prenom AS prenom_membre, mb.email, mb.telephone,
       mb.ville AS ville_membre, mb.date_adhesion,
       NVL(mb.id_doublon_de, mb.id_membre) AS id_personne,
       mm.id_mediatheque AS id_med_membre, mm.nom AS nom_med_membre,
       mm.ville AS ville_med_membre, mm.role AS role_med_membre,
       a.id_atelier, a.libelle AS libelle_atelier, a.debut, a.duree_minutes, a.capacite, a.prix_unitaire,
       c.code_categorie, c.libelle AS libelle_categorie,
       ma.id_mediatheque AS id_med_atelier, ma.nom AS nom_med_atelier,
       ma.ville AS ville_med_atelier, ma.role AS role_med_atelier
FROM   inscription i
JOIN   membre mb      ON mb.id_membre = i.id_membre
JOIN   mediatheque mm ON mm.id_mediatheque = mb.id_mediatheque
JOIN   atelier a      ON a.id_atelier = i.id_atelier
JOIN   categorie c    ON c.code_categorie = a.code_categorie
JOIN   mediatheque ma ON ma.id_mediatheque = a.id_mediatheque;

ALTER TABLE l3_operation_plat ADD CONSTRAINT pk_l3_operation_plat PRIMARY KEY (id_inscription);

-- 2. ANOMALIES DU FICHIER A PLAT

-- insertion : une mediatheque sans membre ni atelier n'existe pas dans le fichier (attendu : Siege)
SELECT m.nom AS mediatheque_absente
FROM   mediatheque m
WHERE  m.id_mediatheque NOT IN (SELECT id_med_membre  FROM l3_operation_plat)
AND    m.id_mediatheque NOT IN (SELECT id_med_atelier FROM l3_operation_plat);

-- mise a jour : lignes a modifier pour changer une seule information (attendu : 17, 38, 160541)
SELECT (SELECT MAX(COUNT(*)) FROM l3_operation_plat GROUP BY id_atelier)     AS max_lignes_un_atelier,
       (SELECT MAX(COUNT(*)) FROM l3_operation_plat GROUP BY id_membre)      AS max_lignes_un_membre,
       (SELECT MAX(COUNT(*)) FROM l3_operation_plat GROUP BY id_med_atelier) AS max_lignes_un_site
FROM   dual;

-- 3. DEPENDANCES FONCTIONNELLES
-- X -> Y est verifiee si chaque X n'a qu'un seul Y :
-- nb de couples (X,Y) distincts - nb de X distincts = 0

-- 3.1 DF retenues (attendu : 0 partout)
SELECT 'DF2 id_membre -> membre' AS df,
       (SELECT COUNT(*) FROM (SELECT DISTINCT id_membre, nom_membre, prenom_membre, email, telephone,
                                     ville_membre, date_adhesion, id_personne, id_med_membre
                              FROM l3_operation_plat))
     - (SELECT COUNT(DISTINCT id_membre) FROM l3_operation_plat) AS ecart
FROM   dual
UNION ALL
SELECT 'DF3 id_atelier -> atelier',
       (SELECT COUNT(*) FROM (SELECT DISTINCT id_atelier, libelle_atelier, debut, duree_minutes, capacite,
                                     prix_unitaire, code_categorie, id_med_atelier
                              FROM l3_operation_plat))
     - (SELECT COUNT(DISTINCT id_atelier) FROM l3_operation_plat)
FROM   dual
UNION ALL
SELECT 'DF4 code_categorie -> libelle',
       (SELECT COUNT(*) FROM (SELECT DISTINCT code_categorie, libelle_categorie FROM l3_operation_plat))
     - (SELECT COUNT(DISTINCT code_categorie) FROM l3_operation_plat)
FROM   dual
UNION ALL
SELECT 'DF5 id_mediatheque -> mediatheque',
       (SELECT COUNT(*) FROM (SELECT id_med_membre, nom_med_membre, ville_med_membre, role_med_membre
                              FROM l3_operation_plat
                              UNION
                              SELECT id_med_atelier, nom_med_atelier, ville_med_atelier, role_med_atelier
                              FROM l3_operation_plat))
     - (SELECT COUNT(*) FROM (SELECT id_med_membre FROM l3_operation_plat
                              UNION
                              SELECT id_med_atelier FROM l3_operation_plat))
FROM   dual
UNION ALL
SELECT 'DF6 (id_atelier, nb_places) -> montant',
       (SELECT COUNT(*) FROM (SELECT DISTINCT id_atelier, nb_places, montant FROM l3_operation_plat))
     - (SELECT COUNT(*) FROM (SELECT DISTINCT id_atelier, nb_places FROM l3_operation_plat))
FROM   dual
UNION ALL
SELECT 'DF7 id_groupe -> id_personne',
       (SELECT COUNT(*) FROM (SELECT DISTINCT id_groupe, id_personne
                              FROM l3_operation_plat WHERE id_groupe IS NOT NULL))
     - (SELECT COUNT(DISTINCT id_groupe) FROM l3_operation_plat)
FROM   dual;

-- 3.2 DF ecartees : les donnees les contredisent (attendu : 1 et 18)
SELECT '(id_membre, id_atelier, date) -> id_inscription' AS df_fausse,
       (SELECT COUNT(*) FROM l3_operation_plat)
     - (SELECT COUNT(*) FROM (SELECT DISTINCT id_membre, id_atelier, date_inscription
                              FROM l3_operation_plat)) AS ecart
FROM   dual
UNION ALL
SELECT 'id_groupe -> id_membre',
       (SELECT COUNT(*) FROM (SELECT DISTINCT id_groupe, id_membre
                              FROM l3_operation_plat WHERE id_groupe IS NOT NULL))
     - (SELECT COUNT(DISTINCT id_groupe) FROM l3_operation_plat)
FROM   dual;

-- 4. DECOMPOSITION
-- Chaque table est une projection du fichier a plat. La cle primaire posee ensuite
-- sert de preuve : elle serait refusee si la DF etait fausse.

CREATE TABLE l3_mediatheque AS
SELECT id_med_membre AS id_mediatheque, nom_med_membre AS nom, ville_med_membre AS ville, role_med_membre AS role
FROM   l3_operation_plat
UNION
SELECT id_med_atelier, nom_med_atelier, ville_med_atelier, role_med_atelier
FROM   l3_operation_plat;
ALTER TABLE l3_mediatheque ADD CONSTRAINT pk_l3_mediatheque PRIMARY KEY (id_mediatheque);

CREATE TABLE l3_categorie AS
SELECT DISTINCT code_categorie, libelle_categorie AS libelle
FROM   l3_operation_plat;
ALTER TABLE l3_categorie ADD CONSTRAINT pk_l3_categorie PRIMARY KEY (code_categorie);

CREATE TABLE l3_membre AS
SELECT DISTINCT id_membre, nom_membre AS nom, prenom_membre AS prenom, email, telephone,
       ville_membre AS ville, date_adhesion, id_personne, id_med_membre AS id_mediatheque
FROM   l3_operation_plat;
ALTER TABLE l3_membre ADD CONSTRAINT pk_l3_membre PRIMARY KEY (id_membre);
ALTER TABLE l3_membre ADD CONSTRAINT fk_l3_membre_mediatheque
  FOREIGN KEY (id_mediatheque) REFERENCES l3_mediatheque (id_mediatheque);

CREATE TABLE l3_atelier AS
SELECT DISTINCT id_atelier, libelle_atelier AS libelle, code_categorie, id_med_atelier AS id_mediatheque,
       debut, duree_minutes, capacite, prix_unitaire
FROM   l3_operation_plat;
ALTER TABLE l3_atelier ADD CONSTRAINT pk_l3_atelier PRIMARY KEY (id_atelier);
ALTER TABLE l3_atelier ADD CONSTRAINT fk_l3_atelier_categorie
  FOREIGN KEY (code_categorie) REFERENCES l3_categorie (code_categorie);
ALTER TABLE l3_atelier ADD CONSTRAINT fk_l3_atelier_mediatheque
  FOREIGN KEY (id_mediatheque) REFERENCES l3_mediatheque (id_mediatheque);

-- sans montant : il se deduit de nb_places et du prix de l'atelier (DF6)
CREATE TABLE l3_inscription AS
SELECT id_inscription, id_membre, id_atelier, date_inscription, nb_places, statut, id_groupe
FROM   l3_operation_plat;
ALTER TABLE l3_inscription ADD CONSTRAINT pk_l3_inscription PRIMARY KEY (id_inscription);
ALTER TABLE l3_inscription ADD CONSTRAINT fk_l3_inscription_membre
  FOREIGN KEY (id_membre) REFERENCES l3_membre (id_membre);
ALTER TABLE l3_inscription ADD CONSTRAINT fk_l3_inscription_atelier
  FOREIGN KEY (id_atelier) REFERENCES l3_atelier (id_atelier);

-- volumes (attendu : 3, 5, 18992, 61224, 353660)
SELECT 'l3_mediatheque' AS table_l3, COUNT(*) AS nb FROM l3_mediatheque
UNION ALL SELECT 'l3_categorie',   COUNT(*) FROM l3_categorie
UNION ALL SELECT 'l3_membre',      COUNT(*) FROM l3_membre
UNION ALL SELECT 'l3_atelier',     COUNT(*) FROM l3_atelier
UNION ALL SELECT 'l3_inscription', COUNT(*) FROM l3_inscription;

-- 5. DECOMPOSITION SANS PERTE : la jointure des 5 tables redonne le fichier a plat

CREATE OR REPLACE VIEW v_l3_recompose AS
SELECT i.id_inscription, i.date_inscription, i.nb_places, i.nb_places * a.prix_unitaire AS montant,
       i.statut, i.id_groupe,
       mb.id_membre, mb.nom AS nom_membre, mb.prenom AS prenom_membre, mb.email, mb.telephone,
       mb.ville AS ville_membre, mb.date_adhesion, mb.id_personne,
       mm.id_mediatheque AS id_med_membre, mm.nom AS nom_med_membre,
       mm.ville AS ville_med_membre, mm.role AS role_med_membre,
       a.id_atelier, a.libelle AS libelle_atelier, a.debut, a.duree_minutes, a.capacite, a.prix_unitaire,
       c.code_categorie, c.libelle AS libelle_categorie,
       ma.id_mediatheque AS id_med_atelier, ma.nom AS nom_med_atelier,
       ma.ville AS ville_med_atelier, ma.role AS role_med_atelier
FROM   l3_inscription i
JOIN   l3_membre mb      ON mb.id_membre = i.id_membre
JOIN   l3_mediatheque mm ON mm.id_mediatheque = mb.id_mediatheque
JOIN   l3_atelier a      ON a.id_atelier = i.id_atelier
JOIN   l3_categorie c    ON c.code_categorie = a.code_categorie
JOIN   l3_mediatheque ma ON ma.id_mediatheque = a.id_mediatheque;

-- attendu : 0 et 0
SELECT (SELECT COUNT(*) FROM (SELECT * FROM l3_operation_plat MINUS SELECT * FROM v_l3_recompose)) AS lignes_perdues,
       (SELECT COUNT(*) FROM (SELECT * FROM v_l3_recompose MINUS SELECT * FROM l3_operation_plat)) AS lignes_en_trop
FROM   dual;

-- 6. DENORMALISATION ASSUMEE : le site de l'atelier (et le montant) recopies sur l'inscription

-- cible de la cle etrangere composite
ALTER TABLE l3_atelier ADD CONSTRAINT uq_l3_atelier_site UNIQUE (id_atelier, id_mediatheque);

CREATE TABLE l3_inscription_site AS
SELECT i.id_inscription, i.id_membre, i.id_atelier, a.id_mediatheque,
       i.date_inscription, i.nb_places, i.nb_places * a.prix_unitaire AS montant, i.statut, i.id_groupe
FROM   l3_inscription i
JOIN   l3_atelier a ON a.id_atelier = i.id_atelier;

ALTER TABLE l3_inscription_site ADD CONSTRAINT pk_l3_inscription_site PRIMARY KEY (id_inscription);
ALTER TABLE l3_inscription_site ADD CONSTRAINT ck_l3_inscription_site CHECK (id_mediatheque IS NOT NULL);
ALTER TABLE l3_inscription_site ADD CONSTRAINT fk_l3_inscription_site_membre
  FOREIGN KEY (id_membre) REFERENCES l3_membre (id_membre);
-- le couple (atelier, site) doit exister dans ATELIER : la copie ne peut pas diverger.
-- DEFERRABLE : permet de changer un atelier de site en une transaction (SET CONSTRAINTS ... DEFERRED)
ALTER TABLE l3_inscription_site ADD CONSTRAINT fk_l3_inscription_site_atelier
  FOREIGN KEY (id_atelier, id_mediatheque) REFERENCES l3_atelier (id_atelier, id_mediatheque)
  DEFERRABLE INITIALLY IMMEDIATE;

-- preuve : un site incoherent est refuse (attendu : ORA-02291)
DECLARE
  e_parent_absent EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_parent_absent, -2291);
BEGIN
  UPDATE l3_inscription_site
  SET    id_mediatheque = CASE id_mediatheque WHEN 2 THEN 3 ELSE 2 END
  WHERE  id_inscription = 1;
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('ANOMALIE : site incoherent accepte');
EXCEPTION
  WHEN e_parent_absent THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('OK, site incoherent refuse : ' || SQLERRM);
END;
/

-- 7. MESURES : chiffre d'affaires par site (C5), en 3NF puis denormalise
-- Les deux requetes doivent donner C5 : 799072 / 1138560 / 1631584

SELECT a.id_mediatheque, SUM(i.nb_places * a.prix_unitaire) AS ca_3nf
FROM   l3_inscription i
JOIN   l3_atelier a ON a.id_atelier = i.id_atelier
WHERE  i.statut = 'CONFIRMEE'
GROUP  BY a.id_mediatheque
ORDER  BY a.id_mediatheque;

SELECT id_mediatheque, SUM(montant) AS ca_denormalise
FROM   l3_inscription_site
WHERE  statut = 'CONFIRMEE'
GROUP  BY id_mediatheque
ORDER  BY id_mediatheque;

BEGIN
  FOR t IN (SELECT table_name FROM user_tables WHERE table_name LIKE 'L3\_%' ESCAPE '\') LOOP
    DBMS_STATS.GATHER_TABLE_STATS(USER, t.table_name);
  END LOOP;
END;
/

-- taille de chaque table (a reporter dans docs/L3_normalisation.md)
SELECT table_name, num_rows, blocks, avg_row_len
FROM   user_tables
WHERE  table_name LIKE 'L3\_%' ESCAPE '\'
ORDER  BY blocks DESC;

-- plans avant / apres (a reporter dans docs/L3_normalisation.md)
EXPLAIN PLAN FOR
SELECT a.id_mediatheque, SUM(i.nb_places * a.prix_unitaire)
FROM   l3_inscription i
JOIN   l3_atelier a ON a.id_atelier = i.id_atelier
WHERE  i.statut = 'CONFIRMEE'
GROUP  BY a.id_mediatheque;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);

EXPLAIN PLAN FOR
SELECT id_mediatheque, SUM(montant)
FROM   l3_inscription_site
WHERE  statut = 'CONFIRMEE'
GROUP  BY id_mediatheque;
SELECT * FROM TABLE(DBMS_XPLAN.DISPLAY);
