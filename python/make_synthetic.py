"""Generate SYNTHETIC fragrance data for the simulation study.

Nothing here describes a real brand, fragrance or price. The effects in TRUTH
are assumptions chosen by hand, so results show what follows from them, not
facts about real fragrances. R/ reads the same assumptions.

Input columns match data/raw/fragrance_data.xlsx, plus is_synthetic.

Run from the project root:  python python/make_synthetic.py
"""
import json
from pathlib import Path

import numpy as np
import pandas as pd

SEED = 2026
OUT = Path(__file__).resolve().parents[1] / "data" / "synthetic"

# Planted effects. Price effects are on log(price per ml), so 0.10 is about +10%.
TRUTH = {
    "quality_per_star": 0.20,       # price effect of one full rating star
    "luxury_note": 0.10,            # has oud, iris, saffron or ambergris
    "niche_vs_designer": 0.45,
    "affordable_vs_designer": -1.30,
    "brand_sd": 0.30,               # spread between brands of the same type
    "residual_sd": 0.25,            # price variation nothing here explains
    "size_elasticity": -0.30,       # bigger bottles cost less per ml
    "concentration": {"EDT": 0.0, "EDP": 0.12, "Parfum/Extrait": 0.35},
    "dupe_rating_gap": -0.15,       # dupe quality minus original quality
    "dupe_log_price_per_ml": -0.80,
    "quality_sd": 0.30,
    "rater_sd": 1.10,               # spread of single votes: few votes = noisy rating
    "discount_mean": {"Designer": 0.35, "Niche": 0.12, "Affordable": 0.25},
    "discounter_carries": {"Designer": 0.95, "Niche": 0.55, "Affordable": 0.95},
}
DISCOUNTERS = ["Discounter A", "Discounter B", "Discounter C"]
LUXURY = ["oud", "iris", "saffron", "ambergris"]
TOP = ["bergamot", "lemon", "pink pepper", "grapefruit", "cardamom", "apple"]
MIDDLE = ["jasmine", "rose", "lavender", "geranium", "cinnamon", "violet"]
BASE = ["vanilla", "cedar", "musk", "patchouli", "vetiver", "amber"]


def draw_market(rng, n_brands=30, per_brand=5, truth=TRUTH):
    """Main-sample fragrances with true quality, retail and street price per ml."""
    n_designer = round(n_brands * 0.4)
    n_affordable = n_brands - 2 * n_designer
    types = np.repeat(["Designer", "Niche", "Affordable"], [n_designer, n_designer, n_affordable])
    b = np.repeat(np.arange(n_brands), per_brand)
    kind, n = types[b], len(b)
    # About 40% most voted, 40% middle, 20% few votes in every brand.
    pattern = np.array(["Most voted", "Middle", "Few votes", "Most voted", "Middle"])
    group = pattern[np.arange(n) % per_brand % 5]
    median = pd.Series(group).map({"Most voted": 6000, "Middle": 800, "Few votes": 100}).to_numpy()
    votes = np.maximum(50, median * np.exp(rng.normal(0, 0.4, n))).round().astype(int)

    quality = np.clip(rng.normal(3.9, truth["quality_sd"], n), 2.2, 4.8)
    rating = np.clip(quality + rng.normal(0, truth["rater_sd"], n) / np.sqrt(votes), 1, 5).round(2)
    luxury = rng.random(n) < 0.25
    conc = rng.choice(["EDT", "EDP", "Parfum/Extrait"], n, p=[0.35, 0.5, 0.15])
    size = rng.choice([50.0, 75.0, 100.0], n, p=[0.15, 0.10, 0.75])
    type_fx = {"Designer": 0.0, "Niche": truth["niche_vs_designer"],
               "Affordable": truth["affordable_vs_designer"]}
    brand_fx = np.array([type_fx[t] for t in types]) + rng.normal(0, truth["brand_sd"], n_brands)
    log_ppml = (np.log(1.30) + brand_fx[b]
                + truth["quality_per_star"] * (quality - 3.9)
                + truth["luxury_note"] * luxury
                + np.array([truth["concentration"][c] for c in conc])
                + truth["size_elasticity"] * np.log(size / 100)
                + rng.normal(0, truth["residual_sd"], n))
    retail = np.exp(log_ppml)

    # Discounts belong mostly to the brand. One price per discounter, some out of stock.
    disc = np.clip(np.array([truth["discount_mean"][t] for t in types])
                   + rng.normal(0, 0.08, n_brands), 0, 0.7)[b]
    carried = rng.random(n) < np.array([truth["discounter_carries"][t] for t in kind])
    listed = carried[:, None] & (rng.random((n, 3)) < 0.8)
    in_stock = listed & (rng.random((n, 3)) < 0.9)
    store_ppml = retail[:, None] * (1 - disc[:, None]) * np.exp(rng.normal(0, 0.06, (n, 3)))
    median_ppml = np.ma.median(np.ma.masked_array(store_ppml, ~in_stock), axis=1).filled(np.nan)
    flagged = ~in_stock.any(axis=1)      # rule: fall back to an authorized seller
    street = np.where(flagged, retail * 0.95, median_ppml)
    df = pd.DataFrame(dict(b=b, brand_type=kind, vote_group=group, votes=votes, quality=quality,
                           rating=rating, luxury=luxury, concentration=conc, size_ml=size,
                           retail=retail, street=street, flagged=flagged))
    return df, listed, in_stock, store_ppml


