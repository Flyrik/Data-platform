# L6 — Analyse comparative CAP & PACELC (Oracle, MongoDB, Neo4j)

## 1. Positionnement théorique et opérationnel

Le théorème **CAP** caractérise le compromis en cas de partition réseau (**P**) entre cohérence forte (**C**) et disponibilité (**A**). Le modèle **PACELC** prolonge cette lecture en fonctionnement nominal (**E**, *Else*) en arbitrant entre latence réduite (**L**) et cohérence (**C**).

*Note : le comportement exact de MongoDB et d'Oracle dépend du réglage des niveaux d'acquittement (`writeConcern`, `readPreference`, synchronicité des transactions distribuées).*

| Critère | Oracle 26ai (Relationnel distribué) | MongoDB 8.0 (Zone Sharding + Replica Sets) | Neo4j 5 (Graphe de recommandations) |
| :--- | :--- | :--- | :--- |
| **Rôle dans la plateforme** | Socle transactionnel de référence (inscriptions, paiements, quotas de places) | Catalogue d'ateliers et historique distribué par site (`shard1`=Lille, `shard2`=Nantes, `shard3`=Lyon) | Moteur de recommandation collaborative multi-sauts (`:Personne` → `:Atelier`) |
| **Profil CAP (en cas de partition P)** | **CP** : une transaction distribuée (2PC) ou une vue globale `UNION ALL` refuse de valider ou d'afficher un état partiel incohérent si un site est coupé | **CP par défaut** (par Replica Set) : seul le sous-réseau disposant d'une majorité de nœuds élira un `PRIMARY` et acceptera les écritures | **CA** en instance unique (`bdd-kit`), **CP** en cluster Raft (écriture soumise au quorum du leader) |
| **Profil PACELC complet** | **PC / EC** : privilégie la cohérence ACID en cas de coupure (**PC**) comme en régime normal (**EC**, verrous et contraintes immédiates au prix d'une latence plus élevée) | **PC / EC** par défaut (`w: "majority"`, lecture sur `primary`), modulable vers **PA / EL** pour le catalogue via `readPreference: "secondaryPreferred"` | **PC / EL** (ou **EC** sur le leader) : lectures rapides en mémoire par traversée de pointeurs (*index-free adjacency*), fraîcheur différée acceptable |
| **Comportement observé lors d'une panne du site Lyon** | La vue fédérée échoue explicitement (`ORA-28000 via @lien_lyon`) ; Lille et Nantes restent opérables localement ; les demandes inter-sites passent par `FILE_ATTENTE_INSCRIPTIONS` | Les shards Lille (`79 803` docs) et Nantes (`113 316` docs) continuent de servir leurs requêtes `SINGLE_SHARD` ; au sein du shard Lyon, un secondaire prend le relais si un seul nœud tombe | Une indisponibilité temporaire bloque uniquement l'affichage des suggestions personnalisées, sans impacter la prise de réservation ni la facturation |

---

## 2. Justification par les données réelles du réseau de médiathèques

Les contrôles exécutés sur le jeu de données validé (`L2`) éclairent directement ces arbitrages :

1. **Pourquoi la réservation de places exige du `PC / EC` (Oracle) :**
   - Le contrôle **`C7`** révèle **`26` ateliers en sur-réservation** dans les données historiques, et le contrôle **`C4`** montre un pic brutal de **`15 524` opérations sur la seule journée du 08/06/2026** (estimation : environ **35,3 %** des inscriptions d'été concentrées sur un seul jour d'après **`R9`**).
   - Lors de ce pic d'ouverture estivale, un modèle à cohérence éventuelle (**EL**) laisserait plusieurs guichets vendre simultanément les dernières places d'un atelier. La sérialisation transactionnelle d'Oracle protège le plafond `capacite`.

2. **Pourquoi la consultation catalogue et le suivi par site tirent parti du Zone Sharding MongoDB (`PC / EL` en lecture) :**
   - La requête **`R10`** démontre une très forte localité géographique : **92,7 %** des inscriptions à Lille, **93,4 %** à Nantes et **94,3 %** à Lyon proviennent de membres rattachés au même site.
   - Le Zone Sharding sur `{ id_mediatheque: 1, id_atelier: 1 }` route donc plus de **93 %** des accès métier en `SINGLE_SHARD`, tout en autorisant des lectures à faible latence (`secondaryPreferred`) sur le catalogue public d'ateliers où un décalage de quelques secondes sur le compteur d'affichage reste acceptable.
   - En revanche, les **`11 561` personnes multi-sites (`C6`)** et les **`1 937` groupes multi-sites (`C8`)** déclenchent un `SHARD_MERGE` transversal (`SCATTER_GATHER`), confirmé expérimentalement sur `id_personne = 7058`.

3. **Pourquoi la recommandation tolère une alimentation asynchrone (`EL` vers Neo4j) :**
   - Le graphe ne porte que sur les **`326 369` inscriptions confirmées (`C3`)** des **`18 905` personnes distinctes (`C1`)** anonymisées RGPD. Un rafraîchissement périodique depuis Oracle suffit largement pour calculer des affinités culturelles sans alourdir les transactions de réservation.
