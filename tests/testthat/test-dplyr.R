test_that("filter preserves key", {
  df <- key(data.frame(id = 1:5, x = 1:5), id)
  result <- dplyr::filter(df, id > 2)

  expect_s3_class(result, "keyed_df")
  expect_equal(get_key_cols(result), "id")
  expect_equal(nrow(result), 3)
})

test_that("select preserves key when key columns kept", {
  df <- key(data.frame(id = 1:3, x = 1:3, y = 4:6), id)
  result <- dplyr::select(df, id, x)

  expect_s3_class(result, "keyed_df")
  expect_equal(get_key_cols(result), "id")
})

test_that("select warns when key column dropped", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  expect_warning(result <- dplyr::select(df, x), "Key column")
  expect_false(has_key(result))
})

test_that("mutate preserves key", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  result <- dplyr::mutate(df, y = x * 2)

  expect_s3_class(result, "keyed_df")
  expect_equal(get_key_cols(result), "id")
})

test_that("mutate errors when key becomes non-unique", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  expect_error(dplyr::mutate(df, id = 1), "no longer unique")
})

test_that("arrange preserves key", {
  df <- key(data.frame(id = c(3, 1, 2), x = c("c", "a", "b")), id)
  result <- dplyr::arrange(df, id)

  expect_s3_class(result, "keyed_df")
  expect_equal(result$id, c(1, 2, 3))
})

test_that("rename updates key column name", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  result <- dplyr::rename(df, new_id = id)

  expect_s3_class(result, "keyed_df")
  expect_equal(get_key_cols(result), "new_id")
})

test_that("summarise degrades to tibble", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  result <- dplyr::summarise(df, total = sum(x))

  expect_false(has_key(result))
})

test_that("summarise preserves key when grouped by key", {
  df <- suppressWarnings(key(data.frame(id = c(1, 1, 2), x = 1:3), id))
  df <- dplyr::group_by(df, id)
  result <- dplyr::summarise(df, total = sum(x))

  expect_s3_class(result, "keyed_df")
  expect_equal(get_key_cols(result), "id")
})

test_that("slice preserves key", {
  df <- key(data.frame(id = 1:5, x = 1:5), id)
  result <- dplyr::slice(df, 1:3)

  expect_s3_class(result, "keyed_df")
  expect_equal(nrow(result), 3)
})

test_that("distinct preserves key when still unique", {
  df <- key(data.frame(id = 1:3, x = c("a", "a", "b")), id)
  result <- dplyr::distinct(df)

  expect_s3_class(result, "keyed_df")
})

test_that("group_by preserves key", {
  df <- key(data.frame(id = 1:3, grp = c("a", "a", "b"), x = 1:3), id)
  result <- dplyr::group_by(df, grp)

  expect_true(has_key(result))
  expect_equal(get_key_cols(result), "id")
})

test_that("ungroup preserves key", {
  df <- key(data.frame(id = 1:3, grp = c("a", "a", "b"), x = 1:3), id)
  df <- dplyr::group_by(df, grp)
  result <- dplyr::ungroup(df)

  expect_s3_class(result, "keyed_df")
  expect_equal(get_key_cols(result), "id")
})

test_that("distinct on non-key column preserves key when unique", {
  df <- key(data.frame(id = c(1, 2, 3), x = c("a", "a", "b")), id)
  result <- dplyr::distinct(df, x, .keep_all = TRUE)

  # After distinct on x, only 2 rows remain with ids 1 and 3
  # Key should still be valid and unique
  expect_equal(nrow(result), 2)
})

test_that("bind_keyed combines keyed data frames", {
  df1 <- key(data.frame(id = 1:2, x = 1:2), id)
  df2 <- key(data.frame(id = 3:4, x = 3:4), id)
  result <- bind_keyed(df1, df2)

  expect_s3_class(result, "keyed_df")
  expect_equal(nrow(result), 4)
  expect_equal(get_key_cols(result), "id")
})

test_that("bind_keyed errors on non-unique keys", {
  df1 <- key(data.frame(id = 1:2, x = 1:2), id)
  df2 <- key(data.frame(id = 1:2, x = 3:4), id)

  expect_error(bind_keyed(df1, df2), "not unique")
})

test_that("bind_keyed works with unkeyed data", {
  df1 <- data.frame(id = 1:2, x = 1:2)
  df2 <- data.frame(id = 3:4, x = 3:4)
  result <- bind_keyed(df1, df2)

  expect_false(has_key(result))
  expect_equal(nrow(result), 4)
})

