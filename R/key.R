# Key Definition ---------------------------------------------------------------

#' Define a key for a data frame
#'
#' Attaches key metadata to a data frame, marking which column(s) form the
#' unique identifier for rows. Keys are validated for uniqueness at creation.
#'
#' @param .data A data frame or tibble.
#' @param ... <[`tidy-select`][dplyr::dplyr_tidy_select]> Columns that form
#'   the key: bare names, strings, or selection helpers such as
#'   [dplyr::all_of()] and [dplyr::starts_with()]. Several columns form a
#'   composite key.
#' @param .validate If `TRUE` (default), check that the key is unique.
#' @param .strict If `TRUE`, error on non-unique keys. If `FALSE` (default),
#'   warn but still attach the key.
#'
#' @return A keyed data frame (class `keyed_df`).
#'
#' @details
#' A step that repeats rows duplicates their key and is an error. This includes
#' sampling with replacement, as in a bootstrap: remove the key with [unkey()]
#' before resampling.
#'
#' @examples
#' df <- data.frame(id = 1:3, x = c("a", "b", "c"))
#' key(df, id)
#'
#' # Composite key
#' df2 <- data.frame(country = c("US", "US", "UK"), year = c(2020, 2021, 2020), val = 1:3)
#' key(df2, country, year)
#'
#' # Column names held in a character vector
#' key_names <- c("country", "year")
#' key(df2, dplyr::all_of(key_names))
#'
#' # A bootstrap sample repeats rows, so the key is removed first
#' df |>
#'   key(id) |>
#'   unkey() |>
#'   dplyr::slice_sample(prop = 1, replace = TRUE)
#'
#' @export
key <- function(.data, ..., .validate = TRUE, .strict = FALSE) {
  key_cols <- key_cols_from_dots(
    .data, ...,
    .missing = "Key column(s) not found in data:"
  )

  if (length(key_cols) == 0) {
    abort("At least one key column must be specified.")
  }

  # Validate uniqueness

  if (.validate) {
    validate_key_uniqueness(.data, key_cols, strict = .strict)
  }


  # Attach key metadata
  new_keyed_df(.data, key_cols)
}

#' @rdname key
#' @param value Character vector of column names to use as key.
#' @export
`key<-` <- function(.data, value) {
  if (!is.character(value)) {
    abort("`value` must be a character vector of column names.")
  }
  key(.data, tidyselect::all_of(value))
}

#' Remove key from a data frame
#'
#' @param .data A keyed data frame.
#' @return A tibble without key metadata.
#' @export
unkey <- function(.data) {
  attr(.data, "keyed_cols") <- NULL
  attr(.data, "keyed_hash") <- NULL
  class(.data) <- setdiff(class(.data), "keyed_df")
  .data
}

#' Check if data frame has a key
#'
#' @param .data A data frame.
#' @return Logical.
#' @export
has_key <- function(.data) {
  inherits(.data, "keyed_df") && !is.null(attr(.data, "keyed_cols"))
}

#' Get key column names
#'
#' @param .data A keyed data frame.
#' @return Character vector of column names, or NULL if no key.
#' @export
get_key_cols <- function(.data) {
  attr(.data, "keyed_cols")
}

#' Check if the key is still valid
#'
#' Checks whether the key columns still exist and are still unique.
#'
#' @param .data A keyed data frame.
#' @return Logical. Returns FALSE with a warning if key is invalid.
#' @export
key_is_valid <- function(.data) {
  if (!has_key(.data)) {
    return(FALSE)
  }

  key_cols <- get_key_cols(.data)

  # Check columns still exist
  if (!all(key_cols %in% names(.data))) {
    return(FALSE)
  }

  # Check uniqueness
  key_vals <- .data[key_cols]
  n_unique <- vctrs::vec_unique_count(key_vals)
  if (n_unique != nrow(.data)) {
    return(FALSE)
  }

  TRUE
}


# Constructor ------------------------------------------------------------------

#' Create a keyed data frame
#'
#' Low-level constructor for keyed_df class.
#'
#' @param x A data frame.
#' @param key_cols Character vector of column names forming the key.
#' @return A keyed_df object.
#' @noRd
new_keyed_df <- function(x, key_cols) {
  if (!has_row_groups(x)) x <- tibble::as_tibble(x)
  attr(x, "keyed_cols") <- key_cols
  class(x) <- c("keyed_df", setdiff(class(x), "keyed_df"))
  x
}

