test_that("timezones", {
  withr::local_envvar(TZ = "America/New_York")
  expect_no_error(test_timezones())
})

test_that("vector operations on date-time vectors keep the timezone", {
  expect_no_error(test_vector_tzone_preservation())
})
