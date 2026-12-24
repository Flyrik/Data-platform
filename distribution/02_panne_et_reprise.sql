@'
-- L6 - Scenario de panne du site de Lyon, autonomie locale et reprise transactionnelle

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
-- PHASE 1 : SIMULATION DE PANNE DU SITE LYON (coupure d'acces depuis le Siege)
-- ============================================================================
REVOKE SELECT, INSERT, UPDATE, DELETE ON site_lyon.atelier     FROM club;
REVOKE SELECT, INSERT, UPDATE, DELETE ON site_lyon.inscription FROM club;

-- 1a. Interrogation de la vue globale -> echec explicite (comportement CP)
DECLARE
  v_total NUMBER;
BEGIN
  EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM club.v_global_inscription' INTO v_total;
  DBMS_OUTPUT.PUT_LINE('Total global : ' || v_total);
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('>>> ECHEC ATTENDU SUR VUE GLOBALE (Lyon injoignable) : ' || SQLERRM);
END;
/

-- 1b. Autonomie locale preservee : Lille et Nantes continuent de fonctionner
SELECT 'LILLE_DISPONIBLE'  AS statut_noeud, COUNT(*) AS nb_inscriptions FROM site_lille.inscription
UNION ALL
SELECT 'NANTES_DISPONIBLE' AS statut_noeud, COUNT(*) AS nb_inscriptions FROM site_nantes.inscription;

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
-- PHASE 2 : REPRISE DU SITE LYON ET RECONCILIATION TRANSACTIONNELLE
-- ============================================================================
GRANT SELECT, INSERT, UPDATE, DELETE ON site_lyon.atelier     TO club;
GRANT SELECT, INSERT, UPDATE, DELETE ON site_lyon.inscription TO club;

ALTER VIEW club.v_global_atelier     COMPILE;
ALTER VIEW club.v_global_inscription COMPILE;

INSERT INTO site_lyon.inscription (
  id_inscription, id_membre, id_atelier, date_inscription, nb_places, montant, statut, id_groupe
)
SELECT id_inscription, id_membre, id_atelier, date_inscription, nb_places, montant, statut, NULL
FROM club.file_attente_inscriptions
WHERE site_cible = 'LYON' AND etat_sync = 'EN_ATTENTE';

UPDATE club.file_attente_inscriptions
SET etat_sync = 'SYNCHRONISEE'
WHERE site_cible = 'LYON' AND etat_sync = 'EN_ATTENTE';
COMMIT;

-- Verification apres reprise : 353 661 lignes (353 660 + 1 rattrapee sur Lyon)
SELECT noeud_source, COUNT(*) AS nb_apres_reprise
FROM club.v_global_inscription
GROUP BY ROLLUP(noeud_source);

SELECT id_attente, site_cible, id_inscription, etat_sync
FROM club.file_attente_inscriptions;

-- Nettoyage de l'inscription de test pour restaurer l'etat nominal (353 660)
DELETE FROM site_lyon.inscription WHERE id_inscription = 999999;
COMMIT;

SELECT COUNT(*) AS total_final_restaure FROM club.v_global_inscription;

EXIT;
'@ | Set-Content -Path distribution\02_panne_et_reprise.sql -Encoding UTF8