# Can you trust ratings with few votes, and does Bayesian shrinkage help?
#
# SYNTHETIC DATA: results describe what follows from the assumptions in
# data/synthetic/planted_effects.json, not real fragrances.
#
# Run from the project root:  Rscript R/02_few_votes.R
suppressPackageStartupMessages({library(dplyr); library(tidyr); library(ggplot2)})
source(here::here("R", "functions.R"))
source(here::here("R", "plot_style.R"))

STUDIES <- 20000                     # simulated studies per setting
STUDY_SIZE <- 150                    # fragrances per study
VOTES <- c(5, 10, 20, 50, 100, 200, 500, 1000)
a <- read_assumptions()
set.seed(2027)
save_table <- function(x, name) {
  write.csv(x, here::here("outputs", "tables", paste0("few_votes_", name, ".csv")), row.names = FALSE)
  cat("\n", name, "\n", sep = ""); print(as.data.frame(x), digits = 3, row.names = FALSE)
}
# Vote counts vary hugely between fragrances: typically 100, but from a handful to thousands.
draw_votes <- function(n) pmax(1, round(exp(rnorm(n, log(100), 1.5))))
new_studies <- function(size, studies, mean = 3.9, sd = a$quality_sd, rater_sd = a$rater_sd) {
  quality <- matrix(rnorm(size * studies, mean, sd), size)
  votes <- matrix(draw_votes(size * studies), size)
  list(quality = quality, votes = votes, rating = matrix(observed_rating(quality, votes, rater_sd), size))
}

# 1. How far off is a rating, by number of votes? --------------------------------
# Each study learns the typical fragrance from its own 150 noisy ratings, then
# rates one new fragrance. `assumed_sd` is the vote spread the analyst believes.
errors <- function(sd = a$quality_sd, rater_sd = a$rater_sd, assumed_sd = rater_sd, shift = 0, votes = VOTES) {
  s <- new_studies(STUDY_SIZE, STUDIES, sd = sd, rater_sd = rater_sd)
  prior <- estimate_prior(s$rating, s$votes, assumed_sd)
  lapply(votes, function(n) {
    truth <- rnorm(STUDIES, 3.9 + shift, sd)
    raw <- observed_rating(truth, n, rater_sd)
    adj <- shrink(raw, n, prior$mean, prior$variance, assumed_sd)
    data.frame(votes = n, raw_error = sqrt(mean((raw - truth)^2)), adjusted_error = sqrt(mean((adj - truth)^2)),
               raw_off_by_quarter = mean(abs(raw - truth) > 0.25), adjusted_off_by_quarter = mean(abs(adj - truth) > 0.25))
  }) |> bind_rows() |> mutate(error_cut = 1 - adjusted_error / raw_error)
}
by_votes <- errors()
save_table(by_votes, "error_by_votes")

# 2. Picking a "top 10" out of 150 ------------------------------------------------
s <- new_studies(STUDY_SIZE, 5000)
prior <- estimate_prior(s$rating, s$votes, a$rater_sd)
each <- function(x) rep(x, each = STUDY_SIZE)
adjusted <- s$rating
adjusted[] <- shrink(c(s$rating), c(s$votes), each(prior$mean), each(prior$variance), a$rater_sd)
top10 <- function(score) apply(score, 2, \(x) order(x, decreasing = TRUE)[1:10])
true_top <- top10(s$quality)
judge <- function(score, method) {
  pick <- top10(score); study <- col(pick)
  data.frame(method, truly_top_10 = 10 * mean(vapply(seq_len(ncol(pick)), \(i) mean(pick[, i] %in% true_top[, i]), 0)),
             average_true_quality = mean(s$quality[cbind(c(pick), c(study))]),
             average_score_shown = mean(score[cbind(c(pick), c(study))]),
             picks_under_50_votes = 10 * mean(s$votes[cbind(c(pick), c(study))] < 50))
}
at_least_50 <- function(score) replace(score, s$votes < 50, -Inf)
top_lists <- bind_rows(judge(s$rating, "Raw ratings"), judge(at_least_50(s$rating), "Raw, at least 50 votes"),
                       judge(adjusted, "Adjusted ratings"), judge(s$quality, "Perfect knowledge"))
save_table(top_lists, "top_10")

# 3. "This dupe is rated as good as the original": how often is that true? ----------
n <- 200000
pairs <- simulate_pairs(n, a)
pairs$dupe_quality <- pairs$quality - pairs$quality_gap
original_votes <- pmax(50, round(exp(rnorm(n, log(2500), 0.8))))
original_rating <- observed_rating(pairs$quality, original_votes, a$rater_sd)
dupe_sd <- sqrt(a$quality_sd^2 + a$dupe_gap_sd^2)
dupe_studies <- new_studies(36, n / 20, mean = mean(pairs$dupe_quality), sd = dupe_sd)   # 36 dupes per study
dupe_prior <- lapply(estimate_prior(dupe_studies$rating, dupe_studies$votes, a$rater_sd), rep, times = 20)
# A better starting point is the dupe's own original: learn the typical rating GAP
# from the same 36 pairs. A gap is as noisy as a rating with `both()` votes.
both <- function(x, y) 1 / (1 / x + 1 / y)
gap_studies <- local({
  shape <- function(x) matrix(x, 36)
  i <- sample.int(n, 36 * n / 20, replace = TRUE)
  v <- draw_votes(length(i))
  list(rating = shape(observed_rating(pairs$dupe_quality[i], v, a$rater_sd) - original_rating[i]),
       votes = shape(both(v, original_votes[i])))
})
gap_prior <- lapply(estimate_prior(gap_studies$rating, gap_studies$votes, a$rater_sd), rep, times = 20)
as_good <- pairs$quality_gap <= 0
claims <- lapply(VOTES, function(v) {
  raw <- observed_rating(pairs$dupe_quality, v, a$rater_sd)
  typical <- shrink(raw, v, dupe_prior$mean, dupe_prior$variance, a$rater_sd)
  gap <- shrink(raw - original_rating, both(v, original_votes), gap_prior$mean, gap_prior$variance, a$rater_sd)
  one <- function(claim, method) data.frame(
    dupe_votes = v, method, claimed = mean(claim), claims_true = mean(as_good[claim]), found = mean(claim[as_good]))
  bind_rows(one(raw >= original_rating, "Raw rating"),
            one(typical >= original_rating, "Adjusted toward typical dupe"),
            one(gap >= 0, "Adjusted toward its original"))
}) |> bind_rows()
cat("\ntruly as good:", mean(as_good), "\n")
save_table(claims, "dupe_claims")

