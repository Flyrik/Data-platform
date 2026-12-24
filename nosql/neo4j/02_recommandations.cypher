// 1. Verification des volumes exacts (alignes sur Oracle L2 : C1 = 18 905, Ateliers = 61 224, C3 = 326 369)
MATCH (m:Mediatheque)
RETURN m.id_mediatheque AS id, m.nom AS nom, m.ville AS ville
ORDER BY id;

MATCH (p:Personne) RETURN count(p) AS total_personnes_C1;
MATCH (a:Atelier) RETURN count(a) AS total_ateliers;
MATCH (:Personne)-[r:A_RESERVE]->(:Atelier) RETURN count(r) AS total_reservations_confirmees_C3;

// 2. Recommandation collaborative ciblee sur l'usager 7058 (autres usagers ayant des ateliers en commun)
MATCH (p1:Personne {id_personne: 7058})
MATCH (p1)-[:A_RESERVE]->(:Atelier)<-[:A_RESERVE]-(p2:Personne)-[:A_RESERVE]->(reco:Atelier)
WHERE p2 <> p1
  AND reco.debut >= '2026-06-01'
  AND NOT EXISTS { (p1)-[:A_RESERVE]->(reco) }
WITH p1, reco, count(DISTINCT p2) AS nb_usagers_communs
ORDER BY nb_usagers_communs DESC
LIMIT 10
RETURN p1.id_personne AS personne, reco.libelle AS atelier_recommande, reco.debut AS debut, nb_usagers_communs;

// 3. Recommandation par categorie preferee et meme ville pour l'usager 7058
MATCH (p1:Personne {id_personne: 7058})
MATCH (p1)-[:A_RESERVE]->(:Atelier)-[:APPARTIENT_A]->(c:Categorie)
WITH p1, c, count(*) AS nb_resa_cat
ORDER BY nb_resa_cat DESC
LIMIT 1
MATCH (reco:Atelier)-[:APPARTIENT_A]->(c)
MATCH (reco)-[:SE_DEROULE_A]->(m:Mediatheque {ville: p1.ville})
WHERE reco.debut >= '2026-06-01'
  AND NOT EXISTS { (p1)-[:A_RESERVE]->(reco) }
RETURN p1.id_personne AS personne, c.nom AS categorie_preferee, m.ville AS ville, reco.libelle AS atelier_recommande, reco.debut AS debut
LIMIT 10;

// 4. Plan d'execution reel (PROFILE) sur la recommandation collaborative ciblee (verification du NodeUniqueIndexSeek)
PROFILE
MATCH (p:Personne {id_personne: 7058})
MATCH (p)-[:A_RESERVE]->(:Atelier)<-[:A_RESERVE]-(autre:Personne)-[:A_RESERVE]->(reco:Atelier)
WHERE autre <> p
  AND reco.debut >= '2026-06-01'
  AND NOT EXISTS { (p)-[:A_RESERVE]->(reco) }
RETURN reco.libelle AS recommandation, count(DISTINCT autre) AS score
ORDER BY score DESC
LIMIT 5;