def scent_notes(rng, luxury):
    pick = lambda pool, k: list(rng.choice(pool, k, replace=False))
    base = pick(BASE, 2) + ([str(rng.choice(LUXURY))] if luxury else [])
    return dict(top_notes=", ".join(pick(TOP, 2)),
                middle_notes=", ".join(pick(MIDDLE, 2)), base_notes=", ".join(base), unlayered_notes="")


def build_tables(seed=SEED, n_pairs=36):
    rng = np.random.default_rng(seed)
    m, listed, in_stock, store_ppml = draw_market(rng)
    day, link = "2026-01-15", "synthetic"
    brand_names = [f"Synthetic Brand {i + 1:02d}" for i in range(m.b.nunique())]
    houses = [f"Synthetic Dupe House {i + 1}" for i in range(5)]
    brands = pd.DataFrame({"brand": brand_names + houses,
                           "brand_type": list(m.groupby("b").brand_type.first()) + ["Dupe house"] * 5,
                           "comments": ""})
    # Popular, expensive fragrances are more likely to have been copied.
    weight = m.votes ** 0.4 * m.retail
    originals = np.sort(rng.choice(len(m), n_pairs, replace=False, p=weight / weight.sum()))
    has_dupe = np.isin(np.arange(len(m)), originals)

    frag, prices, pairs = [], [], []
    def add_price(fid, kind, store, size, ppml, stock=True):
        prices.append(dict(fragrance_id=fid, price_type=kind, store=store, size_ml=size,
                           price_usd=round(ppml * size, 2), in_stock="Yes" if stock else "No",
                           url=link, date_collected=day, comments=""))

    def add_fragrance(fid, sample, brand, name, conc, group, rating, votes, luxury, dupe, search, kind):
        frag.append(dict(fragrance_id=fid, sample=sample, brand=brand, name=name, concentration=conc,
                         vote_group=group, rating=rating, votes=votes, **scent_notes(rng, luxury),
                         fragrantica_url=link, has_dupe=dupe, discounter_search=search,
                         date_collected=day, comments="", brand_type=kind))

    for i, r in enumerate(m.itertuples()):
        fid = f"F{i + 1:03d}"
        add_fragrance(fid, "Main sample", brand_names[r.b], f"Scent {i + 1:03d}", r.concentration,
                      r.vote_group, r.rating, r.votes, r.luxury, "Yes" if has_dupe[i] else "No",
                      "Found" if listed[i].any() else "None found", r.brand_type)
        add_price(fid, "Retail", "Brand website", r.size_ml, r.retail)
        for s in np.flatnonzero(listed[i]):
            add_price(fid, "Discounter", DISCOUNTERS[s], r.size_ml, store_ppml[i, s], in_stock[i, s])
        if r.flagged:
            add_price(fid, "Authorized seller", "Authorized Store", r.size_ml, r.retail * 0.95)
    for k, i in enumerate(originals):
        o, fid = m.iloc[i], f"F{len(m) + k + 1:03d}"
        votes = int(max(50, np.exp(rng.normal(np.log(700), 0.8))))
        q = o.quality + TRUTH["dupe_rating_gap"] + rng.normal(0, 0.25)
        rating = round(float(np.clip(q + rng.normal(0, TRUTH["rater_sd"]) / np.sqrt(votes), 1, 5)), 2)
        add_fragrance(fid, "Dupe", houses[rng.integers(5)], f"Copy of Scent {i + 1:03d}", "EDP", "",
                      rating, votes, o.luxury, "", "", "Dupe house")
        add_price(fid, "Retail", "Dupe house website", 100.0,
                  np.exp(TRUTH["dupe_log_price_per_ml"] + rng.normal(0, 0.25)))
        pairs.append(dict(original_id=f"F{i + 1:03d}", dupe_id=fid, claim_source="Dupe brand says so",
                          claim_url=link, comments=""))
    frag, prices, pairs = map(pd.DataFrame, (frag, prices, pairs))
    prices["price_per_ml"] = (prices.price_usd / prices.size_ml).round(4)
    # A little realistic mess: unknown concentrations, and pages with one unlayered note list.
    frag.loc[rng.random(len(frag)) < 0.03, "concentration"] = "Unknown"
    flat = rng.random(len(frag)) < 0.08
    layers = ["top_notes", "middle_notes", "base_notes"]
    frag.loc[flat, "unlayered_notes"] = frag.loc[flat, layers].agg(", ".join, axis=1)
    frag.loc[flat, layers] = ""
    tables = dict(brands=brands, fragrances=frag, prices=prices, dupe_pairs=pairs)
    for t in tables.values():
        t["is_synthetic"] = True
    return tables


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for name, table in build_tables().items():
        table.to_csv(OUT / f"{name}.csv", index=False)
        print(f"{name}: {len(table)} rows")
    (OUT / "planted_effects.json").write_text(json.dumps(TRUTH, indent=2) + "\n")
    (OUT / "README.md").write_text(
        "# Synthetic data: not real\n\nMade by `python/make_synthetic.py`. Every brand, fragrance, rating and price is\n"
        "invented, and the effects in `planted_effects.json` were chosen by hand.\n"
        "Results from it show what follows from those assumptions, not facts about real fragrances.\n")
    print("saved to", OUT)
