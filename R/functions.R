# Shared functions for the simulation study. All data here is SYNTHETIC.

# The planted effects live in one file, written by python/make_synthetic.py,
# so R and Python always use the same assumptions.
read_assumptions <- function(path = here::here("data", "synthetic", "planted_effects.json")) {
  a <- jsonlite::fromJSON(path)
  # Assumptions that python/make_synthetic.py keeps inside its functions.
  a$type_share     <- c(Designer = 0.4, Niche = 0.4, Affordable = 0.2)
  a$conc_share     <- c("EDT" = 0.35, "EDP" = 0.50, "Parfum/Extrait" = 0.15)
  a$base_price     <- 1.30   # designer EDT, dollars per ml at 100 ml
  a$dupe_price_sd  <- 0.25   # spread of log dupe prices
  a$dupe_gap_sd    <- 0.25   # pair-to-pair spread of the quality gap, in stars
  a$discount_sd    <- 0.08   # brand-to-brand spread of discounts
  a$store_sd       <- 0.06   # price differences between discounters
  a$authorized     <- 0.95   # share of retail paid when no discounter carries it
  a
}

# Simulate n original/dupe pairs. Every pair gets a retail AND a discounter
# price for the same original, so the two are compared on identical fragrances.
# All prices are dollars per ml for a 100 ml bottle.
simulate_pairs <- function(n, a) {
  # Expensive originals are more likely to be copied: draw extra candidates,
  # then pick n with probability proportional to retail price. (With replacement:
  # it is fast, and each pick still gets its own dupe and discounter prices.)
  m <- 4 * n
  type <- sample(names(a$type_share), m, replace = TRUE, prob = a$type_share)
  conc <- sample(names(a$conc_share), m, replace = TRUE, prob = a$conc_share)
  type_effect <- c(Designer = 0, Niche = a$niche_vs_designer, Affordable = a$affordable_vs_designer)
  quality <- rnorm(m, 3.9, a$quality_sd)
  log_retail <- log(a$base_price) + type_effect[type] + unlist(a$concentration)[conc] +
    a$quality_per_star * (quality - 3.9) + a$luxury_note * (runif(m) < 0.25) +
    rnorm(m, 0, a$brand_sd) + rnorm(m, 0, a$residual_sd)
  keep <- sample.int(m, n, replace = TRUE, prob = exp(log_retail))
  type <- type[keep]
  retail <- exp(unname(log_retail[keep]))

  discount <- pmin(pmax(unlist(a$discount_mean)[type] + rnorm(n, 0, a$discount_sd), 0), 0.9)
  carried <- runif(n) < unlist(a$discounter_carries)[type]
  store <- matrix(rnorm(3 * n, 0, a$store_sd), ncol = 3)
  median_store <- rowSums(store) - pmax(store[, 1], store[, 2], store[, 3]) -
    pmin(store[, 1], store[, 2], store[, 3])
  street <- ifelse(carried, retail * (1 - discount) * exp(median_store), retail * a$authorized)

  data.frame(
    type = type, carried = carried, retail = retail, discounter = unname(street),
    quality = quality[keep],
    dupe = exp(rnorm(n, a$dupe_log_price_per_ml, a$dupe_price_sd)),
    # Stars by which the original is truly better than its dupe.
    quality_gap = -a$dupe_rating_gap + rnorm(n, 0, a$dupe_gap_sd)
  )
}

# The value rule. `premium` is how much more a buyer would pay for something
# 0.1 stars better (0.10 = 10% more), and it compounds with each 0.1 stars.
# The dupe wins when the original costs more than its extra quality is worth.
dupe_wins <- function(original_price, dupe_price, quality_gap, premium) {
  # Same as original / dupe > (1 + premium)^(gap / 0.1), but logs are faster.
  log(original_price / dupe_price) > log1p(premium) * quality_gap / 0.1
}

# Compare the verdict under each price. `extra_gap` shifts every pair's gap.
compare_prices <- function(pairs, premium, extra_gap = 0) {
  gap <- pairs$quality_gap + extra_gap
  r <- dupe_wins(pairs$retail, pairs$dupe, gap, premium)
  d <- dupe_wins(pairs$discounter, pairs$dupe, gap, premium)
  data.frame(retail = mean(r), discounter = mean(d),
             flip_to_original = mean(r & !d), flip_to_dupe = mean(!r & d))
}

# Ratings ---------------------------------------------------------------------