test_that("bind_keyed with .id parameter", {
  df1 <- key(data.frame(id = 1:2, x = 1:2), id)
  df2 <- key(data.frame(id = 3:4, x = 3:4), id)
  result <- bind_keyed(df1, df2, .id = "source")

  expect_true("source" %in% names(result))
})

test_that("mutate preserves key when key modified but still unique", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  result <- dplyr::mutate(df, id = id + 10)

  expect_s3_class(result, "keyed_df")
  expect_equal(result$id, c(11, 12, 13))
})

test_that("summarize alias works", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  result <- dplyr::summarize(df, total = sum(x))

  expect_false(has_key(result))
})

test_that("dplyr_reconstruct preserves key on simple operations", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  result <- df[1:2, ]

  expect_s3_class(result, "keyed_df")
})

test_that("transmute drops key when key column not included", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  # transmute keeps only the specified columns
  result <- dplyr::transmute(df, y = x * 2)

  # Key column 'id' was not included, so key should be gone
  expect_false("id" %in% names(result))
})

test_that("dplyr_reconstruct handles null key gracefully", {
  df <- data.frame(id = 1:3, x = 1:3)
  class(df) <- c("keyed_df", class(df))
  attr(df, "keyed_cols") <- NULL

  result <- dplyr::filter(df, id > 1)
  expect_s3_class(result, "tbl_df")
})

test_that("filter degrades when key column removed via subsetting", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  df$id <- NULL
  class(df) <- c("keyed_df", class(df))
  attr(df, "keyed_cols") <- "id"

  result <- dplyr::filter(df, x > 1)
  expect_s3_class(result, "tbl_df")
})

test_that("rename preserves key for non-key columns", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  result <- dplyr::rename(df, y = x)

  expect_s3_class(result, "keyed_df")
  expect_equal(get_key_cols(result), "id")
  expect_true("y" %in% names(result))
})

test_that("select with everything() preserves key", {
  df <- key(data.frame(id = 1:3, x = 1:3), id)
  result <- dplyr::select(df, dplyr::everything())

  expect_s3_class(result, "keyed_df")
  expect_equal(get_key_cols(result), "id")
})

test_that("rename updates the key for string, position and all_of() selections", {
  df <- key(data.frame(id = 1:3, x = c("a", "b", "c")), id)

  by_string <- dplyr::rename(df, new_id = "id")
  by_position <- dplyr::rename(df, new_id = 1)
  by_all_of <- dplyr::rename(df, dplyr::all_of(c(new_id = "id")))

  expect_equal(get_key_cols(by_string), "new_id")
  expect_equal(get_key_cols(by_position), "new_id")
  expect_equal(get_key_cols(by_all_of), "new_id")
  expect_true(key_is_valid(by_string))
})

test_that("rename_with updates the key column name", {
  df <- key(data.frame(id = 1:3, grp = c("a", "a", "b"), x = 1:3), id, grp)

  result <- dplyr::rename_with(df, toupper)

  expect_equal(get_key_cols(result), c("ID", "GRP"))
  expect_true(key_is_valid(result))

  expect_no_warning(partial <- dplyr::rename_with(df, toupper, .cols = x))
  expect_equal(names(partial), c("id", "grp", "X"))
  expect_equal(get_key_cols(partial), c("id", "grp"))

  starts <- dplyr::rename_with(df, toupper, .cols = dplyr::starts_with("i"))
  expect_equal(get_key_cols(starts), c("ID", "grp"))
})

test_that("verbs on a grouped keyed data frame keep the grouping", {
  df <- key(data.frame(id = 1:4, g = c("a", "a", "b", "b"), x = c(1, 2, 3, 4)), id)
  grouped <- dplyr::group_by(df, g)

  mutated <- dplyr::mutate(grouped, m = mean(x))
  expect_equal(dplyr::group_vars(mutated), "g")
  expect_true(has_key(mutated))
  expect_equal(dplyr::mutate(mutated, m2 = mean(x))$m2, c(1.5, 1.5, 3.5, 3.5))

  arranged <- dplyr::arrange(grouped, dplyr::desc(x))
  expect_equal(dplyr::group_vars(arranged), "g")
  expect_equal(dplyr::summarise(arranged, n = dplyr::n())$n, c(2L, 2L))

  filtered <- dplyr::filter(grouped, x > 1)
  expect_equal(dplyr::group_vars(filtered), "g")
  expect_equal(dplyr::summarise(filtered, s = sum(x))$s, c(2, 7))

  sliced <- dplyr::slice(grouped, 1)
  expect_equal(dplyr::group_vars(sliced), "g")
  expect_equal(sliced$id, c(1L, 3L))

  selected <- dplyr::select(grouped, id, g)
  expect_equal(dplyr::group_vars(selected), "g")
  expect_true(has_key(selected))

  ungrouped <- dplyr::ungroup(mutated)
  expect_equal(dplyr::group_vars(ungrouped), character())
  expect_true(has_key(ungrouped))
})

