use("mediatheques");

print("=== 1. REPARTITION DES DOCUMENTS PAR SHARD ===");
printjson(db.inscriptions.getShardDistribution());

print("=== 2. REQUETE CIBLEE (avec la cle -> SINGLE_SHARD) ===");
printjson(
  db.inscriptions.find({ id_mediatheque: 4, id_atelier: 2 }).explain("executionStats").queryPlanner.winningPlan
);

print("=== 3. REQUETE TRANSVERSALE (sans la cle -> SCATTER_GATHER) ===");
printjson(
  db.inscriptions.find({ id_membre: 7058 }).explain("executionStats").queryPlanner.winningPlan
);

print("=== 4. RECHERCHE CATALOGUE L7 (ateliers d'été à Nantes, catégorie jeux) ===");
db.ateliers.createIndex({ ville: 1, categorie: 1, debut: 1 });
printjson(
  db.ateliers.find(
    { ville: "Nantes", categorie: "jeux", debut: { $gte: "2026-06-01" }, places_restantes: { $gt: 0 } },
    { libelle: 1, debut: 1, prix_unitaire: 1, places_restantes: 1, _id: 0 }
  ).limit(5).toArray()
);