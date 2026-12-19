#!/usr/bin/env python3
"""Move list, motion specials and chain combos for every car.

This is the one place to tune the fighting: tools/build_assets.py calls
write_moves() to generate data/moves.inc (the Mv* tables, SpecCar* and
ComboCar* tables and the MOVE_* ids) that src/fighter.s includes.

Two separate systems:
  * Motion specials (Mortal Kombat style): two d-pad taps relative to facing,
    then a button. Each car owns its specials; Down, Up + Y is shared.
  * Chain combos (Street Fighter / Killer Instinct style): a sequence of attack
    buttons. The first press is the normal for that button (Y door slap,
    B handbrake whip, R nitro ram). Every further press that comes while the
    previous hit is connecting cancels into the next chain hit; the opponent
    stays in hitstun the whole way, so a chain entered in time cannot be broken.
    Chains never use a special's input.
"""

# kinds (src/defs.i)
K_MELEE, K_AIR, K_BLAST, K_NITRO, K_THROW, K_TELE = 0, 2, 4, 6, 8, 10
# flags
F_JUGGLE, F_LAUNCH, F_UNBLOCK, F_FINISH, F_COUNTER = 1, 2, 4, 8, 16
FR = dict(IDLE='FR_IDLE', BRAKE='FR_BRAKE', HIT='FR_HIT', LEAN='FR_LEAN',
          WHIP1='FR_WHIP1', WHIP2='FR_WHIP2')


def mv(name, su, ac, rc, dmg, reach, dash, stun, knock, frames, kind=K_MELEE, door=0,
       hits=1, gap=0, spin=0, pspeed=0, plife=0, pbig=0, flags=0):
    s, a, r = frames.split('/')
    return dict(name=name, su=su, ac=ac, rc=rc, dmg=dmg, reach=reach, dash=dash, stun=stun,
                knock=knock, f=(FR[s], FR[a], FR[r]), kind=kind, door=door, hits=hits, gap=gap,
                spin=spin, ps=pspeed, pl=plife, pb=pbig, flags=flags)


