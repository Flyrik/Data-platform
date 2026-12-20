import pandas as pd
from pathlib import Path

DATA_DIR = Path("data")
OUT_DIR = Path("data_clean")
OUT_DIR.mkdir(exist_ok=True)

med = pd.read_csv(DATA_DIR / "mediatheques.csv")
mem = pd.read_csv(DATA_DIR / "membres.csv")
ate = pd.read_csv(DATA_DIR / "ateliers.csv")
ins = pd.read_csv(DATA_DIR / "inscriptions.csv", dtype={"id_groupe": str})

# 1. Normalisation des personnes (règle C1)
no_email = mem["email"].isna() | (mem["email"].astype(str).str.strip() == "")
mem["id_personne"] = (
    mem["email"].fillna("").astype(str).str.replace(r"\s+", "", regex=True).str.lower()
)
mem.loc[no_email, "id_personne"] = "NO_EMAIL_" + mem.loc[no_email, "id_membre"].astype(str)

# 2. Filtrage des opérations valides (règle C2)
ins_ate = ins.merge(
    ate[["id_atelier", "debut", "id_mediatheque", "categorie", "capacite"]],
    on="id_atelier",
    how="left",
)
valid_mask = (
    ins_ate["debut"].notna()
    & (ins_ate["montant"] >= 0)
    & (ins_ate["date_inscription"] <= ins_ate["debut"])
)
ins_valid = ins_ate[valid_mask].copy()
ins_valid["id_mediatheque"] = ins_valid["id_mediatheque"].astype(int)

# Ajout de id_personne (sans nom/email/téléphone -> minimisation RGPD pour MongoDB)
ins_valid = ins_valid.merge(mem[["id_membre", "id_personne"]], on="id_membre", how="left")

# 3. Calcul des places confirmées par atelier pour le catalogue MongoDB
conf_places = (
    ins_valid[ins_valid["statut"] == "CONFIRMEE"]
    .groupby("id_atelier")["nb_places"]
    .sum()
    .rename("places_confirmees")
)

ate_enrichi = ate.merge(
    med[["id_mediatheque", "nom", "ville"]], on="id_mediatheque", how="left"
).merge(conf_places, on="id_atelier", how="left")
ate_enrichi["places_confirmees"] = ate_enrichi["places_confirmees"].fillna(0).astype(int)
ate_enrichi["places_restantes"] = ate_enrichi["capacite"] - ate_enrichi["places_confirmees"]

# Export JSONL pour MongoDB
ate_enrichi.to_json(OUT_DIR / "ateliers_clean.jsonl", orient="records", lines=True, force_ascii=False)
ins_valid.drop(columns=["debut", "capacite"]).to_json(
    OUT_DIR / "inscriptions_clean.jsonl", orient="records", lines=True, force_ascii=False
)

# Export CSV propre pour Neo4j (étape 3 plus tard)
ins_valid[ins_valid["statut"] == "CONFIRMEE"][
    ["id_inscription", "id_personne", "id_atelier", "nb_places", "date_inscription", "id_mediatheque"]
].to_csv(OUT_DIR / "inscriptions_confirmees.csv", index=False)

print(f"Personnes distinctes (C1) : {mem['id_personne'].nunique()}")
print(f"Inscriptions rejetées (C2) : {(~valid_mask).sum()}")
print(f"Inscriptions valides : {len(ins_valid)}")
print(f"Confirmées valides (C3) : {(ins_valid['statut'] == 'CONFIRMEE').sum()}")