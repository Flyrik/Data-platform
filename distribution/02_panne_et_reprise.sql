@'
-- L6 - Scenario de panne du site de Lyon (verrouillage du compte distant), autonomie locale et reprise

SET ECHO ON
SET FEEDBACK ON
SET SERVEROUTPUT ON
SET PAGESIZE 100
SET LINESIZE 160

-- Table tampon au Siege pour absorber les demandes inter-sites pendant une coupure
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE club.file_attente_inscriptions PURGE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE club.file_attente_inscriptions (
  id_attente       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  site_cible       VARCHAR2(20) NOT NULL,
  id_inscription   NUMBER       NOT NULL,
  id_membre        NUMBER       NOT NULL,
  id_atelier       NUMBER       NOT NULL,
  date_inscription DATE         NOT NULL,
  nb_places        NUMBER       NOT NULL,
  montant          NUMBER(10,2) NOT NULL,
  statut           VARCHAR2(20) NOT NULL,
  etat_sync        VARCHAR2(20) DEFAULT 'EN_ATTENTE' NOT NULL
);

-- ============================================================================
-- PHASE 1 : SIMULATION DE PANNE DU SITE LYON (verrouillage du compte distant)
-- ============================================================================
ALTER USER site_lyon ACCOUNT LOCK;

-- 1a. Interrogation de la vue globale via @lien_lyon -> echec attendu (ORA-28000 / ORA-02063)
DECLARE
  v_total NUMBER;
BEGIN
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM club.v_global_inscription' INTO v_total;
  DBMS_OUTPUT.PUT_LINE('Total global : ' || v_total);
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('>>> ECHEC ATTENDU SUR VUE GLOBALE (Lyon injoignable via @lien_lyon) : ' || SQLERRM);
END;
/

-- 1b. Autonomie locale preservee : Lille et Nantes repondent via @lien_lille et @lien_nantes
SELECT 'LILLE_DISPONIBLE'  AS statut_noeud, COUNT(*) AS nb_inscriptions FROM club.v_site_lille_inscription
UNION ALL
SELECT 'NANTES_DISPONIBLE' AS statut_noeud, COUNT(*) AS nb_inscriptions FROM club.v_site_nantes_inscription;

-- 1c. Demande inter-sites vers Lyon (atelier 2) mise en file d'attente au Siege
INSERT INTO club.file_attente_inscriptions (
  site_cible, id_inscription, id_membre, id_atelier, date_inscription, nb_places, montant, statut
) VALUES (
  'LYON', 999999, 7058, 2, SYSDATE, 1, 7, 'CONFIRMEE'
);
COMMIT;

SELECT id_attente, site_cible, id_inscription, id_membre, id_atelier, etat_sync
FROM club.file_attente_inscriptions;

-- ============================================================================
-- PHASE 2 : REPRISE DU SITE LYON ET RECONCILIATION VIA @lien_lyon
-- ============================================================================
ALTER USER site_lyon ACCOUNT UNLOCK;

CONNECT club/club@//localhost:1521/FREEPDB1

INSERT INTO inscription@lien_lyon (
  id_inscription, id_membre, id_atelier, date_inscription, nb_places, montant, statut, id_groupe
)
SELECT id_inscription, id_membre, id_atelier, date_inscription, nb_places, montant, statut, NULL
FROM file_attente_inscriptions
WHERE site_cible = 'LYON' AND etat_sync = 'EN_ATTENTE';

UPDATE file_attente_inscriptions
SET etat_sync = 'SYNCHRONISEE'
WHERE site_cible = 'LYON' AND etat_sync = 'EN_ATTENTE';
COMMIT;

-- Verification apres reprise : 353 661 lignes (353 660 + 1 rattrapee sur Lyon)
SELECT noeud_source, COUNT(*) AS nb_apres_reprise
FROM v_global_inscription
GROUP BY ROLLUP(noeud_source);

SELECT id_attente, site_cible, id_inscription, etat_sync
FROM file_attente_inscriptions;

-- Nettoyage de l'inscription de test pour restaurer l'etat nominal (353 660)
DELETE FROM inscription@lien_lyon WHERE id_inscription = 999999;
COMMIT;

SELECT COUNT(*) AS total_final_restaure FROM v_global_inscription;

EXIT;
'@ | Set-Content -Path distribution\02_panne_et_reprise.sql -Encoding UTF8