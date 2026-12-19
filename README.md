# fragrance-value

**What do you actually pay for in a fragrance: quality, notes, or brand?**

Python collects prices and matches fragrance names across sources. R handles the
EDA, Bayesian shrinkage of ratings, a price regression, and a Shiny app.

## Layout

```
R/                 numbered analysis scripts, run in order (01_eda.R, ...)
python/            price collection + name matching
app/               Shiny app
data/raw/          untouched inputs (never edited by hand, not in git)
data/interim/      Python outputs: collected prices, name matches
data/processed/    analysis-ready tables
outputs/figures/   saved plots
outputs/tables/    saved summary tables
reports/           write-ups
```

## Setup

R (4.5): open `fragrance-value.Rproj`, then

```r
renv::restore()
```

Python (3.11):

```powershell
python -m venv .venv
.\.venv\Scripts\pip install -r requirements.txt
```
