#!/usr/bin/env python3
"""Check the desktop shell before/after a workspace switch and clock tick."""
import sys


def load(path):
    with open(path, 'rb') as f:
        magic, dims, maxval, data = f.read().split(b'\n', 3)
    w, h = map(int, dims.split())
    if magic != b'P6' or maxval != b'255' or len(data) != w * h * 3:
        raise ValueError('expected an 8-bit P6 screendump')
    return w, h, data


def pixels(data, x0, y0, x1, y1):
    return [tuple(data[(y * 1024 + x) * 3:(y * 1024 + x) * 3 + 3])
            for y in range(y0, y1) for x in range(x0, x1)]


shots = [load(path) for path in sys.argv[1:]]
if len(shots) != 2 or any((w, h) != (1024, 768) for w, h, _ in shots):
    sys.exit('FAIL expected two 1024x768 screendumps')
checks = []
for i, (_, _, data) in enumerate(shots, 1):
    clock = pixels(data, 750, 4, 1024, 27)
    workspace = pixels(data, 2, 4, 38, 27)
    background = pixels(data, 64, 80, 128, 700)
    power = pixels(data, 968, 6, 1018, 26)    # the Power button, right end
    checks += [
        (f'frame {i}: clock text visible', sum(min(p) > 140 for p in clock) > 150),
        (f'frame {i}: workspace text visible', sum(min(p) > 140 for p in workspace) > 5),
        (f'frame {i}: Power button visible (red, with text)',
         sum(p[0] > p[2] + 10 for p in power) > len(power) * .5 and
         sum(min(p) > 140 for p in power) > 20),
        (f'frame {i}: wallpaper visible', len(set(background)) > 30 and
         sum(p[2] > p[0] + 15 for p in background) > len(background) * .9),
    ]
a, b = (shot[2] for shot in shots)
checks += [
    ('clock advances', pixels(a, 750, 4, 1024, 27) != pixels(b, 750, 4, 1024, 27)),
    ('workspace indicator changes', pixels(a, 2, 4, 38, 27) != pixels(b, 2, 4, 38, 27)),
]
for name, good in checks:
    print(('ok   ' if good else 'FAIL ') + name)
sys.exit(0 if all(good for _, good in checks) else 1)
