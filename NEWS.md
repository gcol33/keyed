# keyed (development version)

## New Features

* `key()`, `lock_unique()`, `lock_no_na()`, `lock_coverage()`, `make_id()` and
  `find_duplicates()` select columns with tidy-select: strings
  (`key(df, "id")`), `all_of()` with a character vector, and helpers such as
  `starts_with()` work next to bare names.

* `[` method for keyed data frames: the result stays keyed while it holds
  every key column, and selecting a row more than once is an error.

## Bug Fixes

* Duplicated keys are detected when the number of rows is unchanged, as in
  `slice_sample(df, n = nrow(df), replace = TRUE)`, `df[c(1, 1, 2), ]` or an
  `inner_join()` that drops one row and matches another twice. A bootstrap
  resample of keyed data therefore needs `unkey()` first, whatever its size.

* `select(df, new_id = id)` keeps the key under its new name. It used to warn
  that the key column was removed.

* The header of a grouped keyed data frame shows the `Groups:` line.

* The documentation of `add_id()` describes the IDs as random; it used to
  state that they were computed from the row content.

* `stamp()` on data that is already in the snapshot cache no longer evicts
  another snapshot when the cache is full.

* `find_duplicates()` handles data with a column named `.n`: that column is
  kept and the count goes into `.nn`, with a message. On grouped data it
  searches the whole data frame instead of each group, and without duplicates
  it returns zero rows with all columns.

* `diagnose_join()` resolves `by` the same way with and without joinspy. With
  joinspy installed, `by = NULL` reported no matches and `join_by()` was an
  error. A list with the elements `x` and `y` is accepted as in the dplyr
  joins, and any other kind of `by` is an error that names what was passed.

* `diagnose_join(use_joinspy = FALSE)` names both join columns and their types
  when the types are incompatible.

* `lock_coverage()` reports a numeric `NA` threshold (`NA_real_`,
  `NA_integer_`) as invalid. It used to fail with "missing value where
  TRUE/FALSE needed".

* `rowwise()` on keyed data keeps the key, and the verbs that follow keep both
  the key and the row-by-row evaluation. `key()` on rowwise data no longer
  removes the rowwise grouping.

* `summarise()` on grouped keyed data returns the grouping that dplyr returns:
  after `group_by(g, h)` the result stays grouped by `g`, and `.groups` is
  respected. It used to be ungrouped.

# keyed 0.2.0

## New Features

* `stamp()` replaces `commit_keyed()` for snapshot creation. `commit_keyed()`
  is deprecated with a lifecycle warning.

* `diff()` method for keyed data frames: cell-level comparison using key
  columns to align rows. Reports added, removed, and modified rows with
  per-column change detail.

* `watch()` / `unwatch()`: Mark keyed data frames as "watched" so dplyr verbs
  auto-stamp before executing. Turns drift detection from a manual ceremony
  into an automatic safety net.

* `check_drift()` now returns cell-level reports. When both the snapshot and
  current data are keyed with the same key columns, the drift report includes
  a full `keyed_diff` with per-column change detail. Falls back to structural
  comparison (row count, columns) when keys differ or are lost.

* `stamp()` gains a `.silent` parameter for suppressing cli output during
  auto-stamping.

* `list_snapshots()` gains a `size_mb` column showing memory usage per snapshot.

* `compare_structure()`, `compare_keys()`: structural comparison helpers.

## Breaking Changes

* Renamed `commit_keyed()` to `stamp()`. The old name is soft-deprecated.

## Internal Changes

* Snapshot cache now stores full data frames (not just hashes), enabling
  cell-level drift comparison without re-reading source data.

* Cache reduced from 100 to 20 entries and adds a 100 MB soft memory cap.
  Eviction remains LRU-based but now considers both count and memory.

* All dplyr methods (`filter`, `mutate`, `select`, `arrange`, `rename`,
  `summarise`, `slice`, `distinct`, `group_by`, `ungroup`) now propagate
  snapshot references and watched state through transformations.

# keyed 0.1.1

## Breaking Changes

* Operations that break key uniqueness now **error** instead of warning.
  Previously, keyed would warn and silently remove the key. Now it stops
  with an error, requiring explicit `unkey()` to proceed. This prevents
  silent data corruption.

## Improvements

* Added Codecov integration for test coverage tracking
* Improved README with problem-solution framing and Row UUIDs section
* Added CONTRIBUTING.md with contribution guidelines
* Expanded test suite to 90%+ coverage
* Fixed `find_duplicates()` to work with keyed data that has duplicates

# keyed 0.1.0

## Initial Release

### Key Definition

* `key()` / `unkey()`: Define and remove keys from data frames
* `has_key()` / `get_key_cols()` / `key_is_valid()`: Query key status
* Keys survive dplyr transformations (filter, mutate, arrange, etc.)

### Assumption Checks

* `lock_unique()`: Verify column uniqueness
* `lock_no_na()`: Check for missing values
* `lock_complete()`: Ensure expected values are present
* `lock_coverage()`: Validate reference coverage
* `lock_nrow()`: Check row count bounds

### Join Diagnostics

* `diagnose_join()`: Analyze join cardinality before executing
* Optional integration with joinspy for enhanced diagnostics

### Row Identity

* `add_id()` / `remove_id()`: Add/remove stable UUIDs
* `has_id()` / `get_id()`: Query ID status
* `extend_id()`: Fill missing IDs after binding
* `make_id()`: Create composite IDs from columns
* `bind_id()`: Combine data with ID handling
* `check_id()` / `check_id_disjoint()`: Validate ID integrity
* `compare_ids()`: Detect lost/gained rows

### Drift Detection

* `commit_keyed()`: Commit reference snapshot
* `check_drift()`: Detect changes from snapshot
* `list_snapshots()` / `clear_snapshot()` / `clear_all_snapshots()`: Manage snapshots

### Diagnostics

* `key_status()`: Quick status summary
* `summary.keyed_df()`: Detailed summary method
* `compare_structure()`: Compare schema between data frames
* `compare_keys()`: Compare key values between datasets
* `find_duplicates()`: Locate duplicate key values
