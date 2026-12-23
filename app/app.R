# When can you trust a "dupes are better value" claim? An interactive version of
# the three studies. Run from the project root:  shiny::runApp("app")
library(shiny)
library(bslib)
library(ggplot2)
source(here::here("R", "functions.R"))
source(here::here("R", "plot_style.R"))
source(here::here("app", "model.R"))

a <- read_assumptions()
percent <- scales::label_percent(accuracy = 1)
BLUE <- "#257de0"; ORANGE <- "#f47230"; GREEN <- "#00b894"
app_theme <- theme_study + theme(plot.margin = margin(8, 24, 8, 8))

slider <- function(...) sliderInput(..., ticks = FALSE)
gap_slider <- function(id, max) slider(id, "How much better originals really are (stars)", 0, max, -a$dupe_rating_gap, 0.05)
votes_slider <- function(id, value) selectInput(id, "Votes for each dupe", setNames(VOTE_STEPS, format(VOTE_STEPS, big.mark = ",", trim = TRUE)), value)
tile <- function(title, id, note) value_box(title, textOutput(id, inline = TRUE), p(note, class = "small mb-0"), min_height = "0")
tab <- function(title, question, controls, tiles, plot, takeaway) nav_panel(title, layout_sidebar(
  sidebar = sidebar(controls, width = 300, open = list(desktop = "always", mobile = "always-above")),
  h2(question, class = "h4 mb-0"), do.call(layout_columns, c(tiles, list(fill = FALSE, col_widths = breakpoints(xs = 12, sm = 4)))),
  p(textOutput(takeaway, inline = TRUE), class = "mb-0"),
  card(full_screen = TRUE, min_height = "380px", plotOutput(plot, height = "380px"))))

ui <- page_navbar(
  title = "Can you trust a dupe claim?", theme = bs_theme(version = 5, primary = BLUE), fillable = FALSE,
  lang = "en", window_title = "Can you trust a dupe claim?",
  header = div(class = "alert alert-secondary rounded-0 mb-0 py-2", role = "note",
               strong("All data is simulated."), " The results show what follows from the settings you choose, not facts about real fragrances."),
  tab("1. Price source", "Do retail prices make dupes look better?", list(
    selectInput("type", "Kind of original", c("Designer", "Niche", "Affordable")),
    slider("discount", "Average discount at discounters", 0, 80, 100 * a$discount_mean$Designer, 1, post = "%"),
    slider("dupe_price", "Dupe price per ml", 0.1, 1.5, round(exp(a$dupe_log_price_per_ml), 2), 0.05, pre = "$"),
    gap_slider("gap_price", 1),
    slider("premium", "Extra you'd pay for 0.1 more stars", 0, 30, 10, 1, post = "%")),
    list(tile("Dupe wins at retail prices", "win_retail", "Share of pairs where the dupe is better value"),
         tile("Dupe wins at discounter prices", "win_discounter", "Same pairs, cheaper originals"),
         tile("Winner changes", "flips", "Pairs where the price source decides it")), "price_plot", "price_text"),
  tab("2. Few votes", "\u201cRated as good as the original\u201d: how often is it true?", list(votes_slider("votes", 50), gap_slider("gap_votes", 0.5)),
    list(tile("Claims true, raw ratings", "true_raw", "When the dupe's rating is at least as high"),
         tile("Claims true, adjusted ratings", "true_adjusted", "After pulling the dupe toward its original"),
         tile("Dupes truly as good", "truly_votes", "The right answer, known because we planted it")), "votes_plot", "votes_text"),
  tab("3. Brand hype", "What happens when a famous name lifts the rating?", list(
    slider("hype", "Stars added to originals by their name", 0, 0.4, 0.2, 0.05), votes_slider("votes_hype", 1000), gap_slider("gap_hype", 0.5)),
    list(tile("Dupes rated as good", "rated_good", "Rated at least as high as the original"),
         tile("Dupes truly as good", "truly_hype", "Judged without the name"),
         tile("Good dupes missed", "missed", "Truly as good, but rated lower")), "hype_plot", "hype_text"),
  tab("4. Brand or quality?", "Can a regression tell brand from quality?", list(
    slider("halo", "Stars that fame adds to ratings", 0, 0.4, 0.2, 0.1), helpText("For a brand 1 standard deviation more famous than average."),
    selectInput("per_brand", "Fragrances per brand (30 brands)", c(3, 5, 10), 5)),
    list(tile("Truth", "star_truth", "Price rise for one extra star of quality"),
         tile("Comparing across brands", "star_across", "What the typical study concludes"),
         tile("Comparing within brands", "star_within", "What the typical study concludes")), "brand_plot", "brand_text"),
  nav_panel("About", div(class = "container py-3", style = "max-width: 720px",
    h2("How this works", class = "h4"),
    p("Everything here is simulated. Each fragrance gets a true quality, a price and some noisy ratings, using assumptions chosen by hand. Because the truth is known, you can see when a method gets it wrong."),
    h3("What counts as better value?", class = "h5"),
    p("The dupe wins when the original costs more than its extra quality is worth to you. You set how much that is on the first tab."),
    h3("Main assumptions", class = "h5"),
    tags$ul(tags$li("Quality varies by about 0.3 stars between fragrances, around an average of 3.9."),
            tags$li("Single votes vary by about 1.1 stars, so averages of few votes are noisy."),
            tags$li("Discounters carry 95% of designer and affordable originals but 55% of niche ones. When none does, the price is 5% off retail."),
            tags$li("All bottles are 100 ml, and dupes are always at full price."),
            tags$li("Adjusted ratings know the typical gap between dupes and originals. In a real study you would have to estimate it, so they would do slightly worse.")),
    p("The three reports in the project's ", code("reports"), " folder give the full methods, results and limits."))))

