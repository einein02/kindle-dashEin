# United departures (and arrivals) at one airport, from ADS-B snapshots.
# POSIX/busybox awk only. Invoked by flights.sh:
#   awk -f flights.awk -v NOW=epoch -v OFF=utc_offset_min -v APT_LAT=.. -v APT_LON=.. \
#       -v IATA=SCE -v OPS="UAL SKW GJS RPA UCA ASH" -v ROWS=rows.txt -v EVENTS=events.txt \
#       -v NEED=need_routes.txt -v WATCHF=watch.txt state.txt routes.txt local.txt far.txt > new_state.txt
#
# local.txt: aircraft within 60 nm of the airport. far.txt: aircraft from an
# origin-airport scan or a callsign lookup; only flights routed to us are kept.
#
# state.txt   key|hex|cs|flt|role|first|out|off|on|last|lat0|lon0|day|other|eta|dist|gs|alt|type|reg
# routes.txt  cs|flt|orig|dest
# aircraft.txt (adsb.fi JSON split on "{" so each aircraft starts a line)

function abs(x) { return x < 0 ? -x : x }
function rad(d) { return d * 3.14159265358979 / 180 }
function distnm(la1, lo1, la2, lo2,   dl, a) {          # haversine, nautical miles
  dl = rad(lo2 - lo1)
  a = sin(rad(la2 - la1) / 2) ^ 2 + cos(rad(la1)) * cos(rad(la2)) * sin(dl / 2) ^ 2
  return 3440.065 * 2 * atan2(sqrt(a), sqrt(1 - a))
}
function bearing(la1, lo1, la2, lo2,   y, x, b) {
  y = sin(rad(lo2 - lo1)) * cos(rad(la2))
  x = cos(rad(la1)) * sin(rad(la2)) - sin(rad(la1)) * cos(rad(la2)) * cos(rad(lo2 - lo1))
  b = atan2(y, x) * 180 / 3.14159265358979
  return b < 0 ? b + 360 : b
}
function clock(t,   s, h, m, ap) {                      # epoch -> "6:12a"
  s = int((t + OFF * 60) % 86400); if (s < 0) s += 86400
  h = int(s / 3600); m = int((s % 3600) / 60)
  ap = h < 12 ? "a" : "p"; h = h % 12; if (h == 0) h = 12
  return h ":" (m < 10 ? "0" : "") m ap
}
function dayof(t) { return int((t + OFF * 60) / 86400) }
function str(rec, key,   re) {                          # "key":"value"
  re = "\"" key "\":\"[^\"]*\""
  if (!match(rec, re)) return ""
  return substr(rec, RSTART + length(key) + 4, RLENGTH - length(key) - 5)
}
function num(rec, key,   re, v) {                       # "key":123.4  (or "ground")
  re = "\"" key "\":-?[0-9.]+"
  if (match(rec, re)) return substr(rec, RSTART + length(key) + 3, RLENGTH - length(key) - 3)
  if (key == "alt_baro" && index(rec, "\"alt_baro\":\"ground\"")) return "ground"
  return ""
}
function fltname(cs,   d) {                             # GJS4521 -> UA 4521; SKW583H stays as is
  if (cs ~ /^[A-Z][A-Z][A-Z][0-9]+$/) { d = cs; sub(/^[A-Z]+/, "", d); return "UA " d }
  return cs
}

BEGIN {
  FS = "|"; today = dayof(NOW)
  nops = split(OPS, opl, " "); for (i = 1; i <= nops; i++) isop[opl[i]] = 1
  GROUND_NM = 2.5; FIELD_ALT = 1239; RANGE_NM = 60
}