test_that("slice errors when a row is selected more than once", {
  df <- key(data.frame(id = 1:3, x = c("a", "b", "c")), id)

  expect_error(dplyr::slice(df, c(1, 1)), "no longer unique")
  expect_error(dplyr::slice(df, c(1, 1, 2)), "no longer unique")
  expect_equal(dplyr::slice(df, c(3, 1))$id, c(3L, 1L))
})

test_that("rename keeps the name of a key column that is absent from the data", {
  df <- key(data.frame(id = 1:3, x = c("a", "b", "c")), id)
  df$id <- NULL

  expect_equal(get_key_cols(dplyr::rename(df, y = x)), "id")
  expect_equal(get_key_cols(dplyr::rename_with(df, toupper)), "id")
})

test_that("row selection at unchanged row count rejects duplicated keys", {
  df <- key(data.frame(id = 1:3, g = c("a", "a", "b"), x = 4:6), id)

  set.seed(1)
  idx <- sample.int(3, 3, replace = TRUE)
  expect_true(anyDuplicated(idx) > 0)
  set.seed(1)
  expect_error(
    dplyr::slice_sample(df, n = 3, replace = TRUE),
    "no longer unique"
  )

  # One row lost and one matched twice leaves the row count unchanged
  other <- data.frame(id = c(1L, 1L, 2L), z = 1:3)
  expect_error(dplyr::inner_join(df, other, by = "id"), "no longer unique")

  expect_true(has_key(dplyr::slice_sample(df, n = 3)))
  expect_true(has_key(dplyr::arrange(df, dplyr::desc(id))))
  expect_true(has_key(dplyr::mutate(df, x = x + 1)))
  expect_error(dplyr::mutate(df, id = c(1L, 1L, 2L)), "no longer unique")
})

test_that("grouped keyed data rejects duplicated keys at unchanged row count", {
  df <- key(data.frame(id = 1:4, g = c("a", "a", "b", "b")), id)
  gd <- dplyr::group_by(df, g)

  expect_error(dplyr::slice(gd, c(1, 1)), "no longer unique")
  expect_error(dplyr::mutate(gd, id = 1L), "no longer unique")
})

test_that("select() follows a renamed key column", {
  df <- key(data.frame(id = 1:3, year = 2001:2003, x = c("a", "b", "c")), id, year)

  expect_no_warning(result <- dplyr::select(df, new_id = id, year, x))
  expect_equal(get_key_cols(result), c("new_id", "year"))
  expect_equal(names(result), c("new_id", "year", "x"))

  expect_no_warning(result <- dplyr::select(df, x, yr = year, id))
  expect_equal(get_key_cols(result), c("id", "yr"))
})

test_that("select() reports a key column replaced by another column", {
  df <- key(data.frame(id = 1:3, x = c("a", "b", "c")), id)

  expect_warning(result <- dplyr::select(df, id = x), "Key column")
  expect_false(has_key(result))
})

test_that("select() on grouped keyed data keeps a key that is a grouping column", {
  df <- key(data.frame(id = 1:3, g = c("a", "b", "c"), x = 4:6), g)
  gd <- dplyr::group_by(df, g)

  suppressMessages(result <- dplyr::select(gd, x))
  expect_equal(get_key_cols(result), "g")

  result <- dplyr::select(gd, grp = g, x)
  expect_equal(get_key_cols(result), "grp")
  expect_equal(dplyr::group_vars(result), "grp")
})