# Average rating from `votes` votes: the truth plus noise that shrinks with votes.
observed_rating <- function(quality, votes, rater_sd) {
  quality + rnorm(length(quality), 0, rater_sd) / sqrt(votes)
}

# Estimate what a typical fragrance is like (mean and spread of TRUE quality)
# from noisy ratings, allowing for vote noise (DerSimonian-Laird method).
# `rating` and `votes` are matrices with one simulated study per column.
estimate_prior <- function(rating, votes, rater_sd) {
  noise <- rater_sd^2 / votes
  w <- 1 / noise
  center <- colSums(w * rating) / colSums(w)
  q <- colSums(w * sweep(rating, 2, center)^2)
  spread2 <- pmax(0, (q - (nrow(rating) - 1)) / (colSums(w) - colSums(w^2) / colSums(w)))
  w <- 1 / sweep(noise, 2, spread2, `+`)
  list(mean = colSums(w * rating) / colSums(w), variance = spread2)
}

# Bayesian shrinkage: pull a rating toward the typical fragrance. Few votes are
# pulled a lot, many votes hardly at all.
shrink <- function(rating, votes, prior_mean, prior_variance, rater_sd) {
  weight <- prior_variance / (prior_variance + rater_sd^2 / votes)
  weight * rating + (1 - weight) * prior_mean
}

# Brand vs quality --------------------------------------------------------------

# One simulated study of `brands` x `per_brand` fragrances. Famous brands charge
# more, and `halo` is how many stars a brand's fame (1 SD) adds to its ratings.
#   real_brand_quality: stars by which famous brands (1 SD) are TRULY better
#   price_halo:         stars added to a rating when a bottle is 1 SD pricier
#                       than its own brand and contents explain
simulate_market <- function(a, halo = 0, brands = 30, per_brand = 5, real_brand_quality = 0,
                            price_halo = 0, premium_per_fame = a$brand_sd, min_votes = 50) {
  n <- brands * per_brand
  brand <- rep(seq_len(brands), each = per_brand)
  designers <- round(brands * 0.4)
  type <- rep(names(a$type_share), c(designers, designers, brands - 2 * designers))[brand]
  fame <- rnorm(brands)[brand]
  own_quality <- rnorm(n, 0, a$quality_sd)
  quality <- 3.9 + own_quality + real_brand_quality * fame
  luxury <- runif(n) < 0.25
  conc <- sample(names(a$conc_share), n, replace = TRUE, prob = a$conc_share)
  extra <- rnorm(n)
  type_effect <- c(Designer = 0, Niche = a$niche_vs_designer, Affordable = a$affordable_vs_designer)
  log_price <- log(a$base_price) + unname(type_effect[type]) + premium_per_fame * fame +
    a$quality_per_star * (quality - 3.9) + a$luxury_note * luxury +
    unname(unlist(a$concentration)[conc]) + a$residual_sd * extra
  typical_votes <- rep_len(c(6000, 800, 100, 6000, 800), per_brand)[(seq_len(n) - 1) %% per_brand + 1]
  votes <- pmax(min_votes, round(typical_votes * exp(rnorm(n, 0, 0.4))))
  rating <- observed_rating(quality + halo * fame + price_halo * extra, votes, a$rater_sd)
  # list2DF() is data.frame() without the slow checks: this runs thousands of times.
  list2DF(list(brand = brand, type = type, fame = fame, quality = quality, luxury = luxury,
               conc = conc, votes = votes, rating = rating, log_price = log_price))
}

# Regress log price on rating, scent, concentration and either brand or only
# brand type. Returns the price effect of one extra star, its standard error
# and whether it is significant. (Same answer as lm(), but much faster.)
quality_effect <- function(d, compare_within_brand) {
  group <- if (compare_within_brand) d$brand else match(d$type, unique(d$type))
  dummies <- outer(group, seq_len(max(group)), `==`)
  x <- cbind(d$rating, d$luxury, d$conc == "EDP", d$conc == "Parfum/Extrait", dummies) + 0
  fit <- .lm.fit(x, d$log_price)
  if (fit$rank < ncol(x)) return(c(estimate = NA, se = NA, significant = NA))
  df <- nrow(x) - fit$rank
  xtx_inv <- chol2inv(fit$qr[seq_len(fit$rank), seq_len(fit$rank), drop = FALSE])
  se <- sqrt(xtx_inv[1, 1] * sum(fit$residuals^2) / df)
  estimate <- fit$coefficients[1]
  c(estimate = estimate, se = se, significant = abs(estimate / se) > qt(0.975, df))
}
