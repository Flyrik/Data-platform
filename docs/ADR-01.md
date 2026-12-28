# ADR-01 · Valider l'inscription groupée multi-sites en tout ou rien dans un package PL/SQL

- **Statut :** Accepté le 26/12/2026
- **Auteur :** Younes (Groupe 01 — Réseau de médiathèques)
- **Périmètre :** Livrables L4 (Fiabilité), L5 (Performance et sécurité)

---

## 1. Contexte

Un membre peut s'inscrire en une seule action à plusieurs ateliers répartis sur plusieurs sites (opération groupée). Sur le socle nettoyé sous Oracle (`L2`) : **354 017 inscriptions** au total, dont **353 660 valides** (`357` rejets `C2`) et **326 369 confirmées** (`C3`), **8 268** lignes portant un `id_groupe` et **1 937 opérations groupées engageant au moins deux sites** (`C8`). Les données chargées contiennent déjà **26 ateliers en sur-réservation** (`C7`), car la capacité (RG16) n'a pas été imposée à l'historique. Le pic d'inscriptions du **08/06/2026** (`15 524` opérations, `C4`) montre que plusieurs membres s'inscrivent en même temps sur un même atelier.

**Contrainte imposée retenue :** une inscription groupée doit être enregistrée en totalité ou pas du tout, et aucune inscription ne peut dépasser la capacité d'un atelier, y compris quand deux membres s'inscrivent au même moment.

---

## 2. Options envisagées

- **A · Package PL/SQL (`PKG_INSCRIPTION`) :** une seule transaction Oracle, un `SELECT … FOR UPDATE` par atelier qui verrouille la ligne, vérification de la capacité confirmée, puis insertion ; `COMMIT` global ou `ROLLBACK` total.
- **B · Logique applicative (backend) :** insertions successives et annulation gérées par le code applicatif, sans verrou côté base.
- **C · Validation en deux phases entre schémas de site :** coordination par liens de base (`database link`) et commit en deux phases entre les schémas des sites.

---

## 3. Critères

| Critère | A · Package PL/SQL | B · Logique applicative | C · Deux phases |
| :--- | :---: | :---: | :---: |
| **Atomicité tout ou rien** | `++` (transaction ACID native) | `−` (dépend du code applicatif) | `++` (2PC) |
| **Anti-surréservation en concurrence** | `++` (`FOR UPDATE`, refus `ORA-20011`) | `−−` (`10` places prises sur `5` mesurées) | `+` (coûteux à coordonner) |
| **Disponibilité** | `+` (dépend d'une seule base) | `+` (dépend de la base et du backend) | `−−` (un site en panne bloque tout le groupe) |
| **Latence** | `+` (un aller-retour en base) | `+` | `−` (coordination inter-schémas) |
| **Volumétrie** | `++` (tout dans la base ; pic à tenir : `15 524` opérations, `C4`) | `+` (plus d'allers-retours) | `−` (coordination à chaque groupe) |
| **Simplicité et coût** | `+` (déjà en base, un seul moteur) | `+` | `−−` (fragile à maintenir) |
| **Sécurité** | `++` (exécuté sous le compte applicatif) | `+` | `+` |

---

## 4. Mesures

- **Anomalie de concurrence (`sql/08_L4_concurrence.sql`) :** avec la procédure naïve sans verrou, deux sessions simultanées sur un atelier de `5` places réservent `10` places (sur-réservation reproduite). Avec `PKG_INSCRIPTION.INSCRIRE_GROUPE` (`SELECT … FOR UPDATE`), la seconde session est refusée avec `ORA-20011` « Sur-reservation refusee ».
- **Historique (`C7`) :** `26` ateliers déjà en sur-réservation dans les données chargées ; le package empêche désormais toute nouvelle sur-réservation.
- **Besoin réel (`C8`) :** `1 937` opérations groupées engagent au moins deux sites, ce qui justifie la garantie tout ou rien multi-sites.
- **Performance de contrôle (`sql/09_L5_performance.sql`, mesures `ALLSTATS LAST`) :** les lectures de capacité et d'agrégats sont soutenues par un index couvrant et un index de date ; blocs réellement lus (colonne `Buffers`) `2 139 → 68` sur la fenêtre de dates (`INDEX RANGE SCAN`) et `2 713 → 2 152` sur le chiffre d'affaires par site (`INDEX FAST FULL SCAN`).

---

## 5. Décision

Nous choisissons **l'option A (package PL/SQL)** parce que la transaction Oracle garantit l'atomicité (tout ou rien) et que le `SELECT … FOR UPDATE` sérialise l'accès à chaque atelier, ce qui supprime la sur-réservation en accès concurrent sans dépendre du code applicatif ni introduire la complexité d'un commit en deux phases.

---

## 6. Conséquences et risques

- **Facile :** atomicité native, un seul point de contrôle de la capacité, rejeu simple, journal d'audit (`JOURNAL_AUDIT`) sur chaque mouvement.
- **Difficile :** la règle métier vit dans la base (PL/SQL), moins visible pour l'équipe backend, et se teste à deux sessions.
- **Risques et parades :**
  - *Contention sur un atelier très demandé aux pics d'été :* le verrou sérialise les inscriptions ; parade par transaction courte et verrou tenu le temps minimal.
  - *Extension future à un site hébergé sur un autre SGBD :* le package ne suffirait plus ; reprendre alors l'option C (deux phases).
- **Seuil de révision :** si plus de `5 %` des inscriptions groupées échouent pour contention, passer à une réservation optimiste ou à une file d'attente.

---

## 7. Volet RGPD

- **Données personnelles concernées :** `id_membre`, atelier, nombre de places, montant et date de l'inscription. Le package n'écrit que des identifiants, aucune donnée nominative directe (nom, prénom, e-mail, téléphone).
- **Minimisation (qui voit quoi) :** les agents consultent les inscriptions via la vue de restriction `V_INSCRIPTION_ANON` (sans nom ni e-mail) ; le compte de test `agent_stats`, porteur du seul rôle `lecteur_stats`, voit l'e-mail et le téléphone masqués (`V_MEMBRE_MASQUE`) mais se voit refuser la table `MEMBRE` en clair (`ORA-00942`).
- **Durée de conservation et mécanisme :** 3 ans après la dernière activité du membre, comme dans l'`ADR-02`, puis purge annuelle des inscriptions et du journal d'audit ; le package ne crée pas d'autre donnée que l'inscription et sa ligne d'audit.
- **Droit à l'effacement (copies, répliques et sauvegardes comprises) :** supprimer une inscription ajoute une ligne `DELETE` au `JOURNAL_AUDIT` et conserve les lignes précédentes. Ces lignes ne contiennent ni nom ni `id_membre`, seulement l'identifiant de l'inscription, son statut, son nombre de places, le compte Oracle et la date de l'action. Leur purge, comme celle des sauvegardes chiffrées, est à faire séparément selon le délai du registre.
- **Localisation et transferts :** tout reste dans la base Oracle du réseau (siège et sites) en France (Union européenne), aucun transfert hors UE ; chiffrement TLS en transit et chiffrement au repos exigés en production.

---

## 8. Liens

Livrables `L4` (`sql/05_L4_audit.sql` à `sql/08_L4_concurrence.sql`), `L5` (`sql/09_L5_performance.sql` à `sql/11_L5_securite.sql`, vue de restriction `V_INSCRIPTION_ANON`), annexe D du rapport (captures D2, D3, D4), valeurs `C7` et `C8`, et `ADR-02` (décisions de distribution `L6`–`L7`).
