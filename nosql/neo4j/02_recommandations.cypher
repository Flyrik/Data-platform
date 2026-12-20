// 1. Vérification des volumes et des sites
MATCH (m:Mediatheque)
RETURN m.id_mediatheque AS id, m.nom AS nom, m.ville AS ville
ORDER BY id;

MATCH (p:Personne)-[r:A_RESERVE]->(a:Atelier)
RETURN count(DISTINCT p) AS personnes, count(r) AS reservations, count(DISTINCT a) AS ateliers;

// 2. Recommandation collaborative ciblée sur 1 usager (autres usagers ayant des ateliers en commun)
MATCH (p1:Personne)
WITH p1 ORDER BY p1.id_personne LIMIT 1
MATCH (p1)-[:A_RESERVE]->(:Atelier)<-[:A_RESERVE]-(p2:Personne)-[:A_RESERVE]->(reco:Atelier)
WHERE p2 <> p1
  AND NOT (p1)-[:A_RESERVE]->(reco)
WITH p1, reco, count(DISTINCT p2) AS nb_usagers_communs
ORDER BY nb_usagers_communs DESC
LIMIT 10
RETURN p1.id_personne AS personne, reco.libelle AS atelier_recommande, nb_usagers_communs;

// 3. Recommandation par catégorie préférée et même ville pour cet usager
MATCH (p1:Personne)
WITH p1 ORDER BY p1.id_personne LIMIT 1
MATCH (p1)-[:A_RESERVE]->(:Atelier)-[:APPARTIENT_A]->(c:Categorie)
WITH p1, c, count(*) AS nb_resa_cat
ORDER BY nb_resa_cat DESC
LIMIT 1
MATCH (reco:Atelier)-[:APPARTIENT_A]->(c)
MATCH (reco)-[:SE_DEROULE_A]->(m:Mediatheque)
WHERE NOT (p1)-[:A_RESERVE]->(reco)
RETURN p1.id_personne AS personne, c.nom AS categorie_preferee, m.ville AS ville, reco.libelle AS atelier_recommande
LIMIT 10;

// 4. Plan d'exécution réel (PROFILE) sur la recommandation collaborative ciblée
PROFILE
MATCH (p:Personne {id_personne: 'NO_EMAIL_10505'})
MATCH (p)-[:A_RESERVE]->(:Atelier)<-[:A_RESERVE]-(autre:Personne)-[:A_RESERVE]->(reco:Atelier)
WHERE autre <> p AND NOT (p)-[:A_RESERVE]->(reco)
RETURN reco.libelle AS recommandation, count(DISTINCT autre) AS score
ORDER BY score DESC
LIMIT 5;