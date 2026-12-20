use("mediatheques");

// Activer le sharding sur la base
sh.enableSharding("mediatheques");

// Index nécessaires avant de sharder
db.inscriptions.createIndex({ id_mediatheque: 1, id_atelier: 1 });
db.ateliers.createIndex({ id_mediatheque: 1, categorie: 1, debut: 1 });

// Sharding avec clé composée (localité par site + granularité fine pour Lyon)
sh.shardCollection("mediatheques.inscriptions", { id_mediatheque: 1, id_atelier: 1 });
sh.shardCollection("mediatheques.ateliers", { id_mediatheque: 1, categorie: 1, debut: 1 });