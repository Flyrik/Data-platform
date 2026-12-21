-- L2 - Requetes metier (Oracle), compte club
-- operation valide = ligne de INSCRIPTION, site = site de l'atelier
-- personne = NVL(id_doublon_de, id_membre)

-- lignes vides autorisees dans les requetes
SET SQLBLANKLINES ON
ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD';

-- R1 : jointure externe

-- nb d'ateliers et CA confirme par mediatheque (LEFT JOIN pour garder le siege a 0)
SELECT m.nom                                  AS mediatheque,
       m.role,
       COUNT(DISTINCT a.id_atelier)           AS nb_ateliers,
       NVL(SUM(i.montant), 0)                 AS chiffre_affaires
FROM   mediatheque m
LEFT   JOIN atelier a     ON a.id_mediatheque = m.id_mediatheque
LEFT   JOIN inscription i ON i.id_atelier = a.id_atelier
                         AND i.statut = 'CONFIRMEE'
GROUP  BY m.id_mediatheque, m.nom, m.role
ORDER  BY m.id_mediatheque;

-- R2 : HAVING
-- personnes avec au moins 7 annulations
SELECT NVL(mb.id_doublon_de, mb.id_membre)    AS personne,
       COUNT(*)                               AS nb_annulations
FROM   inscription i
JOIN   membre mb ON mb.id_membre = i.id_membre
WHERE  i.statut = 'ANNULEE'
GROUP  BY NVL(mb.id_doublon_de, mb.id_membre)
HAVING COUNT(*) >= 7
ORDER  BY nb_annulations DESC, personne;

-- R3 : sous-requete correlee

-- par categorie, nb d'ateliers avec plus de places confirmees que la moyenne de leur categorie
WITH places AS (
  SELECT a.id_atelier, a.code_categorie, NVL(SUM(i.nb_places), 0) AS nb_places
  FROM   atelier a
  LEFT   JOIN inscription i ON i.id_atelier = a.id_atelier
                           AND i.statut = 'CONFIRMEE'
  GROUP  BY a.id_atelier, a.code_categorie
)
SELECT p.code_categorie                       AS categorie,
       COUNT(*)                               AS ateliers_au_dessus_moyenne
FROM   places p
WHERE  p.nb_places > (SELECT AVG(p2.nb_places)
                      FROM   places p2
                      WHERE  p2.code_categorie = p.code_categorie)
GROUP  BY p.code_categorie
ORDER  BY p.code_categorie;

-- R4 : division (double NOT EXISTS)
-- personnes avec des inscriptions confirmees dans les 3 sites

-- MATERIALIZE sinon tres lent (8 min 42 sans, 37 s avec)

WITH frequente AS (
  SELECT /*+ MATERIALIZE */ DISTINCT
         NVL(mb.id_doublon_de, mb.id_membre) AS personne,
         a.id_mediatheque
  FROM   inscription i
  JOIN   membre mb ON mb.id_membre = i.id_membre
  JOIN   atelier a ON a.id_atelier = i.id_atelier
  WHERE  i.statut = 'CONFIRMEE'

)
SELECT COUNT(*)                               AS personnes_tous_sites
FROM   membre p
WHERE  p.id_doublon_de IS NULL
AND    NOT EXISTS (
         SELECT 1
         FROM   mediatheque s
         WHERE  s.role = 'SITE'
         AND    NOT EXISTS (
                  SELECT 1
                  FROM   frequente f
                  WHERE  f.personne = p.id_membre

                  AND    f.id_mediatheque = s.id_mediatheque));

-- R4 bis meme division par comptage, pour verifier R4

SELECT COUNT(*)                               AS personnes_tous_sites
FROM  (SELECT NVL(mb.id_doublon_de, mb.id_membre) AS personne
       FROM   inscription i
       JOIN   membre mb ON mb.id_membre = i.id_membre
       JOIN   atelier a ON a.id_atelier = i.id_atelier
       WHERE  i.statut = 'CONFIRMEE'
       GROUP  BY NVL(mb.id_doublon_de, mb.id_membre)
       HAVING COUNT(DISTINCT a.id_mediatheque) = (SELECT COUNT(*) FROM mediatheque WHERE role = 'SITE'));

-- R5 : fenetrage

-- top 3 des ateliers par CA dans chaque site 
SELECT site, rang, id_atelier, libelle, chiffre_affaires
FROM  (SELECT m.nom                       AS site,
              a.id_atelier,
              a.libelle,
              SUM(i.montant)              AS chiffre_affaires,
              ROW_NUMBER() OVER (PARTITION BY m.id_mediatheque
                                 ORDER BY SUM(i.montant) DESC, a.id_atelier) AS rang
       FROM   inscription i
       JOIN   atelier a     ON a.id_atelier = i.id_atelier
       JOIN   mediatheque m ON m.id_mediatheque = a.id_mediatheque
       WHERE  i.statut = 'CONFIRMEE'
       GROUP  BY m.id_mediatheque, m.nom, a.id_atelier, a.libelle)