FILENAME == ARGV[1] {                                   # previous state
  if (NF < 20 || $13 != today) next
  k = $1; keys[k] = 1
  for (i = 1; i <= 20; i++) S[k, i] = $i
  next
}
FILENAME == ARGV[2] {                                   # route cache
  R_flt[$1] = $2; R_org[$1] = $3; R_dst[$1] = $4; next
}
{                                                        # aircraft snapshot
  rec = $0
  if (index(rec, "\"hex\"") == 0) next
  cs = str(rec, "flight"); gsub(/ /, "", cs)
  op = substr(cs, 1, 3)
  if (cs == "" || !(op in isop)) next
  lat = num(rec, "lat"); lon = num(rec, "lon")
  if (lat == "" || lon == "") next
  alt = num(rec, "alt_baro"); gs = num(rec, "gs") + 0
  hex = str(rec, "hex"); typ = str(rec, "t"); reg = str(rec, "r")
  d = distnm(APT_LAT, APT_LON, lat, lon)
  far = (FILENAME == ARGV[4]) || d > RANGE_NM
  if (far && R_dst[cs] != IATA) {                       # far away: only flights routed to us
    if (!(cs in R_flt) && op != "UAL") {                 # (mainline UAL doesn't serve us)
      # wide scan: only look up flights pointed at us; hub scans: look up everything
      if (FARKIND != "wide" || \
          (alt != "ground" && abs((num(rec, "track") - bearing(lat, lon, APT_LAT, APT_LON) + 540) % 360 - 180) < 15))
        print cs > NEED
    }
    next
  }
  onground = (alt == "ground") || (d < GROUND_NM && alt != "" && alt + 0 < FIELD_ALT + 250 && gs < 60)

  if (!(cs in R_flt)) print cs > NEED                   # ask flights.sh to look up the route
  orig = R_org[cs]; dest = R_dst[cs]

  k = hex "-" cs
  via_us = (orig == "" || dest == "" || orig == IATA || dest == IATA)
  if (!via_us && !(onground && d < GROUND_NM)) {        # route says it isn't ours...
    if (!(k in keys) || distnm(S[k,11], S[k,12], APT_LAT, APT_LON) >= GROUND_NM) {
      delete keys[k]; next                               # ...and we never saw it on our ramp
    }
  }
  if (!(k in keys)) {                                   # first sighting: decide role
    role = ""
    if (orig == IATA) role = "dep"
    else if (dest == IATA) role = "arr"
    else if (onground && d < GROUND_NM) role = "dep"      # powered up on our ramp (route db may be stale)
    else if (!via_us) role = ""                          # known route not via us: overflight
    else if (d < 8 && alt != "" && alt + 0 < FIELD_ALT + 4000 && \
             abs(bearing(lat, lon, APT_LAT, APT_LON) - num(rec, "track")) > 90) role = "dep"
    else if (alt != "" && alt + 0 < 14000 && d < 45 && \
             abs(bearing(lat, lon, APT_LAT, APT_LON) - num(rec, "track")) < 60) role = "arr"
    if (role == "") next
    keys[k] = 1
    S[k,1] = k; S[k,2] = hex; S[k,3] = cs; S[k,5] = role; S[k,6] = NOW
    S[k,7] = ""; S[k,8] = ""; S[k,9] = ""; S[k,11] = lat; S[k,12] = lon; S[k,13] = today
    if (role == "dep" && !onground) S[k,8] = NOW         # first seen already airborne
  }
  role = S[k,5]
  S[k,4] = fltname(cs)
  S[k,14] = (role == "dep") ? dest : orig
  S[k,10] = NOW; S[k,16] = d; S[k,17] = gs; S[k,18] = alt; S[k,19] = typ; S[k,20] = reg

  if (role == "dep") {
    if (onground && d < GROUND_NM) {
      if (S[k,7] == "" && S[k,8] == "" && (gs >= 3 || distnm(S[k,11], S[k,12], lat, lon) > 0.03)) {
        S[k,7] = NOW                                     # OUT of the gate
        print k "|" S[k,4] "|" S[k,14] > EVENTS
      }
    } else if (S[k,8] == "") {
      S[k,8] = NOW                                       # wheels up
      if (S[k,7] == "") S[k,7] = "?"
    }
  } else {                                               # arrival
    if (onground && d < GROUND_NM) { if (S[k,9] == "") S[k,9] = NOW; S[k,15] = "" }
    else if (onground) S[k,15] = ""                       # still at the origin airport
    else if (gs > 60)                                    # straight line + time for the descent/approach
      S[k,15] = NOW + int(d / (gs < 120 ? 120 : gs) * 3600) + (d > RANGE_NM ? 600 : 180)
  }
}