# 4. Do the answers survive different assumptions? -----------------------------------
# Real votes are whole stars from 1 to 5. The truth is then the average of endless votes.
star_votes <- function(votes = c(5, 10, 50)) {
  latent <- function(q, m) matrix(pmin(5, pmax(1, round(rnorm(length(q) * m, rep(q, m), a$rater_sd)))), length(q))
  chance <- function(q) sapply(1:5, \(k) pnorm(if (k == 5) Inf else k + 0.5, q, a$rater_sd) - pnorm(if (k == 1) -Inf else k - 0.5, q, a$rater_sd))
  p <- rnorm(20000, 3.9, a$quality_sd); probs <- chance(p); truth <- c(probs %*% 1:5)
  within <- sqrt(mean(probs %*% (1:5)^2 - truth^2))
  lapply(votes, function(n) {
    raw <- rowMeans(latent(p, n)); groups <- matrix(raw, 100)       # 200 studies of 100
    prior <- lapply(estimate_prior(groups, matrix(n, 100, ncol(groups)), within), rep, each = 100)
    adj <- shrink(raw, n, prior$mean, prior$variance, within)
    data.frame(votes = n, raw_error = sqrt(mean((raw - truth)^2)), adjusted_error = sqrt(mean((adj - truth)^2)))
  }) |> bind_rows() |> mutate(error_cut = 1 - adjusted_error / raw_error)
}
few <- c(5, 10, 50)
sensitivity <- bind_rows(
  "Baseline" = errors(votes = few),
  "Fragrances differ less in quality (SD 0.2)" = errors(sd = 0.2, votes = few),
  "Fragrances differ more in quality (SD 0.4)" = errors(sd = 0.4, votes = few),
  "Vote spread guessed too low (0.8, really 1.1)" = errors(assumed_sd = 0.8, votes = few),
  "Vote spread guessed too high (1.5, really 1.1)" = errors(assumed_sd = 1.5, votes = few),
  "Few-vote fragrances are really 0.3 stars worse" = errors(shift = -0.3, votes = few),
  "Votes are whole stars, 1 to 5" = star_votes(few), .id = "scenario") |>
  select(scenario, votes, raw_error, adjusted_error, error_cut)
save_table(sensitivity, "sensitivity")

# Figures ---------------------------------------------------------------------------
COLORS <- c("Raw rating" = "#257de0", "Adjusted rating" = "#f47230")
percent <- scales::label_percent(accuracy = 1)
lines_by_votes <- function(d, x) ggplot(d, aes({{ x }}, value, color = rating)) +
  geom_vline(xintercept = 50, color = MUTED, linewidth = 0.4, linetype = "dashed") +
  geom_line(linewidth = 0.9) + geom_point(size = 2.6) +
  scale_x_log10(breaks = VOTES, labels = scales::label_comma()) + scale_color_manual(values = COLORS) + theme_study

fig1 <- by_votes |> select(votes, "Raw rating" = raw_error, "Adjusted rating" = adjusted_error) |>
  pivot_longer(-votes, names_to = "rating") |> mutate(rating = factor(rating, names(COLORS))) |> lines_by_votes(votes) +
  annotate("text", x = 54, y = 0.45, label = "50-vote minimum", hjust = 0, size = 3.3, color = MUTED) +
  scale_y_continuous(limits = c(0, NA)) +
  labs(title = "Adjusting ratings helps most below 50 votes", subtitle = "Typical error in a fragrance's rating (stars, root mean square). Lower is better.",
       x = "Number of votes (log scale)", y = NULL, caption = NOTE)
save_figure(fig1, "few_votes_1_error", 4.4)

COLORS <- c("Raw rating" = "#257de0", "Adjusted toward typical dupe" = "#f47230", "Adjusted toward its original" = "#00b894")
fig2 <- claims |> mutate(rating = factor(method, names(COLORS)), value = claims_true) |> lines_by_votes(dupe_votes) +
  annotate("text", x = 54, y = 0.1, label = "50-vote minimum", hjust = 0, size = 3.3, color = MUTED) +
  scale_y_continuous(limits = c(0, 1), labels = percent) +
  labs(title = "\u201cRated as good as the original\u201d is often wrong when the dupe has few votes",
       subtitle = "Share of those claims that are true, by how many votes the dupe has.",
       x = "Votes for the dupe (log scale)", y = NULL, caption = NOTE)
save_figure(fig2, "few_votes_2_dupe_claims", 4.4)
