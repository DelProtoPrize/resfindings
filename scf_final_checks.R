# =============================================================================
# scf_final_checks.R
# Two things to do before the thesis numbers are final. Not run in R by me:
# I checked every figure with an independent replication of your models, which
# matched your re-run to two decimals wherever your re-run produced an estimate.
# =============================================================================

# -----------------------------------------------------------------------------
# PART 1. One-line change in the .Rmd (Step 5, "Standard demographic controls")
# -----------------------------------------------------------------------------
# Why: about ten households in the sample have zero income. log(pmax(1, income))
# gives them a log income of 0 while everyone else is near 11. Those ten points
# make some replicate-weight fits fail, which is why your re-run shows
# [0.00, Inf] and p = 1 for every origin row of the homeownership Model B.
#
# Replace
#     log_income        = log(pmax(1, income)),
# with
#     log_income        = log(pmax(1000, income)),
#
# Then knit again. Model A does not change. Model B should come out as below.

# -----------------------------------------------------------------------------
# PART 2. Print the full coefficient tables (run after the data chunks)
# -----------------------------------------------------------------------------
rhs_a <- "origin_region + years_in_us + age_centered"
rhs_b <- "origin_region + years_in_us + age_centered + educ_cat + currently_married + log_income"

full_table <- function(outcome_var, rhs, design = scf_fb) {
  f <- as.formula(paste(outcome_var, "~", rhs))
  environment(f) <- globalenv()
  r <- scf_glm(design, f, family = binomial())$results
  data.frame(term = r$term,
             OR   = round(exp(r$estimate), 2),
             lo   = round(exp(r$estimate - 1.96 * r$std.error), 2),
             hi   = round(exp(r$estimate + 1.96 * r$std.error), 2),
             p    = signif(r$p.value, 2))
}

for (y in c("own_retire", "credit_denied", "own_home")) {
  cat("\n=====", y, "Model A =====\n"); print(full_table(y, rhs_a))
  cat("\n=====", y, "Model B =====\n"); print(full_table(y, rhs_b))
}

# Expected Model B origin rows after the Part 1 change (OR [95% CI]):
#   own_retire     Caribbean 3.77 [1.35, 10.58]  Asian 2.64 [1.52, 4.59]
#                  European  4.03 [2.28, 7.14]   Other 1.69 [0.90, 3.18]
#   credit_denied  Caribbean 1.20 [0.41, 3.52]   Asian 1.97 [0.74, 5.22]
#                  European  1.03 [0.41, 2.59]   Other 3.09 [1.60, 5.97]
#   own_home       Caribbean 2.00 [1.05, 3.80]   Asian 1.53 [0.89, 2.63]
#                  European  1.48 [0.89, 2.45]   Other 1.04 [0.56, 1.95]
# Expected log income rows: 4.05 (own_retire), 0.70 (credit_denied), 1.97 (own_home)
# Confidence limits may differ from these in the second decimal.

# -----------------------------------------------------------------------------
# PART 3. The two stability checks reported in the Results
# -----------------------------------------------------------------------------
subset_design <- function(obj, keep) {
  out <- obj
  out$mi_design <- lapply(obj$mi_design, function(des) subset(des, eval(keep, des$variables)))
  out
}

# (a) reference persons who arrived at age 18 or older; expect n = 578
scf_adult <- subset_design(scf_fb, quote((age - years_in_us) >= 18))
cat("\nAdult arrivals, n =", nrow(scf_adult$mi_design[[1]]$variables), "\n")
for (y in c("own_retire", "credit_denied", "own_home")) {
  cat("\n=====", y, "adult arrivals, Model A =====\n"); print(full_table(y, rhs_a, scf_adult))
  cat("\n=====", y, "adult arrivals, Model B =====\n"); print(full_table(y, rhs_b, scf_adult))
}
# Expected: own_retire A Asian 11.01, European 11.78; B Asian 2.72, European 4.32
#           credit_denied Other: A 3.12, B 2.80

# (b) more than 15 years in the U.S.; expect n = 709
scf_long <- subset_design(scf_fb, quote(years_in_us > 15))
cat("\nMore than 15 years, n =", nrow(scf_long$mi_design[[1]]$variables), "\n")
for (y in c("own_retire", "credit_denied", "own_home")) {
  cat("\n=====", y, "more than 15 years, Model B =====\n"); print(full_table(y, rhs_b, scf_long))
}
# Expected: own_retire Caribbean 6.99, Asian 2.17, European 3.75
#           own_home Caribbean 2.20, Asian 2.01; credit_denied Other 2.56
