# dplyr Methods for keyed_df ---------------------------------------------------
#
# These methods attempt to preserve key metadata through dplyr transformations.
# When preservation isn't possible (e.g., key columns dropped), the result
# degrades gracefully to a plain tibble with a warning.


# Shared helpers ---------------------------------------------------------------

#' Capture snapshot state before a dplyr verb
#'
#' Auto-stamps if the data is watched, then captures the snapshot reference
#' and watched status for restoration after NextMethod().
#' @noRd
capture_snapshot_state <- function(.data) {
  if (is_watched(.data)) .data <- stamp(.data, .silent = TRUE)
  list(
    data         = .data,
    watched      = is_watched(.data),
    snapshot_ref = attr(.data, "keyed_snapshot_ref")
  )
}

#' Restore snapshot/watch attributes on dplyr verb result
#'
#' NextMethod() → as_tibble strips custom attributes. This restores them.
#' @noRd
apply_snapshot_state <- function(result, state) {
  if (!is.null(state$snapshot_ref)) {
    attr(result, "keyed_snapshot_ref") <- state$snapshot_ref
  }
  if (state$watched) attr(result, "keyed_watched") <- TRUE
  result
}

#' Re-attach key if key columns survived, else degrade to tibble
#' @noRd
rekey_if_present <- function(result, key_cols) {
  if (all(key_cols %in% names(result))) {
    new_keyed_df(result, key_cols)
  } else {
    as_unkeyed_tibble(result)
  }
}

#' Re-attach key if key columns survived AND are still unique, else degrade
#' @noRd
rekey_if_unique <- function(result, key_cols) {
  if (all(key_cols %in% names(result))) {
    n_unique <- vctrs::vec_unique_count(result[key_cols])
    if (n_unique == nrow(result)) {
      return(new_keyed_df(result, key_cols))
    }
  }
  as_unkeyed_tibble(result)
}

#' Key column names after a rename
#'
#' Renaming keeps column positions, so each key column is looked up by its
#' position in the data before the rename. A key column that is absent from
#' the data keeps its name.
#' @noRd
renamed_key_cols <- function(before, after, key_cols) {
  pos <- match(key_cols, names(before))
  present <- !is.na(pos)
  key_cols[present] <- names(after)[pos[present]]
  key_cols
}


#' @importFrom dplyr dplyr_reconstruct
#' @export
dplyr_reconstruct.keyed_df <- function(data, template) {
  key_cols <- get_key_cols(template)

  # Rebuild the groups of a grouped or rowwise template before the key is
  # re-attached
  if (has_row_groups(template)) {
    data <- NextMethod()
  }

  if (is.null(key_cols)) {
    return(as_unkeyed_tibble(data))
  }

  # Check if key columns still exist
  if (!all(key_cols %in% names(data))) {
    # Silently degrade - the operation intentionally removed key columns
    return(as_unkeyed_tibble(data))
  }

  check_key_still_unique(data, template, key_cols)

  new_keyed_df(data, key_cols)
}

