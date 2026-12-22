-- les valeurs de controles C1 à C9



-- C1: nbr de personnes distinctes

SELECT COUNT(*) AS c1_personnes
FROM membre
WHERE id_doublon_de IS NULL;

-- C2 : nbr d'operations non valides, et leur repartition par motif

SELECT NVL(motif, 'TOTAL') AS motif_rejet, COUNT(*) AS c2_non_valides
FROM   inscription_rejet
GROUP  BY ROLLUP (motif)
ORDER  BY GROUPING(motif), motif;

-- C3 : nbr d'operations valides confirmees
SELECT COUNT(*) AS c3_valides_confirmees
FROM   inscription
WHERE  statut = 'CONFIRMEE';




-- C4 : le jour ou le plus d'operations valides ont ete passees et avec leur nombre
SELECT TRUNC(date_inscription) AS c4_jour, COUNT(*) AS c4_nb_operations
FROM   inscription
GROUP  BY TRUNC(date_inscription)
ORDER  BY COUNT(*) DESC
FETCH FIRST 1 ROWS WITH TIES;

-- C5 : le chiffre d'affaires de chaque site 
SELECT m.nom AS site, SUM(i.montant) AS c5_chiffre_affaires
FROM   inscription i
JOIN   atelier a     ON a.id_atelier = i.id_atelier
JOIN   mediatheque m ON m.id_mediatheque = a.id_mediatheque
WHERE  i.statut = 'CONFIRMEE'
GROUP  BY m.id_mediatheque, m.nom
ORDER  BY m.id_mediatheque;

-- C6 : nombre de personnes ayant des operations valides sur au moins deux sites
SELECT COUNT(*) AS c6_personnes_multi_sites
FROM  (SELECT NVL(mb.id_doublon_de, mb.id_membre) AS personne
    FROM   inscription i
    JOIN   membre mb ON mb.id_membre = i.id_membre
    JOIN   atelier a ON a.id_atelier = i.id_atelier
    GROUP  BY NVL(mb.id_doublon_de, mb.id_membre)
    HAVING COUNT(DISTINCT a.id_mediatheque) >= 2);

-- C7 : nbr d'ateliers en sur-reservation
SELECT COUNT(*) AS c7_ateliers_sur_reserves
FROM  (SELECT a.id_atelier
       FROM   atelier a
       JOIN   inscription i ON i.id_atelier = a.id_atelier
       WHERE  i.statut = 'CONFIRMEE'
       GROUP  BY a.id_atelier, a.capacite
       HAVING SUM(i.nb_places) > a.capacite);


-- C8 :nbr d'operations groupees dont les operations valides engagent au moins deux sites
SELECT COUNT(*) AS c8_groupes_multi_sites
FROM  (SELECT i.id_groupe
       FROM   inscription i
       JOIN   atelier a ON a.id_atelier = i.id_atelier
       WHERE  i.id_groupe IS NOT NULL
       GROUP  BY i.id_groupe
       HAVING COUNT(DISTINCT a.id_mediatheque) >= 2);

-- C9 : nombre de places confirmees par categorie d'atelier (operations valides)
SELECT a.code_categorie AS categorie, SUM(i.nb_places) AS c9_places_confirmees
FROM   inscription i
JOIN   atelier a ON a.id_atelier = i.id_atelier
WHERE  i.statut = 'CONFIRMEE'
GROUP  BY a.code_categorie
ORDER  BY a.code_categorie;