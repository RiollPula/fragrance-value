# Shared chart style. Needs ggplot2 loaded.
INK <- "#191919"; MUTED <- "#666666"
NOTE <- "Synthetic data: shows what follows from the study's assumptions, not real fragrances."
theme_study <- theme_minimal(base_size = 12) + theme(
  text = element_text(color = INK), axis.text = element_text(color = MUTED), axis.title = element_text(color = MUTED),
  plot.title = element_text(face = "bold"), plot.title.position = "plot", plot.caption.position = "plot",
  plot.subtitle = element_text(color = MUTED), plot.caption = element_text(color = MUTED, hjust = 0),
  panel.grid.minor = element_blank(), panel.grid.major = element_line(color = "#ebebeb", linewidth = 0.3),
  legend.position = "top", legend.justification = "left", legend.title = element_blank(),
  strip.text = element_text(color = INK, face = "bold", hjust = 0), panel.spacing.x = unit(1.4, "lines"),
  plot.background = element_rect(fill = "white", color = NA))
save_figure <- function(p, name, height) ggsave(
  here::here("outputs", "figures", paste0(name, ".png")), p, width = 8.5, height = height, dpi = 200)