#' Is `x` grouped or rowwise?
#'
#' `tibble::as_tibble()` drops both kinds of grouping.
#' @noRd
has_row_groups <- function(x) {
  inherits(x, c("grouped_df", "rowwise_df"))
}

#' Drop key metadata, keeping a grouped or rowwise data frame as such
#' @noRd
as_unkeyed_tibble <- function(x) {
  x <- unkey(x)
  if (has_row_groups(x)) x else tibble::as_tibble(x)
}

#' Is the key unique in `x`?
#' @noRd
key_is_unique <- function(x, key_cols) {
  key_vals <- vctrs::new_data_frame(key_values(x, key_cols), n = nrow(x))
  vctrs::vec_unique_count(key_vals) == nrow(x)
}

#' Key columns as a bare list, without dispatching on the class of `x`
#' @noRd
key_values <- function(x, key_cols) {
  unclass(x)[key_cols]
}

#' @noRd
abort_key_not_unique <- function(call = caller_env()) {
  abort(
    c(
      "Key is no longer unique after transformation.",
      i = "Use `unkey()` first if you intend to break uniqueness."
    ),
    call = call
  )
}

#' Abort when a transformation left duplicated keys in `result`
#'
#' Key columns that are the same vectors as in `template` need no uniqueness
#' pass. A key that was already duplicated in `template` (attached with
#' `.strict = FALSE`) is carried through a transformation that keeps the
#' number of rows.
#'
#' @param result Transformed data that holds all key columns.
#' @param template Keyed data before the transformation.
#' @param key_cols Key column names.
#' @noRd
check_key_still_unique <- function(result, template, key_cols,
                                   call = caller_env()) {
  if (identical(key_values(result, key_cols), key_values(template, key_cols))) {
    return(invisible(result))
  }
  if (key_is_unique(result, key_cols)) {
    return(invisible(result))
  }
  carried <- nrow(result) == nrow(template) &&
    all(key_cols %in% names(template)) &&
    !key_is_unique(template, key_cols)
  if (!carried) {
    abort_key_not_unique(call)
  }
  invisible(result)
}

#' Restore keyed_df after transformation
#'
#' Re-attaches key metadata if key columns still exist and are unique.
#'
#' @param x Transformed data.
#' @param key_cols Original key column names.
#' @return keyed_df if valid, otherwise plain tibble with warning.
#' @noRd
restore_keyed_df <- function(x, key_cols) {
  # Check if key columns still exist
  if (!all(key_cols %in% names(x))) {
    warn(c(
      "Key column(s) lost during transformation.",
      i = paste("Expected:", paste(key_cols, collapse = ", "))
    ))
    return(tibble::as_tibble(x))
  }

  if (!key_is_unique(x, key_cols)) {
    abort_key_not_unique()
  }

  new_keyed_df(x, key_cols)
}


# Subsetting -------------------------------------------------------------------

#' Subset a keyed data frame
#'
#' Rows and columns are selected as for a tibble. The result stays keyed while
#' it holds every key column; selecting a row more than once duplicates its
#' key and is an error.
#'
#' @param x A keyed data frame.
#' @param i,j Row and column indices, as in [tibble::subsetting].
#' @param ... Passed on to the tibble method.
#' @param drop Coerce a single column to a vector?
#'
#' @return A keyed data frame, a tibble without key if a key column was
#'   dropped, or a vector for `drop = TRUE` with a single column.
#'
#' @examples
#' df <- key(data.frame(id = 1:3, x = c("a", "b", "c")), id)
#' df[2:3, ]
#' df[, "x"]
#' try(df[c(1, 1), ])
#'
#' @name subset-keyed
#' @export
`[.keyed_df` <- function(x, i, j, ..., drop = FALSE) {
  key_cols <- get_key_cols(x)
  out <- NextMethod()

  if (!is.data.frame(out) || is.null(key_cols)) {
    return(out)
  }
  if (!all(key_cols %in% names(out))) {
    return(as_unkeyed_tibble(out))
  }
  check_key_still_unique(out, x, key_cols)
  out
}


# Helpers ----------------------------------------------------------------------

#' Column names selected by tidy-select dots
#'
#' @param .data A data frame.
#' @param ... Tidy-select expressions. Argument names are ignored.
#' @param .missing Header of the error raised for columns that do not exist.
#' @param .call Calling environment shown in errors.
#' @return Character vector of column names, in selection order.
#' @noRd
key_cols_from_dots <- function(.data, ...,
                               .missing = "Column(s) not found:",
                               .call = caller_env()) {
  dots <- unname(enquos(...))
  loc <- tryCatch(
    tidyselect::eval_select(
      rlang::expr(c(!!!dots)),
      .data,
      allow_rename = FALSE,
      error_call = .call
    ),
    vctrs_error_subscript_oob = function(cnd) {
      if (!is.character(cnd$i)) {
        rlang::cnd_signal(cnd)
      }
      abort(
        c(.missing, paste0("- ", setdiff(cnd$i, names(.data)))),
        call = .call
      )
    }
  )
  names(.data)[loc]
}

