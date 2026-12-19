#!/usr/bin/env python3
"""Static check for 65816 register-width mismatches in the ca65/libSFX sources.

libSFX's RW macros track the accumulator/index width *textually*. A label that
is reached by a branch from code in one width, but assembled under another
(typically code after an early `RW a8 / rts`), gets immediates encoded with the
wrong size and the CPU executes garbage. This walks src/main.s plus its
includes, records the tracked width at every branch/jump site and at every
fall-through, and reports labels whose incoming widths disagree.

  python3 tools/check_rw.py        # exit code 1 if problems are found
"""
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))


def load(path, out):
    for n, raw in enumerate(open(os.path.join(ROOT, path)), 1):
        line = raw.split(';', 1)[0].rstrip()
        m = re.match(r'\s*\.include\s+"(src/[^"]+\.s)"', line)
        if m:
            load(m.group(1), out)
            continue
        out.append((path, n, line))


def width(spec, cur):
    a, i = cur
    if 'a8' in spec:
        a = 8
    if 'a16' in spec:
        a = 16
    if 'i8' in spec:
        i = 8
    if 'i16' in spec:
        i = 16
    return (a, i)


BRANCH = re.compile(r'\s+(bra|brl|beq|bne|bcc|bcs|bpl|bmi|bvc|bvs|jmp)\s+([@:\w][\w+\-]*)\s*$', re.I)
END = re.compile(r'\s+(rts|rtl|rti|bra|brl|jmp)\b', re.I)
LABEL = re.compile(r'^(@?\w+|):')


def main():
    lines = []
    load('src/main.s', lines)
    # strip macro bodies (BEAM_SIDE enters and leaves in a16)
    body, skip = [], False
    for f, n, l in lines:
        if re.match(r'\s*\.macro\b', l):
            skip = True
            continue
        if re.match(r'\s*\.endmacro\b', l):
            skip = False
            continue
        if not skip:
            body.append((f, n, l))

    # index labels
    scope = ''
    labels = []          # (idx, key)
    unnamed = []         # idx of unnamed labels
    for idx, (f, n, l) in enumerate(body):
        m = LABEL.match(l)
        if not m:
            continue
        name = m.group(1)
        if name == '':
            unnamed.append(idx)
        elif name.startswith('@'):
            labels.append((idx, scope + name))
        else:
            scope = name
            labels.append((idx, name))
    key_at = {i: k for i, k in labels}
    idx_of = {k: i for i, k in labels}

    def resolve(idx, target, scope):
        if target.startswith(':'):
            k = target.count('+') or -target.count('-')
            if k > 0:
                nxt = [u for u in unnamed if u > idx]
                return nxt[k - 1] if len(nxt) >= k else None
            prv = [u for u in unnamed if u <= idx]
            return prv[k] if len(prv) >= -k else None
        if target.startswith('@'):
            return idx_of.get(scope + target)
        return idx_of.get(target)

    incoming = {}        # label idx -> list of (state, where)
    state = None
    scope = ''
    assumed = set()
    problems = []
    for idx, (f, n, l) in enumerate(body):
        m = LABEL.match(l)
        if m:
            if m.group(1) and not m.group(1).startswith('@'):
                scope = m.group(1)
            if state is not None:
                incoming.setdefault(idx, []).append((state, f'{f}:{n} (fall-through)'))
            rest = l[len(m.group(0)):]
        else:
            rest = l
        if re.search(r'\bRW_assume\b', rest):
            state = width(rest, state or (None, None))
            assumed.add(idx)
            incoming.setdefault(idx, [])
            for j in range(idx - 1, -1, -1):        # attach to the label just above
                if LABEL.match(body[j][2]):
                    assumed.add(j)
                    break
                if body[j][2].strip():
                    break
            continue
        mm = re.search(r'\bRW\s+([ai0-9]+)', rest)
        if mm and state is not None:
            state = width(mm.group(1), state)
        b = BRANCH.match(' ' + rest.strip()) if rest.strip() else None
        if b and state is not None:
            tgt = resolve(idx, b.group(2), scope)
            if tgt is not None:
                incoming.setdefault(tgt, []).append((state, f'{f}:{n} ({b.group(1)} {b.group(2)})'))
        if END.match(' ' + rest.strip() if rest.strip() else ''):
            op = rest.strip().split()[0].lower()
            if op in ('rts', 'rtl', 'rti', 'bra', 'brl') or (op == 'jmp' and '(' not in rest):
                state = None
        if m and state is None and idx in incoming and incoming[idx]:
            state = incoming[idx][0][0]

    # label state as assembled = the first fall-through/branch state seen before it textually;
    # simplest robust rule: all incoming states must agree on A and X width.
    for idx, ins in sorted(incoming.items()):
        states = {s for s, _ in ins if s and None not in s}
        if len(states) > 1:
            f, n, l = body[idx]
            problems.append(f'{f}:{n}: label "{l.strip()}" reached with different widths:\n' +
                            '\n'.join(f'    {s} from {w}' for s, w in ins))
    # code after an early return: label with no fall-through whose assembled width
    # (the tracker state left by the code above) differs from the branch sources
    state = None
    for idx, (f, n, l) in enumerate(body):
        m = LABEL.match(l)
        rest = l[len(m.group(0)):] if m else l
        if m and idx not in assumed:
            srcs = [s for s, w in incoming.get(idx, []) if 'fall-through' not in w]
            ft = any('fall-through' in w for _, w in incoming.get(idx, []))
            if srcs and not ft and state and srcs[0] != state:
                problems.append(f'{f}:{n}: label "{l.strip()}" assembled as a{state[0]}i{state[1]} '
                                f'but entered as a{srcs[0][0]}i{srcs[0][1]}')
        if re.search(r'\bRW_assume\b', rest):
            state = width(rest, state or (None, None))
            continue
        mm = re.search(r'\bRW\s+([ai0-9]+)', rest)
        if mm and state is not None:
            state = width(mm.group(1), state)

    # subroutine calls: caller width must match the callee's RW_assume
    entry = {}
    for idx, (f, n, l) in enumerate(body):
        m = LABEL.match(l)
        if m and m.group(1) and not m.group(1).startswith('@'):
            for j in range(idx, min(idx + 3, len(body))):
                mm = re.search(r'\bRW_assume\s+(\w+)', body[j][2])
                if mm:
                    entry[m.group(1)] = width(mm.group(1), (None, None))
                    break
    state, scope = None, ''
    for idx, (f, n, l) in enumerate(body):
        m = LABEL.match(l)
        rest = l[len(m.group(0)):] if m else l
        if m and m.group(1) and not m.group(1).startswith('@'):
            scope = m.group(1)
        if re.search(r'\bRW_assume\b', rest):
            state = width(rest, state or (None, None))
            continue
        mm = re.search(r'\bRW\s+([ai0-9]+)', rest)
        if mm and state is not None:
            state = width(mm.group(1), state)
        c = re.match(r'\s*(jsr|jmp)\s+(\w+)\s*$', rest)
        if c and c.group(2) in entry and state:
            want = entry[c.group(2)]
            bad = (want[0] and state[0] and want[0] != state[0]) or (want[1] and state[1] and want[1] != state[1])
            if bad:
                problems.append(f'{f}:{n}: {c.group(1)} {c.group(2)} from a{state[0]}i{state[1]}, '
                                f'callee assumes a{want[0]}i{want[1]}')

    if problems:
        print('\n'.join(problems))
        print(f'\n{len(problems)} register-width problem(s)')
        sys.exit(1)
    print('register widths consistent')


if __name__ == '__main__':
    main()