WHERE  rang <= 3

ORDER  BY site, rang, id_atelier;


-- R6 : fenetrage
-- CA confirme par mois, cumul et ecart avec le mois precedent
SELECT TO_CHAR(mois, 'YYYY-MM')                                    AS mois,
       ca_mois,
       SUM(ca_mois) OVER (ORDER BY mois)                           AS ca_cumule,
       ca_mois - LAG(ca_mois) OVER (ORDER BY mois)                 AS ecart_mois_precedent
FROM  (SELECT TRUNC(date_inscription, 'MM') AS mois, SUM(montant) AS ca_mois
       FROM   inscription
       WHERE  statut = 'CONFIRMEE'

       GROUP  BY TRUNC(date_inscription, 'MM'))
ORDER  BY mois;

-- R7 : taux de remplissage moyen par site et categorie
SELECT m.nom                                                       AS site,
       x.code_categorie                                            AS categorie,
       COUNT(*)                                                    AS nb_ateliers,
       ROUND(100 * AVG(x.nb_places / x.capacite), 1)               AS taux_remplissage_pct
FROM  (SELECT a.id_atelier, a.id_mediatheque, a.code_categorie, a.capacite,
              NVL(SUM(i.nb_places), 0) AS nb_places
       FROM   atelier a

       LEFT   JOIN inscription i ON i.id_atelier = a.id_atelier
                               AND i.statut = 'CONFIRMEE'
       GROUP  BY a.id_atelier, a.id_mediatheque, a.code_categorie, a.capacite) x
JOIN   mediatheque m ON m.id_mediatheque = x.id_mediatheque
GROUP  BY m.id_mediatheque, m.nom, x.code_categorie
ORDER  BY m.id_mediatheque, x.code_categorie;

-- R8 :taux d'annulation par site
SELECT m.nom                                                       AS site,
       COUNT(*)                                                    AS nb_operations,
       SUM(CASE WHEN i.statut = 'ANNULEE' THEN 1 ELSE 0 END)       AS nb_annulees,
       ROUND(100 * AVG(CASE WHEN i.statut = 'ANNULEE' THEN 1 ELSE 0 END), 2) AS taux_annulation_pct
FROM   inscription i
JOIN   atelier a     ON a.id_atelier = i.id_atelier
JOIN   mediatheque m ON m.id_mediatheque = a.id_mediatheque
GROUP  BY m.id_mediatheque, m.nom
ORDER  BY m.id_mediatheque;

-- R9 : pic du 8 juin 2026 (voir C4)
-- part des inscriptions aux ateliers d'ete (juillet-aout 2026) faites ce jour-la
SELECT NVL(m.nom, 'TOTAL')                                         AS site,
       COUNT(*)                                                    AS inscriptions_ete,
       SUM(CASE WHEN TRUNC(i.date_inscription) = DATE '2026-06-08' THEN 1 ELSE 0 END) AS le_jour_du_pic,
       ROUND(100 * AVG(CASE WHEN TRUNC(i.date_inscription) = DATE '2026-06-08' THEN 1 ELSE 0 END), 1) AS part_pic_pct
FROM   inscription i
JOIN   atelier a     ON a.id_atelier = i.id_atelier
JOIN   mediatheque m ON m.id_mediatheque = a.id_mediatheque
WHERE  a.debut >= DATE '2026-07-01'
AND    a.debut <  DATE '2026-09-01'
GROUP  BY ROLLUP ((m.id_mediatheque, m.nom))
ORDER  BY m.id_mediatheque;

-- R10 : part des inscriptions venant de membres d'un autre site

SELECT m.nom                                                       AS site_atelier,
       COUNT(*)                                                    AS nb_operations,
       SUM(CASE WHEN mb.id_mediatheque <> a.id_mediatheque THEN 1 ELSE 0 END) AS venant_autre_site,
       ROUND(100 * AVG(CASE WHEN mb.id_mediatheque <> a.id_mediatheque THEN 1 ELSE 0 END), 1) AS part_autre_site_pct
FROM   inscription i
JOIN   membre mb     ON mb.id_membre = i.id_membre
JOIN   atelier a     ON a.id_atelier = i.id_atelier
JOIN   mediatheque m ON m.id_mediatheque = a.id_mediatheque
GROUP  BY m.id_mediatheque, m.nom
ORDER  BY m.id_mediatheque;