#' Validate that key columns are unique
#' @noRd
validate_key_uniqueness <- function(.data, key_cols, strict = FALSE) {
  key_vals <- .data[key_cols]
  n_rows <- nrow(.data)
  n_unique <- vctrs::vec_unique_count(key_vals)

  if (n_unique != n_rows) {
    n_dups <- n_rows - n_unique
    msg <- c(
      "Key is not unique.",
      i = paste0(n_dups, " duplicate key value(s) found."),
      i = paste("Key columns:", paste(key_cols, collapse = ", "))
    )
    if (strict) {
      abort(msg)
    } else {
      warn(msg)
    }
  }

  invisible(TRUE)
}


# Print method -----------------------------------------------------------------

#' @export
print.keyed_df <- function(x, ...) {
  # Just use tibble's print - tbl_sum adds key info to header

  NextMethod()
}

#' @importFrom pillar tbl_sum
#' @export
tbl_sum.keyed_df <- function(x, ...) {
  key_cols <- get_key_cols(x)
  key_str <- if (!is.null(key_cols)) paste(key_cols, collapse = ", ") else "none"
  if (has_id(x)) key_str <- paste0(key_str, " | .id")

  # Entries after the dimensions come from the classes below keyed_df, such as
  # the "Groups" line of a grouped data frame
  inherited <- NextMethod()[-1]

  c(
    "A keyed tibble" = paste0(nrow(x), " x ", ncol(x)),
    "Key" = key_str,
    inherited
  )
}

#' Summary method for keyed data frames
#'
#' @param object A keyed data frame.
#' @param ... Additional arguments (ignored).
#'
#' @return Invisibly returns a summary list.
#'
#' @export
summary.keyed_df <- function(object, ...) {
  key_cols <- get_key_cols(object)

  cli::cli_h3("Keyed Data Frame Summary")
  cli::cli_text("Dimensions: {nrow(object)} rows x {ncol(object)} columns")

  # Key info
  if (!is.null(key_cols)) {
    cli::cli_text("")
    cli::cli_text("{.strong Key columns}: {.field {paste(key_cols, collapse = ', ')}}")

    # Check key validity
    if (all(key_cols %in% names(object))) {
      key_vals <- object[key_cols]
      n_unique <- vctrs::vec_unique_count(key_vals)
      n_na <- sum(rowSums(is.na(key_vals)) > 0)

      if (n_unique == nrow(object)) {
        cli::cli_alert_success("Key is unique")
      } else {
        cli::cli_alert_warning("{nrow(object) - n_unique} duplicate key value(s)")
      }
      if (n_na > 0) {
        cli::cli_alert_warning("{n_na} row(s) with NA in key")
      }
    } else {
      missing <- setdiff(key_cols, names(object))
      cli::cli_alert_danger("Key column(s) missing: {paste(missing, collapse = ', ')}")
    }
  } else {
    cli::cli_text("{.strong Key}: none")
  }

  # ID info
  cli::cli_text("")
  if (has_id(object)) {
    ids <- object[[".id"]]
    n_na <- sum(is.na(ids))
    n_unique <- length(unique(ids[!is.na(ids)]))
    n_dups <- length(ids) - n_na - n_unique

    cli::cli_text("{.strong Row IDs}: present (.id column)")
    if (n_na == 0 && n_dups == 0) {
      cli::cli_alert_success("{n_unique} unique IDs, no issues")
    } else {
      if (n_na > 0) cli::cli_alert_warning("{n_na} missing ID(s)")
      if (n_dups > 0) cli::cli_alert_warning("{n_dups} duplicate ID(s)")
    }
  } else {
    cli::cli_text("{.strong Row IDs}: none")
  }

  # Snapshot info
  if (!is.null(attr(object, "keyed_snapshot_ref"))) {
    cli::cli_text("")
    cli::cli_text("{.strong Snapshot}: committed")
  }

  invisible(list(
    nrow = nrow(object),
    ncol = ncol(object),
    key_cols = key_cols,
    has_id = has_id(object)
  ))
}
