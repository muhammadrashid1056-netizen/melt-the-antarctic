"""The plan of the town in Zone 2. One winding main road and crooked lanes; houses of different sizes stand along them, turned
to the road, wherever they fit. Then small things. It tries many towns and keeps the fullest one.
Run: python docs/tools/town_layout.py [map.png]   prints VillageConfig.Places (and the streets as Luau, to paint the ground).
World positions; +X is left as you come from the gate, +Z is ahead. Turn as in VillageConfig."""
import math, multiprocessing, os, random, struct, sys, zlib

# Half sizes. Houses: at scale 1. Small things: as they are.
HOUSE = dict(Cottage=(14.5, 10), Gable=(12, 14.5), Long=(14, 12), Tall=(14.5, 14.5), Low=(16.5, 10), Stilt=(12.5, 14.5), Hall=(22, 15), Windmill=(12, 12))
TALL = dict(Cottage=24, Gable=36, Long=36, Tall=53, Low=26, Stilt=37, Hall=68, Windmill=60)
WALL = dict(Bastion=(12, 12), Rampart=(20, 8), Breach=(32, 8))
PROP = dict(StallPurple=(6.5, 7.6), StallRed=(5, 8.3), StallGreen=(7.3, 5), StallBlue=(7, 4.6), Barrel=(1.6, 1.6), Crate=(1.8, 1.8), Well=(4.8, 3.6), Lantern=(1.9, 1),
            Fountain=(8, 8), Fence=(4.2, .5), Bench=(2.6, 1), Cart=(5.3, 2.8), Snowman=(3.2, 1.5), Sign=(2, 2), Logs=(2.3, 2), Pine=(3.6, 3.6),
            Rubble=(6.5, 5), Boulder=(3, 3), Spikes=(5.8, 3.8), Catapult=(10, 4.5), Ballista=(6, 6))
