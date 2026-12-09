# Critical power and W' for everyone entered in a Zwift event

Like
[`zv_signups_cp()`](https://nickopotamus.github.io/zwiftverse/reference/zv_signups_cp.md),
but takes the entry list from Zwift itself rather than ZwiftPower, so it
also works for private events (pass the `eventSecret` from the invite
link) and for events ZwiftPower doesn't list. `zv_entrants_cp_json()`
returns the same table as JSON: one object per rider with `name`,
`athleteId`, `cp` (W) and `wPrime` (J), rounded to whole numbers, and
`null` where no value could be found.

## Usage

``` r
zv_entrants_cp(
  za,
  zp,
  event_id,
  pen = NULL,
  event_secret = NULL,
  zr = NULL,
  ...,
  progress = interactive()
)

zv_entrants_cp_json(
  za,
  zp,
  event_id,
  pen = NULL,
  event_secret = NULL,
  zr = NULL,
  ...,
  file = NULL,
  progress = interactive()
)
```

## Arguments

- za:

  A
  [`zwift_auth()`](https://nickopotamus.github.io/zwiftverse/reference/zwift_auth.md).

- zp:

  A
  [`zp_session()`](https://nickopotamus.github.io/zwiftverse/reference/zp_session.md),
  for the power curves.

- event_id:

  Zwift event id (the number in `zwift.com/events/view/<id>`).

- pen:

  Optional pen letter(s), e.g. `"C"`. `NULL` takes every pen.

- event_secret:

  The `eventSecret` of a private event's invite link.

- zr:

  Optional
  [`zr_client()`](https://nickopotamus.github.io/zwiftverse/reference/zr_client.md);
  see
  [`zv_rider_cp()`](https://nickopotamus.github.io/zwiftverse/reference/zv_rider_cp.md).

- ...:

  Passed to
  [`zv_rider_cp()`](https://nickopotamus.github.io/zwiftverse/reference/zv_rider_cp.md)
  (`max_age_days`, `durations`, `tries`).

- progress:

  Show a progress bar.

- file:

  Optional path to write the JSON to as well.

## Value

`zv_entrants_cp()`: a tibble with one row per entrant: `zwid`, `name`,
`pen`, then the columns of
[`zv_rider_cp()`](https://nickopotamus.github.io/zwiftverse/reference/zv_rider_cp.md).

`zv_entrants_cp_json()`: the JSON, as a `json` string (invisibly when
`file` is given).

## Details

CP and W' come from
[`zv_rider_cp()`](https://nickopotamus.github.io/zwiftverse/reference/zv_rider_cp.md).
With `zr = NULL` (the default) they are fitted to each rider's 90-day
ZwiftPower power curve; a ZwiftRacing.app key with access to event
results can be passed as `zr` to prefer its values.

## See also

[`zv_signups_cp()`](https://nickopotamus.github.io/zwiftverse/reference/zv_signups_cp.md)
for the ZwiftPower sign-up list.

## Examples

``` r
if (FALSE) { # \dontrun{
za <- zwift_auth()
zp <- zp_set_cookie(zp_session(), Sys.getenv("ZP_SID"))
zv_entrants_cp(za, zp, 5822209)
zv_entrants_cp_json(za, zp, 5827864, pen = "C",
                    event_secret = "abc123", file = "pen_c.json")
} # }
```