# K_AIR moves: startup + active must equal 27 (the lift arc).
MOVES = [
    # ---- normals and shared specials
    mv('DOOR',      4,  6, 12,  8, 108,   0, 16,  40, 'IDLE/IDLE/IDLE', door=1),
    mv('WHIP',      5,  6, 14, 11, 104,  24, 20,  64, 'WHIP1/WHIP2/WHIP1'),
    mv('BLAST',    10,  6, 18,  9,   0,   0, 18,  40, 'BRAKE/BRAKE/BRAKE', K_BLAST, pspeed=5, plife=60),
    mv('NITRO',     3, 14, 18, 13, 100,  96, 22,  72, 'LEAN/LEAN/BRAKE', K_NITRO),
    mv('THROW',     4,  3, 22, 14, 100,   0, 16,  64, 'BRAKE/BRAKE/BRAKE', K_THROW),
    mv('HYDRO',     4, 23, 12, 14, 104,  40, 24,  64, 'IDLE/IDLE/BRAKE', K_AIR),
    # ---- Stingray
    mv('BIGBLOCK',  4, 16, 20, 16, 100, 112, 26,  88, 'LEAN/LEAN/IDLE', K_NITRO),
    mv('SPLIT',     4, 22, 16,  5, 110,   8, 12,  24, 'IDLE/IDLE/IDLE', door=1, hits=3, gap=7),
    mv('SHOTGUN',   6,  4, 16, 12,   0,   0, 20,  56, 'BRAKE/BRAKE/BRAKE', K_BLAST, pspeed=8, plife=14),
    mv('STINGBACK', 3, 16, 14,  0,   0,   0,  0,   0, 'BRAKE/BRAKE/WHIP2', door=1, hits=0, flags=F_COUNTER),
    mv('FUELFLIP',  6,  5, 18,  9, 104,  16, 20,  12, 'WHIP1/WHIP2/WHIP1', flags=F_LAUNCH),
    # ---- Testarossa
    mv('TORNADO',   6, 21, 12,  9, 112,  48, 18,  56, 'IDLE/IDLE/BRAKE', K_AIR, hits=2, gap=9, spin=1),
    mv('RAZOR',     3, 10, 16,  7, 104,  80, 14,  48, 'LEAN/LEAN/LEAN', hits=2, gap=5),
    mv('INFERNO',  14,  6, 22, 15,   0,   0, 24,  64, 'BRAKE/BRAKE/BRAKE', K_BLAST, pspeed=3, plife=90, pbig=1),
    mv('PRANCE',    5, 22, 12, 10, 104,  88, 20,  40, 'IDLE/IDLE/BRAKE', K_AIR, spin=1),
    mv('ROSSORUSH', 5, 18, 18,  6, 104,  96, 16,  20, 'LEAN/LEAN/IDLE', K_NITRO, hits=3, gap=6),
    # ---- Countach
    mv('WEDGE',     4, 18, 18,  8, 104, 104, 20,  56, 'LEAN/LEAN/IDLE', K_NITRO, hits=2, gap=8),
    mv('SCISSOR',   6, 18, 16,  6, 108,  16, 14,  32, 'IDLE/IDLE/IDLE', door=1, hits=3, gap=6),
    mv('TORO',      8,  6, 18, 11,   0,   0, 20,  48, 'BRAKE/BRAKE/BRAKE', K_BLAST, pspeed=7, plife=40),
    mv('BULLUP',    5,  6, 18, 10, 104,  32, 20,  14, 'BRAKE/LEAN/IDLE', flags=F_LAUNCH),
    mv('V12HOWL',  12,  6, 18, 14, 100,  48, 24,  80, 'BRAKE/LEAN/IDLE', K_NITRO, flags=F_UNBLOCK),
    # ---- 69 Charger
    mv('HEMI',     10, 16, 22, 18, 100, 120, 28,  96, 'BRAKE/LEAN/IDLE', K_NITRO),
    mv('BURNOUT',   5, 24, 16,  4, 112,   0, 10,  20, 'WHIP1/WHIP2/WHIP1', hits=4, gap=6),
    mv('RAMP',      6, 21, 14, 15, 104,  56, 24,  72, 'LEAN/IDLE/BRAKE', K_AIR),
    mv('BULLDOG',   3, 16, 16,  0,   0,   0,  0,   0, 'BRAKE/BRAKE/WHIP2', hits=0, flags=F_COUNTER),
    mv('BLOWER',   14,  6, 20, 14,   0,   0, 24,  64, 'BRAKE/BRAKE/BRAKE', K_BLAST, pspeed=3, plife=100, pbig=1),
    # ---- DeLorean
    mv('FLUX',     16,  6, 16, 13, 112,   0, 22,  64, 'IDLE/WHIP2/WHIP1', K_TELE),
    mv('GULLWING',  5, 14, 14,  8, 108,  24, 18,  40, 'IDLE/IDLE/IDLE', door=1, hits=2, gap=7),
    mv('PLUTONIUM', 6,  4, 18,  8,   0,   0, 16,  36, 'BRAKE/BRAKE/BRAKE', K_BLAST, pspeed=9, plife=30),
    mv('BOLT',     10,  4, 20,  9,   0,   0, 18,  40, 'BRAKE/BRAKE/BRAKE', K_BLAST, pspeed=10, plife=26, flags=F_UNBLOCK),
    mv('GLIDE',     6, 21, 12,  9, 104,  96, 18,  40, 'IDLE/IDLE/BRAKE', K_AIR, door=1),
    # ---- 930 Turbo
    mv('TURBOLAG', 14, 12, 16, 17, 104, 128, 26,  88, 'BRAKE/LEAN/IDLE', K_NITRO),
    mv('WHALETAIL', 5, 22, 14,  7, 108,  40, 16,  48, 'IDLE/IDLE/IDLE', K_AIR, hits=2, gap=9, spin=1),
    mv('WASTEGATE',12,  6, 20, 13,   0,   0, 24,  64, 'BRAKE/BRAKE/BRAKE', K_BLAST, pspeed=4, plife=80, pbig=1),
    mv('LIFTOFF',   5,  5, 18,  9, 108,   8, 20,  12, 'WHIP1/WHIP2/WHIP1', flags=F_LAUNCH),
    mv('FLURRY',    6, 20, 16,  5, 104,  80, 14,  16, 'LEAN/LEAN/IDLE', K_NITRO, hits=4, gap=5),
    # ---- chain hits (only reachable inside a chain)
    mv('CH_JAB',    3,  3,  9,  4, 110,  12, 22,   6, 'IDLE/IDLE/IDLE', door=1, flags=F_JUGGLE),
    mv('CH_SHOVE',  3,  4, 10,  5, 106,  24, 22,   8, 'LEAN/LEAN/IDLE', flags=F_JUGGLE),
    mv('CH_TAIL',   3,  4, 10,  6, 106,   8, 22,   8, 'WHIP1/WHIP2/WHIP1', flags=F_JUGGLE),
    mv('CH_POP',    3,  4, 10,  5, 104,  20, 22,   8, 'BRAKE/LEAN/IDLE', K_NITRO, flags=F_JUGGLE),
    mv('CH_LAUNCH', 4,  4, 14,  6, 106,  10, 22,   6, 'BRAKE/WHIP2/WHIP1', flags=F_LAUNCH | F_JUGGLE),
    mv('CH_RISE',   4, 23,  8,  7, 112,  16, 26,  64, 'IDLE/IDLE/BRAKE', K_AIR, flags=F_JUGGLE | F_FINISH),
    # ---- combo finishers, one per car
    mv('FIN_STING', 4,  8, 20, 12, 110,  24, 30, 110, 'WHIP1/WHIP2/WHIP2', door=1, hits=2, gap=5, flags=F_FINISH | F_JUGGLE),
    mv('FIN_ROSSO', 4, 12, 20,  8, 108,  64, 30, 110, 'LEAN/LEAN/IDLE', K_NITRO, hits=2, gap=6, flags=F_FINISH | F_JUGGLE),
    mv('FIN_TORO',  4,  6, 20, 13, 108,  40, 30,  40, 'BRAKE/LEAN/IDLE', flags=F_LAUNCH | F_FINISH | F_JUGGLE),
    mv('FIN_HEMI',  5, 10, 22, 15, 104, 112, 30, 120, 'BRAKE/LEAN/BRAKE', K_NITRO, flags=F_FINISH | F_JUGGLE),
    mv('FIN_FLUX',  8,  6, 18, 13, 112,   0, 30,  90, 'IDLE/WHIP2/WHIP1', K_TELE, flags=F_FINISH | F_JUGGLE),
    mv('FIN_TURBO', 4, 23, 12,  7, 110,  40, 30,  90, 'IDLE/IDLE/IDLE', K_AIR, hits=2, gap=8, spin=1, flags=F_FINISH | F_JUGGLE),
]

