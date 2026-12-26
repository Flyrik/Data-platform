# L6 — Architecture Oracle distribuée (Fragmentation, Vues globales, Panne & Reprise)

## Modèle de distribution retenu

Dans `FREEPDB1`, les 3 sites opérationnels sont isolés dans des schémas autonomes (`SITE_LILLE`, `SITE_NANTES`, `SITE_LYON`) fédérés par le nœud du Siège (`CLUB`) :

- **Réplication** des référentiels légers et stables (`MEDIATHEQUE`, `CATEGORIE`) sur chaque site afin de garantir l'autonomie des jointures locales.
- **Fragmentation horizontale primaire** de `ATELIER` sur `id_mediatheque` (`2 = Lille`, `3 = Nantes`, `4 = Lyon`), protégée par des contraintes `CHECK`.
- **Fragmentation horizontale dérivée** de `INSCRIPTION` selon le site de l'atelier réservé (`79 803` à Lille, `113 316` à Nantes, `160 541` à Lyon).
- **Reconstruction globale** au Siège via les vues `CLUB.V_GLOBAL_ATELIER` et `CLUB.V_GLOBAL_INSCRIPTION` (`UNION ALL`), vérifiant un écart nul (`0`) en complétude et en disjonction sur les `61 224` ateliers et `353 660` inscriptions.

## Exécution et vérification

```powershell
Get-Content distribution\01_fragmentation_vues.sql -Raw | docker exec -i oracle-bdd sqlplus system/oracle@//localhost:1521/FREEPDB1
Get-Content distribution\02_panne_et_reprise.sql   -Raw | docker exec -i oracle-bdd sqlplus system/oracle@//localhost:1521/FREEPDB1
```
