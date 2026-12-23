# fragrance-value

**When can you trust a "dupes are better value" claim?**

**[Try the live app](https://01a2a400-c409-51dd-6a5a-f7262fd11126.share.connect.posit.cloud/)**

A simulation study. Every fragrance, rating and price here is **synthetic**, with
known effects built in, so each method can be checked against the right answer.
Results show what follows from the assumptions, not facts about real fragrances.

| Question | Status |
|---|---|
| Do retail prices favor dupes over discounter prices? | [Done](reports/01_retail_vs_discounter.md) |
| Can you trust ratings with few votes? | [Done](reports/02_few_votes.md) |
| Can a regression separate brand from quality? | [Done](reports/03_brand_vs_quality.md) |
| How much data do you need? | `python/check_sample_size.py` |

## Try the app

Move the sliders to change the assumptions (discount size, number of votes, brand
hype) and see whether the conclusions hold. Use the [live app](https://01a2a400-c409-51dd-6a5a-f7262fd11126.share.connect.posit.cloud/),
or run it on your own computer with R 4.5 from the project folder:

```r
shiny::runApp("app")
```

Its default settings are tested against the reports by `R/test_app.R`. To put the app
online, follow the steps at the top of `deploy/prepare.R`.

## Layout

```
R/                 numbered analysis scripts, run in order (01_retail_vs_discounter.R, ...)
python/            synthetic data and sample size check
app/               Shiny app (app.R is the page, model.R does the calculations)
deploy/            makes the copy of the app that goes online
data/raw/          untouched inputs (never edited by hand, not in git)
data/interim/      Python outputs: collected prices, name matches
data/processed/    analysis-ready tables
data/synthetic/    the invented data and the assumptions behind it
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

## Run it

From the project root, with the Python environment set up:

```powershell
.\.venv\Scripts\python.exe python\make_synthetic.py
Rscript R\test_functions.R
Rscript R\01_retail_vs_discounter.R
Rscript R\02_few_votes.R
Rscript R\03_brand_vs_quality.R
Rscript R\test_app.R
```

If `Rscript` isn't found, open the `.R` files in RStudio and click **Source**.
