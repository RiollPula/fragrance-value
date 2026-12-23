# What the app calculates. Uses the same functions as the three studies, so the
# default settings give the same answers as the reports. All data is SYNTHETIC.
APP_PAIRS <- 30000
CURVE_PAIRS <- 8000                  # fewer pairs per point keeps the sliders quick
VOTE_STEPS <- c(5, 10, 20, 50, 100, 200, 500, 1000)
HYPE_STEPS <- c(0, 0.1, 0.2, 0.3, 0.4)
DISCOUNT_STEPS <- seq(0, 0.8, 0.1)

# Simulated pairs for one kind of original. The seed is fixed, so moving a slider
# shows the effect of the setting and not of new random numbers.
app_pairs <- function(a, type = "Designer", discount = a$discount_mean[[type]],
                      dupe_price = exp(a$dupe_log_price_per_ml), quality_gap = -a$dupe_rating_gap,
                      n = APP_PAIRS) {
  a$type_share <- setNames(1, type)
  a$discount_mean[[type]] <- discount
  a$discount_sd <- min(a$discount_sd, discount / 1.5)   # so an average of 0% really means no discounts
  a$dupe_log_price_per_ml <- log(dupe_price)
  a$dupe_rating_gap <- -quality_gap
  set.seed(1)
  simulate_pairs(n, a)
}

# Tab 1: share of pairs the dupe wins, at retail and across discounts. Simulating
# is the slow part, so it is kept apart from the quick comparison.
curve_pairs <- function(a, ...) lapply(DISCOUNT_STEPS, function(d) app_pairs(a, discount = d, n = CURVE_PAIRS, ...))
price_curve <- function(pair_sets, premium) {
  shares <- do.call(rbind, lapply(pair_sets, compare_prices, premium = premium))
  data.frame(discount = DISCOUNT_STEPS, retail = shares$retail, discounter = shares$discounter)
}

# Tabs 2 and 3: when a dupe is rated as good as its original, is that true?
# `hype` is added to the original's rating. The adjusted method pulls each rating
# gap toward the typical gap.
claims <- function(a, pairs, dupe_votes, hype = 0) {
  set.seed(2)
  n <- nrow(pairs)
  original_votes <- pmax(50, round(exp(rnorm(n, log(2500), 0.8))))
  gap <- observed_rating(pairs$quality - pairs$quality_gap, dupe_votes, a$rater_sd) -
    observed_rating(pairs$quality, original_votes, a$rater_sd) - hype
  votes <- 1 / (1 / dupe_votes + 1 / original_votes)
  adjusted <- shrink(gap, votes, mean(-pairs$quality_gap) - hype, a$dupe_gap_sd^2, a$rater_sd)
  as_good <- pairs$quality_gap <= 0
  one <- function(claim, method) data.frame(votes = dupe_votes, hype, method, truly_as_good = mean(as_good),
    rated_as_good = mean(claim), claims_true = if (any(claim)) mean(as_good[claim]) else NA, good_dupes_found = mean(claim[as_good]))
  rbind(one(gap >= 0, "Raw rating"), one(adjusted >= 0, "Adjusted toward its original"))
}

# Tab 4: many simulated studies, each analyzed across and within brands.
study_estimates <- function(a, halo, per_brand, studies = 200) {
  set.seed(3)
  r <- vapply(seq_len(studies), function(i) {
    d <- simulate_market(a, halo = halo, per_brand = per_brand)
    c(quality_effect(d, FALSE)[["estimate"]], quality_effect(d, TRUE)[["estimate"]])
  }, numeric(2))
  data.frame(method = rep(c("Across brands", "Within brands"), each = studies), price_per_star = exp(c(r[1, ], r[2, ])) - 1)
}
