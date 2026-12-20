#!/usr/bin/env bash
# Assemble the GitHub Pages site into _site/: screenshots from the built data,
# the zipped ROM, and site/index.html. Run after `make`.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf _site && mkdir -p _site/shots
cp site/index.html _site/
pv() { python3 tools/preview_frame.py --scale 1 "$@" > /dev/null; }
pv --zone 1 --kf 18 --curve -90 --camz 40 --p1 3 --p2 1 --flames p1 --text "FIGHT!" --hill -6 --objz "640:6,1664:0,2688:0,3712:1,4736:0" --out _site/shots/sunset.png
pv --kf 12 --curve 60 --car1 2 --car2 5 --p1 1 --p2 3 --flames p2 --proj 124 --text "" --combo "3 HIT COMBO" --objz "560:33,1584:0,2608:0,3632:2,4656:0" --out _site/shots/day.png
pv --zone 2 --kf 34 --curve 30 --car1 0 --car2 1 --p2 6 --p2lift 34 --text "" --hill 8 --objz "500:0,1524:21,2548:0,3572:0" --out _site/shots/night.png
pv --kf 21 --curve -40 --car1 3 --car2 4 --p1 3 --p2 12 --flames p1 --dmg2 2 --text "" --out _site/shots/delorean.png
python3 tools/make_screens.py --shots _site/shots > /dev/null
cat > _site/CONTROLS.txt <<'TXT'
STR33T FIGHTER - controls (both pads)

FLOW     Title: START -> car select: d-pad picks, any face button locks in
         -> VS -> best of 3 -> winner presses a button -> back to car select.
         Same car twice = alt paint. Not locked in when the 10 s countdown
         ends = the CPU drives your default car (play solo from either pad).

GROUND   A jump | Y door slap | B handbrake whip | X exhaust blast
         L / R toward opponent: throw if touching (beats block), else nitro ram
         L / R away: nitro dash that way | hold back = block
AIR      L / R barrel roll left / right | Y air door chop | B dive slam | X air blast
SPECIALS_AND_CHAINS
Hold SELECT to fast-forward the time of day.
TXT
python3 -c "import sys; sys.path.insert(0, 'tools'); import moves; t = open('_site/CONTROLS.txt').read(); open('_site/CONTROLS.txt', 'w').write(t.replace('SPECIALS_AND_CHAINS', moves.controls_text() + '\n'))"
zip -j -q _site/str33tfighter.zip str33tfighter.sfc _site/CONTROLS.txt
sha="${GITHUB_SHA:-$(git rev-parse HEAD 2>/dev/null || echo dev)}"
sed -i "s/{{VERSION}}/${sha:0:7}/g" _site/index.html
echo "site ready in _site/"
