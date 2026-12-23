# Copies only the files the app needs into deploy/bundle, ready to put online.
# Run from the project root:  Rscript deploy/prepare.R
# Then, in the RStudio console (the first line opens a browser to sign in, once):
#   rsconnect::connectCloudUser()
#   rsconnect::deployApp("deploy/bundle", appName = "dupe-claims")
bundle <- here::here("deploy", "bundle")
needed <- c("app/app.R", "app/model.R", "R/functions.R", "R/plot_style.R", "data/synthetic/planted_effects.json")
for (f in needed) {
  dir.create(dirname(file.path(bundle, f)), recursive = TRUE, showWarnings = FALSE)
  stopifnot(file.copy(here::here(f), file.path(bundle, f), overwrite = TRUE))
}
writeLines('source("app/app.R")$value', file.path(bundle, "app.R"))
file.create(file.path(bundle, ".here"))                       # marks the bundle as the project root
file.create(file.path(bundle, "R", "_disable_autoload.R"))    # app.R loads the R files itself
cat("Ready in deploy/bundle:\n", paste0("  ", list.files(bundle, recursive = TRUE, all.files = TRUE), "\n"), sep = "")