#' @importFrom dplyr filter
#' @export
filter.keyed_df <- function(.data, ..., .preserve = FALSE) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()
  result <- rekey_if_present(result, key_cols)
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr select
#' @export
select.keyed_df <- function(.data, ...) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()

  # `loc` holds the old position of each selected column under its new name.
  # Grouping columns that were not selected are kept under their own name.
  loc <- tidyselect::eval_select(rlang::expr(c(...)), unkey(.data))
  selected <- match(match(key_cols, names(.data)), loc)
  new_key_cols <- ifelse(is.na(selected), key_cols, names(loc)[selected])

  dropped <- is.na(selected) & !key_cols %in% dplyr::group_vars(.data)
  if (any(dropped)) {
    warn(c(
      "Key column(s) removed by select:",
      paste0("- ", key_cols[dropped])
    ))
    result <- as_unkeyed_tibble(result)
  } else {
    result <- new_keyed_df(result, new_key_cols)
  }
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr mutate
#' @export
mutate.keyed_df <- function(.data, ...) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()

  if (all(key_cols %in% names(result))) {
    check_key_still_unique(result, .data, key_cols)
    result <- new_keyed_df(result, key_cols)
  } else {
    result <- as_unkeyed_tibble(result)
  }
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr arrange
#' @export
arrange.keyed_df <- function(.data, ..., .by_group = FALSE) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()
  result <- new_keyed_df(result, key_cols)
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr rename
#' @export
rename.keyed_df <- function(.data, ...) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()
  result <- new_keyed_df(result, renamed_key_cols(.data, result, key_cols))
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr rename_with
#' @export
rename_with.keyed_df <- function(.data, .fn, .cols = dplyr::everything(), ...) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  # `.cols` is a tidy-select expression, which NextMethod() cannot forward
  result <- dplyr::rename_with(unkey(.data), .fn, .cols = {{ .cols }}, ...)
  result <- new_keyed_df(result, renamed_key_cols(.data, result, key_cols))
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr summarise summarize
#' @export
summarise.keyed_df <- function(.data, ..., .groups = NULL) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()

  groups <- dplyr::group_vars(.data)
  if (length(groups) > 0 && setequal(groups, key_cols)) {
    result <- rekey_if_unique(result, key_cols)
  } else {
    result <- tibble::as_tibble(result)
  }
  apply_snapshot_state(result, state)
}

#' @export
summarize.keyed_df <- summarise.keyed_df

#' @importFrom dplyr slice
#' @export
slice.keyed_df <- function(.data, ..., .preserve = FALSE) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()

  # Selecting a row more than once duplicates its key
  check_key_still_unique(result, .data, key_cols)

  result <- new_keyed_df(result, key_cols)
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr distinct
#' @export
distinct.keyed_df <- function(.data, ..., .keep_all = FALSE) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()
  result <- rekey_if_unique(result, key_cols)
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr group_by
#' @export
group_by.keyed_df <- function(.data, ..., .add = FALSE, .drop = TRUE) {
  state <- capture_snapshot_state(.data)
  .data <- state$data
  key_cols <- get_key_cols(.data)
  result <- NextMethod()

  if (all(key_cols %in% names(result))) {
    attr(result, "keyed_cols") <- key_cols
    class(result) <- unique(c("keyed_df", class(result)))
  }
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr rowwise
#' @export
rowwise.keyed_df <- function(data, ...) {
  state <- capture_snapshot_state(data)
  data <- state$data
  key_cols <- get_key_cols(data)
  result <- NextMethod()
  result <- rekey_if_present(result, key_cols)
  apply_snapshot_state(result, state)
}

#' @importFrom dplyr ungroup
#' @export
ungroup.keyed_df <- function(x, ...) {
  state <- capture_snapshot_state(x)
  x <- state$data
  key_cols <- get_key_cols(x)
  result <- NextMethod()
  result <- rekey_if_present(result, key_cols)
  apply_snapshot_state(result, state)
}


# Bind operations --------------------------------------------------------------

#' Bind rows of keyed data frames
#'
#' Bind keyed data frames
#'
#' Wrapper for [dplyr::bind_rows()] that attempts to preserve key metadata.
#'
#' @param ... Data frames to bind.
#' @param .id Optional column name to identify source.
#'
#' @return A keyed data frame if key is preserved and unique, otherwise tibble.
#'
#' @export
bind_keyed <- function(..., .id = NULL) {
  dfs <- list(...)

  # Get key from first keyed_df
  key_cols <- NULL
  for (df in dfs) {
    if (has_key(df)) {
      key_cols <- get_key_cols(df)
      break
    }
  }

  result <- dplyr::bind_rows(lapply(dfs, unkey), .id = .id)

  if (!is.null(key_cols) && all(key_cols %in% names(result))) {
    # Check uniqueness after bind
    n_unique <- vctrs::vec_unique_count(result[key_cols])
    if (n_unique != nrow(result)) {
      abort(c(
        "Key is not unique after binding.",
        i = "Use `unkey()` on inputs first if you intend to break uniqueness."
      ))
    }
    new_keyed_df(result, key_cols)
  } else {
    result
  }
}
