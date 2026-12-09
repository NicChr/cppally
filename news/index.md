# Changelog

## cppally 1.3.0

CRAN release: 2026-12-08

### Bug fixes

- Fixed a bug where `str_paste()` and `str_collapse()` would garble
  latin1 strings (and native strings in a non-UTF-8 session) by copying
  their bytes directly into a UTF-8 marked `r_str`. They are now
  translated to UTF-8 first.

### Breaking changes

- `roll` has been changed from an `enum` to an `enum class`. Values must
  be qualified (e.g. `roll::away`) and will not implicitly convert to
  plain integer types like `int`.

- `r_psxct` is now timezone aware. Previously all date-times were
  treated as UTC. Now date-times can be handled in other timezones (from
  IANA tzdb). Any operation that requires a clock time (e.g. `hour()`)
  may return a different result than before.

- A missing “tzone” attribute used to mean UTC, it now means the session
  timezone.

- An unrecognised timezone now results in `NA` instead of being treated
  as UTC.

### Other changes

- Minimum R dependency has been lowered from R 4.5.0 to R 4.3.0.

### New features

- Timezone handling (see Timezones)

- Registering functions with default arguments (see Default arguments)

- Strings are now compared by their text across the API (see
  Encoding-aware strings)

- New `r_date` and `r_psxct` member `quarter()`

- New function `floor_div()` to mimic R’s `%/%` operator

### Improvements

