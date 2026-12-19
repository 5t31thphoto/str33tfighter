#!/usr/bin/env bash
# Assemble the GitHub Pages site into _site/: screenshots from the built data,
# the zipped ROM, and site/index.html. Run after `make`.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf _site && mkdir -p _site/shots
cp site/index.html _site/
pv() { python3 tools/preview_frame.py --scale 1 "$@" > /dev/null; }
pv --kf 18 --curve -90 --camz 40 --p1 3 --p2 1 --flames p1 --text "FIGHT!"        --out _site/shots/sunset.png
pv --kf 12 --curve 60 --car1 2 --car2 5 --p1 1 --p2 3 --flames p2 --proj 124 --text "" --combo "3 HIT COMBO" --out _site/shots/day.png
pv --kf 34 --curve 30 --car1 0 --car2 1 --p2 6 --p2lift 34 --text ""              --out _site/shots/night.png
pv --kf 21 --curve -40 --car1 3 --car2 4 --p1 3 --p2 12 --flames p1 --dmg2 2 --text "" --out _site/shots/delorean.png
python3 tools/make_screens.py --shots _site/shots > /dev/null
cat > _site/CONTROLS.txt <<'TXT'
STR33T FIGHTER - controls (both pads)

FLOW     Title: START -> car select: d-pad picks, any face button locks in
         -> VS -> best of 3 -> winner presses a button -> back to car select.
         Same car twice = alt paint. Not locked in when the 10 s countdown
         ends = the CPU drives your default car (play solo from either pad).

GROUND   A jump | Y door slap | B handbrake whip | X exhaust blast
         L brake-check throw (beats block) | R nitro ram | hold back = block
AIR      L / R barrel roll left / right | Y air door chop | B dive slam | X air blast
SPECIALS (taps relative to facing, then the button)
  every car    Down, Up + Y      Hydro Slam
  63 Stingray  Fwd, Fwd + B      Big Block Charge
               Back, Back + Y    Split-Window Slam
               Down, Down + X    Side-Pipe Shotgun
  Testarossa   Fwd, Fwd + B      Flat-12 Tornado
               Back, Fwd + Y     Strake Razor
               Down, Down + X    Rosso Inferno
  Countach     Fwd, Fwd + B      Wedge Rush
               Back, Fwd + Y     Scissor Guillotine
               Down, Down + X    Toro Flame
  69 Charger   Fwd, Fwd + B      Hemi Ram
               Back, Back + Y    Burnout
               Down, Down + X    Ramp Jump
  DeLorean     Fwd, Fwd + B      88 MPH (vanishes, reappears behind you)
               Back, Back + Y    Gullwing Slam
               Down, Down + X    Plutonium Bolt
  930 Turbo    Fwd, Fwd + B      Turbo Lag
               Back, Fwd + Y     Whale Tail
               Down, Down + X    Wastegate
COMBOS   Door Slap -> Handbrake Whip -> special, on contact
Hold SELECT to fast-forward the time of day.
TXT
zip -j -q _site/str33tfighter.zip str33tfighter.sfc _site/CONTROLS.txt
sha="${GITHUB_SHA:-$(git rev-parse HEAD 2>/dev/null || echo dev)}"
sed -i "s/{{VERSION}}/${sha:0:7}/g" _site/index.html
echo "site ready in _site/"
