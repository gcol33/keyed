# Join Diagnostics -------------------------------------------------------------
#
# Pre-join diagnostics to understand cardinality before executing.
# For validated joins with cardinality enforcement, use joinspy.

#' Diagnose a join before executing
#'
#' Analyzes join cardinality without performing the full join.
#' Useful for detecting many-to-many joins that would explode row count.
#'
#' If the joinspy package is installed, this function delegates to
#' `joinspy::join_spy()` for enhanced diagnostics including whitespace
#' detection, encoding issues, and detailed match analysis.
#'
#' The built-in diagnostics stop with an error when the join columns have
#' incompatible types, as the dplyr joins do.
#'
#' @param x Left data frame.
#' @param y Right data frame.
#' @param by Join columns, given as in the dplyr joins: a character vector
#'   (named when the columns are called differently in `x` and `y`), a
#'   [dplyr::join_by()] specification with equality conditions, or a list with
#'   the character vectors `x` and `y`. `NULL` (default) uses all columns that
#'   `x` and `y` have in common.
#' @param use_joinspy If TRUE (default), use joinspy for enhanced diagnostics
#'   when available. Set to FALSE to use built-in diagnostics only.
#'
#' @return A list with cardinality information, or a JoinReport object if
#'   joinspy is used.
#'
#' @examples
#' x <- data.frame(id = c(1, 1, 2), a = 1:3)
#' y <- data.frame(id = c(1, 1, 2), b = 4:6)
#' diagnose_join(x, y, by = "id", use_joinspy = FALSE)
#'
#' @seealso `joinspy::join_spy()` for enhanced diagnostics (if installed)
#'
#' @export
diagnose_join <- function(x, y, by = NULL, use_joinspy = TRUE) {
  by_spec <- normalize_by(by, x, y)

  if (length(by_spec$x) == 0) {
    abort("`by` must be supplied when `x` and `y` have no common columns.")
  }
  missing_x <- setdiff(by_spec$x, names(x))
  if (length(missing_x) > 0) {
    abort(c("Join column(s) not found in x:", paste0("- ", missing_x)))
  }
  missing_y <- setdiff(by_spec$y, names(y))
  if (length(missing_y) > 0) {
    abort(c("Join column(s) not found in y:", paste0("- ", missing_y)))
  }

  # Use joinspy if available and requested
  if (use_joinspy && has_joinspy()) {
    return(joinspy::join_spy(x, y, by = by_as_character(by_spec)))
  }

  # Built-in diagnostics
  check_join_types(x, y, by_spec)

  x_unique <- is_unique_on(x, by_spec$x)
  y_unique <- is_unique_on(y, by_spec$y)

  # Count duplicates
  x_dups <- count_duplicates(x, by_spec$x)
  y_dups <- count_duplicates(y, by_spec$y)

  # Estimate result size
  max_explosion <- estimate_join_size(x, y, by_spec)

  cardinality <- if (x_unique && y_unique) {
    "one-to-one"
  } else if (x_unique && !y_unique) {
    "one-to-many"
  } else if (!x_unique && y_unique) {
    "many-to-one"
  } else {
    "many-to-many"
  }

  structure(
    list(
      cardinality = cardinality,
      x_unique = x_unique,
      y_unique = y_unique,
      x_rows = nrow(x),
      y_rows = nrow(y),
      x_duplicates = x_dups,
      y_duplicates = y_dups,
      max_result_rows = max_explosion
    ),
    class = "keyed_join_diagnosis"
  )
}

#' @export
print.keyed_join_diagnosis <- function(x, ...) {
  cli::cli_h3("Join Diagnosis")
  cli::cli_text("Cardinality: {.strong {x$cardinality}}")
  cli::cli_text("x: {x$x_rows} rows, {if (x$x_unique) 'unique' else paste0(x$x_duplicates, ' duplicates')}")
  cli::cli_text("y: {x$y_rows} rows, {if (x$y_unique) 'unique' else paste0(x$y_duplicates, ' duplicates')}")
  if (x$cardinality == "many-to-many") {
    cli::cli_alert_warning("Many-to-many join may produce up to {x$max_result_rows} rows")
  }
  invisible(x)
}


# Helpers ----------------------------------------------------------------------