# Motion specials per car: (tap1, tap2, button, move)
SPECIALS = [
    [('F', 'F', 'B', 'BIGBLOCK'), ('B', 'B', 'Y', 'SPLIT'), ('D', 'D', 'X', 'SHOTGUN'),
     ('D', 'F', 'Y', 'STINGBACK'), ('F', 'B', 'B', 'FUELFLIP')],                       # 63 Stingray
    [('F', 'F', 'B', 'TORNADO'), ('B', 'F', 'Y', 'RAZOR'), ('D', 'D', 'X', 'INFERNO'),
     ('D', 'F', 'B', 'PRANCE'), ('B', 'B', 'X', 'ROSSORUSH')],                         # Testarossa
    [('F', 'F', 'B', 'WEDGE'), ('B', 'F', 'Y', 'SCISSOR'), ('D', 'D', 'X', 'TORO'),
     ('D', 'F', 'B', 'BULLUP'), ('B', 'D', 'Y', 'V12HOWL')],                           # Countach
    [('F', 'F', 'B', 'HEMI'), ('B', 'B', 'Y', 'BURNOUT'), ('D', 'D', 'X', 'RAMP'),
     ('D', 'B', 'Y', 'BULLDOG'), ('D', 'F', 'X', 'BLOWER')],                           # 69 Charger
    [('F', 'F', 'B', 'FLUX'), ('B', 'B', 'Y', 'GULLWING'), ('D', 'D', 'X', 'PLUTONIUM'),
     ('D', 'F', 'X', 'BOLT'), ('F', 'B', 'B', 'GLIDE')],                               # DeLorean
    [('F', 'F', 'B', 'TURBOLAG'), ('B', 'F', 'Y', 'WHALETAIL'), ('D', 'D', 'X', 'WASTEGATE'),
     ('D', 'F', 'B', 'LIFTOFF'), ('B', 'B', 'X', 'FLURRY')],                           # 930 Turbo
]
SHARED_SPECIALS = [('D', 'U', 'Y', 'HYDRO')]