STREETS = [  # name, half width, points it swings through
    ("Main Road", 10, [(0, 228), (2, 290), (0, 340), (14, 374), (56, 384), (98, 368), (130, 348), (168, 336), (210, 342), (246, 364), (280, 376), (318, 376)]),
    ("Breach Street", 9, [(0, 376), (-40, 384), (-84, 372), (-150, 362)]),
    ("Lake Street", 9, [(204, 340), (198, 370), (208, 402), (222, 428), (224, 454), (224, 486)]),
    ("Crooked Lane", 5.5, [(4, 302), (34, 298), (62, 314), (94, 312), (122, 301), (154, 304), (182, 314), (198, 338)]),
    ("Cliff Lane", 5.5, [(62, 384), (66, 406), (94, 412), (128, 404), (160, 411), (188, 403), (204, 390)]),
    ("Cut Lane", 5, [(118, 356), (128, 380), (126, 404)]),
    ("South Court", 5, [(228, 350), (238, 322), (230, 300), (240, 284)]),
    ("Moat Lane", 5, [(266, 372), (272, 400), (262, 424)]),
    ("Mill Lane", 5, [(-46, 384), (-54, 402), (-80, 412)]),
]
SQUARES = [(0, 374, 30), (276, 376, 20), (240, 284, 13)]
GIANT = [(-85, 232, 9, 345), (9, 232, 36, 274)]  # the freed giant charges through the gate and rests at (-57, 319); that scene's camera flies here too
SOLID = [(-88, 270, 5), (-100, 276, 6), (-97, 323, 5), (-118, 262, 5), (44, 246, 5), (67, 273, 6), (-22, 352, 8), (-22, 330, 7), (140, 272, 6)]  # trees, rock, deposit, eggs
FIXED = [  # the wall on the right, with its towers, and the two big houses
    ("Bastion", -128, 262, -90, 1), ("Rampart", -131, 290, -96, 1), ("Bastion", -134, 320, -90, 1), ("Breach", -135, 362, -90, 1), ("Bastion", -134, 404, -90, 1), ("Rampart", -131, 431, -84, 1), ("Bastion", -128, 456, -90, 1),
    ("Hall", -20, 432, 0, 1.2), ("Hall", 163, 374, 14, 1.05), ("Windmill", -94, 436, 150, 1.25), ("Tall", 46, 344, 187, 1.3),
]
KITS = [("Tall", 1.1, 1.35, 9), ("Gable", 1.15, 1.4, 4), ("Long", 1.15, 1.35, 3), ("Stilt", 1.15, 1.4, 3), ("Cottage", 1.25, 1.5, .7), ("Low", 1.2, 1.4, .3)]
PLACED = [
    ("Fountain", 276, 376, 0), ("Well", -26, 402, 25), ("Well", 240, 284, 60),
    ("Rubble", -124, 344, 20), ("Rubble", -122, 382, 130), ("Rubble", -146, 345, 75), ("Rubble", -148, 381, 0), ("Rubble", -104, 356, 60), ("Boulder", -112, 374, 10), ("Boulder", -96, 382, 40), ("Boulder", -92, 358, 70),
    ("Boulder", -70, 386, 25), ("Boulder", -128, 358, 15), ("Boulder", 24, 392, 50), ("Boulder", 112, 372, 5), ("Boulder", 200, 350, 33),
    ("Catapult", -172, 352, 180), ("Catapult", -170, 376, 176), ("Ballista", -84, 356, 90), ("Ballista", -80, 390, 95), ("Ballista", 256, 388, 90),
    ("Spikes", -102, 344, 90), ("Spikes", -102, 390, 90), ("Spikes", -92, 344, 80), ("Spikes", -158, 340, -90), ("Spikes", -158, 390, -90), ("Spikes", 262, 358, 90), ("Spikes", 302, 394, 90), ("Spikes", -74, 356, 95),
    ("StallRed", -60, 394, 0), ("StallGreen", -33, 395, 0), ("StallBlue", 26, 404, 0), ("StallPurple", 20, 330, 0), ("StallRed", 286, 400, 180), ("StallBlue", 290, 350, 90), ("StallGreen", 214, 352, 0), ("StallPurple", 256, 284, 90), ("StallBlue", 84, 404, 0),
    ("StallGreen", 180, 340, 120), ("StallPurple", 212, 392, 90), ("StallRed", 82, 330, 180),
    ("Snowman", 226, 292, 200), ("Snowman", -34, 408, 150), ("Snowman", 142, 404, 180), ("Snowman", 48, 414, 20), ("Snowman", 262, 420, 0),
    ("Cart", 60, 336, 5), ("Cart", 116, 330, 60), ("Cart", 240, 424, 90), ("Cart", 150, 296, 10), ("Cart", -66, 398, 3), ("Cart", 222, 316, 170), ("Cart", 292, 420, 60), ("Cart", 36, 408, 100),
    ("Sign", 14, 304, 0), ("Sign", 24, 366, 180), ("Sign", 196, 340, 200), ("Sign", 236, 366, 0), ("Sign", -30, 392, 0), ("Sign", 74, 402, 0), ("Sign", 212, 420, 0),
    ("Bench", -20, 344, 160), ("Bench", 262, 366, 130), ("Bench", 288, 386, -50), ("Bench", 228, 280, 160), ("Bench", 92, 398, 0), ("Bench", 6, 408, 20), ("Bench", 190, 384, 90),
    ("Pine", 208, 440, 0), ("Pine", 240, 440, 40), ("Pine", 14, 348, 10), ("Pine", 300, 330, 70), ("Pine", 137, 446, 30), ("Pine", 34, 444, 80), ("Pine", 60, 284, 40), ("Pine", -108, 408, 20), ("Pine", -112, 300, 0), ("Pine", 300, 300, 15),
    ("Pine", 128, 326, 0), ("Pine", 280, 440, 0), ("Pine", 300, 290, 60), ("Pine", 176, 442, 0), ("Pine", -112, 330, 50),
]

def swing(pts, step=4):  # a smooth way through the points (Catmull-Rom)
    out = []
    for i in range(len(pts) - 1):
        p = [pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]]; n = max(int(math.dist(p[1], p[2]) / step), 1)
        for k in range(n):
            t = k / n
            out.append(tuple(.5 * (2 * p[1][a] + (p[2][a] - p[0][a]) * t + (2 * p[0][a] - 5 * p[1][a] + 4 * p[2][a] - p[3][a]) * t * t + (3 * p[1][a] - p[0][a] - 3 * p[2][a] + p[3][a]) * t ** 3) for a in (0, 1)))
    return out + [pts[-1]]
WAYS = [(name, half, swing(pts)) for name, half, pts in STREETS]

def street(x, z):  # studs inside the nearest street or square; negative: outside
    return max(max(h - math.dist((x, z), q) for _, h, w in WAYS for q in w), max(r - math.dist((x, z), (a, b)) for a, b, r in SQUARES))
GRID = {}
def paved(x, z):
    k = (round(x), round(z))
    if k not in GRID: GRID[k] = street(*k)
    return GRID[k]
def rect(kind, x, z, turn, scale=1, grow=0):
    hx, hz = HOUSE.get(kind) or WALL.get(kind) or PROP[kind]; hx, hz = hx * scale + grow, hz * scale + grow
    a = math.radians(turn); c, s = math.cos(a), math.sin(a)
    return [(x + u * c + v * s, z - u * s + v * c) for u, v in ((-hx, -hz), (hx, -hz), (hx, hz), (-hx, hz))]