line_chart <- function(d, x, y, now, label) ggplot(d, aes({{ x }}, {{ y }}, color = method)) +
  geom_vline(xintercept = now, color = MUTED, linewidth = 0.4) + geom_line(linewidth = 1) + geom_point(size = 2.8) +
  scale_y_continuous(limits = c(0, 1), labels = percent) + labs(x = label, y = NULL) + app_theme

server <- function(input, output, session) {
  observeEvent(input$type, updateSliderInput(session, "discount", value = 100 * a$discount_mean[[input$type]]), ignoreInit = TRUE)

  # 1. Price source
  settings <- reactive(list(type = input$type, dupe_price = input$dupe_price, quality_gap = input$gap_price)) |> debounce(200)
  price_pairs <- reactive(do.call(app_pairs, c(list(a), settings(), discount = input$discount / 100)))
  curve_sets <- reactive(do.call(curve_pairs, c(list(a), settings())))
  verdict <- reactive(compare_prices(price_pairs(), input$premium / 100))
  curve <- reactive(price_curve(curve_sets(), input$premium / 100))
  output$win_retail <- renderText(percent(verdict()$retail))
  output$win_discounter <- renderText(percent(verdict()$discounter))
  output$flips <- renderText(percent(verdict()$flip_to_original + verdict()$flip_to_dupe))
  output$price_plot <- renderPlot({
    d <- rbind(data.frame(discount = curve()$discount, share = curve()$retail, method = "Retail"),
               data.frame(discount = curve()$discount, share = curve()$discounter, method = "Discounter"))
    line_chart(d, discount, share, input$discount / 100, "Average discount at discounters (line: your setting)") +
      geom_hline(yintercept = 0.5, color = MUTED, linewidth = 0.3, linetype = "dashed") +
      scale_x_continuous(labels = percent) + scale_color_manual(values = c(Retail = BLUE, Discounter = ORANGE), breaks = c("Retail", "Discounter")) +
      labs(title = "Share of pairs where the dupe is better value")
  }, res = 110, alt = "Line chart of how often dupes win at retail and discounter prices, by discount.")
  output$price_text <- renderText({
    v <- verdict(); side <- function(x) if (x >= 0.5) "dupes" else "originals"
    if (side(v$retail) != side(v$discounter)) "Here the price source changes the overall answer: dupes win most pairs at retail prices, but originals win most at discounter prices."
    else paste0("Either way, ", side(v$retail), " win most pairs. The price source changes the winner in ", percent(v$flip_to_original + v$flip_to_dupe), " of them.")
  })

  # 2. Few votes
  vote_claims <- reactive({ p <- app_pairs(a, quality_gap = input$gap_votes); do.call(rbind, lapply(VOTE_STEPS, \(v) claims(a, p, v))) })
  at_votes <- reactive({ d <- vote_claims(); d[d$votes == as.numeric(input$votes), ] })
  pct_or_none <- function(x) if (is.na(x)) "None" else percent(x)   # nothing to take a share of
  output$true_raw <- renderText(pct_or_none(at_votes()$claims_true[1]))
  output$true_adjusted <- renderText(pct_or_none(at_votes()$claims_true[2]))
  output$truly_votes <- renderText(percent(at_votes()$truly_as_good[1]))
  output$votes_plot <- renderPlot({
    line_chart(vote_claims(), votes, claims_true, as.numeric(input$votes), "Votes for each dupe (log scale; line: your setting)") +
      scale_x_log10(breaks = VOTE_STEPS, labels = scales::label_comma()) +
      scale_color_manual(values = c("Raw rating" = BLUE, "Adjusted toward its original" = GREEN), breaks = c("Raw rating", "Adjusted toward its original")) +
      labs(title = "Share of \u201cas good as the original\u201d claims that are true")
  }, res = 110, alt = "Line chart of how often claims are true, by number of votes, for raw and adjusted ratings.")
  output$votes_text <- renderText({
    d <- at_votes()
    paste0("With ", format(d$votes[1], big.mark = ","), " votes, raw ratings find ", pct_or_none(d$good_dupes_found[1]), " of the dupes that truly are as good. ",
           "Adjusted ratings are more careful and find ", pct_or_none(d$good_dupes_found[2]), ".")
  })

  # 3. Brand hype
  hype_pairs <- reactive(app_pairs(a, quality_gap = input$gap_hype))
  hype_now <- reactive(claims(a, hype_pairs(), as.numeric(input$votes_hype), input$hype)[1, ])
  output$rated_good <- renderText(percent(hype_now()$rated_as_good))
  output$truly_hype <- renderText(percent(hype_now()$truly_as_good))
  output$missed <- renderText(pct_or_none(1 - hype_now()$good_dupes_found))
  output$hype_plot <- renderPlot({
    d <- do.call(rbind, lapply(HYPE_STEPS, \(h) claims(a, hype_pairs(), as.numeric(input$votes_hype), h)[1, ]))
    d <- rbind(data.frame(hype = d$hype, share = d$rated_as_good, method = "Rated as good"), data.frame(hype = d$hype, share = d$truly_as_good, method = "Truly as good"))
    line_chart(d, hype, share, input$hype, "Stars added to originals by their name (line: your setting)") + coord_cartesian(ylim = c(0, max(0.35, d$share))) +
      scale_color_manual(values = c("Rated as good" = BLUE, "Truly as good" = GREEN)) + labs(title = "Share of dupes that match or beat their original")
  }, res = 110, alt = "Line chart of the share of dupes rated as good and truly as good, by brand hype.")
  output$hype_text <- renderText("More votes don't remove hype, because every vote is pushed the same way. Try switching between 50 and 1,000 votes.")

  # 4. Brand or quality?
  estimates <- reactive(study_estimates(a, input$halo, as.numeric(input$per_brand))) |> debounce(200)
  truth <- exp(a$quality_per_star) - 1
  typical <- function(m) percent(median(estimates()$price_per_star[estimates()$method == m]))
  output$star_truth <- renderText(percent(truth))
  output$star_across <- renderText(typical("Across brands"))
  output$star_within <- renderText(typical("Within brands"))
  output$brand_plot <- renderPlot({
    set.seed(4)
    ggplot(estimates(), aes(price_per_star, factor(method, c("Within brands", "Across brands")), color = method)) +
      geom_vline(xintercept = truth, color = MUTED, linewidth = 0.4, linetype = "dashed") +
      geom_point(position = position_jitter(height = 0.22, width = 0), size = 1.8, alpha = 0.55, show.legend = FALSE) +
      annotate("text", x = truth, y = 2.45, label = paste0(" Truth: ", percent(truth)), hjust = 0, size = 3.6, color = MUTED) +
      scale_color_manual(values = c("Across brands" = ORANGE, "Within brands" = BLUE)) + scale_x_continuous(labels = percent) +
      labs(title = "Estimated price rise for one extra star, in 200 simulated studies", x = "Each dot is one study", y = NULL) + app_theme
  }, res = 110, alt = "Dot plot of estimates from 200 simulated studies, across and within brands, compared with the truth.")
  output$brand_text <- renderText("Comparing within brands stays on target because a brand's fame lifts all of its fragrances equally. More fragrances per brand narrow the spread.")
}

shinyApp(ui, server)
