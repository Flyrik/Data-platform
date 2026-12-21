-- les valeurs de controles C1 à C9



-- C1: nbr de personnes distinctes

SELECT COUNT(*) AS c1_personnes
FROM membre
WHERE id_doublon_de IS NULL;

-- C2 : nbr d'operations non valides, et leur repartition par motif
SELECT NVL(motif, 'TOTAL') AS motif, COUNT(*) AS c2_non_valides
FROM   inscription_rejet
GROUP  BY ROLLUP (motif)
ORDER  BY GROUPING(motif), motif;

-- C3 : nbr d'operations valides confirmees
SELECT COUNT(*) AS c3_valides_confirmees
FROM   inscription
WHERE  statut = 'CONFIRMEE';