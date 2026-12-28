-- Bonus objet-relationnel (M2-1), compte club
-- un type parent (t_personne), un type enfant (t_membre) et une methode (anciennete)
-- les tables existantes ne sont pas modifiees ; script relancable

SET SQLBLANKLINES ON

-- FORCE : permet de recreer le parent meme si l'enfant existe deja
CREATE OR REPLACE TYPE t_personne FORCE AS OBJECT (
  id_personne  NUMBER(8),
  nom          VARCHAR2(50),
  prenom       VARCHAR2(50)
) NOT FINAL;
/

-- heritage : t_membre reprend id_personne, nom et prenom
CREATE OR REPLACE TYPE t_membre FORCE UNDER t_personne (
  ville          VARCHAR2(50),
  date_adhesion  DATE,
  MEMBER FUNCTION anciennete(p_date DATE) RETURN NUMBER
);
/

CREATE OR REPLACE TYPE BODY t_membre AS
  -- nombre d'annees completes d'adhesion a la date donnee
  MEMBER FUNCTION anciennete(p_date DATE) RETURN NUMBER IS
  BEGIN
    RETURN TRUNC(MONTHS_BETWEEN(p_date, SELF.date_adhesion) / 12);
  END;
END;
/

-- vue objet : chaque ligne principale de MEMBRE (sans les doublons) devient un objet t_membre
CREATE OR REPLACE VIEW v_membre_objet AS
SELECT t_membre(id_membre, nom, prenom, ville, date_adhesion) AS membre
FROM   membre
WHERE  id_doublon_de IS NULL;

-- requete 1 : nb de personnes par anciennete au 31/12/2026 (le total doit donner C1 = 18 905)
SELECT v.membre.anciennete(DATE '2026-12-31') AS anciennete_ans,
       COUNT(*)                               AS nb_personnes
FROM   v_membre_objet v
GROUP  BY ROLLUP (v.membre.anciennete(DATE '2026-12-31'))
ORDER  BY 1 NULLS LAST;

-- requete 2 : les 5 plus anciens membres (nom et prenom viennent du type parent)
SELECT v.membre.nom                           AS nom,
       v.membre.prenom                        AS prenom,
       v.membre.ville                         AS ville,
       v.membre.date_adhesion                 AS date_adhesion,
       v.membre.anciennete(DATE '2026-12-31') AS anciennete_ans
FROM   v_membre_objet v
ORDER  BY v.membre.date_adhesion, v.membre.id_personne
FETCH  FIRST 5 ROWS ONLY;