SPECIAL_NAMES = dict(
    BIGBLOCK='Big Block Charge', SPLIT='Split-Window Slam (3 hits)', SHOTGUN='Side-Pipe Shotgun',
    STINGBACK='Sting Back (counter stance)', FUELFLIP='Fuel-Injected Flip (launcher)',
    TORNADO='Flat-12 Tornado (2 hits)', RAZOR='Strake Razor (2 hits)', INFERNO='Rosso Inferno (beats projectiles)',
    PRANCE='Prancing Leap (crosses over)', ROSSORUSH='Rosso Rush (3 hits)',
    WEDGE='Wedge Rush (2 hits)', SCISSOR='Scissor Guillotine (3 hits)', TORO='Toro Flame',
    BULLUP='Bull Lift (launcher)', V12HOWL='V12 Howl (unblockable)',
    HEMI='Hemi Ram', BURNOUT='Burnout (4 hits)', RAMP='Ramp Jump',
    BULLDOG='Bulldog Counter (counter stance)', BLOWER='Blower Bomb (beats projectiles)',
    FLUX='88 MPH (reappears behind)', GULLWING='Gullwing Slam (2 hits)', PLUTONIUM='Plutonium Bolt',
    BOLT='1.21 Gigawatts (unblockable)', GLIDE='Gullwing Glide (crosses over)',
    TURBOLAG='Turbo Lag', WHALETAIL='Whale Tail (2 hits)', WASTEGATE='Wastegate (beats projectiles)',
    LIFTOFF='Lift-Off Oversteer (launcher)', FLURRY='Flat-Six Flurry (4 hits)',
    HYDRO='Hydro Slam')

