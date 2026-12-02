# United flight board for the Kindle dashboard (sourced by loop.sh).
# Live ADS-B positions from adsb.fi (https://adsb.fi, personal use, credited on
# the board) and flight routes from adsbdb.com. Tracks United/United Express
# departures at the airport: at the gate -> OUT of the gate -> departed.

FLIGHTS="${FLIGHTS:-1}"
FL_EVERY="${FL_EVERY:-30}"                     # seconds between ADS-B checks
APT_LAT="${APT_LAT:-40.8493}"; APT_LON="${APT_LON:--77.8487}"   # KUNV
APT_IATA="${APT_IATA:-SCE}"; APT_NAME="${APT_NAME:-State College}"
FL_OPS="${FL_OPS:-UAL SKW GJS RPA UCA ASH}"    # United + United Express operators
FL_DIR=/tmp/flights
FL_ROWS="$FL_DIR/rows.txt"
FL_FONT_B="$DIR/fonts/Inter-Bold.otf"
FL_FONT_M="$DIR/fonts/Inter-Medium.otf"
last_fl=0; fl_checked=""; fl_sum=""

utc_off() {
  z=$(date +%z 2>/dev/null)
  case "$z" in
    [-+][0-9][0-9][0-9][0-9])
      sg=1; [ "${z%"${z#?}"}" = "-" ] && sg=-1
      echo $(( sg * ( $(num "$(echo "$z" | cut -c2-3)") * 60 + $(num "$(echo "$z" | cut -c4-5)") ) )) ;;
    *) echo -300 ;;
  esac
}

# Look up up to 3 new callsigns per check (adsbdb.com); cache unknowns too.
lookup_routes() {
  [ -s "$FL_DIR/need.txt" ] || return 0
  for cs in $(sort -u "$FL_DIR/need.txt" | head -3); do
    grep -q "^$cs|" "$FL_DIR/routes.txt" 2>/dev/null && continue
    j=$(curl -s --max-time 8 "https://api.adsbdb.com/v0/callsign/$cs" 2>/dev/null)
    echo "$j" | awk -v cs="$cs" '
      function grab(s, key,   re) { re = "\"" key "\":\"[^\"]*\""
        if (!match(s, re)) return ""; return substr(s, RSTART + length(key) + 4, RLENGTH - length(key) - 5) }
      function block(s, key,   i, rest) { i = index(s, "\"" key "\":{"); if (!i) return ""
        rest = substr(s, i); return substr(rest, 1, index(rest, "}")) }
      { s = s $0 }
      END { f = grab(s, "callsign_iata"); if (f != "") { d = f; sub(/^[A-Z0-9][A-Z0-9]/, "", d); f = substr(f, 1, 2) " " d }
            print cs "|" f "|" grab(block(s, "origin"), "iata_code") "|" grab(block(s, "destination"), "iata_code") }' \
      >> "$FL_DIR/routes.txt"
  done
}

# Returns 0 if a flight just left the gate (event text in $FL_DIR/events.txt).
fetch_flights() {
  [ "$FLIGHTS" = 1 ] || return 1
  mkdir -p "$FL_DIR"; touch "$FL_DIR/state.txt" "$FL_DIR/routes.txt"
  curl -s --max-time 15 -A "kindle-dash (personal, non-commercial)" \
    -o "$FL_DIR/adsb.json" "https://opendata.adsb.fi/api/v2/lat/$APT_LAT/lon/$APT_LON/dist/60" 2>/dev/null
  [ -s "$FL_DIR/adsb.json" ] || return 1
  tr '{' '\n' < "$FL_DIR/adsb.json" > "$FL_DIR/aircraft.txt"
  : > "$FL_DIR/need.txt"; : > "$FL_DIR/events.txt"
  awk -f "$DIR/flights.awk" -v NOW="$(date +%s)" -v OFF="$(utc_off)" \
      -v APT_LAT="$APT_LAT" -v APT_LON="$APT_LON" -v IATA="$APT_IATA" -v OPS="$FL_OPS" \
      -v ROWS="$FL_ROWS" -v EVENTS="$FL_DIR/events.txt" -v NEED="$FL_DIR/need.txt" \
      "$FL_DIR/state.txt" "$FL_DIR/routes.txt" "$FL_DIR/aircraft.txt" > "$FL_DIR/state.new" \
    && mv "$FL_DIR/state.new" "$FL_DIR/state.txt"
  lookup_routes
  h=$(num "$(date +%H)"); ap=a; [ "$h" -ge 12 ] && ap=p; h=$((h % 12)); [ "$h" = 0 ] && h=12
  fl_checked="$h:$(date +%M)$ap"
  [ -s "$FL_DIR/events.txt" ]
}

# fbink TrueType text in a box: x y w h px font [extra fbink flags...] -- text
fl_text() {
  fx=$1; fy=$2; fw=$3; fh=$4; fpx=$5; ffont=$6; shift 6
  extra=""; while [ "$1" != "--" ]; do extra="$extra $1"; shift; done; shift
  "$FBINK" -q -b $extra -t regular="$ffont",px="$fpx",top="$fy",bottom=$((1448 - fy - fh)),left="$fx",right=$((1072 - fx - fw)) \
    "$*" >/dev/null 2>&1
}

draw_flights() {
  page=flights
  [ -n "$FBINK" ] && [ -f "$FL_FONT_B" ] || return 0
  "$FBINK" -q -b -g file="$ASSETS/flights-bg.png" >/dev/null 2>&1
  y=262
  while IFS='|' read -r flt where st det hl; do
    [ $((y + 128)) -gt 1330 ] && break
    inv=""
    if [ "$hl" = 1 ]; then
      inv="-h"
      "$FBINK" -q -b -h -t regular="$FL_FONT_M",px=20,top=$((y - 6)),bottom=$((1448 - y - 122)),left=40,right=40,padding=BOTH " " >/dev/null 2>&1
    fi
    fl_text 56 "$y" 270 64 52 "$FL_FONT_B" $inv -- "$flt"
    fl_text 330 "$((y + 6))" 260 56 42 "$FL_FONT_B" $inv -- "$where"
    fl_text 590 "$((y + 6))" 440 56 42 "$FL_FONT_B" $inv -- "$st"
    [ -n "$det" ] && fl_text 56 "$((y + 70))" 976 40 30 "$FL_FONT_M" $inv -- "$det"
    y=$((y + 134))
  done < "$FL_ROWS"
  fl_text 56 1386 700 40 26 "$FL_FONT_M" -- "Checked ${fl_checked:-?}"
  "$FBINK" -q -f -s >/dev/null 2>&1
  fl_sum=$(cksum < "$FL_ROWS")
}