- [`cpp_source()`](https://nicchr.github.io/cppally/reference/cpp_source.md)
  now runs `[[cppally::init]]` calls when the code is loaded.

- Better `NaN` preservation in double arithmetic,
  e.g. `r_dbl::nan() / 2` = `r_dbl::nan()`

- The year/month/day/hour/minute/second constructor for `r_psxct()` now
  defaults hour, minute and second to 0. E.g. `r_psxct(2026, 1, 1)` is
  2026-01-01 00:00:00 UTC.

### Timezones

cppally now supports timezone handling with date-times (`r_psxct`).

#### Timezone data

The IANA timezone database 2026f is embedded and compressed in
`tzdata.h`. Each cppally version ships with a **fixed** IANA timezone
database, which may differ from R’s, though in practice this is unlikely
to matter.

Newer timezone database versions may be released with newer versions of
cppally.

#### Opting out of the timezone database

Packages that do not need date-times or only need UTC can opt out with
[`cppally::use_without_tzdb()`](https://nicchr.github.io/cppally/reference/use_without_tzdb.md),
a function that defines the `CPPALLY_WITHOUT_TZDB` flag. This can speed
up compilation and reduce binary sizes. With this flag enabled,
everything works the same except for non-UTC clock times, e.g. `hour()`
on an `r_psxct` with timezone `"Europe/London"` returns `NA`.

#### Ambiguous and non-existent clock times

Ambiguous and non-existent clock times produce `NA` by default (except
when rounding). Specify a `roll` option to either `on_impossible` or
`on_ambiguous` to handle these.

New option `roll::boundary` that rolls to the start of the interval
after the transition (start of next month or new UTC offset).

For example,
`r_psxct(2026, 1, 30, 12, 0, 0).add<"months">(1, roll::boundary)` (30
Jan noon) returns `r_psxct(2026, 3, 1, 0, 0, 0)` (1 Mar midnight),
whereas `r_psxct(2026, 1, 30, 12, 0, 0).add<"months">(1, roll::forward)`
returns `r_psxct(2026, 3, 1, 12, 0, 0)` (1 Mar noon), preserving the
time of day.

New option `roll::offset` that uses the original date-time’s UTC offset
to resolve ambiguous and non-existent date-times. For example, consider
calling `using_clock()` with `on_ambiguous = roll::offset` on a
date-time with offset BST. If the operation lands in an ambiguous DST
overlap, `roll::offset` resolves to the BST reading of that clock time.
Likewise if the date-time started in GMT and the clock operation landed
in the overlap, it resolves to the GMT reading. If neither side of the
overlap contains the original offset, then `NA` is returned.

#### Rounding date-times

[`floor()`](https://rdrr.io/r/base/Round.html),
[`ceiling()`](https://rdrr.io/r/base/Round.html) and
[`round()`](https://rdrr.io/r/base/Round.html) always round the clock
time. Ambiguous and non-existent times are handled automatically, so
`NA` is **not returned** in these cases.

- In a gap (non-existent date-time): roll to the transition boundary.
- In an overlap (ambiguous date-time): sub-day units (smaller than a
  day) keep the UTC offset of the pre-rounded date-time. Days and larger
  units use the first occurrence.

``` cpp
// Clocks go back at 2AM BST, so 1am happens twice that day
r_psxct first_130 = r_psxct(2024, 10, 27, 0, 30, 0.0).with_tzone("Europe/London");  // 01:30 BST
r_psxct second_130 = r_psxct(2024, 10, 27, 1, 30, 0.0).with_tzone("Europe/London"); // 01:30 GMT

first_130.floor<"hours">()  // 2024-10-27 01:00:00 BST
second_130.floor<"hours">() // 2024-10-27 01:00:00 GMT

// Havana's clocks go back an hour at 01:00 CDT, so midnight happens twice that day
r_psxct havana_noon = r_psxct(2024, 11, 3, 17, 0, 0.0).with_tzone("America/Havana"); // 12:00 CST
havana_noon.floor<"days">() // 2024-11-03 00:00:00 CDT, the first midnight
```

#### New `r_psxct` members

- `tzone()` - Returns the timezone as a C string (`const char*`)
- `is_utc()` - Returns whether the timezone is UTC
- `utc_offset()` - Returns the UTC offset in seconds
- `offset_abbrev()` - Returns the abbreviation of the UTC offset in
  effect (e.g. BST, GMT, etc.)
- `with_tzone()` - Same UTC time, new timezone
- `replace_tzone()` - Same clock time, new timezone (usually a different
  UTC time)
- `using_clock()` - Apply a function to the clock time
- `session_tzone()` - Current session timezone
- `is_valid_tzone()` - Checks if timezone is valid
- `is_dst()` - Checks if the date-time is in Daylight Saving Time

#### `timeline`

New `enum class timeline`, an optional template argument of `add<>` and
`time_diff<>`, with three options:

- `timeline::automatic`: Chooses `stopwatch` (seconds-based) for sub-day
  units, otherwise `clock` (clock time)
- `timeline::clock`: Uses clock time for time arithmetic, which
  sometimes produces ambiguous or non-existent results
- `timeline::stopwatch`: Shifts date-times by elapsed seconds, avoiding
  ambiguous and non-existent results. Units have a fixed number of
  seconds (e.g. months are 2629746 seconds).

`timeline::automatic` is the default and doesn’t need to be specified.

``` cpp
x.add<"hours">(1)   // time moves forward by 3600 seconds
x.add<"months">(1)  // clock moves forward by 1 month
```

`timeline` options can be specified to override the default if wanted.

``` cpp
x.add<"hours", timeline::clock>(1);              // clock moves forward 1 hour
x.add<"hours", timeline::stopwatch>(1)           // time moves forward by 3600 seconds

x.add<"months", timeline::clock>(1)              // clock moves forward 1 month
x.add<"months", timeline::stopwatch>(1)          // time moves forward by 2629746 seconds
```

This distinction mostly matters at DST transitions, like when the clocks
move forward:

``` cpp
// Clocks go forward at 1AM, from GMT to BST
r_psxct before_gap(2024, 3, 31, 0, 30, 0.0, "Europe/London");

before_gap.add<"hours", timeline::stopwatch>(1) // 2024-03-31 02:30:00 BST
before_gap.add<"hours", timeline::clock>(1)     // NA because 2024-03-31 01:30:00 doesn't exist
```

or backward:

``` cpp
// Clocks go backward at 2AM, from BST to GMT
r_psxct before_overlap(2024, 10, 27, 0, 30, 0.0, "Europe/London");

before_overlap.add<"hours", timeline::stopwatch>(1) // 2024-10-27 01:30:00 BST
before_overlap.add<"hours", timeline::stopwatch>(2) // 2024-10-27 01:30:00 GMT
before_overlap.add<"hours", timeline::clock>(1)     // NA because 2024-10-27 01:30:00 is ambiguous
```

Impossible and ambiguous date-times can be handled by choosing a `roll`
option.

``` cpp
before_gap.add<"hours", timeline::clock>(1, /*on_impossible=*/ roll::forward, /*on_ambiguous=*/ roll::forward); // 2024-03-31 02:30:00 BST
before_gap.add<"hours", timeline::clock>(1, /*on_impossible=*/ roll::backward, /*on_ambiguous=*/ roll::backward); // 2024-03-31 00:30:00 GMT
```

The `stopwatch` option always uses seconds, so time units are expressed
as an average number of seconds based on the Gregorian calendar. This
results in years and months being 31556952 and 31556952/12 seconds long
respectively.

``` cpp
r_psxct year_start(2026, 1, 1, 0, 0, 0);
year_start.add<"years">(1);                          // 2027-01-01 UTC
year_start.add<"years", timeline::stopwatch>(1);     // 2027-01-01 05:49:12 UTC
```

Users of the R package lubridate might be surprised to find a small
difference in the number of seconds in an average month. A lubridate
duration month `lubridate::dmonths(1)` is 2629800 seconds whereas a
cppally stopwatch month is 2629746 seconds. lubridate uses the Julian
calendar (365.25 days/year) for `dmonths()` and `dyears()`, whereas
cppally uses the Gregorian calendar (365.2425 days/year), which also
matches `std::chrono::months` and `std::chrono::years`.

#### Date-time comparisons

`==` and [`identical()`](https://rdrr.io/r/base/identical.html) compare
UTC time as before, so an `r_psxct` in one timezone is identical to an
`r_psxct` in a different timezone, provided they have the same UTC time.

#### Core attributes

- New `r_vec` member `copy_core_attrs_from`. This copies the attributes
  of a vector that make up its identity. Currently, this is “tzone” for
  date-time vectors (`r_vec<r_psxct>`), and “class” for Date vectors
  (`r_vec<r_date>`), date-time vectors (`r_vec<r_psxct>`), and 64-bit
  integer vectors (`r_vec<r_int64>`). Since class is fixed by the C++
  type, in practice this only copies “tzone” between date-time vectors.
  For all other types it’s a no-op, making it safe to call in generic
  code.

### Default arguments

Registering C++ functions to R with default arguments is now supported.

``` cpp
#include <cppally.hpp>
using namespace cppally;

[[cppally::register]]
r_dbl cpp_sum(r_vec<r_dbl> x, bool na_rm = true){
  return sum(x, /*na_rm=*/ na_rm);
}
```

Generated R function

``` r

cpp_sum
function(x, na_rm = TRUE) {
  .Call(`_mypkg_cpp_sum`, x, na_rm)
}
```

This is useful because the generated R function already has the `na_rm`
default value as part of the signature, so we don’t have to go through
the hassle of writing an extra wrapper on top to have that default
argument.

``` r
cpp_sum(c(1, NA, 2, 3)) # na_rm = TRUE by default
[1] 6
cpp_sum(c(1, NA, 2, 3), na_rm = FALSE)
[1] NA
```

Many C++ constants can become R defaults, including `r_null`, literals
(logical, numeric, string), and `NA` values.

``` cpp
[[cppally::register]]
r_lgl foo(r_lgl x = r_lgl(true), bool y = false, r_lgl z = na<r_lgl>()){
    return x || y || z;
}
[[cppally::register]]
r_dbl bar(double x = 1, r_dbl y = r_dbl(-1)){
    return x + y;
}
[[cppally::register]]
r_str foobar(r_str x = r_str("default_string")){
    return x;
}
```

R-registered functions with R-mapped defaults

``` r
foo
function(x = TRUE, y = FALSE, z = NA) {
  .Call(`_mypkg_foo`, x, y, z)
}
foo()
[1] TRUE
bar
function(x = 1L, y = -1) {
  .Call(`_mypkg_bar`, x, y)
}
bar()
[1] 0
foobar
function(x = "default_string") {
  .Call(`_mypkg_foobar`, x)
}
foobar()
[1] "default_string"
```

Example with a more complicated default argument:

``` cpp
[[cppally::register]]
r_lgl eq(r_dbl x, r_dbl y, r_dbl tol = sqrt(r_limits<r_dbl>::epsilon())){
  return abs(x - y) <= tol;
}
```

If the default argument can’t be mapped to an R equivalent, a small C++
routine is generated for it.

``` r

eq
function(x, y, tol = .Call(`_mypkg_eq_arg_tol`, cpp_default = "sqrt(r_limits<r_dbl>::epsilon())")) {
  .Call(`_mypkg_eq`, x, y, tol)
}
```

The default argument’s C++ expression is captured in the
[`.Call()`](https://rdrr.io/r/base/CallExternal.html) signature as the
`cpp_default` parameter:
`cpp_default = "sqrt(r_limits<r_dbl>::epsilon())"`. This parameter is
ignored by [`.Call()`](https://rdrr.io/r/base/CallExternal.html) and
only shows which C++ expression will be evaluated to generate the
default value.

``` r
eq(2, sqrt(2)^2) # `tol = sqrt(.Machine$double.eps)` by default
[1] TRUE
```

### Encoding-aware strings

Strings are now compared by their text (like base R). This means that
strings containing the same text are now equal even if their bytes
differ (e.g. Latin-1 “é” vs UTF-8 “é”).

- New `enum` class `str_encoding` with values `native`, `utf8`,
  `latin1`, `bytes` and `unsupported`.

- `==`, `!=` and [`identical()`](https://rdrr.io/r/base/identical.html)
  now compare string text. Previously they compared `CHARSXP` pointer
  addresses. This means that non-ASCII strings like `"é"` will be
  considered equal, whether they are encoded as Latin-1, native
  (unknown), or UTF-8.

- `<`, `<=`, `>`, and `>=` compare string text using the C-locale after
  trying to convert the text to UTF-8. Bytes-encoded strings are never
  converted to UTF-8, so these are always ordered after non-bytes
  strings. Bytes-encoded strings are compared to each other using their
  raw bytes.

- New `r_str` member function `needs_utf8_translation()` which returns
  `true` if `as_utf8()` were to perform a conversion if requested,
  i.e. it returns `true` if the bytes would change upon UTF-8
  conversion. For ASCII and bytes-encoded strings this is always
  `false`.

- New `r_str` member function `encoding()`.

- New `r_str` member function `with_encoding()` which changes the
  encoding label without changing the underlying raw bytes.

- New `r_str` member function `n_chars()` returns the number of
  characters (Unicode code points). It returns `r_int::na()`
  (`NA_integer_`) for `r_str::na()` (`NA_character_`). `n_chars()`
  errors for bytes-encoded strings.

- The `r_str` constructor from `const char*` now takes an optional
  `str_encoding`. The default is now explicitly `str_encoding::utf8`
  whereas before it was implicit.

- New `r_str` constructor from `std::string_view`.

- The underlying hash function for `r_str`/`r_str_view` now hashes text.
  Specifically it uses a pointer-based hash for ASCII strings (and
  `r_str::na()`), and a text-based hash for everything else.

- Functions like [`unique()`](https://rdrr.io/r/base/unique.html),
  [`match()`](https://bit64.r-lib.org/reference/bit64S3.html),
  `make_groups()`, and anything that uses hashing now treat strings with
  equal text as one unique value, consistent with cppally’s `r_str`
  operator `==`. On mixed-encoding strings, this can give fewer unique
  values than before. Unlike
  [`base::unique()`](https://rdrr.io/r/base/unique.html), text is
  compared even in the presence of bytes-encoded strings.

## cppally 1.2.1

CRAN release: 2026-11-06

- Fix CRAN check result vignette error related to a GC issue in
  `bench:::autoplot.bench_mark` + `tidyr:::unnest.data.frame`.

## cppally 1.2.0 (2026-11-05)

CRAN release: 2026-11-05

### Breaking changes

- `r_size_t` is now always `int64_t` on 64-bit platforms and so does not
  always align with R’s `R_xlen_t`.

- `r_sexp::length` has been fully deprecated and removed. Use
  [`cppally::length`](https://rdrr.io/r/base/length.html) for returning
  object length.

- Sequences no longer abort on overflow, but instead silently return
  `NA`.

- Removed `r_vec::subset` and `r_factors::subset` as they didn’t
  thematically fit in with the rest of the members. The free `subset`
  function is still available.

- Renamed `common_length` to `list_common_length`. `common_length` now
  accepts variadic inputs.

- Relocated various headers to and from the sugar folder.

- `r_factors` member functions `get_codes`, `set_codes`, and `new_codes`
  have been removed. The functionality of these can be achieved with the
  existing members.

- `as<r_str>(r_dbl::inf())` now returns title case `r_str("Inf")`
  instead of lower case `r_str("inf")`. Similarly
  `as<r_str>( -r_dbl::inf() )` returns `r_str("-Inf")`.

- C++ char types (except `const char*` and `unsigned char`) no longer
  satisfy `CastableToRScalar` and therefore cannot participate in R/C++
  function registration.

- Many `r_sexp`-based free functions have been removed and there are a
  few reasons for doing so. The first being that cppally didn’t provide
  a complete set of `r_sexp` free functions anyway, and so providing an
  incomplete set felt lackluster. Another reason is that removing these
  methods speeds up compilation and makes the API more lightweight and
  predictable. Users are now encouraged to write their own `r_sexp`
  methods as and when they require them.

- `r_sym::value_type` is now correctly `SEXP` and not `r_sexp`.

- The `preserve_ties` argument of
  [`order()`](https://bit64.r-lib.org/reference/bit64S3.html) is
  deprecated and ignored. Stable-sorting is now always used.

- Default arguments are now explicitly rejected (before they were
  quietly ignored). Default arguments will almost certainly be supported
  in the next release.

### Bug fixes

- Fixed a bug where matching on integer vectors with a non `NA`
  `nomatch` value would still return `NA`.

- Fixed a bug where getting `r_df` rows would return CHARSXP instead of
  STRSXP.

- Fixed a bug where `r_vec::apply` would throw a compiler error when
  called on lists and character vectors.

- Fixed a bug where the wrong OMP pragma was being used for non-SIMD
  parallel for loops.

- Fixed a bug where calling `set_attr()` on `r_df` or `r_factors` would
  produce a compiler error.

- Fixed a rare bug where copying `r_str` elements with `r_copy_n()`
  would let `CHARSXP` objects be prematurely garbage-collected.

- Setting attributes (using cppally) now preserves immutable attributes.
  This includes the `"Date"` class for `r_vector<r_date>`, the
  `"integer64"` class for `r_vector<r_int64>`, and the
  `c("POSIXct", "POSIXt")` class for `r_vector<r_psxct>`. `r_factors`
  now always keeps its levels as well.

### r_function

- New class `r_function` to safely call R functions from C++.

- New helper `pkg_env` to return the environment of a package, allowing
  users to easily retrieve functions from specific packages,
  e.g. `r_function("foo", pkg_env<"bar">())`.

### std::optional arguments

- Registering functions with optional arguments is now fully supported
  with `std::optional<T>`.

- R’s `NULL` when passed to C++ becomes `std::nullopt`, and vice versa:
  `std::nullopt` when passed to R becomes `NULL`.

- Previously only `r_vector<T>` supported optional arguments via `NULL`,
  but optional scalars are now supported, e.g. `std::optional<r_dbl>`.

- `std::optional` arguments default to `NULL` in the registered R
  function and so don’t need to be specified.

C++ function with optional arg:

``` cpp
[[cppally::register]]
r_dbl foo(r_dbl x, std::optional<r_dbl> y){
  if (y.has_value()){
    return x + y.value();
  } else {
    return x;
  }
}
```

This becomes the registered R function:

``` r

foo <- function(x, y = NULL) {
  .Call(`_package_foo`, x, y)
}
```

So both these are valid calls:

``` r

foo(100)
foo(100, 200)
```

### random_stream

- A new class `random_stream`, allowing one to use C++ random number
  generators, while preserving reproducibility from R’s seed. This means
  that numbers drawn from `random_stream` are reproducible via
  [`set.seed()`](https://rdrr.io/r/base/Random.html).

- `random_stream` is driven by xoshiro256++ (Blackman & Vigna) via the
  bundled Xoshiro-cpp library (Ryo Suzuki, MIT), rather than a
  `<random>` engine. It still models
  `std::uniform_random_bit_generator`, so it can be handed to `<random>`
  distributions and algorithms such as `std::shuffle`.

- Default-constructing a `random_stream` seeds it from R’s RNG (via two
  `unif_rand()` draws), so
  [`set.seed()`](https://rdrr.io/r/base/Random.html) still determines
  every draw, while R’s RNG state is only touched once per stream rather
  than once per draw.

- `random_stream` can also be constructed directly from a custom
  `uint64_t` seed, allowing the generation of random numbers without
  affecting R’s RNG state. This can be useful if you do not need
  reproducibility from R’s
  [`set.seed()`](https://rdrr.io/r/base/Random.html).

- `random_stream::split()` returns an independent child stream. Parallel
  code should build its streams up front via
  [`split()`](https://rdrr.io/r/base/split.html) before dispatching
  work.

- `random_stream::index` samples random indices in \[a, b\], allowing
  for fast sampling with replacement. It uses Lemire’s divisionless
  method (source: arXiv:1805.10941) along with a portable 128-bit
  multiply, provided by the ankerl library. This makes it fast and
  platform-agnostic, therefore results should be reproducible across
  platforms.

- `random_stream` also offers most of the same distributional random
  number generators that ‘stats’ offers, including `uniform()`,
  `normal()`, `exponential()`, and many more. While these will not
  produce identical numbers to ‘stats’ equivalents, their distributional
  properties are the same.

- `draw_from_r` must be used if one wishes to call scalar RNG functions
  from the R C API header ‘Random.h’.

### r_date & r_psxct

A new complete set of fast and parallelisable thread-safe member and
free functions for `r_date` and `r_psxct`, which respectively represent
R dates and date-times. Currently, all `r_date` and `r_psxct` member
functions are thread-safe except for `r_date::date_str()` and
`r_psxct::datetime_str()`.

- New field accessors like `year()`, `month()`, `week()`, `day()`,
  `hour()`, `minute()`, `second()`, `iso_week()` and `iso_year()`.

- New date arithmetic member template function `add<>`, allowing
  flexible addition with time units such as “years”, “months”, “weeks”,
  “days”, “hours”, “minutes”, and “seconds”.

- New date rounding member functions `floor`, `ceiling` and `round`.

- New static member functions `r_date::today()` and `r_psxct::now()` to
  get the current date or current time. `r_psxct::now()` returns the
  current time in fractional seconds to microsecond precision.

- New template function `time_diff<>` to calculate time differences
  between two dates or date-times.

#### Date and date-time arithmetic

To perform time arithmetic with dates and date-times, use `add<>`, e.g. 
`x.add<"days">(1)` adds 1 day to x, and `x.add<"months">(-3)` subtracts
3 months from x.

The `on_impossible_date` argument of `add<>` allows you to control how
to handle impossible dates that arise when performing month-based
arithmetic, e.g. 31 Jan + 1 month = ?

All `roll` options:

``` cpp
enum roll : uint8_t {
    none = 0,       // does not roll and impossible dates are returned as NA
    backward = 1,   // rolls backwards until the last day of the current month is reached
    forward = 2,    // rolls to first day of next month
    away = 3,       // rolls forward when adding and backward when subtracting
    nearest = 4     // rolls backward when adding and forward when subtracting
};
```

Sub-day units are accepted in both `r_date` and `r_psxct` arithmetic.
For `r_date` specifically, fractional dates are produced when using
sub-day units (such as “hours”) for date arithmetic.
`r_date::today().add<"hours">(12)` will produce a fractional date
representing noon of the current day and
`r_date::today().as_datetime().add<"hours">(12)` will produce a
date-time `r_psxct` also representing noon of the current day.

I would generally recommend against using sub-day units with `r_date`
and to use `r_psxct` if you ever need sub-day granularity.

To add sub-second units such as milliseconds and microseconds, simply
supply fractional seconds, e.g. `x.add<"seconds">(1.0/1000.0)` adds 1
millisecond to x. It’s worth noting that loss in floating-point
precision can occur when working with small microseconds, though this is
inherent in R’s `POSIXct` class as well.

#### Date and date-time rounding

To round dates and date-times, use member functions `floor`, `ceiling`
and `round`.

For example, `x.floor<"months">()` floors x to the start of the current
month. `x.ceiling<"months">()` advances x to the start of the next
month, unless it is already at the start of the month.

Rounding functions accept a `week_start` argument, which is only
relevant for rounding “weeks”. It follows the same convention as
`wday()`, where 1 is Monday and 7 is Sunday (the default). For example,
`x.floor<"weeks">()` floors x to the most recent past Sunday, whereas
`x.floor<"weeks">(1)` floors x to the most recent past Monday.

When the date is exactly at the midpoint between boundaries,
[`round()`](https://rdrr.io/r/base/Round.html) will floor the date, so
for example if we are rounding a date-time to the nearest day and the
time is at noon, the date-time gets floored to midnight on the same day.

#### Date and date-time differences

To calculate the time difference between two dates or date-times, use
`time_diff<>`.

For example, `time_diff<"months">(x, y)` calculates the difference in
months between x and y. If x and y do not share the same
day-of-the-month, then a fractional difference is returned. Use
[`cppally::floor()`](https://rdrr.io/r/base/Round.html) to floor the
result if you always need a whole difference.

To return time differences using `n` time unit periods (the default is
1), just pass it to the `n` argument,
e.g. `time_diff<"months">(x, y, /*n=*/ 3)` returns the difference in
quarters between x and y, and similarly
`time_diff<"days">(x, y, /*n=*/ 7)` is the same as
`time_diff<"weeks">(x, y)`.

For monthly time differences, sometimes impossible dates can arise when
either x or y has a day-of-the-month that is larger than the other’s
number of days in the month. While the default `time_diff<"months">()`
would return `NA`, we can control the internal impossible date rolling
with the `on_impossible_date` arg.

For example, assuming x is 31 Jan 2024 and y is 29 Feb 2024,
`time_diff<"months">(x, y, 1, roll::nearest)` rolls the impossible 31
Feb date back to 29th February, resulting in a difference of exactly 1
month. If we specified `roll::away` the date becomes 1st March instead,
giving a fractional answer that is slightly less than 1 month.

### Resizable vectors

cppally now supports resizable vectors for R versions \>= 4.6.0.

The R C API itself is still **experimental**, so the cppally API may
evolve with it.

To check whether resizable vectors are available, use this flag:

``` cpp
#ifdef CPPALLY_HAS_RESIZABLE_VECTORS
  // Do something with resizable vectors
#else
  // Do something with fixed vectors
#endif
```

To create a resizable vector, allocate an empty vector and set capacity
with `reserve()`.

``` cpp
r_vector<r_int> int_vec;
int_vec.reserve(100); // length = 0, capacity = 100
```

You can then resize the vector with `set_length()`.

``` cpp
int_vec.set_length(50); // length = 50, capacity = 100
```

Alternatively you can create a resizable vector upfront with the
`resizable{}` tag.

``` cpp
r_vector<r_int> int_vec(50, resizable{}, /*capacity=*/ 100); // length = 50, capacity = 100
```

Useful members for resizable vectors:

- `capacity()` - Total capacity which is always \>= length.
- `reserve()` - Reserve a capacity larger than current capacity (it
  never shrinks capacity).
- `set_capacity()` - Like `reserve()` but the capacity is allowed to
  shrink.
- `set_length()` - Resize vector in-place, reallocating if new length
  exceeds capacity.
- `push_back()` - Append value. Capacity automatically grows (2x) when
  full.
- `pop_back()` - Remove last value. Abort if vector is empty.
- `clear()` - Remove all elements while preserving capacity.
- `shrink_to_fit()` - Shrink capacity to match length.
- [`append()`](https://rdrr.io/r/base/append.html) - Append vector,
  increasing capacity if necessary.
- [`is_empty()`](https://rlang.r-lib.org/reference/is_empty.html) - Is
  vector empty (length == 0)?
- `front()` - First value of vector. Abort if vector is empty.
- `back()` - Last value of vector. Abort if vector is empty.

**Important:** Members that change the length or capacity will
automatically convert regular fixed vectors into resizable vectors.

A note on `r_vector::resize()`:

Unlike `std::vector::resize()`, `resize()` does not modify the vector.
It is an older member that always allocates a fresh vector. To resize
in-place, use `set_length()`. If the vector is shared elsewhere,
`set_length()` copies it first (regardless of `CPPALLY_COPY_ON_MODIFY`),
so other references are never affected.

### Improvements

- `cpp_source` now generates OpenMP flags by default, so its compiled
  functions can use both OpenMP SIMD vectorisation and multi-threaded
  execution (threads set via `set_threads()`).

- `cpp_source` gains the `openmp` argument.

- Integer multiplication overflow handling is now more portable.

- `r_sym` now constructs symbols from strings (`const char*`, `r_str`,
  `r_str_view`) under unwind protection, so R errors can no longer
  longjmp past C++ destructors.

- `r_lgl` construction from integers other than `int` is now a SFINAE
  error instead of an ambiguous constructor error.

- Speed improvements to logical operators of `r_lgl`.

- User-supplied `[[cppally::init]]` routines are now placed around
  try/catch blocks to catch C++ exceptions (or R errors which
  `cppally::abort()` converts into C++ exceptions).

- Sorting speed has been improved for both character vectors and numeric
  vectors. Sorting is faster for character vectors when there are a
  relatively high proportion of unique strings. Sorting is also
  dramatically faster for double vectors when all values in the vector
  are exact whole numbers.

- `groups` class members `starts()`, `counts()` now see substantial
  speed improvements when data are in group-sorted order. When sorted,
  `starts()` and `counts()` may perform a hybrid linear/exponential (or
  galloping) search. This new search strategy dramatically improves
  performance on large data with small numbers of groups. Time
  complexity now scales with the number of groups and not the size of
  data.

- `groups::order()` also sees speed improvements for unsorted data, due
  to the fact that it unconditionally applies a counting sort, without
  checking for `NA` values (since group IDs do not have `NA` values) or
  scanning the group IDs for their range, like
  [`cppally::order()`](https://bit64.r-lib.org/reference/bit64S3.html)
  generally (and correctly) does for other integer vectors. When data
  are already sorted it simply returns the sequence \[0, n - 1\] for n
  data points (as it did before).

- `n_unique` has been sped-up for integer vectors.

- Some algorithms now benefit from a cardinality estimate. For large
  inputs, an extended Chao estimator (<doi:10.1016/j.csda.2011.01.017>)
  is applied to a random sample of the data to choose a better initial
  reserve size for the hash maps involved. This improves performance on
  high-cardinality data, where it avoids repeatedly resizing the map as
  new keys are added.

- Algorithms that utilise hashing should now see speed improvements for
  strings in particular, as SEXP type checking is now skipped for
  hashing specifically.

- [`use_cppally()`](https://nicchr.github.io/cppally/reference/use_cppally.md)
  now includes the “\$(CXX_VISIBILITY)” Makevars flag, making dll symbol
  visibility hidden by default. This should have no effect on code
  written with cppally, though it may slightly improve compilation time.
  R/C++ registered functions are now registered with the R C API tag
  `attribute_hidden`.

- Auto-generated C++ code for R function registration now uses a tidier
  naming convention for generated lambda arguments in registered
  template functions. Previously “\_internal” was appended to each arg.
  Now “\_sexp” is appended, reducing visual bloat and conveying a more
  accurate meaning. This should have no backwards compatibility
  consequences as it simply renames the auto-generated lambda argument
  names on re-registration.

### Other new features

- New highly efficient stats function
  [`cppally::quantile()`](https://rdrr.io/r/stats/quantile.html), a C++
  implementation of R’s `stats:::quantile.default`.

- `r_vec<>` gains two new `initializer_list` constructors, one for
  constructing unnamed vectors, and another for constructing named
  vectors.

- New function `scalar_coerce`. Use this with `allow_lossy = true` if
  you want to return `NA` instead of an error on a completely lossy
  scalar coercion. For example, converting a letter string to a double
  (e.g. `as<r_dbl>(r_str("a"))`) always results in an error by default
  whereas `scalar_coerce<r_dbl>(r_str("a"), /*allow_lossy=*/ true)`
  returns `na<r_dbl>()`.

- New `copy` member for `r_vec`, `r_factors` and `r_df`. `copy` shallow
  copies the vector by creating a fresh copy of the atomic data, without
  deep copying lists or attributes, just like `Rf_shallow_duplicate`.

- New member `r_vec::materialise()`, a safe route to always materialise
  a (possibly ALTREP) vector if it hasn’t already been materialised.

- New member `r_vec::is_materialised()` to replace `materialised()`,
  which has been soft-deprecated.

- New template `make_vector`, an alias of `make_vec`.

- New by-group left-fold functional `reduce_by_group`, allowing for very
  efficient binary reductions by-group.

- New `r_sexp` visit helpers `visit_as` and `view_as`.

- New `r_str` member function `is_utf8` to check whether a string has
  valid UTF-8 encoding, which includes ASCII strings.

- New `r_str` member function `as_utf8` to convert a string to a UTF-8
  string. If the string is already a UTF-8 string, it is a no-op and
  simply returns the same `r_str`.

- `r_str` and `r_str_view` gain new member `n_bytes`, which returns the
  length of the string in bytes.

- `r_str` and `r_str_view` gain new member `is_ascii`, which checks if
  the string is valid ASCII.

- `r_sym` gains new static member `missing_symbol`, which returns R’s
  symbol for a missing argument.

- New class `string_literal` to facilitate compile-time string literal
  NTTP programming.

- New relational operators between `r_str_view` and `std::string_view`,
  allowing for comparing cppally strings to string literals, like:
  `r_str("A") == "A"`. `NA` strings return `NA`: `r_str::na() == "A"`.

- R function `cpp_eval` gains a new argument, `cppally_header`, allowing
  one to compile expressions using the optional light header
  “cppally_light.hpp”.

- `r_factors` gains a new member function, `refactor`, which creates a
  new `r_factors` object given a new set of levels.

- New function `list_recycle` to recycle vectors of a list.

- New R function
  [`use_openmp()`](https://nicchr.github.io/cppally/reference/use_openmp.md)
  to set OpenMP-enabling Makevars flags.

- A new **optional** feature where users can now restrict the set of
  candidates that participate in template dispatch for
  template-registered R/C++ functions via
  [`use_template_dispatch_candidates()`](https://nicchr.github.io/cppally/reference/use_template_dispatch_candidates.md).
  For example, if a user wishes to write a C++ algebra library using
  only integers and doubles, they can call
  `use_template_dispatch_candidates(c("r_int", "r_dbl"))`, and any
  template they register to R will only ever accept **at most** those
  types, regardless of the concepts and constraints of the template.
  This can dramatically reduce compilation times for template-heavy code
  when specifying a small number of candidates. Generally the same
  effect can be achieved with concepts and constraints, but this acts as
  an additional layer to ensure faster compile-times in scenarios where
  it makes sense to use a small candidate set.

## cppally 1.1.0 (2026-07-12)

CRAN release: 2026-07-12

### Breaking changes

- Improved type-safety regarding implicit coercion of RScalar types.
  They now can implicitly coerce **only** to their wrapped types,
  whereas before they could implicitly coerce to that as well as other C
  types.

- `RTimeType` arithmetic has been deprecated and removed.

- Arithmetic involving `r_lgl` is now always promoted to `r_int`,
  matching R’s own semantics.

- `common_math_t<T, U>` now never returns `r_lgl`, effectively treating
  `r_lgl` as `r_int`.

### Bug fixes

- Fixed bug where exclusion of concepts header was affecting vignette
  creation on macos.

- Fixed incorrect NA handling of `r_date` and `r_psxct`.

- Fixed a bug where
  [`identical()`](https://rdrr.io/r/base/identical.html) would return
  `false` for two genuinely identical `NA_real_` values.

- `NULL` optional arguments are now correctly handled. Vector, factor
  and data frame arguments can now be `NULL` to allow for optional
  argument programming from R.

- Fixed a bug where checking exact equality (via `identical`) for C/C++
  types was not compiling due to template ordering issue.

### r_lgl (logical) semantics

- `r_lgl` can now implicitly coerce to `int` (and only `int`),
  consistent with the other RScalar types.

- `r_lgl` values are now always normalised on construction internally to
  either 0, 1, or `NA`.

### Arithmetic

- Integer overflow is now explicitly handled in all cppally arithmetic,
  returning `NA` when detected. Integer addition and subtraction in
  particular are written using branchless or vectorisable code, enabling
  SIMD vectorisation.

- Integer in-place division `/=` now matches R’s `%/%` (floored
  division), instead of C’s truncating division, e.g. `-7L /= 2L` now
  gives `-4` instead of `-3`. Division by zero or `NA` now correctly
  returns `NA` instead of crashing the R session. Precision is also
  preserved for large `r_int64` values that previously round-tripped
  through `double`.

- Scalar in-place arithmetic that narrows a wider result back to the
  left-hand type (e.g. `r_int += r_int64`) now checks the value fits
  first, giving `NA` on overflow instead of a silently wrapped result.

- `%` now accepts mixed integer/float operands (e.g. `r_int(7) % 2.5`),
  promoting and flooring consistent with R’s `%%`.

- Vector in-place arithmetic (`+=`, `-=`, `*=`, `%=`) now routes through
  the scalar operators, fixing a bug where mixed-width operations (e.g. 
  `r_vec<r_int> += r_vec<r_int64>`) could silently truncate values,
  including turning `NA` into `0`.

### Improvements

- Better errors when passing invalid types to template functions.

- Constructing invalid dates and date-times now returns `NA` instead of
  an error.

- New concept `RNumber` to represent number-based types like `r_int` and
  `r_dbl`.

- New member `is_na` for RScalar types, in addition to the equivalent
  `is_na` free function.

- New member function `na()` for RScalar classes.

- Relational operators have been extended to cover all RNumericType
  classes which includes `r_date` and `r_psxct`.

## cppally 1.0.0 (2026-07-02)

CRAN release: 2026-07-02

First major release. cppally’s public API is now considered stable.
While there may be structural changes to the `r_df` and `r_raw` classes
in the future, cppally’s vector and scalar classes are considered
stable.

### Breaking changes

- `r_sexp.length` has been deprecated, in favour of the free function
  `length`

- `length(r_df)` now returns the number of rows instead of the number of
  cols, marking a shift in how cppally treats data frames. They are now
  seen as row-wise vectors.

- Setting attributes on plain `SEXP` is now unsupported, e.g. via
  `cppally::attr::set_attr`. Use cppally types such as `r_vector`,
  `r_factors`, `r_df` and in some cases `r_sexp` for attribute
  manipulation.

- Various out-of-place or trivial to implement `r_vec` member functions
  have been removed.

- `visit_vector`, `visit_sexp` and `view_sexp` have been deprecated in
  favour of the more flexible constrained `r_sexp` visitors:
  `r_sexp_visit`, `r_sexp_view` and `r_sexp_mutate`. These allow
  concepts and custom constraints to be applied directly on the lambda’s
  template parameter, e.g. `r_sexp_visit(x, [&]<RVector T>(T vec){})` —
  here `x` is dispatched as its concrete vector type and aborts at
  runtime if the underlying type isn’t an `RVector`. `r_sexp_view` is
  the non-owning sibling: the wrapper handed to the lambda is a view (no
  extra protect), so it must not outlive `x`. `r_sexp_mutate` is for
  in-place mutation: it moves `x` into the typed wrapper (making it the
  sole owner), calls `f`, then writes the result back.

- `r_factors` elements are now treated as `r_str` in member functions
  like `get` and `set`

- `r_sexp_visit` now visits `r_null` as `r_vec<r_sexp>(r_null)`,
  essentially treating `NULL` as an empty list but without changing the
  underlying data.

For example, in the below pseudo-code, when x is `r_null` of type
`r_sexp`, `r_sexp_visit` will disambiguate it as
`r_vec<r_sexp>(r_null)`, preserving its data as R’s `NULL` but assigning
its type as `r_vec<r_sexp>` (list).

``` cpp
 r_sexp_visit(x, [&]<RVector T>(const T& vec) -> bool {
  return vec.is_null();
 });
```

This preservation behaviour is not new, in fact all `r_vec<T>` vectors
preserve `r_null` by design, allowing for efficient and easier attribute
manipulation with vectors that may or may not be `r_null`. What is new
is that previously `r_null` was not a visitable `r_sexp` object and now
it is.

### Data frames

- `r_df` is now fully integrated into cppally.

- New variadic function `make_df` to create in-line data frames.

- Various `r_df` members have been added to allow easier data frame
  manipulation.

### std::vector

- Partial support for `std::vector` coercion. The following
  `std::vector` coercion directions are supported:
  - `std::vector` -\> `std::vector`
  - `std::vector` -\> `cppally::r_vec`
  - `cppally::r_vec` -\> `std::vector`

Any coercion between `std::vector` and `cppally::r_vec` is possible so
long as the element coercions are supported by `cppally::as`

### Regular sequences

- New function `seq` which behaves similarly to
  [`base::seq`](https://rdrr.io/r/base/seq.html).

- New function `sequence` which is similar to
  [`base::sequence`](https://rdrr.io/r/base/sequence.html) but accepts
  only scalar inputs.

### Named vector hash lookups

For named vectors, lookup by name has been dramatically improved in C++
by introducing a hashing approach. It works in the following way: the
first time a lookup is requested, a linear scan is done to find the
named value. The second time triggers the hash map of name-value pairs
to be built and cached with the vector. That second lookup is completed
using the cached hash map and all subsequent lookups also use the hash
map. The rationale for hashing on second lookup is covered in the
‘Automatic Names Hashing’ vignette.

A similar hashing approach is also used for `r_factors`, making
conversions of strings to and from factor codes fast and analytically
viable.

### Copy-on-modify

cppally now supports copy-on-modify as an opt-in feature. This feature
prevents accidentally overwriting data between shared objects, just like
R. To opt-in, run
[`cppally::use_copy_on_modify`](https://nicchr.github.io/cppally/reference/use_copy_on_modify.md)
or set the `copy_on_modify` to `TRUE` in `cpp_source`.

The major downside of this feature is significantly slower element
setting as every set must verify the object is not referenced by another
object. This check is single-threaded and thus nearly all parallel
cppally code is disabled as a safety precaution. If using
copy-on-modify, it is recommended to avoid writing cppally registered R
functions that rely on in-place modification.

### pmap

Inspired by
[`purrr::pmap`](https://purrr.tidyverse.org/reference/pmap.html) and
[`base::mapply`](https://rdrr.io/r/base/mapply.html),
[`cppally::pmap`](https://purrr.tidyverse.org/reference/pmap.html) is a
C++ variadic function that supports applying custom C++ lambda functions
across corresponding elements of multiple vectors.

With `pmap` it is trivial to calculate parallel statistics like max,
min, etc. Example of C++ version of
[`base::pmax`](https://rdrr.io/r/base/Extremes.html) applied to two
vectors.

``` cpp
template <RVector T, RVector U>
requires requires(typename T::data_type a, typename U::data_type b) { max(a, b); }
[[cppally::register]]
auto cpp_pmax2(T x, U y){
  return pmap([](auto a, auto b){ return max(a, b); }, x, y);
}
```

### reduce

A left-fold reduction functional that successively applies a binary
function along the elements of the vector (from left-to-right).

Example: maximum value across vector of doubles

``` cpp
[[cppally::register]]
r_dbl cpp_max(r_vec<r_dbl> x){
  return x.reduce([](auto acc, auto curr){ return max(acc, curr); });
}
```

### Other changes

- New alias of `r_vec`, `r_vector`.

- Named-vector subsetting is now supported.

- New C++ functions `combine` and `flatten`. `combine` is a variadic
  function that allows for combining multiple vectors into one, similar
  to [`base::c`](https://rdrr.io/r/base/c.html) but always casts vectors
  to the common type among them. `flatten` allows one to flatten a list
  of vectors into one vector of a specified type, similar to
  `unlist(recursive = FALSE)`.

- Many functions that were originally `r_vec`-only members are now free
  functions that also work on `r_sexp` as well as `RComposite` types,
  allowing for easier manipulation of lists.

- All C++ reference qualifiers (T&, T&&, const T&) are now supported for
  registered functions, including templated ones.

- New concept `RVectorisable` which encompasses types that are OMP
  friendly.

- New infix operator `IS_IN`, identical to R’s `%in%`.

- New C++ function `coalesce()`.

- `r_psxct.datetime_str()` always appends “UTC” at the end to avoid
  time-zone ambiguity.

### Bug fixes

- When registering C++ functions, cppally.hpp is now included in the
  generated C++ code. Not including it caused issues when trying to
  compile functions that constructed factors.

- Zero-length `r_vec` vectors can now be constructed unambiguously via
  `r_vec<T>(0)`.

- Math operations involving mixed types that included `r_dbl` are now
  correct when involving `NA` values.

## cppally 0.1.0

CRAN release: 2026-04-28

- Initial CRAN submission.