# Chain combos per car: (name, buttons, chain moves for presses 2..n)
COMBOS = [
    [('STINGER',            'YYB',   ['CH_JAB', 'CH_TAIL']),
     ('SPLIT DECISION',     'YBXB',  ['CH_TAIL', 'CH_POP', 'FIN_STING']),
     ('SIDE PIPE SYMPHONY', 'BYYXR', ['CH_JAB', 'CH_JAB', 'CH_LAUNCH', 'CH_RISE'])],
    [('FLAT TWELVE',        'BBY',   ['CH_TAIL', 'CH_JAB']),
     ('PRANCING HORSE',     'YXYR',  ['CH_POP', 'CH_JAB', 'FIN_ROSSO']),
     ('MARANELLO MAULER',   'RYBYX', ['CH_JAB', 'CH_TAIL', 'CH_LAUNCH', 'CH_RISE'])],
    [('WEDGE WORK',         'YYY',   ['CH_JAB', 'CH_JAB']),
     ('SCISSOR LIFT',       'BYXR',  ['CH_JAB', 'CH_LAUNCH', 'CH_RISE']),
     ('RAGING BULL',        'YBYBR', ['CH_TAIL', 'CH_JAB', 'CH_SHOVE', 'FIN_TORO'])],
    [('HEMI HOOK',          'BYB',   ['CH_SHOVE', 'CH_TAIL']),
     ('BURNOUT BLITZ',      'YYXR',  ['CH_JAB', 'CH_POP', 'FIN_HEMI']),
     ('BIG BLOCK BEATDOWN', 'RBYXB', ['CH_TAIL', 'CH_SHOVE', 'CH_POP', 'FIN_HEMI'])],
    [('GULLWING GRIND',     'YBB',   ['CH_TAIL', 'CH_SHOVE']),
     ('FLUX CAPACITOR',     'BXYR',  ['CH_POP', 'CH_JAB', 'FIN_FLUX']),
     ('TIME CIRCUIT',       'YYBXR', ['CH_JAB', 'CH_TAIL', 'CH_LAUNCH', 'CH_RISE'])],
    [('WHALE SLAP',         'YBY',   ['CH_SHOVE', 'CH_JAB']),
     ('FLAT SIX FURY',      'BBXR',  ['CH_TAIL', 'CH_POP', 'FIN_TURBO']),
     ('WIDOWMAKER',         'RYYBX', ['CH_JAB', 'CH_JAB', 'CH_LAUNCH', 'CH_RISE'])],
]
BUTTON_CODE = dict(Y=1, B=2, X=3, R=4)

# Wrecks (the finishing move after the deciding round): three taps + button,
# from the right range, while DEMOLISH IT! is up. Scripts live in src/fatality.s.
FATALITIES = [
    ('SIDE PIPE INFERNO',   ('F', 'D', 'F'), 'B', 'close'),   # 63 Stingray
    ('FLAT TWELVE FURNACE', ('D', 'D', 'F'), 'Y', 'close'),   # Testarossa
    ('SKY HIGH STAMPEDE',   ('B', 'B', 'F'), 'B', 'far'),     # Countach
    ('HOOD HOP CRUSH',      ('F', 'B', 'F'), 'X', 'far'),     # 69 Charger
    ('OUTATIME',            ('F', 'F', 'F'), 'B', 'far'),     # DeLorean
    ('OVERSTEER OBLIVION',  ('B', 'D', 'B'), 'X', 'close'),   # 930 Turbo
]
FATAL_BLURB = [
    'backs up, revs and nitro-rams the wreck into a rolling, exploding fireball',
    'spins into the wreck like a grinder until it burns and blows',
    'gores the wreck so high it leaves the screen, then it comes down in flames',
    'hops onto the roof, crushes it flat, and the blast throws it clear',
    'hits 88 MPH: three lightning strikes and the wreck is gone, leaving two fire trails',
    'whips the tail out, sends the wreck cartwheeling off the road; boom, off camera',
]
COMBO_NAMES = [c[0] for car in COMBOS for c in car] + ['COUNTER!', 'DEMOLISH IT!', 'TOTALED!'] + \
    [f[0] for f in FATALITIES]


def msg_label(m):
    return 'MSG_' + m.replace(' ', '_').replace('!', '').replace('.', '')


def check():
    ids = {m['name']: i * 2 for i, m in enumerate(MOVES)}
    for m in MOVES:
        if m['kind'] == K_AIR:
            assert m['su'] + m['ac'] == 27, m['name']
    for car, combos in enumerate(COMBOS):
        seen = {}
        for name, btns, moves in combos:
            assert 2 <= len(btns) <= 5 and len(moves) == len(btns) - 1, name
            assert btns[0] in 'YBR', f'{name}: starts on a normal with a hit (Y, B or R)'
            for k in range(2, len(btns) + 1):     # shared prefixes must agree on the moves
                key = btns[:k]
                mv_ = moves[k - 2]
                assert seen.setdefault(key, mv_) == mv_, f'{name}: prefix {key} conflicts'
            for x in moves:
                assert x in ids, x
        for a, b, btn, x in SPECIALS[car] + SHARED_SPECIALS:
            assert x in ids, x
        ins = [(a, b, btn) for a, b, btn, _ in SPECIALS[car] + SHARED_SPECIALS]
        assert len(ins) == len(set(ins)), f'car {car}: duplicate special input'
    return ids


