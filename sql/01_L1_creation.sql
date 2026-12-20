-- L1 - Script de creation du schema (Oracle)
-- Reseau de mediatheques - groupe 01
-- Relancable : supprime d'abord les tables existantes.
-- Avec 17  RG ( règles de  gestion)

-- A CHECK

BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name IN ('INSCRIPTION_REJET','INSCRIPTION','ATELIER',
                                 'MEMBRE','CATEGORIE','MEDIATHEQUE')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
  END LOOP;
END;
/

-- RG1, RG2 :  le siege et les sites
CREATE TABLE mediatheque (
  id_mediatheque  NUMBER(3)     CONSTRAINT pk_mediatheque PRIMARY KEY,
  nom             VARCHAR2(50)  CONSTRAINT nn_mediatheque_nom NOT NULL,
  ville           VARCHAR2(50)  CONSTRAINT nn_mediatheque_ville NOT NULL,
  role            VARCHAR2(10)  CONSTRAINT nn_mediatheque_role NOT NULL,
  CONSTRAINT ck_mediatheque_role CHECK (role IN ('SIEGE', 'SITE')),
  CONSTRAINT uq_mediatheque_nom UNIQUE (nom)
);

--  RG7
CREATE TABLE categorie (
  code_categorie  VARCHAR2(20)  CONSTRAINT pk_categorie PRIMARY KEY,
  libelle         VARCHAR2(50)  CONSTRAINT nn_categorie_libelle NOT NULL
);

-- RG3, RG4, RG5, RG6 (EST_DOUBLON_DE = association reflexive)
CREATE TABLE membre (
  id_membre        NUMBER(8)     CONSTRAINT pk_membre PRIMARY KEY,
  nom              VARCHAR2(50)  CONSTRAINT nn_membre_nom NOT NULL,
  prenom           VARCHAR2(50)  CONSTRAINT nn_membre_prenom NOT NULL,
  email            VARCHAR2(100),
  email_normalise  VARCHAR2(100) GENERATED ALWAYS AS (LOWER(REPLACE(email, ' ', ''))) VIRTUAL,
  telephone        VARCHAR2(20),
  ville            VARCHAR2(50),
  date_adhesion    DATE          CONSTRAINT nn_membre_date_adhesion NOT NULL,
  id_mediatheque   NUMBER(3)     CONSTRAINT nn_membre_mediatheque NOT NULL,
  id_doublon_de    NUMBER(8),
  CONSTRAINT fk_membre_mediatheque FOREIGN KEY (id_mediatheque) REFERENCES mediatheque (id_mediatheque),
  CONSTRAINT fk_membre_doublon     FOREIGN KEY (id_doublon_de)  REFERENCES membre (id_membre),
  CONSTRAINT ck_membre_doublon_soi CHECK (id_doublon_de <> id_membre)
);

-- RG5 : une seule ligne "principale" par adresse normalisee (les doublons pointent vers elle)
CREATE UNIQUE INDEX uq_membre_email_principal
  ON membre (CASE WHEN id_doublon_de IS NULL THEN LOWER(REPLACE(email, ' ', '')) END);

-- RG7, RG8, RG9
CREATE TABLE atelier (
  id_atelier      NUMBER(8)     CONSTRAINT pk_atelier PRIMARY KEY,
  libelle         VARCHAR2(100) CONSTRAINT nn_atelier_libelle NOT NULL,
  code_categorie  VARCHAR2(20)  CONSTRAINT nn_atelier_categorie NOT NULL,
  id_mediatheque  NUMBER(3)     CONSTRAINT nn_atelier_mediatheque NOT NULL,
  debut           DATE          CONSTRAINT nn_atelier_debut NOT NULL,
  duree_minutes   NUMBER(4)     CONSTRAINT nn_atelier_duree NOT NULL,
  capacite        NUMBER(4)     CONSTRAINT nn_atelier_capacite NOT NULL,
  prix_unitaire   NUMBER(7,2)   CONSTRAINT nn_atelier_prix NOT NULL,
  CONSTRAINT fk_atelier_categorie   FOREIGN KEY (code_categorie) REFERENCES categorie (code_categorie),
  CONSTRAINT fk_atelier_mediatheque FOREIGN KEY (id_mediatheque) REFERENCES mediatheque (id_mediatheque),
  CONSTRAINT ck_atelier_duree    CHECK (duree_minutes > 0),
  CONSTRAINT ck_atelier_capacite CHECK (capacite > 0),
  CONSTRAINT ck_atelier_prix     CHECK (prix_unitaire >= 0)
);

-- S'INSCRIRE (ternaire porteuse MEMBRE x ATELIER x INSTANT) : RG10 a RG14
-- id_inscription est la cle : le trio (membre, atelier, date) n'est pas unique dans les donnees.
CREATE TABLE inscription (
  id_inscription    NUMBER(10)    CONSTRAINT pk_inscription PRIMARY KEY,
  id_membre         NUMBER(8)     CONSTRAINT nn_inscription_membre NOT NULL,
  id_atelier        NUMBER(8)     CONSTRAINT nn_inscription_atelier NOT NULL,
  date_inscription  DATE          CONSTRAINT nn_inscription_date NOT NULL,
  nb_places         NUMBER(3)     CONSTRAINT nn_inscription_places NOT NULL,
  montant           NUMBER(9,2)   CONSTRAINT nn_inscription_montant NOT NULL,
  statut            VARCHAR2(10)  CONSTRAINT nn_inscription_statut NOT NULL,
  id_groupe         VARCHAR2(20),
  CONSTRAINT fk_inscription_membre  FOREIGN KEY (id_membre)  REFERENCES membre (id_membre),
  CONSTRAINT fk_inscription_atelier FOREIGN KEY (id_atelier) REFERENCES atelier (id_atelier),
  CONSTRAINT ck_inscription_places  CHECK (nb_places > 0),
  CONSTRAINT ck_inscription_montant CHECK (montant >= 0),
  CONSTRAINT ck_inscription_statut  CHECK (statut IN ('CONFIRMEE', 'ANNULEE'))
);

CREATE INDEX ix_inscription_membre  ON inscription (id_membre);
CREATE INDEX ix_inscription_atelier ON inscription (id_atelier);
CREATE INDEX ix_inscription_groupe  ON inscription (id_groupe);




-- RG15 : les operations non valides sont gardees telles quelles, avec leur motif (rejet trace)
CREATE TABLE inscription_rejet (
  id_inscription    NUMBER(10)    CONSTRAINT pk_inscription_rejet PRIMARY KEY,
  id_membre         VARCHAR2(20),
  id_atelier        VARCHAR2(20),
  date_inscription  VARCHAR2(30),
  nb_places         VARCHAR2(10),
  montant           VARCHAR2(20),
  statut            VARCHAR2(20),
  id_groupe         VARCHAR2(20),
  motif             VARCHAR2(30)  CONSTRAINT nn_rejet_motif NOT NULL,
  date_rejet        DATE          DEFAULT SYSDATE CONSTRAINT nn_rejet_date NOT NULL,
  CONSTRAINT ck_rejet_motif CHECK (motif IN ('ATELIER_INEXISTANT', 'MONTANT_NEGATIF', 'DATE_APRES_DEBUT'))
);
