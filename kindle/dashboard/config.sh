# Dashboard settings. Edit DASH_URL (and optionally Wi-Fi) before first start.

# Where the dashboard image lives (from the GitHub Pages setup).
DASH_URL="https://matty-doop.github.io/kindle-dash/dash-daeaa084d03ce8b4.png"

# Optional but recommended: lets the dashboard rejoin Wi-Fi by itself if the
# Kindle drops its saved network after waking from sleep. 2.4 GHz network only.
WIFI_SSID=""
WIFI_PSK=""

# How often to check for a new image, in seconds.
INTERVAL=300               # on the charger (stays awake)
BATTERY_INTERVAL=1800      # on battery (sleeps in between)
BATTERY_LOW_INTERVAL=3600  # on battery below 20%

# Overnight: check once an hour.
NIGHT_START="23:00"
NIGHT_END="06:00"

# Frontlight (on the charger; always off on battery). Levels 0..24.
LIGHT=1              # 1 = follow the schedule below, 0 = fixed FLINTENSITY
EVENING_LIGHT=8      # sunset -> BEDTIME
NIGHT_LIGHT=2        # BEDTIME -> sunrise
BEDTIME="23:00"
LAT=40.8072          # for sunrise/sunset (Grays Woods)
LON=-77.9486
FLINTENSITY=0

TZ="EST5EDT,M3.2.0,M11.1.0"

# While on the charger: live clock, and pages that rotate as name:seconds.
# A page with nothing to show hands its turn on. Set CLOCK/QUOTES/FLIGHTS to 0
# to turn one off.
CLOCK=1
QUOTES=1
PAGES="main:30 quote:30"           # add flights:15 to bring back the flight board

# United flight board (live ADS-B from adsb.fi, routes from adsbdb.com).
# When a United flight leaves the gate, the board takes over for TAP_HOLD s.
FLIGHTS=0
FL_EVERY=30                      # seconds between checks
APT_LAT=40.8493; APT_LON=-77.8487; APT_IATA=SCE
FL_OPS="UAL SKW GJS RPA UCA ASH" # United + United Express operators
# Hubs whose departure areas are scanned to follow SCE-bound flights from takeoff
FL_ORIGINS="41.9786,-87.9048,ORD 38.9445,-77.4558,IAD"
TAP=1          # tap the screen to switch pages (on the charger)
TAP_HOLD=120   # a page you tap to stays up this many seconds
