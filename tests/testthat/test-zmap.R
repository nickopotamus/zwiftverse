# zwift_power_profile() and zv_team_zmap(). The ZwiftPower power curve fixture
# is synthetic, built from CP 280 W and W' 20000 J (rounded to whole watts, so
# the fit lands close to, not exactly on, those values).

mock_zmap <- function(me_id = 1000363, valid = TRUE, env = parent.frame()) {
  file_body <- function(f) { p <- test_path("fixtures", f); readBin(p, "raw", file.size(p)) }
  pp <- jsonlite::read_json(test_path("fixtures", "zwift", "power_profile.json"))
  pp$validPowerProfile <- valid
  routes <- list(
    `_riders\\.json`         = file_body("zp/team.json"),
    `critical_power_profile` = file_body("zp/power_curve.json"),
    `power-profile`          = charToRaw(jsonlite::toJSON(pp, auto_unbox = TRUE)),
    `/api/profiles/me$`      = charToRaw(sprintf('{"id":%d,"ftp":290}', me_id)),
    `/api/profiles/\\d+$`    = charToRaw('{"id":1,"ftp":250}')
  )
  seen <- new.env(); seen$urls <- character()
  httr2::local_mocked_responses(function(req) {
    seen$urls <- c(seen$urls, req$url)
    hit <- which(vapply(names(routes), grepl, logical(1), x = req$url))[1]
    if (is.na(hit)) return(httr2::response(status_code = 404, url = req$url))
    httr2::response(status_code = 200, url = req$url,
                    headers = list(`Content-Type` = "application/json"), body = routes[[hit]])
  }, env = env)
  seen
}

test_that("zwift_power_profile reads the signed-in rider's zFTP and zMAP", {
  seen <- mock_zmap()
  pp <- zwift_power_profile(fake_zwift())
  expect_match(seen$urls[[1]], "/api/power-curve/power-profile$")
  expect_equal(nrow(pp), 1)
  expect_equal(pp$zftp, 281)
  expect_equal(pp$zmap, 335)
  expect_equal(pp$weight_kg, 70)
  expect_true(pp$valid)
  expect_s3_class(pp$as_of, "POSIXct")
  expect_named(pp, c("zftp", "zmap", "vo2max", "valid", "category", "category_women",
                     "compound_score", "weight_kg", "as_of"))
})

test_that("zv_team_zmap estimates zMAP as CP + W'/map_secs for every rider", {
  seen <- mock_zmap()
  out <- zv_team_zmap(fake_zp(), 1)
  n <- length(unique(jsonlite::fromJSON(test_path("fixtures", "zp", "team.json"))$data$zwid))
  expect_equal(nrow(out), n)
  expect_equal(out$cp, rep(280, n), tolerance = 0.005)
  expect_equal(out$w_prime, rep(20000, n), tolerance = 0.02)
  expect_equal(out$zmap_est, out$cp + out$w_prime / 390)
  expect_equal(out$zmap, out$zmap_est)
  expect_true(all(out$zmap_source == "estimate"))
  expect_true(all(is.na(out$zftp)) && all(is.na(out$zwift_ftp)))
  expect_equal(out$zmap_wkg, out$zmap / out$weight)
  expect_false(any(grepl("power-profile|/api/profiles", seen$urls)))   # no Zwift calls without za

  out2 <- zv_team_zmap(fake_zp(), 1, map_secs = 300)
  expect_equal(out2$zmap_est, out2$cp + out2$w_prime / 300)
  expect_error(zv_team_zmap(fake_zp(), 1, map_secs = 0), "positive")
})

test_that("with za, your row uses Zwift's real zMAP and shows the implied duration", {
  mock_zmap(me_id = 1000363)
  out <- zv_team_zmap(fake_zp(), 1, za = fake_zwift())
  me <- out[out$zwid == 1000363, ]
  expect_equal(me$zmap, 335)
  expect_equal(me$zmap_source, "zwift")
  expect_equal(me$zftp, 281)
  expect_equal(me$zmap_est, me$cp + me$w_prime / 390)
  expect_equal(me$implied_secs, me$w_prime / (335 - me$cp))
  expect_equal(out$zmap[[1]], 335)                      # sorted by zMAP, highest first
  others <- out[out$zwid != 1000363, ]
  expect_true(all(others$zmap_source == "estimate"))
  expect_true(all(is.na(others$implied_secs)))
  expect_true(all(others$zwift_ftp == 250))   # every fixture rider has a curve
})

test_that("an invalid Zwift power profile, or you not on the team, leaves estimates", {
  mock_zmap(valid = FALSE)
  out <- zv_team_zmap(fake_zp(), 1, za = fake_zwift())
  expect_true(all(out$zmap_source == "estimate"))
  mock_zmap(me_id = 42)
  out <- zv_team_zmap(fake_zp(), 1, za = fake_zwift())
  expect_true(all(out$zmap_source == "estimate"))
})