def write_moves(path):
    ids = check()
    out = ['; generated by tools/moves.py - edit that file, not this one', '']
    for m in MOVES:
        out.append(f"MOVE_{m['name']:<12}= {ids[m['name']]}")
    out.append(f'MOVE_COUNT      = {len(MOVES)}')
    out.append('')

    def col(label, key, fmt=str):
        vals = [fmt(m[key]) for m in MOVES]
        out.append(f'{label}:')
        for i in range(0, len(vals), 12):
            out.append('        .word ' + ', '.join(vals[i:i + 12]))
    for label, key in (('MvStartup', 'su'), ('MvActive', 'ac'), ('MvRecover', 'rc'), ('MvDamage', 'dmg'),
                       ('MvReach', 'reach'), ('MvDash', 'dash'), ('MvStun', 'stun'), ('MvKnock', 'knock'),
                       ('MvDoor', 'door'), ('MvKind', 'kind'), ('MvHits', 'hits'), ('MvGap', 'gap'),
                       ('MvSpin', 'spin'), ('MvPSpeed', 'ps'), ('MvPLife', 'pl'), ('MvPBig', 'pb'),
                       ('MvFlags', 'flags')):
        col(label, key)
    for label, i in (('MvFrame', 0), ('MvFrameA', 1), ('MvFrameR', 2)):
        vals = [m['f'][i] for m in MOVES]
        out.append(f'{label}:')
        for j in range(0, len(vals), 6):
            out.append('        .word ' + ', '.join(vals[j:j + 6]))
    out.append('')
    d = dict(F='DIR_F', B='DIR_B', D='DIR_D', U='DIR_U')
    for car, sp in enumerate(SPECIALS):
        out.append(f'SpecCar{car}:')
        for a, b, btn, x in sp + SHARED_SPECIALS:
            out.append(f'        .word {d[a]}, {d[b]}, JOY_{btn}, MOVE_{x}')
        out.append('        .word 0')
    out.append('SpecTable: .addr ' + ', '.join(f'SpecCar{c}' for c in range(len(SPECIALS))))
    out.append('')
    out.append('; chains: length, packed buttons (3 bits per press, first press lowest),')
    out.append('; name message, chain moves for presses 2..5 (unused = 0). 14 bytes each.')
    for car, combos in enumerate(COMBOS):
        out.append(f'ComboCar{car}:')
        for name, btns, moves in combos:
            code = 0
            for k, b in enumerate(btns):
                code |= BUTTON_CODE[b] << (3 * k)
            mvs = [f'MOVE_{x}' for x in moves] + ['0'] * (4 - len(moves))
            out.append(f'        .word {len(btns)}, ${code:04X}, {msg_label(name)}, ' + ', '.join(mvs) +
                       f'   ; {btns}')
        out.append('        .word 0')
    out.append('ComboTable: .addr ' + ', '.join(f'ComboCar{c}' for c in range(len(COMBOS))))
    out.append('')
    out.append('; wrecks: tap0, tap1, tap2, button, range (0 close / 1 far), script, name')
    out.append('FatalTab:')
    for car, (name, taps, btn, rng) in enumerate(FATALITIES):
        t = ', '.join(d[x] for x in taps)
        out.append(f'        .word {t}, JOY_{btn}, {0 if rng == "close" else 1}, .loword(FatalScript{car}), {msg_label(name)}')
    out.append('')
    out.append('; CPU: each chain as an input macro, presses 12 frames apart (2 frames per step)')
    for car, combos in enumerate(COMBOS):
        for i, (name, btns, _) in enumerate(combos):
            steps = []
            for b in btns:
                steps += [f'JOY_{b}'] + ['0'] * 5
            out.append(f'BotChain{car}_{i}: .word ' + ', '.join(steps) + ', $FFFF')
    out.append('BotChainTab:')
    for car, combos in enumerate(COMBOS):
        names = [f'.loword(BotChain{car}_{i})' for i in range(len(combos))]
        names += names[:4 - len(names)]
        out.append('        .word ' + ', '.join(names[:4]))
    open(path, 'w').write('\n'.join(out) + '\n')


