// 1. Contraintes d'unicité (créent aussi des index)
CREATE CONSTRAINT uniq_mediatheque IF NOT EXISTS FOR (m:Mediatheque) REQUIRE m.id_mediatheque IS UNIQUE;
CREATE CONSTRAINT uniq_atelier IF NOT EXISTS FOR (a:Atelier) REQUIRE a.id_atelier IS UNIQUE;
CREATE CONSTRAINT uniq_categorie IF NOT EXISTS FOR (c:Categorie) REQUIRE c.nom IS UNIQUE;
CREATE CONSTRAINT uniq_personne IF NOT EXISTS FOR (p:Personne) REQUIRE p.id_personne IS UNIQUE;

// 2. Chargement des médiathèques
LOAD CSV WITH HEADERS FROM 'file:///mediatheques.csv' AS row
MERGE (m:Mediatheque {id_mediatheque: toInteger(row.id_mediatheque)})
SET m.nom = row.nom,
    m.ville = row.ville,
    m.role = row.role;

// 3. Chargement des ateliers, catégories et lien vers le site
LOAD CSV WITH HEADERS FROM 'file:///ateliers.csv' AS row
MERGE (a:Atelier {id_atelier: toInteger(row.id_atelier)})
SET a.libelle = row.libelle,
    a.debut = row.debut,
    a.duree_minutes = toInteger(row.duree_minutes),
    a.capacite = toInteger(row.capacite),
    a.prix_unitaire = toFloat(row.prix_unitaire)
MERGE (c:Categorie {nom: row.categorie})
MERGE (a)-[:APPARTIENT_A]->(c)
WITH a, row
MATCH (m:Mediatheque {id_mediatheque: toInteger(row.id_mediatheque)})
MERGE (a)-[:SE_DEROULE_A]->(m);

// 4. Chargement des personnes et des 326 369 inscriptions confirmées (par lots)
LOAD CSV WITH HEADERS FROM 'file:///inscriptions_confirmees.csv' AS row
CALL {
  WITH row
  MERGE (p:Personne {id_personne: row.id_personne})
  WITH p, row
  MATCH (a:Atelier {id_atelier: toInteger(row.id_atelier)})
  MERGE (p)-[r:A_RESERVE {id_inscription: toInteger(row.id_inscription)}]->(a)
  SET r.nb_places = toInteger(row.nb_places),
      r.date_inscription = row.date_inscription
} IN TRANSACTIONS OF 5000 ROWS;