END {
  printf "" > WATCHF                                    # (re)create even when empty
  # Callsigns we have learned fly here are watched every day until they land.
  for (k in keys) if (S[k,5] == "arr") { seen_cs[S[k,3]] = 1; if (S[k,9] != "") landed_cs[S[k,3]] = 1 }
  for (c in R_dst) if (R_dst[c] == IATA && !(c in seen_cs) && !(c in landed_cs)) print c > WATCHF
  n = 0
  for (k in keys) {
    for (i = 1; i <= 20; i++) printf "%s%s", S[k,i], (i < 20 ? "|" : "\n")
    role = S[k,5]; age = NOW - S[k,10]
    det = S[k,19]; if (S[k,20] != "") det = det (det != "" ? " · " : "") S[k,20]
    if (role == "dep") {
      if (S[k,8] != "") { if (NOW - S[k,8] > 3600) continue        # keep an hour after takeoff
                          st = "Departed " clock(S[k,8]); pri = 3; sk = -S[k,8]
                          if (S[k,7] != "" && S[k,7] != "?") det = "Out " clock(S[k,7]) (det != "" ? " · " : "") det }
      else if (S[k,7] != "") { st = "Out " clock(S[k,7]); pri = 1; sk = -S[k,7]
                               det = (S[k,17] >= 3 ? "Taxiing" : "Holding") (det != "" ? " · " : "") det }
      else { if (age > 5400) continue; st = "At gate"; pri = 2; sk = S[k,6] }
      hl = (S[k,7] != "" && S[k,7] != "?" && S[k,8] == "" ) ? 1 : 0
      where = (S[k,14] != "") ? "to " S[k,14] : ""
    } else {
      if (S[k,9] != "") { if (NOW - S[k,9] > 3600) continue        # keep an hour after landing
                          st = "Landed " clock(S[k,9]); pri = 5; sk = -S[k,9] }
      else {
        if (age > 1800) continue                                     # lost track of it
        print S[k,3] > WATCHF                                        # keep following it by callsign
        if (S[k,18] == "ground") {                                   # not yet off at the origin
          st = (S[k,14] != "" ? "At " S[k,14] : "At origin"); pri = 4; sk = 9e9
          det = (S[k,17] >= 3 ? "Taxiing" : "At gate") (det != "" ? " · " det : "")
        } else {
          st = (S[k,15] != "") ? "Arriving " clock(S[k,15]) : "Inbound"; pri = 4; sk = S[k,15] + 0
          det = "In air · " int(S[k,16] * 1.15078 + 0.5) " mi out" (det != "" ? " · " det : "")
        }
      }
      hl = 0; where = (S[k,14] != "") ? "from " S[k,14] : "inbound"
    }
    n++; line[n] = pri "|" sk "|" S[k,4] "|" where "|" st "|" det "|" hl
  }
  # sort rows: priority, then key (insertion sort; few rows)
  for (i = 2; i <= n; i++) {
    v = line[i]; split(v, a, "|"); j = i - 1
    while (j >= 1) { split(line[j], b, "|"); if (b[1] + 0 < a[1] + 0 || (b[1] == a[1] && b[2] + 0 <= a[2] + 0)) break
                     line[j + 1] = line[j]; j-- }
    line[j + 1] = v
  }
  printf "" > ROWS
  for (i = 1; i <= n && i <= 8; i++) { sub(/^[^|]*\|[^|]*\|/, "", line[i]); print line[i] > ROWS }
}
