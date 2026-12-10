# =============================================================================
# Fix for scf_segmented_assimilation_v14.Rmd
# The script copies X6915 and X6906 into the analysis data by ROW POSITION.
# The raw file p22i6 is ordered by household (Y1 = 11, 12, 13, 14, 15, 21, ...),
# not as five stacked blocks, so each household gets another household's values.
# Part 1 shows the problem. Parts 2-4 replace code in the .Rmd.
# =============================================================================


# ---- Part 1. Check (run in the console after the `load-data` and
#      `merge-raw-immigration-vars` chunks have run) -------------------------

raw <- readRDS(file.path("scf_data", "p22i6.rds"))
names(raw) <- toupper(names(raw))
v1  <- scf_2022$mi_design[[1]]$variables

head(as.numeric(raw$Y1), 12)   # 11 12 13 14 15 21 22 ... : five records per household
head(as.numeric(v1$y1), 5)     # 11 21 31 41 51          : implicate 1 only

true_x6915 <- as.numeric(raw$X6915)[match(as.numeric(v1$y1), as.numeric(raw$Y1))]
mean(as.numeric(v1$X6915) == true_x6915)        # with the current script: about 0.21; should be 1
sum(as.numeric(v1$X6906) > v1$age)              # with the current script: about 320; should be about 10


# ---- Part 2. Replace the whole body of the `merge-raw-immigration-vars`
#      chunk with this ---------------------------------------------------------

if (need_raw_merge) {

  raw_candidates <- c(
    file.path("scf_data", "p22i6.rds"),
    file.path("scf_data", "scfp2022.rds"),
    file.path("scf_data", "p22.rds"),
    "p22i6.rds",
    "scfp2022.rds"
  )
  raw_path <- raw_candidates[file.exists(raw_candidates)][1]
  if (is.na(raw_path)) stop("Raw 2022 SCF file (p22i6.rds) not found in scf_data/.")

  raw_data <- readRDS(raw_path)
  names(raw_data) <- toupper(names(raw_data))
  if (!"Y1" %in% names(raw_data)) stop("Raw SCF file has no Y1 record ID.")

  available_imm <- imm_vars[imm_vars %in% names(raw_data)]
  raw_y1 <- as.numeric(raw_data$Y1)

  for (i in seq_along(scf_2022$mi_design)) {
    v <- scf_2022$mi_design[[i]]$variables

    # Y1 = household ID x 10 + implicate number. Match on it; never on row order.
    id_col <- intersect(c("y1", "Y1"), names(v))[1]
    if (is.na(id_col)) stop("The scf package data has no y1 record ID; cannot match households.")

    idx <- match(as.numeric(v[[id_col]]), raw_y1)
    if (anyNA(idx)) stop("Implicate ", i, ": some households have no match in the raw file.")
    if (!all(raw_y1[idx] %% 10 == i)) stop("Implicate ", i, ": implicate numbers do not line up.")

    for (var in available_imm) {
      scf_2022$mi_design[[i]]$variables[[var]] <- as.numeric(raw_data[[var]][idx])
    }
  }

  # Guard: years lived in the U.S. cannot exceed age for more than a handful of cases.
  chk <- scf_2022$mi_design[[1]]$variables
  if (mean(chk$X6906 > chk$age + 1) > 0.01) stop("Merge check failed: years in U.S. exceeds age too often.")
}

# Re-check what's now available
imp1 <- scf_2022$mi_design[[1]]$variables
have_X7404 <- "X7404" %in% names(imp1)
have_yiu   <- "X6906" %in% names(imp1)
have_X8000 <- "X8000" %in% names(imp1)
have_X8049 <- "X8049" %in% names(imp1)

# After Part 2 alone, the analytic sample should be n = 1,129 in implicate 1,
# with 344 / 37 / 238 / 389 / 121 by origin region.


# ---- Part 3. Foreign-born rule (replace Steps 1 and 2 of the
#      `data-engineering-and-subsetting` chunk). Agree the rule with your
#      advisor first. ------------------------------------------------------------
# X6906 is asked of everyone: -2 = entire life, -1 = less than a year. Many
# U.S.-born respondents answer with a number equal to their age, so "any
# positive answer" is too loose. This rule requires at least two years fewer
# in the U.S. than the reference person's age.

scf_2022 <- scf_update(scf_2022,
  yiu_raw      = as.numeric(X6906),
  years_in_us  = ifelse(yiu_raw == -1, 0.5, ifelse(yiu_raw <= 0, NA_real_, yiu_raw)),
  yiu_missing  = as.integer(is.na(years_in_us)),
  yiu_clean    = ifelse(is.na(years_in_us), 0, years_in_us),
  foreign_born = as.integer(
    !is.na(years_in_us) &
    (age - years_in_us) >= 2 &
    as.numeric(X6915) != 1200
  )
)

# With Parts 2 and 3, the analytic sample should be n = 885 in implicate 1,
# with 327 / 33 / 228 / 205 / 92 by origin region.


# ---- Part 4. Fit Model A the same way as Model B (replace the function
#      `fit_model_a_outcome` in the `h1-model-a-total-effect` chunk) -------------

fit_model_a_outcome <- function(outcome_var) {
  fmla <- as.formula(paste(outcome_var, "~", model_a_rhs))
  environment(fmla) <- globalenv()

  fit <- tryCatch(
    scf_glm(scf_fb, fmla, family = binomial()),
    error = function(e) list(error = TRUE, message = conditionMessage(e))
  )
  if (is.list(fit) && isTRUE(fit$error)) return(fit)

  res <- fit$results
  data.frame(
    term       = res$term,
    estimate   = res$estimate,
    se         = res$std.error,
    p.value    = res$p.value,
    odds_ratio = exp(res$estimate),
    conf_low   = exp(res$estimate - 1.96 * res$std.error),
    conf_high  = exp(res$estimate + 1.96 * res$std.error),
    stringsAsFactors = FALSE
  )
}
