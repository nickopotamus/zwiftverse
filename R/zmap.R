# zMAP for a whole team ----------------------------------------------------------

#' zMAP for everyone on a ZwiftPower team
#'
#' Zwift only reveals zMAP (and zFTP) to the rider themselves, through
#' [zwift_power_profile()]. For a team, this function estimates zMAP for every
#' rider from their 90-day ZwiftPower power curve, and uses the real value for
#' you when `za` is given.
#'
#' **The estimate.** Each rider's critical power (CP) and W' are fitted to
#' their 90-day curve by [zv_rider_cp()] (ZwiftPower only). zMAP is then
#' estimated as the power the two-parameter model gives for `map_secs`
#' seconds: `CP + W' / map_secs`. Zwift doesn't publish how it computes zMAP.
#' The default, 390 s, comes from one rider whose real values were known
#' (zFTP 295 W against a fitted CP of 294 W; zMAP 353 W, which the model
#' reaches at about 390 s), so treat estimates as approximate. With `za`, your
#' own row shows the real zMAP next to the estimate and `implied_secs`, the
#' duration that would make the two agree; real values from a few more riders
#' are the way to check or tune `map_secs`.
#'
#' The estimate is only as good as the curve: a rider who hasn't gone hard for
#' 2-20 minutes in the last 90 days gets a low CP, an unreliable W' and so an
#' unreliable zMAP. Check `fit_r2` and treat values below about 0.9 with
#' suspicion. Riders with no ZwiftPower curve in the last 90 days (typically
#' inactive members, often half a large team's roster) get `NA`.
#'
#' Each rider costs a ZwiftPower power-curve request, plus a Zwift profile
#' request with `za`. All are cached, but the first run for a large team takes
#' a while (about 15 minutes for 780 riders).
#'
#' @param zp A [zp_session()], for the roster and the power curves.
#' @param team_id ZwiftPower team id (the number in
#'   `zwiftpower.com/team.php?id=<id>`).
#' @param za Optional [zwift_auth()]. Adds your own real zMAP and zFTP, and
#'   `zwift_ftp`: the FTP set on each rider's Zwift profile (fetched only for
#'   riders with a curve). That is not zFTP, and is often well above it.
#' @param map_secs Duration (s) at which the CP model is read off as zMAP.
#' @param ... Passed to [zv_rider_cp()] (`durations`).
#' @param progress Show a progress bar.
#' @return A tibble, one row per rider, sorted by zMAP: `zwid`, `name`,
#'   `weight` (kg, from ZwiftPower), `zmap` (W: Zwift's own value where known,
#'   otherwise the estimate), `zmap_wkg`, `zmap_source` (`"zwift"`,
#'   `"estimate"`, or `NA` with no usable curve), `zmap_est`, `zftp` (Zwift's
#'   own zFTP; yours only), `zwift_ftp` (with `za`), `cp`, `w_prime`, `fit_r2`,
#'   `as_of` (the newest effort in the curve) and `implied_secs` (your row only,
#'   with `za`).
#' @seealso [zwift_power_profile()], [zv_rider_cp()].
#' @export
#' @examples
#' \dontrun{
#' zp <- zp_set_cookie(zp_session(), Sys.getenv("ZP_SID"))
#' zv_team_zmap(zp, 9976)                       # estimates only
#' zv_team_zmap(zp, 9976, za = zwift_auth())    # + your real zMAP, Zwift FTPs
#' }
zv_team_zmap <- function(zp, team_id, za = NULL, map_secs = 390, ...,
                         progress = interactive()) {
  stopifnot(inherits(zp, "zp_session"), is.null(za) || inherits(za, "zwift_auth"))
  if (!is.numeric(map_secs) || length(map_secs) != 1 || !is.finite(map_secs) || map_secs <= 0) {
    rlang::abort("`map_secs` must be one positive number of seconds.")
  }
  roster <- zp_unflag(zp_team(zp, team_id))
  if (!NROW(roster) || !"zwid" %in% names(roster)) {
    rlang::abort(sprintf("ZwiftPower team %s has no riders (or isn't visible to this session).", team_id))
  }
  riders <- tibble::tibble(
    zwid   = as.integer(roster$zwid),
    name   = as.character(roster$name %||% NA),
    weight = suppressWarnings(as.numeric(roster$w %||% NA))
  )
  riders$weight[!is.na(riders$weight) & riders$weight <= 0] <- NA_real_
  riders <- riders[!is.na(riders$zwid) & !duplicated(riders$zwid), , drop = FALSE]

  cp <- .zv_cp_for_riders(riders, NULL, zp, ..., progress = progress)
  cp$zmap_est <- cp$cp + cp$w_prime / map_secs
  cp$zmap_est[!is.finite(cp$zmap_est)] <- NA_real_
  cp$zmap <- cp$zmap_est
  cp$zmap_source <- ifelse(is.na(cp$zmap_est), NA_character_, "estimate")
  cp$zftp <- NA_real_
  cp$zwift_ftp <- NA_real_
  cp$implied_secs <- NA_real_

  if (!is.null(za)) {
    has <- !is.na(cp$cp)
    cp$zwift_ftp[has] <- vapply(cp$zwid[has], function(id) {
      p <- tryCatch(zwift_profile(za, id, parse = "json"), error = function(e) NULL)
      v <- suppressWarnings(as.numeric(p$ftp %||% NA))
      if (length(v) == 1 && isTRUE(v > 0)) v else NA_real_
    }, numeric(1))
    me <- suppressWarnings(as.integer(zwift_profile(za, "me", parse = "json")$id))
    i <- match(me, cp$zwid)
    if (!is.na(i)) {
      pp <- zwift_power_profile(za)
      if (isTRUE(pp$valid) && isTRUE(pp$zmap > 0)) {
        cp$zmap[i] <- pp$zmap
        cp$zmap_source[i] <- "zwift"
        cp$zftp[i] <- pp$zftp
        if (isTRUE(pp$zmap > cp$cp[i])) cp$implied_secs[i] <- cp$w_prime[i] / (pp$zmap - cp$cp[i])
      }
    }
  }

  cp$zmap_wkg <- cp$zmap / cp$weight
  out <- cp[, c("zwid", "name", "weight", "zmap", "zmap_wkg", "zmap_source", "zmap_est",
                "zftp", "zwift_ftp", "cp", "w_prime", "fit_r2", "as_of", "implied_secs")]
  out[order(-out$zmap, na.last = TRUE), , drop = FALSE]
}