def apart(p, q):
    if math.dist(p[0], q[0]) > 160: return True
    for r in (p, q):
        for i in range(4):
            (x0, z0), (x1, z1) = r[i], r[(i + 1) % 4]; nx, nz = z1 - z0, x0 - x1
            a = [nx * x + nz * z for x, z in p]; b = [nx * x + nz * z for x, z in q]
            if max(a) <= min(b) or max(b) <= min(a): return True
    return False
def spots(r, n=5): return [(r[i][0] + (r[(i + 1) % 4][0] - r[i][0]) * t / n, r[i][1] + (r[(i + 1) % 4][1] - r[i][1]) * t / n) for i in range(4) for t in range(n)]
def on_land(r):
    for x, z in r:
        if x < -112 or x > 306 or z > 449 - max(0, 6 * (212 < x < 236)) or z < (258 if x < 60 else 268): return False
    return True
def in_way(r): return any(x0 < x < x1 and z0 < z < z1 for x, z in spots(r) for x0, z0, x1, z1 in GIANT)
def hits_solid(r): return any(min(math.dist((x, z), q) for q in spots(r)) < o for x, z, o in SOLID)

def town(seed):
    rnd = random.Random(seed); items = [(h, rect(*h)) for h in FIXED]; tries = []
    for name, half, way in WAYS:
        for i in range(1, len(way) - 1, 1):
            for side in (1, -1): tries.append((half, way[i], (way[i + 1][0] - way[i - 1][0], way[i + 1][1] - way[i - 1][1]), side, name == "Main Road"))
    rnd.shuffle(tries); tries.sort(key=lambda t: not t[4])
    for shrink, back, goes in ((1, 4, 4), (.92, 8, 5), (.88, 36, 6)):  # big ones first, then what still fits, also in the second row
        for half, (x, z), (dx, dz), side, main in tries:
            long = math.hypot(dx, dz); nx, nz = dz / long * side, -dx / long * side
            for _ in range(goes):
                kit, low, high, _w = rnd.choices(KITS, [k[3] for k in KITS])[0]
                scale = round(rnd.uniform(low, high) * shrink, 2); off = half + rnd.uniform(1, back) + HOUSE[kit][1] * scale
                turn = round(math.degrees(math.atan2(nx, nz)) + rnd.uniform(-9, 9)); turn = (turn + 180) % 360 - 180
                h = (kit, round(x + nx * off, 1), round(z + nz * off, 1), turn, scale); r = rect(*h); wide = rect(*h, .8)
                if on_land(r) and not in_way(r) and not hits_solid(r) and all(paved(*q) < 0 for q in spots(r)) and all(apart(wide, q) for _, q in items):
                    items.append((h, r)); break
    return items

def dress(houses, seed):
    rnd = random.Random(seed); items = list(houses); placed = []; bad = []
    def fits(k, x, z, t, room=.9, free=True, edge=.5):
        r = rect(k, x, z, t, 1, room); own = rect(k, x, z, t)
        return (not free or max(paved(*q) for q in spots(own)) <= edge) and not hits_solid(own) and all(apart(r, q) for _, q in items + placed)
    def add(p): placed.append((p, rect(*p)))
    for k, x0, z0, t in PLACED:
        war = k in ("Rubble", "Boulder", "Spikes", "Catapult", "Ballista"); found = None
        for far in range(0, 30):
            for turn in range(16 if far else 1):
                x, z = round(x0 + far * .5 * math.cos(turn * math.pi / 8), 1), round(z0 + far * .5 * math.sin(turn * math.pi / 8), 1)
                r = rect(k, x, z, t)
                if (war and x < -60 or not in_way(r)) and fits(k, x, z, t, free=k not in ("Fountain", "Well"), edge=4 if war else 1) and z < 452: found = (k, x, z, t); break
            if found: break
        if found: add(found)
        else: bad.append((k, x0, z0))
    side = 1
    for name, half, way in WAYS:
        since = 16
        for a, b in zip(way, way[1:]):
            since += math.dist(a, b)
            if since < 30: continue
            long = math.dist(a, b); ux, uz = (b[0] - a[0]) / long, (b[1] - a[1]) / long
            for s, push in [(s, p) for s in (side, -side) for p in (1.5, 2.5, 4)]:
                x, z = round(a[0] + uz * s * (half + push), 1), round(a[1] - ux * s * (half + push), 1)
                t = (round(math.degrees(math.atan2(-uz, ux)) + (90 if s > 0 else -90)) + 270) % 360 - 180
                if z < 466 and (x > 0 or not in_way(rect("Lantern", x, z, t))) and -112 < x and fits("Lantern", x, z, t) and all(math.dist((x, z), q[0][1:3]) > 20 for q in placed if q[0][0] == "Lantern"):
                    add(("Lantern", x, z, t)); side = -side; since = 0; break
    for h, _ in houses:
        if h[0] in WALL: continue
        t = math.radians(h[3]); hx, hz = (v * h[4] for v in HOUSE[h[0]])
        if rnd.random() < .6:  # a yard fence goes on from the house's front
            for s in (1, -1):
                for n in range(2):
                    u, v = s * (hx + 5.2 + 8.6 * n), -hz * .6
                    p = ("Fence", round(h[1] + u * math.cos(t) + v * math.sin(t), 1), round(h[2] - u * math.sin(t) + v * math.cos(t), 1), h[3])
                    if p[2] < 448 and p[1] < 306 and not in_way(rect(*p)) and fits(*p, room=0, edge=-.5): add(p)
                    else: break
        n = 0
        for x, z in rnd.sample(spots(rect(*h, 2.6), 7), 28):
            k = rnd.choice(("Crate", "Barrel", "Crate", "Barrel", "Logs")); a = rnd.randrange(0, 90) if k != "Logs" else h[3]
            x, z = round(x, 1), round(z, 1)
            if n < 4 and -112 < x < 306 and 262 < z < 450 and fits(k, x, z, a, 1.1, edge=0) and not in_way(rect(k, x, z, a)): add((k, x, z, a)); n += 1
    return placed, bad

