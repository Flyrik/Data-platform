### Neo4j (L7) — Dépassement mémoire lors de la recommandation collaborative
- **Date :** 2026-12-20
- **Problème :** La requête collaborative globale (croisant les 18 905 personnes entre elles) a déclenché l'erreur `dbms.memory.transaction.total.max threshold reached` (dépassement du plafond mémoire transactionnel de `716,8 MiB`).
- **Cause :** Explosion combinatoire en mémoire lors de la jointure globale sans point de départ filtré.
- **Solution :** Ancrage de la requête sur un nœud `Personne` cible unique via son index d'unicité (`id_personne: 'NO_EMAIL_10505'`), et déplacement de `PROFILE` en tout début de requête.
- **Résultat mesuré (`PROFILE`) :** Temps d'exécution de **`100 ms`**, **`21 755` `DbHits`**, et consommation mémoire ramenée à **`664 792` octets (~`649 Kio`)**.