if __name__ == '__main__':
    write_moves('data/moves.inc')
    print('ok')


CAR_TITLES = ["'63 Stingray", 'Testarossa', 'Countach', "'69 Charger", 'DeLorean', '930 Turbo']
TAP = dict(F='Fwd', B='Back', D='Down', U='Up')
ARROW = dict(F='&rarr;', B='&larr;', D='&darr;', U='&uarr;')
MD_ARROW = dict(F='→', B='←', D='↓', U='↑')


def controls_text():
    """Plain-text move list for CONTROLS.txt."""
    lines = ['SPECIALS (two taps relative to facing, then the button)',
             '  every car     Down, Up + Y      Hydro Slam']
    for car, sp in enumerate(SPECIALS):
        for i, (a, b, btn, x) in enumerate(sp):
            head = CAR_TITLES[car].replace("'", '') if i == 0 else ''
            lines.append(f'  {head:<13} {TAP[a] + ", " + TAP[b] + " + " + btn:<17} {SPECIAL_NAMES[x]}')
    lines += ['', 'WRECKS (after the deciding round, while DEMOLISH IT! is up: three taps + button,',
              '        from the right distance)']
    for car, (name, taps, btn, rng) in enumerate(FATALITIES):
        lines.append(f'  {CAR_TITLES[car].replace(chr(39), ""):<13} {", ".join(TAP[t] for t in taps) + " + " + btn:<21} {rng:<6} {name.title()}')
    lines += ['', 'CHAIN COMBOS (press in rhythm, each press while the last hit is landing;',
              '              the first press is the normal, nothing breaks a chain in time)']
    for car, combos in enumerate(COMBOS):
        for i, (name, btns, _) in enumerate(combos):
            head = CAR_TITLES[car].replace("'", '') if i == 0 else ''
            lines.append(f'  {head:<13} {" ".join(btns):<17} {name.title()}')
    return '\n'.join(lines)


def readme_tables():
    out = ['| Car | Motion specials | Chain combos |', '|---|---|---|']
    for car in range(len(SPECIALS)):
        sp = '<br>'.join(f'{MD_ARROW[a]} {MD_ARROW[b]} + {btn} {SPECIAL_NAMES[x]}' for a, b, btn, x in SPECIALS[car])
        cb = '<br>'.join(f'{" ".join(btns)} {name.title()}' for name, btns, _ in COMBOS[car])
        out.append(f'| {CAR_TITLES[car]} | {sp} | {cb} |')
    return '\n'.join(out)


def site_cards():
    out = []
    for car in range(len(SPECIALS)):
        out.append(f'    <div class="card"><p class="car">{CAR_TITLES[car].replace(chr(39), "&rsquo;")}</p>')
        for a, b, btn, x in SPECIALS[car]:
            out.append(f'      <div><kbd>{ARROW[a]}{ARROW[b]}{btn}</kbd>{SPECIAL_NAMES[x]}</div>')
        out.append('      <p class="sub">Chains</p>')
        for name, btns, _ in COMBOS[car]:
            out.append(f'      <div><kbd>{" ".join(btns)}</kbd>{name.title()}</div>')
        fname, taps, btn, rng = FATALITIES[car]
        out.append('      <p class="sub">Wreck</p>')
        out.append(f'      <div><kbd>{"".join(ARROW[t] for t in taps)}{btn}</kbd>{fname.title()} ({rng})</div>')
        out.append('    </div>')
    return '\n'.join(out)
