// 0. Purge de l'ancien graphe (evite tout melange avec l'ancien import Python)
MATCH (n)
CALL {
  WITH n
  DETACH DELETE n
} IN TRANSACTIONS OF 10000 ROWS;

// 1. Contraintes d'unicite (creent automatiquement les index)
CREATE CONSTRAINT uniq_mediatheque IF NOT EXISTS FOR (m:Mediatheque) REQUIRE m.id_mediatheque IS UNIQUE;
CREATE CONSTRAINT uniq_atelier IF NOT EXISTS FOR (a:Atelier) REQUIRE a.id_atelier IS UNIQUE;
CREATE CONSTRAINT uniq_categorie IF NOT EXISTS FOR (c:Categorie) REQUIRE c.nom IS UNIQUE;
CREATE CONSTRAINT uniq_personne IF NOT EXISTS FOR (p:Personne) REQUIRE p.id_personne IS UNIQUE;

// 2. Chargement des mediatheques (4 noeuds)
LOAD CSV WITH HEADERS FROM 'file:///mediatheques.csv' AS row
MERGE (m:Mediatheque {id_mediatheque: toInteger(row.id_mediatheque)})
SET m.nom = row.nom,
    m.ville = row.ville,
    m.role = row.role;

// 3. Chargement des 18 905 personnes distinctes C1 (minimisation RGPD)
LOAD CSV WITH HEADERS FROM 'file:///personnes.csv' AS row
CALL {
  WITH row
  MERGE (p:Personne {id_personne: toInteger(row.id_personne)})
  SET p.id_mediatheque = toInteger(row.id_mediatheque),
      p.ville = row.ville
} IN TRANSACTIONS OF 5000 ROWS;

// 4. Chargement des 61 224 ateliers, categories et lien vers le site
LOAD CSV WITH HEADERS FROM 'file:///ateliers.csv' AS row
CALL {
  WITH row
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
  MERGE (a)-[:SE_DEROULE_A]->(m)
} IN TRANSACTIONS OF 5000 ROWS;

// 5. Chargement des 326 369 inscriptions confirmees C3 (par lots)
LOAD CSV WITH HEADERS FROM 'file:///inscriptions_confirmees.csv' AS row
CALL {
  WITH row
  MATCH (p:Personne {id_personne: toInteger(row.id_personne)})
  MATCH (a:Atelier {id_atelier: toInteger(row.id_atelier)})
  CREATE (p)-[r:A_RESERVE {id_inscription: toInteger(row.id_inscription)}]->(a)
  SET r.nb_places = toInteger(row.nb_places),
      r.montant = toFloat(row.montant),
      r.date_inscription = row.date_inscription
} IN TRANSACTIONS OF 10000 ROWS;