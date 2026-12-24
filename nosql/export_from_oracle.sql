-- Export des donnees propres et minimisees RGPD depuis Oracle (L2)
-- Source unique pour MongoDB (L6/L7) et Neo4j (L7)

SET ECHO OFF
SET FEEDBACK OFF
SET VERIFY OFF
SET HEADING OFF
SET PAGESIZE 0
SET LINESIZE 1000
SET TRIMSPOOL ON
SET TERMOUT OFF
SET MARKUP CSV ON DELIMITER ',' QUOTE ON

ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD HH24:MI:SS';
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

-- 1. Mediatheques (4 lignes)
SPOOL /tmp/mediatheques.csv
PROMPT id_mediatheque,nom,ville,role
SELECT id_mediatheque, nom, ville, role
FROM mediatheque
ORDER BY id_mediatheque;
SPOOL OFF

-- 2. Ateliers enrichis de la ville du site (61 224 lignes)
SPOOL /tmp/ateliers.csv
PROMPT id_atelier,libelle,categorie,id_mediatheque,ville,debut,duree_minutes,capacite,prix_unitaire
SELECT a.id_atelier, a.libelle, a.code_categorie, a.id_mediatheque,
       m.ville, a.debut, a.duree_minutes, a.capacite, a.prix_unitaire
FROM atelier a
JOIN mediatheque m ON m.id_mediatheque = a.id_mediatheque
ORDER BY a.id_atelier;
SPOOL OFF

-- 3. Personnes distinctes C1 - RGPD : sans nom, prenom, email ni telephone (18 905 lignes)
SPOOL /tmp/personnes.csv
PROMPT id_personne,id_mediatheque,ville
SELECT id_membre, id_mediatheque, ville
FROM membre
WHERE id_doublon_de IS NULL
ORDER BY id_membre;
SPOOL OFF

-- 4. Inscriptions valides pour MongoDB avec id_mediatheque pour le Zone Sharding (353 660 lignes)
SPOOL /tmp/inscriptions_valides.csv
PROMPT id_inscription,id_personne,id_atelier,id_mediatheque,date_inscription,nb_places,montant,statut,id_groupe
SELECT i.id_inscription,
       NVL(mb.id_doublon_de, mb.id_membre),
       i.id_atelier,
       a.id_mediatheque,
       i.date_inscription,
       i.nb_places,
       i.montant,
       i.statut,
       i.id_groupe
FROM inscription i
JOIN membre mb ON mb.id_membre = i.id_membre
JOIN atelier a ON a.id_atelier = i.id_atelier
ORDER BY i.id_inscription;
SPOOL OFF

-- 5. Inscriptions confirmees C3 pour Neo4j (326 369 lignes)
SPOOL /tmp/inscriptions_confirmees.csv
PROMPT id_inscription,id_personne,id_atelier,id_mediatheque,date_inscription,nb_places,montant
SELECT i.id_inscription,
       NVL(mb.id_doublon_de, mb.id_membre),
       i.id_atelier,
       a.id_mediatheque,
       i.date_inscription,
       i.nb_places,
       i.montant
FROM inscription i
JOIN membre mb ON mb.id_membre = i.id_membre
JOIN atelier a ON a.id_atelier = i.id_atelier
WHERE i.statut = 'CONFIRMEE'
ORDER BY i.id_inscription;
SPOOL OFF

EXIT;