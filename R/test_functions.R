# Checks for R/functions.R. Run: Rscript R/test_functions.R
source(here::here("R", "functions.R"))
a <- read_assumptions()
n <- 2e5
check <- function(what, ok) { cat(if (ok) "ok    " else "FAIL  ", what, "\n", sep = ""); stopifnot(ok) }

set.seed(1); p <- simulate_pairs(n, a)
set.seed(1); check("same seed gives the same pairs", identical(p, simulate_pairs(n, a)))
check("no missing or non-positive prices", !anyNA(p) && all(p[c("retail", "discounter", "dupe")] > 0))

# With no discount, the price source cannot matter.
z <- a; z$discount_mean[] <- 0; z$discounter_carries[] <- 1; z$discount_sd <- 0; z$store_sd <- 0
set.seed(2); q <- simulate_pairs(n, z); v <- compare_prices(q, 0.1)
check("no discount: both prices agree on every pair", all.equal(q$retail, q$discounter) == TRUE &&
        v$flip_to_original + v$flip_to_dupe == 0)

# A discount on originals can only ever help originals.
z <- a; z$store_sd <- 0
set.seed(3); v <- compare_prices(simulate_pairs(n, z), 0.2, 0.3)
check("discounts never turn a winning original into a loser", v$flip_to_dupe == 0 && v$flip_to_original > 0)

# Average discounts match what was planted, for fragrances discounters carry.
for (t in names(a$discount_mean)) {
  s <- p[p$type == t & p$carried, ]
  check(paste("planted discount recovered:", t), abs(mean(1 - s$discounter / s$retail) - a$discount_mean[[t]]) < 0.012)
}
check("niche is carried by discounters less often", abs(mean(p$carried[p$type == "Niche"]) - a$discounter_carries$Niche) < 0.01)

# Known answer: one type, no price-based selection effects, all spreads normal.
z <- a; z$type_share <- c(Designer = 1); z$conc_share <- c(EDT = 1); z$luxury_note <- 0; z$quality_per_star <- 0
set.seed(4); q <- simulate_pairs(n, z)
sd2 <- z$brand_sd^2 + z$residual_sd^2           # price-weighted sampling shifts the mean by sd^2
theta <- log(1.2) / 0.1
mu <- log(z$base_price) + sd2 - z$dupe_log_price_per_ml + theta * z$dupe_rating_gap
exact <- pnorm(mu / sqrt(sd2 + z$dupe_price_sd^2 + (theta * z$dupe_gap_sd)^2))
check(sprintf("matches the exact formula (%.4f vs %.4f)", compare_prices(q, 0.2)$retail, exact),
      abs(compare_prices(q, 0.2)$retail - exact) < 0.005)

# Python's 36 synthetic pairs come from the same assumptions, so should look alike.
rd <- function(f) read.csv(here::here("data", "synthetic", f))
pr <- rd("prices.csv"); dp <- rd("dupe_pairs.csv"); pr <- pr[pr$price_type == "Retail", ]
get <- function(id) log(pr$price_per_ml[match(id, pr$fragrance_id)])
py <- get(dp$original_id) - get(dp$dupe_id); ours <- log(p$retail / p$dupe)
check(sprintf("agrees with the Python pairs (log price gap %.2f vs %.2f)", mean(ours), mean(py)),
      abs(mean(ours) - mean(py)) < 3 * sd(py) / sqrt(length(py)))

# Ratings and shrinkage ---------------------------------------------------------
set.seed(5)
sims <- 20000; k <- 150; rs <- a$rater_sd; qs <- a$quality_sd
truth <- matrix(rnorm(k * sims, 3.9, qs), k)
votes <- matrix(round(exp(rnorm(k * sims, log(300), 1.2))) + 5, k)
rating <- truth + matrix(rnorm(k * sims), k) * rs / sqrt(votes)
prior <- estimate_prior(rating, votes, rs)
check(sprintf("recovers the typical quality (%.3f vs 3.9)", mean(prior$mean)), abs(mean(prior$mean) - 3.9) < 0.002)
check(sprintf("recovers the spread of quality (%.4f vs %.4f)", mean(prior$variance), qs^2), abs(mean(prior$variance) - qs^2) < 0.001)
check("shrinkage hardly moves a rating with many votes", abs(shrink(4.8, 1e6, 3.9, qs^2, rs) - 4.8) < 0.001)
check("shrinkage moves a one-vote rating most of the way", shrink(5, 1, 3.9, qs^2, rs) < 4.05)
truth1 <- rnorm(4e5, 3.9, qs); r1 <- observed_rating(truth1, 10, rs)
rmse <- function(x) sqrt(mean((x - truth1)^2)); s2 <- rs^2 / 10
check("raw error matches the exact formula", abs(rmse(r1) - sqrt(s2)) < 0.002)
check("shrunk error matches the exact formula", abs(rmse(shrink(r1, 10, 3.9, qs^2, rs)) - sqrt(qs^2 * s2 / (qs^2 + s2))) < 0.002)

# Brand vs quality ----------------------------------------------------------------
set.seed(6); d <- simulate_market(a, halo = 0.2)
same_as_lm <- function(within) {
  m <- lm(if (within) log_price ~ rating + luxury + conc + factor(brand) else log_price ~ rating + luxury + conc + type, d)
  all.equal(unname(quality_effect(d, within)[1:2]), unname(coef(summary(m))["rating", 1:2]))
}
check("fast regression matches lm(), within brands", isTRUE(same_as_lm(TRUE)))
check("fast regression matches lm(), across brands", isTRUE(same_as_lm(FALSE)))

big <- function(...) { set.seed(7); simulate_market(a, brands = 4000, min_votes = 1e6, ...) }
across <- quality_effect(big(halo = 0.2), FALSE)[["estimate"]]
exact <- (a$quality_per_star * qs^2 + a$brand_sd * 0.2) / (qs^2 + 0.2^2)
check(sprintf("bias across brands matches the exact formula (%.3f vs %.3f)", across, exact), abs(across - exact) < 0.03)
check("no halo: comparing across brands is fine", abs(quality_effect(big(), FALSE)[["estimate"]] - a$quality_per_star) < 0.03)
b <- big(halo = 0.2)
demean <- function(x) x - ave(x, b$brand)
within <- unname(coef(lm(demean(b$log_price) ~ 0 + demean(b$rating) + demean(b$luxury + 0) +
                           demean((b$conc == "EDP") + 0) + demean((b$conc == "Parfum/Extrait") + 0)))[1])
check(sprintf("comparing within brands recovers the truth (%.3f vs %.1f)", within, a$quality_per_star), abs(within - a$quality_per_star) < 0.02)

# Two different truths, identical data: hype vs famous brands really being better.
set.seed(8); hype <- simulate_market(a, halo = 0.2)
set.seed(8); real <- simulate_market(a, real_brand_quality = 0.2, premium_per_fame = a$brand_sd - 0.2 * a$quality_per_star)
check("hype and real brand quality can give identical data", isTRUE(all.equal(hype[c("rating", "log_price", "votes")], real[c("rating", "log_price", "votes")])) &&
        max(abs(hype$quality - real$quality)) > 0.2)
