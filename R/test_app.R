# Checks that the app agrees with the reports. Run: Rscript R/test_app.R
# Or run half at a time, in two terminals: add  price  or  ratings  to the end.
suppressPackageStartupMessages(library(shiny))
app <- new.env(); app$app <- source(here::here("app", "app.R"), local = app)$value
check <- function(what, ok) { cat(if (isTRUE(ok)) "ok    " else "FAIL  ", what, "\n", sep = ""); stopifnot(isTRUE(ok)) }
table_of <- function(name) read.csv(here::here("outputs", "tables", paste0(name, ".csv")))
num <- function(x) as.numeric(sub("%", "", x)) / 100
near <- function(what, got, want, tolerance = 0.015) check(sprintf("%s (app %.0f%%, report %.0f%%)", what, 100 * got, 100 * want), abs(got - want) <= tolerance)

part <- c(commandArgs(trailingOnly = TRUE), "all")[1]
start <- function(session) session$setInputs(type = "Designer", discount = 35, dupe_price = 0.45, gap_price = 0.15, premium = 10,
  votes = "50", gap_votes = 0.15, hype = 0.2, votes_hype = "1000", gap_hype = 0.15, halo = 0.2, per_brand = "5")

if (part %in% c("all", "price")) testServer(app$server, {
  start(session)
  w <- table_of("retail_vs_discounter_winners"); w <- w[w$premium == 0.1, ]
  for (t in c("Designer", "Niche", "Affordable")) {
    session$setInputs(type = t, discount = 100 * app$a$discount_mean[[t]], dupe_price = exp(app$a$dupe_log_price_per_ml), gap_price = 0.15, premium = 10)
    session$elapse(300)
    near(paste(t, "retail"), num(output$win_retail), w$retail[w$type == t]); near(paste(t, "discounter"), num(output$win_discounter), w$discounter[w$type == t])
  }
  session$setInputs(discount = 0); check("no discount: winner almost never changes", num(output$flips) <= 0.03)
  session$setInputs(discount = 80, dupe_price = 1.5, gap_price = 1, premium = 30); session$elapse(300); check("extreme prices work", !is.na(num(output$win_discounter)))
  session$setInputs(premium = 0, gap_price = 0); session$elapse(300); check("zero settings work", !is.na(num(output$win_retail)))
  p <- table_of("brand_vs_quality_price_per_star")
  for (x in c(0, 0.2)) {
    session$setInputs(halo = x, per_brand = "5"); session$elapse(300); r <- p[abs(p$halo - x) < 1e-9, ]
    near(paste("across brands, halo", x), num(output$star_across), r$typical[1], 0.05); near(paste("within brands, halo", x), num(output$star_within), r$typical[2], 0.03)
  }
})

if (part %in% c("all", "ratings")) testServer(app$server, {
  start(session)
  k <- table_of("few_votes_dupe_claims")
  for (v in c(5, 50, 1000)) {
    session$setInputs(votes = as.character(v), gap_votes = 0.15); r <- k[k$dupe_votes == v, ]
    near(paste("claims true, raw,", v, "votes"), num(output$true_raw), r$claims_true[r$method == "Raw rating"], 0.02)
    near(paste("claims true, adjusted,", v, "votes"), num(output$true_adjusted), r$claims_true[r$method == "Adjusted toward its original"], 0.05)
  }
  h <- table_of("brand_vs_quality_dupes")
  for (x in c(0, 0.2, 0.4)) {
    session$setInputs(hype = x, votes_hype = "1000", gap_hype = 0.15)
    near(paste("rated as good, hype", x), num(output$rated_good), h$rated_as_good[abs(h$halo - x) < 1e-9])
    near(paste("good dupes missed, hype", x), num(output$missed), h$good_dupes_missed[abs(h$halo - x) < 1e-9], 0.02)
  }
  # Extreme settings must not break anything.
  for (g in c(0, 0.5)) {
    session$setInputs(votes = "5", gap_votes = g, hype = 0.4, gap_hype = g)
    check(paste("extreme ratings settings work, gap", g), !any(grepl("NA|NaN", c(output$true_raw, output$true_adjusted, output$votes_text, output$missed))))
  }
})