def picture(path, items):
    x0, z0, w, h, m = -200, 225, 540, 265, 2
    px = [[(225, 232, 240)] * (w * m) for _ in range(h * m)]
    def fill(r, c):
        for j in range(max(int(min(z for _, z in r) - z0) * m, 0), min(int(max(z for _, z in r) - z0 + 1) * m, h * m)):
            for i in range(max(int(min(x for x, _ in r) - x0) * m, 0), min(int(max(x for x, _ in r) - x0 + 1) * m, w * m)):
                p = (i / m + x0, j / m + z0)
                if all((b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0]) >= 0 for a, b in zip(r, r[1:] + r[:1])): px[j][i] = c
    for j in range(h * m):
        for i in range(w * m):
            if paved(i / m + x0, j / m + z0) > 0: px[j][i] = (150, 160, 180)
    for p, r in items: fill(r, (60, 90, 160) if p[0] in HOUSE else (40, 40, 60) if p[0] in WALL else (200, 90, 60) if p[0] in ("Rubble", "Boulder", "Spikes", "Catapult", "Ballista") else (70, 150, 110))
    raw = b"".join(b"\0" + bytes(v for c in reversed(row) for v in c) for row in reversed(px))  # as seen from the gate: +X left, +Z up
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    open(path, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w * m, h * m, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))

def main():
    size = lambda items: sum(40 + TALL[h[0]] * h[4] for h, _ in items if h[0] in HOUSE)  # many and tall
    
    with multiprocessing.Pool(min(6, max(os.cpu_count() // 2, 1))) as pool: houses = max(pool.map(town, range(48)), key=size)
    placed, bad = dress(houses, 3); count = {}
    for i, (h, r) in enumerate(houses):
        for g, q in houses[:i]:
            if not apart(r, q) and not (h[0] in WALL and g[0] in WALL): print("-- touch", h, g)
        if h[0] in HOUSE and max(paved(*q) for q in spots(r)) > .5: print("-- in street", h)
    for p, _ in houses + placed: count[p[0]] = count.get(p[0], 0) + 1
    print("-- no room:", bad); print("--", count, "houses", sum(h[0] in HOUSE for h, _ in houses), "small", len(placed))
    print("STREETS={" + ",".join("{%g,{%s}}" % (h, ",".join("{%.0f,%.0f}" % q for q in w[::2] + [w[-1]])) for _, h, w in WAYS) + "} SQUARES={" + ",".join("{%g,%g,%g}" % s for s in SQUARES) + "}")
    print("VillageConfig.Places = {")
    for p, _ in houses + placed: print(f"\t{{ Kit = \"{p[0]}\", X = {p[1]:g}, Z = {p[2]:g}, Turn = {p[3]:g}" + (f", Scale = {p[4]:g}" if len(p) > 4 else "") + " },")
    print("} :: { Place }")
    if len(sys.argv) > 1: picture(sys.argv[1], houses + placed)
if __name__ == "__main__": main()
