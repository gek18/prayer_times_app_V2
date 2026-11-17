# 3B-3C-2 — Evidence for high-latitude estimation

Date: 2026-11-15. No new estimation policy was activated in production. The
existing `adhan 2.0.0+1` high-latitude rules, prayer events, notification
reconciliation, WorkManager, IANA zones and Ramadan correction are unchanged.

## Authorities and applicability

- [IAC's account of the MWL/ICOP 2009 decision](https://astronomycenter.net/latitude.html?l=en)
  documents **local relative estimation** for the European 48.6°–66.6° band:
  average the valid-day fraction `(actual Isha − sunset) / (following sunrise −
  sunset)`, apply it to missing Isha and Fajr, and bridge the disappearance and
  return with five-minute daily steps. The document expressly requires a
  defined night. Its [underlying paper](https://www.icoproject.org/pdf/2009_High_Latitude.pdf)
  excludes the 66.6°–90° polar region.
- [Diyanet decision 61 (2009)](https://kurul.diyanet.gov.tr/tr/kurul/karar/45-enlemin-otesinde-namaz-vakitleri/d681fdc5-924c-4f02-bb74-08dd1c135350)
  uses one third of the *religious* night after 45°, an 80-minute Isha ceiling
  under specified conditions, a related March–September imsak rule, and 62°
  reference times above 62°. This is an institutional method, not a universal
  fallback. The decision alone does not establish all coordinates, rounding,
  transition and date-mapping choices required to reproduce its city tables.
- [Adhan's method guide](https://github.com/batoulapps/adhan-swift/blob/main/METHODS.md)
  defines half-night, seventh-night and angle-based **bounds**, and says its
  Turkey preset approximates Diyanet outside Turkey. These bounds can replace
  an existing astronomical Fajr/Isha sign. The app's default above 48° is
  seventh-night; an advanced user override retains the other two rules.
- Nearest valid day and nearest valid place need a named institution's exact
  reference day/latitude, longitude and civil-date mapping. The sources above
  do not validate a general global choice. They are not active policies.

## Independent 2010 table comparison

`tool/mwl_relative_probe.dart` computes the annual mean from the pinned
engine's **raw 17° Isha signs**, then applies that fraction directly on
2010-06-21. This is a diagnostic candidate, not a production result and not a
full implementation of the five-minute transition. Times are local IANA clock
times. The independent source is the published 2010 [Germany](https://astronomycenter.net/Germany.pdf),
[UK](https://astronomycenter.net/UK.pdf), and
[Sweden](https://astronomycenter.net/Sweden.pdf) MWL/ICOP tables. The app's
coordinates/solar model yield sunset 2–3 minutes earlier than these city
tables, so a few minutes of residual difference does not identify the precise
religious-policy cause.

| City | Published Fajr / Isha | Current app Fajr / Isha | Direct ratio candidate Fajr / Isha | Candidate minus publication |
| --- | --- | --- | --- | --- |
| Berlin | 03:24 / 22:53 | 03:42 / 22:35 | 03:26 / 22:49 | +2 / −4 min |
| London | 03:21 / 22:43 | 03:40 / 22:25 | 03:23 / 22:41 | +2 / −2 min |
| Stockholm | 02:28 / 23:11 | 02:45 / 22:54 | 02:31 / 23:07 | +3 / −4 min |

The direct fraction is promising at the solstice. It does **not** verify the
transition rule. The UK table already marks London Isha on 2010-05-22 as
estimated and moves its estimate by five minutes a day. The pinned MWL preset
still has a finite 17° astronomical Isha sign on that date. A trial that used
the app's 17° disappearance boundary and a five-minute bridge produced London
Isha **22:57** on 2010-06-21, versus the published **22:43**. That 14-minute
gap is material. The trial was removed; it never became a production policy.
The table may use a different twilight criterion, coordinates or calculation
details; the available text does not establish the exact source of the gap.

## Geographic and technical characterization

`test/polar_policy_evidence_test.dart` adds the London transition assertion
and checks Yellowknife, Fairbanks, Utqiaġvik, Ushuaia and McMurdo on both
solstices and equinoxes. It verifies that unavailable events have no invented
instant, Dhuhr remains available, UTC event identities remain unique and
ordered, and a polar day creates no Maghrib alarm while retaining valid Dhuhr.
The existing `polar_characterization_test.dart` and event/notification tests
cover Berlin, London, Stockholm, Reykjavik, Kiruna, Tromsø, Longyearbyen,
post-midnight Isha, simultaneous prayers, DST, IANA location dates, Ramadan
and WorkManager. These characterize the current engine; they are not an
independent institutional validation for every city.

| Case | Current result and remaining limit |
| --- | --- |
| Normal lower-latitude cities and Ramadan | No calculation or notification path changed; difference before/after this task is **0 minutes**. |
| European summer twilight absent but sunrise/sunset present | Existing seventh-night bound still supplies Fajr/Isha; the UI already marks estimated rows. It may cap a real sign on other dates. |
| Polar sunrise/sunset absent | Those events remain unavailable and receive no alarm. Other valid partial-day events remain in the UTC timeline; WorkManager treats absence as expected and does not retry indefinitely. |
| Isha after local midnight | The 3B-3C-1 event timeline keeps its originating prayer date and correct UTC instant; no change here. |
| Competing Diyanet / nearest-place / nearest-day choices | No automatic selection without table-level validation. |

## Safe route to activation

1. Confirm the twilight angle, published city coordinates, solar/refraction
   model, rounding and any method adjustments used by the 2010 MWL tables.
   Reproduce their **daily** sign-availability boundaries, not only a solstice.
2. Implement the local-relative and two-sided five-minute transition in an
   independent policy interface that receives raw solar signs. Verify full
   disappearance and return seasons in Berlin, London and Stockholm against
   the institutional tables. Preserve an explicitly selected latitude rule.
3. Apply only to the validated geographic/method scope. Keep natural solar
   signs and independent prayers; tag the selected estimate and retain method
   and manual offsets separately. If sunset or the following sunrise is
   missing, this policy must return unavailable rather than invent a night.
4. Cache the annual ratio per location/method/year and compute it only when
   needed, outside the one-second countdown. Feed the result into the existing
   UTC timeline so UI, alarms and WorkManager use identical instants.
5. Validate a separate Diyanet 45°/62° implementation against official city
   tables before considering it for the Turkey method. An institution-specific
   polar reference latitude must not be applied to unrelated methods.

## Verification

- `flutter test --no-pub`: **113/113 passed**, including prior Ramadan,
  timezone and notification suites and three new evidence tests.
- `flutter analyze --no-pub`: no errors or warnings; exit 1 from the same 16
  pre-existing `info` diagnostics in unrelated UI files. No new diagnostic.
- `flutter build apk --debug --no-pub`: `assembleDebug` succeeded. Gradle still
  printed its existing NDK-version advisory for `integration_test`.
- No Android component, Manifest, dependency, version, app ID, signing, AdMob,
  Release or AAB change was made. Real Android/iOS alarm and battery checks
  remain required before publication.