#' Check if data frame is unique on specified columns
#' @noRd
is_unique_on <- function(df, cols) {
  if (length(cols) == 0) return(TRUE)
  if (nrow(df) == 0) return(TRUE)

  vals <- df[cols]
  vctrs::vec_unique_count(vals) == nrow(df)
}

#' Normalize join 'by' specification
#' @noRd
normalize_by <- function(by, x, y, call = caller_env()) {
  if (is.null(by)) {
    # Natural join - find common columns
    common <- intersect(names(x), names(y))
    return(list(x = common, y = common))
  }

  if (is.character(by)) {
    # Unnamed elements use the same column name on both sides;
    # named elements read c("x_col" = "y_col")
    y_cols <- unname(by)
    x_cols <- names(by) %||% y_cols
    unnamed <- !nzchar(x_cols)
    x_cols[unnamed] <- y_cols[unnamed]
    return(list(x = x_cols, y = y_cols))
  }

  if (inherits(by, "dplyr_join_by")) {
    if (!all(by$condition == "==") || !all(by$filter == "none")) {
      abort("Only equality conditions are supported in `join_by()`.")
    }
    return(list(x = by$x, y = by$y))
  }

  if (is.list(by) && is.character(by[["x"]]) && is.character(by[["y"]]) &&
      length(by[["x"]]) == length(by[["y"]])) {
    return(list(x = unname(by[["x"]]), y = unname(by[["y"]])))
  }

  abort(
    c(
      paste(
        "`by` must be NULL, a character vector, a `join_by()` specification,",
        "or a list with character vectors `x` and `y` of the same length."
      ),
      x = paste0("`by` is a <", class(by)[1], "> object.")
    ),
    call = call
  )
}

#' Normalized 'by' as the character vector `c("x_col" = "y_col")`
#' @noRd
by_as_character <- function(by_spec) {
  if (identical(by_spec$x, by_spec$y)) {
    return(by_spec$x)
  }
  rlang::set_names(by_spec$y, by_spec$x)
}

#' Abort when a pair of join columns has no common type
#' @noRd
check_join_types <- function(x, y, by_spec, call = caller_env()) {
  for (i in seq_along(by_spec$x)) {
    x_name <- paste0("x$", by_spec$x[i])
    y_name <- paste0("y$", by_spec$y[i])
    tryCatch(
      vctrs::vec_ptype2(x[[by_spec$x[i]]], y[[by_spec$y[i]]]),
      vctrs_error_incompatible_type = function(cnd) {
        abort(
          c(
            paste0("Can't join `", x_name, "` with `", y_name,
                   "`: incompatible types."),
            x = paste0("`", x_name, "` is <", vctrs::vec_ptype_full(cnd$x), ">."),
            x = paste0("`", y_name, "` is <", vctrs::vec_ptype_full(cnd$y), ">."),
            i = "Convert one of the columns before joining."
          ),
          call = call
        )
      }
    )
  }
  invisible(NULL)
}

#' Count duplicate key values
#' @noRd
count_duplicates <- function(df, cols) {
  if (length(cols) == 0 || nrow(df) == 0) return(0)
  vals <- df[cols]
  nrow(df) - vctrs::vec_unique_count(vals)
}

#' Estimate maximum join result size
#' @noRd
estimate_join_size <- function(x, y, by_spec) {
  if (nrow(x) == 0 || nrow(y) == 0) return(0)

  # Get key values from both sides
  x_keys <- as.data.frame(x)[by_spec$x]
  y_keys <- as.data.frame(y)[by_spec$y]
  names(y_keys) <- names(x_keys)

  # Count occurrences of each key, then pair the counts of matching keys
  x_counts <- vctrs::vec_count(x_keys, sort = "none")
  y_counts <- vctrs::vec_count(y_keys, sort = "none")
  matched <- vctrs::vec_match(x_counts$key, y_counts$key)

  sum(as.numeric(x_counts$count) * as.numeric(y_counts$count[matched]),
      na.rm = TRUE)
}


# joinspy integration ----------------------------------------------------------

#' Check if joinspy is available
#' @noRd
has_joinspy <- function() {
  requireNamespace("joinspy", quietly = TRUE)
}
