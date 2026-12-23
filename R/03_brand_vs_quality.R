# Can a regression separate brand from quality when fame inflates ratings?
#
# SYNTHETIC DATA: results describe what follows from the assumptions in
# data/synthetic/planted_effects.json, not real fragrances.
#
# Run from the project root:  Rscript R/03_brand_vs_quality.R
suppressPackageStartupMessages({library(dplyr); library(tidyr); library(ggplot2)})
source(here::here("R", "functions.R"))
source(here::here("R", "plot_style.R"))

STUDIES <- 1000                      # simulated studies per setting
HALOS <- c(0, 0.1, 0.2, 0.3, 0.4)    # stars added by 1 SD of brand fame
METHODS <- c("Across brands", "Within brands")
a <- read_assumptions()
save_table <- function(x, name) {
  write.csv(x, here::here("outputs", "tables", paste0("brand_vs_quality_", name, ".csv")), row.names = FALSE)
  cat("\n", name, "\n", sep = ""); print(as.data.frame(x), digits = 3, row.names = FALSE)
}
as_percent <- function(log_effect) exp(log_effect) - 1

# Run many studies of 150 fragrances and analyze each one both ways.
run <- function(halo, truth = a, ...) {
  set.seed(2028)                     # same random draws for every setting
  one_study <- function() {
    d <- simulate_market(truth, halo = halo, ...)
    c(quality_effect(d, FALSE), quality_effect(d, TRUE))
  }
  r <- vapply(seq_len(STUDIES), function(i) one_study(), numeric(6))   # replicate() would hijack `...`
  stopifnot(!anyNA(r))
  one <- function(rows, method) data.frame(
    halo, method, truth = as_percent(truth$quality_per_star), typical = as_percent(median(r[rows[1], ])),
    low = as_percent(quantile(r[rows[1], ], 0.025, names = FALSE)), high = as_percent(quantile(r[rows[1], ], 0.975, names = FALSE)),
    says_quality_matters = mean(r[rows[3], ]))
  bind_rows(one(1:3, METHODS[1]), one(4:6, METHODS[2]))
}

# 1. How much more do people pay for one extra star? ------------------------------
by_halo <- lapply(HALOS, run) |> bind_rows()
save_table(by_halo, "price_per_star")

# 2. What if quality had NO effect on price? A good method should say so 95% of the time.
none <- modifyList(a, list(quality_per_star = 0))
false_alarms <- lapply(HALOS, run, truth = none) |> bind_rows() |> select(halo, method, false_alarms = says_quality_matters)
save_table(false_alarms, "false_alarms")

# 3. Do dupes look worse than they are? Halo is added to the original's rating only.
set.seed(2029)
n <- 200000
pairs <- simulate_pairs(n, a)
votes <- 1000                        # plenty of votes, so noise is not the problem
dupe_rating <- observed_rating(pairs$quality - pairs$quality_gap, votes, a$rater_sd)
original_rating <- observed_rating(pairs$quality, votes, a$rater_sd)
as_good <- pairs$quality_gap <= 0
dupes <- lapply(HALOS, function(h) {
  looks_as_good <- dupe_rating >= original_rating + h
  data.frame(halo = h, truly_as_good = mean(as_good), rated_as_good = mean(looks_as_good),
             good_dupes_missed = mean(!looks_as_good[as_good]),
             dupe_wins_on_value_true = mean(dupe_wins(pairs$discounter, pairs$dupe, pairs$quality_gap, 0.10)),
             dupe_wins_on_value_rated = mean(dupe_wins(pairs$discounter, pairs$dupe, original_rating + h - dupe_rating, 0.10)))
}) |> bind_rows()
save_table(dupes, "dupes")

# 4. Do the answers survive different assumptions? ----------------------------------
change <- function(...) modifyList(a, list(...))
sensitivity <- bind_rows(
  "Baseline (halo 0.2 stars)" = filter(by_halo, halo == 0.2),
  "10 fragrances per brand" = run(0.2, per_brand = 10),
  "Prices are noisier" = run(0.2, change(residual_sd = 0.35)),
  "Brand names matter less for price" = run(0.2, premium_per_fame = 0.15),
  "Famous brands really are 0.2 stars better, no halo" = run(0, real_brand_quality = 0.2),
  "People also rate pricier bottles 0.1 stars higher" = run(0.2, price_halo = 0.1), .id = "scenario")
save_table(sensitivity, "sensitivity")

# Figures -----------------------------------------------------------------------------
COLORS <- c("Across brands" = "#f47230", "Within brands" = "#257de0")
percent <- scales::label_percent(accuracy = 1)
fig1 <- by_halo |> mutate(method = factor(method, METHODS)) |> ggplot(aes(halo, typical, color = method)) +
  geom_hline(yintercept = as_percent(a$quality_per_star), color = MUTED, linewidth = 0.4, linetype = "dashed") +
  geom_linerange(aes(ymin = low, ymax = high), linewidth = 0.8, alpha = 0.45, position = position_dodge(0.022), show.legend = FALSE) +
  geom_line(linewidth = 0.9, position = position_dodge(0.022)) + geom_point(size = 2.8, position = position_dodge(0.022)) +
  annotate("text", x = 0.42, y = as_percent(a$quality_per_star) + 0.04, label = paste("Truth:", percent(as_percent(a$quality_per_star))),
           hjust = 0, size = 3.3, color = MUTED) +
  scale_color_manual(values = COLORS) + scale_y_continuous(labels = percent) + scale_x_continuous(limits = c(-0.02, 0.47), breaks = HALOS) +
  labs(title = "Comparing across brands mistakes fame for quality",
       subtitle = "Estimated extra price for one more star. Dots: typical study. Bars: where 95% of studies land.",
       x = "How much fame inflates ratings (stars per 1 SD of fame)", y = NULL, caption = NOTE) + theme_study
save_figure(fig1, "brand_vs_quality_1_price_per_star", 4.6)

fig2 <- ggplot(dupes, aes(halo, rated_as_good)) +
  geom_hline(yintercept = dupes$truly_as_good[1], color = MUTED, linewidth = 0.4, linetype = "dashed") +
  geom_line(color = "#257de0", linewidth = 0.9) + geom_point(color = "#257de0", size = 2.8) +
  geom_text(aes(label = percent(rated_as_good)), vjust = 2, size = 3.5, color = INK) +
  annotate("text", x = 0.4, y = dupes$truly_as_good[1] + 0.015, label = paste0("Truly as good: ", percent(dupes$truly_as_good[1])),
           hjust = 1, size = 3.3, color = MUTED) +
  scale_y_continuous(limits = c(0, 0.35), labels = percent) + scale_x_continuous(breaks = HALOS) +
  labs(title = "Brand hype hides good dupes, even with plenty of votes",
       subtitle = "Share of dupes rated at least as high as their original. Every fragrance has 1,000 votes.",
       x = "Stars added to the original's rating by its name", y = NULL, caption = NOTE) + theme_study
save_figure(fig2, "brand_vs_quality_2_dupes", 4.2)
