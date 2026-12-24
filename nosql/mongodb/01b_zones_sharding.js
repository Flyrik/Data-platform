use("mediatheques");

// 1. Associer chaque shard à un site (Zone Sharding)
sh.addShardToZone("shard1-rs", "LILLE");
sh.addShardToZone("shard2-rs", "NANTES");
sh.addShardToZone("shard3-rs", "LYON");

// 2. Définir les plages par id_mediatheque sur inscriptions
sh.updateZoneKeyRange(
  "mediatheques.inscriptions",
  { id_mediatheque: 2, id_atelier: MinKey },
  { id_mediatheque: 3, id_atelier: MinKey },
  "LILLE"
);
sh.updateZoneKeyRange(
  "mediatheques.inscriptions",
  { id_mediatheque: 3, id_atelier: MinKey },
  { id_mediatheque: 4, id_atelier: MinKey },
  "NANTES"
);
sh.updateZoneKeyRange(
  "mediatheques.inscriptions",
  { id_mediatheque: 4, id_atelier: MinKey },
  { id_mediatheque: 5, id_atelier: MinKey },
  "LYON"
);

// 3. Démarrer le balancer pour déplacer les chunks automatiquement
sh.startBalancer();