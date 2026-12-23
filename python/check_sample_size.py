"""How much data is enough? Simulate the study many times and count detections.

Power = share of simulated studies that detect an effect we planted (p < 0.05).
80% is the usual target. Answers depend on the assumptions in make_synthetic.TRUTH.

Run from the project root:  python python/check_sample_size.py
"""
import os
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")  # one core per worker process

import numpy as np
import pandas as pd

from make_synthetic import TRUTH, draw_market

OUT = Path(__file__).resolve().parents[1] / "outputs" / "tables"
SIMS = 1000
WORKERS = max(1, min(6, (os.cpu_count() or 2) - 2))  # leave some cores free


def t_crit(df):
    """Two-sided 5% critical t value (Cornish-Fisher, accurate to ~0.01 for df >= 8)."""
    z = 1.959964
    return z + (z**3 + z) / (4 * df) + (5 * z**5 + 16 * z**3 + 3 * z) / (96 * df**2)


def fit(df):
    """OLS of log street price per ml on rating, note, concentration, size and brand."""
    brand = (df.b.to_numpy()[:, None] == np.arange(df.b.max() + 1)).astype(float)
    X = np.column_stack([df.rating, df.luxury, df.concentration == "EDP",
                         df.concentration == "Parfum/Extrait", np.log(df.size_ml / 100),
                         df.flagged, brand]).astype(float)
    y = np.log(df.street.to_numpy())
    coef, _, rank, _ = np.linalg.lstsq(X, y, rcond=None)
    dof = len(y) - rank
    resid = y - X @ coef
    se = np.sqrt(np.diag(np.linalg.pinv(X.T @ X)) * (resid @ resid) / dof)
    return coef, se, dof


def welch(a, b):
    """Welch t test: difference in means, and whether it is significant."""
    va, vb = a.var(ddof=1) / len(a), b.var(ddof=1) / len(b)
    df = (va + vb) ** 2 / (va**2 / (len(a) - 1) + vb**2 / (len(b) - 1))
    return abs(a.mean() - b.mean()) > t_crit(df) * np.sqrt(va + vb)


def regression_power(n_brands, per_brand, truth, sims, seed):
    rng = np.random.default_rng(seed)
    hits, est = np.zeros(3), []
    for _ in range(sims):
        df = draw_market(rng, n_brands, per_brand, truth)[0]
        coef, se, dof = fit(df)
        sig = np.abs(coef[:2]) > t_crit(dof) * se[:2]
        # Niche vs designer is a comparison between brands, so test brand averages (retail).
        means = np.log(df.retail).groupby(df.b).mean().to_numpy()
        types = df.groupby("b").brand_type.first().to_numpy()
        hits += [sig[0], sig[1], welch(means[types == "Niche"], means[types == "Designer"])]
        est.append(coef[:2])
    return hits / sims, np.mean(est, axis=0)


def pair_power(n_pairs, gap, sims, seed):
    """Paired t test on the rating gap between each dupe and its original."""
    rng = np.random.default_rng(seed)
    noise = lambda med: rng.normal(0, TRUTH["rater_sd"], (sims, n_pairs)) / np.sqrt(
        np.maximum(50, med * np.exp(rng.normal(0, 0.8, (sims, n_pairs)))))
    d = gap + rng.normal(0, 0.25, (sims, n_pairs)) + noise(700) - noise(2500)
    t = d.mean(1) / (d.std(1, ddof=1) / np.sqrt(n_pairs))
    return (np.abs(t) > t_crit(n_pairs - 1)).mean()


if __name__ == "__main__":
    designs = [(sd, nb, pb) for sd in (0.15, 0.25, 0.35)
               for nb, pb in ((20, 4), (30, 3), (30, 5), (40, 5), (30, 10))]
    slopes = (0.0, 0.1, 0.2, 0.3, 0.4)
    with ProcessPoolExecutor(WORKERS) as pool:
        main_jobs = [pool.submit(regression_power, nb, pb, {**TRUTH, "residual_sd": sd}, SIMS, 1)
                     for sd, nb, pb in designs]
        slope_jobs = [pool.submit(regression_power, 30, 5, {**TRUTH, "quality_per_star": q}, SIMS, 2)
                      for q in slopes]
        recovery = pool.submit(regression_power, 100, 20, TRUTH, 100, 4)
        main = pd.DataFrame([dict(unexplained_price_sd=sd, brands=nb, per_brand=pb, fragrances=nb * pb,
                                  **dict(zip(("quality", "luxury_note", "niche_vs_designer"), j.result()[0])))
                             for (sd, nb, pb), j in zip(designs, main_jobs)]).round(2)
        strong = pd.DataFrame([dict(quality_per_star=q, power_150=j.result()[0][0])
                               for q, j in zip(slopes, slope_jobs)]).round(2)
        est = recovery.result()[1]
    pairs = pd.DataFrame([dict(rating_gap=g, pairs=n, power=pair_power(n, g, 20000, 3))
                          for g in (0.0, 0.10, 0.15, 0.20) for n in (15, 20, 30, 40)]).round(2)
    OUT.mkdir(parents=True, exist_ok=True)
    for name, t in (("main", main), ("quality_effect", strong), ("dupe_pairs", pairs)):
        t.to_csv(OUT / f"synthetic_sample_size_{name}.csv", index=False)
        print(f"\n{name}\n{t.to_string(index=False)}")
    print(f"\nRecovery with 2,000 fragrances: quality {est[0]:.3f} (planted {TRUTH['quality_per_star']}), "
          f"luxury note {est[1]:.3f} (planted {TRUTH['luxury_note']})")
