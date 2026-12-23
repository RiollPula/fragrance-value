# Does using retail prices instead of discounter prices favor dupes?
#
# SYNTHETIC DATA: results describe what follows from the assumptions in
# data/synthetic/planted_effects.json, not real fragrances.
#
# Run from the project root:  Rscript R/01_retail_vs_discounter.R
suppressPackageStartupMessages({library(dplyr); library(tidyr); library(ggplot2)})
source(here::here("R", "functions.R"))
source(here::here("R", "plot_style.R"))

N <- 100000                          # shares move by less than 1 point at 200,000
PREMIUMS <- c(0.05, 0.10, 0.20)      # extra a buyer pays per 0.1 stars
BASE_PREMIUM <- 0.10
a <- read_assumptions()
set.seed(2026)
pairs <- simulate_pairs(N, a)
base_gap <- -a$dupe_rating_gap
save_table <- function(x, name) {
  write.csv(x, here::here("outputs", "tables", paste0("retail_vs_discounter_", name, ".csv")), row.names = FALSE)
  cat("\n", name, "\n", sep = ""); print(as.data.frame(x), digits = 3, row.names = FALSE)
}

# 1. How big is the price gap under each price? -------------------------------
ratios <- bind_rows(pairs, mutate(pairs, type = "All")) |>
  group_by(type) |>
  summarise(share_of_pairs = n() / N, retail = median(retail / dupe),
            discounter = median(discounter / dupe), .groups = "drop")
save_table(ratios, "price_ratio")

# 2. Who wins, and how often does the price source change the winner? ----------
by_type <- bind_rows(pairs, mutate(pairs, type = "All"))
winners <- expand_grid(premium = PREMIUMS, type = c("All", "Designer", "Niche", "Affordable")) |>
  rowwise() |>
  mutate(compare_prices(by_type[by_type$type == type, ], premium)) |>
  ungroup()
save_table(winners, "winners")

# 3. When does it matter? Vary how much better the original really is. --------
curve <- expand_grid(premium = PREMIUMS, average_gap = seq(0, 2, 0.1)) |>
  rowwise() |>
  mutate(compare_prices(pairs, premium, average_gap - base_gap)) |>
  ungroup()
save_table(filter(curve, round(average_gap * 10) %% 5 == 0), "by_quality_gap")
crossing <- curve |>
  pivot_longer(c(retail, discounter), names_to = "price", values_to = "dupe_wins") |>
  group_by(premium, price) |>
  summarise(gap_where_original_wins_half =
              if (min(dupe_wins) < 0.5) approx(dupe_wins, average_gap, 0.5)$y else NA_real_, .groups = "drop")
save_table(crossing, "break_even_gap")

# 4. How deep would discounts have to be? Same discount on every original. -----
depth <- expand_grid(premium = PREMIUMS, discount = seq(0, 0.9, 0.05)) |>
  rowwise() |>
  mutate(dupe_wins = mean(dupe_wins(pairs$retail * (1 - discount), pairs$dupe, pairs$quality_gap, premium))) |>
  ungroup()
break_even <- depth |> group_by(premium) |>
  summarise(discount_where_original_wins_half = approx(dupe_wins, discount, 0.5)$y)
save_table(break_even, "break_even_discount")

# 5. Do the answers survive different assumptions? ------------------------------
change <- function(...) modifyList(a, list(...))
scenarios <- list(
  "Baseline"                              = a,
  "Dupes cost twice as much"              = change(dupe_log_price_per_ml = a$dupe_log_price_per_ml + log(2)),
  "Dupes cost half as much"               = change(dupe_log_price_per_ml = a$dupe_log_price_per_ml - log(2)),
  "Dupes are equally good on average"     = change(dupe_rating_gap = 0),
  "Dupes are 0.5 stars worse"             = change(dupe_rating_gap = -0.5),
  "Discounts 15 points deeper"            = change(discount_mean = lapply(a$discount_mean, `+`, 0.15)),
  "Discounters carry everything"          = change(discounter_carries = lapply(a$discounter_carries, \(x) 1)),
  "Only designer originals"               = {s <- a; s$type_share <- c(Designer = 1); s},
  "Only affordable originals"             = {s <- a; s$type_share <- c(Affordable = 1); s}
)
sensitivity <- lapply(names(scenarios), function(s) {
  set.seed(2026)
  data.frame(scenario = s, compare_prices(simulate_pairs(N, scenarios[[s]]), BASE_PREMIUM))
}) |> bind_rows()
save_table(sensitivity, "sensitivity")

# Figures ---------------------------------------------------------------------
COLORS <- c(Retail = "#257de0", Discounter = "#f47230")
percent <- scales::label_percent(accuracy = 1)
buyer <- function(x) factor(x, PREMIUMS, paste0("Pays ", percent(PREMIUMS), " more\nper 0.1 stars"))

fig1 <- ratios |>
  mutate(type = factor(type, c("Affordable", "Niche", "Designer", "All"),
                       c("Affordable originals", "Niche originals", "Designer originals", "All pairs"))) |>
  pivot_longer(c(retail, discounter), names_to = "price", values_to = "ratio") |>
  mutate(price = factor(tools::toTitleCase(price), names(COLORS))) |>
  ggplot(aes(ratio, type)) +
  geom_vline(xintercept = 1, color = MUTED, linewidth = 0.4) +
  geom_line(aes(group = type), color = "#c9c9c9", linewidth = 1) +
  geom_point(aes(color = price), size = 4) +
  geom_text(aes(label = sprintf("%.1fx", ratio), hjust = ifelse(price == "Retail", -0.45, 1.45)), color = INK, size = 3.6) +
  scale_color_manual(values = COLORS) +
  scale_x_continuous(limits = c(0, NA), expand = expansion(c(0, 0.1)), labels = \(x) paste0(x, "x")) +
  labs(title = "Discounters narrow the price gap most for designer originals",
       subtitle = "Typical (median) price of the original as a multiple of its dupe, per ml. 1x = same price.",
       x = NULL, y = NULL, caption = NOTE) + theme_study + theme(panel.grid.major.y = element_blank())
save_figure(fig1, "retail_vs_discounter_1_price_ratio", 3.8)

fig2 <- curve |>
  pivot_longer(c(retail, discounter), names_to = "price", values_to = "share") |>
  mutate(price = factor(tools::toTitleCase(price), names(COLORS)), premium = buyer(premium)) |>
  ggplot(aes(average_gap, share, color = price)) +
  geom_hline(yintercept = 0.5, color = MUTED, linewidth = 0.4) +
  geom_vline(xintercept = base_gap, color = MUTED, linewidth = 0.4, linetype = "dashed") +
  geom_line(linewidth = 0.9) + facet_wrap(~premium) +
  geom_text(data = data.frame(premium = buyer(PREMIUMS[1])), aes(x = base_gap + 0.05, y = 0.06),
            label = "Assumed gap\n(0.15 stars)", hjust = 0, size = 3.1, color = MUTED, lineheight = 0.95, inherit.aes = FALSE) +
  scale_color_manual(values = COLORS) + scale_y_continuous(limits = c(0, 1), labels = percent) +
  labs(title = "Discounter prices help originals, but rarely change the winner when quality is close",
       subtitle = "Share of pairs where the dupe is the better value. Below 50%, originals win more often.",
       x = "How much better the original is, on average (stars)", y = NULL, caption = NOTE) + theme_study
save_figure(fig2, "retail_vs_discounter_2_quality_gap", 4.4)