test_that("keyed data can be bootstrapped after unkey()", {
  df <- key(data.frame(id = 1:3, x = 4:6), id)

  for (n in c(2, 3, 5)) {
    # Two draws of the first row, then the others
    idx <- rep_len(c(1, 1, 2, 3), n)
    expect_error(dplyr::slice(df, idx), "unkey")
    expect_equal(dplyr::slice(unkey(df), idx)$id, idx)
  }

  set.seed(1)
  boot <- dplyr::slice_sample(unkey(df), prop = 1, replace = TRUE)
  expect_true(anyDuplicated(boot$id) > 0)
  expect_false(has_key(boot))
})

test_that("rowwise() keeps the key through the following verbs", {
  plain <- tibble::tibble(id = 1:3, g = c(1, 1, 2), a = c(1, 5, 3), b = c(4, 2, 6))
  df <- key(plain, id)
  rw <- dplyr::rowwise(df)
  rw_plain <- dplyr::rowwise(plain)

  verbs <- list(
    identity,
    function(d) dplyr::mutate(d, m = max(a, b)),
    function(d) dplyr::filter(d, max(a, b) > 4),
    function(d) dplyr::arrange(d, dplyr::desc(a)),
    function(d) dplyr::select(d, id, a),
    function(d) dplyr::rename(d, z = a),
    function(d) dplyr::rename_with(d, toupper, .cols = a),
    function(d) dplyr::slice(d, 1),
    function(d) dplyr::distinct(d, id, .keep_all = TRUE),
    function(d) d[2:3, ]
  )
  for (verb in verbs) {
    result <- verb(rw)
    expect_equal(get_key_cols(result), "id")
    expect_s3_class(result, "rowwise_df")
    expect_equal(unkey(result), verb(rw_plain))
  }

  ungrouped <- dplyr::ungroup(rw)
  expect_equal(get_key_cols(ungrouped), "id")
  expect_false(inherits(ungrouped, "rowwise_df"))

  regrouped <- dplyr::group_by(rw, g)
  expect_equal(get_key_cols(regrouped), "id")
  expect_equal(dplyr::group_vars(regrouped), "g")

  expect_error(dplyr::mutate(rw, id = 1L), "no longer unique")
})

test_that("rowwise() with id columns and on grouped keyed data", {
  df <- key(tibble::tibble(id = 1:3, g = c(1, 1, 2), x = 1:3), id)

  by_id <- dplyr::rowwise(df, id)
  expect_equal(dplyr::group_vars(by_id), "id")
  result <- dplyr::summarise(by_id, s = sum(x), .groups = "keep")
  expect_equal(get_key_cols(result), "id")

  from_grouped <- dplyr::rowwise(dplyr::group_by(df, g))
  expect_equal(get_key_cols(from_grouped), "id")
  expect_equal(dplyr::group_vars(from_grouped), "g")
})

test_that("key() keeps rowwise data rowwise", {
  df <- key(dplyr::rowwise(tibble::tibble(id = 1:2, a = 1:2, b = 4:3)), id)
  expect_equal(dplyr::mutate(df, m = max(a, b))$m, c(4L, 3L))
})

test_that("rowwise() keeps the snapshot reference and the watched state", {
  df <- watch(key(tibble::tibble(id = 1:2, x = 1:2), id))
  rw <- dplyr::rowwise(df)
  expect_true(isTRUE(attr(rw, "keyed_watched")))
  expect_false(is.null(attr(rw, "keyed_snapshot_ref")))
})

test_that("summarise() on grouped keyed data groups its result as dplyr does", {
  plain <- tibble::tibble(
    id = 1:4, g = c(1, 1, 2, 2), h = c(1, 2, 1, 1), x = 1:4
  )
  gd <- dplyr::group_by(key(plain, id), g, h)
  gd_plain <- dplyr::group_by(plain, g, h)

  for (groups in c("drop_last", "drop", "keep", "rowwise")) {
    result <- dplyr::summarise(gd, s = sum(x), .groups = groups)
    expect_identical(
      result,
      dplyr::summarise(gd_plain, s = sum(x), .groups = groups)
    )
    expect_false(has_key(result))
  }
})

test_that("summarise() by the key columns keeps the key and the groups", {
  plain <- tibble::tibble(a = c(1, 1, 2), b = c(1, 2, 1), x = 1:3)
  gd <- dplyr::group_by(key(plain, a, b), a, b)

  result <- dplyr::summarise(gd, s = sum(x), .groups = "drop_last")
  expect_equal(get_key_cols(result), c("a", "b"))
  expect_equal(dplyr::group_vars(result), "a")
})
