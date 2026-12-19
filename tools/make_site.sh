#!/usr/bin/env bash
# Assemble the GitHub Pages site into _site/: screenshots from the built data,
# the zipped ROM, and site/index.html. Run after `make`.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf _site && mkdir -p _site/shots
cp site/index.html _site/
pv() { python3 tools/preview_frame.py --scale 1 "$@" > /dev/null; }
pv --kf 18 --curve -90 --camz 40 --p1 3 --p2 1 --flames p1 --text "FIGHT!"        --out _site/shots/sunset.png
pv --kf 6  --curve 0               --text "STR33T FIGHTER"                          --out _site/shots/title.png
pv --kf 12 --curve 60 --p1 1 --p2 3 --flames p2 --proj 124 --text "" --combo "3 HIT COMBO" --out _site/shots/day.png
pv --kf 34 --curve 30 --p2 6 --p2lift 34 --text ""                                 --out _site/shots/night.png
cat > _site/CONTROLS.txt <<'TXT'
STR33T FIGHTER - controls (both pads)

GROUND   A jump | Y door slap | B handbrake whip | X exhaust blast
         L brake-check throw (beats block) | R nitro ram | hold back = block
AIR      L / R barrel roll left / right | Y air door chop | B dive slam | X air blast
SPECIALS (taps relative to facing, then the button)
  both        Down, Up + Y      Hydro Slam
  Stingray    Fwd, Fwd + B      Big Block Charge
              Back, Back + Y    Split-Window Slam
              Down, Down + X    Side-Pipe Shotgun
  Testarossa  Fwd, Fwd + B      Flat-12 Tornado
              Back, Fwd + Y     Strake Razor
              Down, Down + X    Rosso Inferno
COMBOS   Door Slap -> Handbrake Whip -> special, on contact
START begins a match (best of 3). Hold SELECT to fast-forward the time of day.
TXT
zip -j -q _site/str33tfighter.zip str33tfighter.sfc _site/CONTROLS.txt
sha="${GITHUB_SHA:-$(git rev-parse HEAD 2>/dev/null || echo dev)}"
sed -i "s/{{VERSION}}/${sha:0:7}/g" _site/index.html
echo "site ready in _site/"
