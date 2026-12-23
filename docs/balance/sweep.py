"""Zone 1 played once by a new solo player, with the real rules of MeltField.Hit: a spot melts at a limited speed, so a
strong tool only helps as far as it reaches. The player holds the tool on the nearest snow until it is bare, then moves on.
Not a timed play. Run: python docs/balance/sweep.py"""
import math

N, ICE_CELLS, FINISH, FINALE_S = 32, 105, 0.90, 7
SPILL, SNAP, MAX_SPEED_UP = 1.5, 0.07, 1.5
UPTIME, TRIP = 0.7, 9            # share of the time spent melting; seconds to the deposit and back
AIM_SPEED = 14                   # studs a second the aim travels between spots

class Tool:
    def __init__(self, name, radius, seconds, damage, hz, edge=.5, ice=1.0, length=0.0, spill=SPILL):
        self.name, self.r, self.s, self.d, self.hz = name, radius / 4, seconds, damage, hz
        self.edge, self.ice, self.length, self.spill = edge, ice, length / 4, spill

def hit(snow, start, x, z, tool, power):
    reach = tool.r * tool.spill
    share = min(min(power, MAX_SPEED_UP) / (tool.s * tool.hz), 1)
    spots = []
    for i in range(max(int(x - reach), 0), min(int(x + reach), N - 1) + 1):
        for j in range(max(int(z - reach), 0), min(int(z + reach + tool.length * .8), N - 1) + 1):
            have = snow[i * N + j]
            on = min(max(j + .5 - z, 0), tool.length * .8)  # a deep stroke runs on, away from the player
            d = (i + .5 - x) ** 2 + (j + .5 - z - on) ** 2
            outer = d >= tool.r ** 2
            w = 1 - d / (reach if outer else tool.r) ** 2
            if w > 0 and have > 0:
                spots.append([i * N + j, w, min(start * share * (tool.edge + (1 - tool.edge) * w), have), outer])
    left = first = tool.d * power
    gone = 0
    for k in range(5):
        use = [q for q in spots if q[2] > 1e-9 and (k >= 3 or not q[3])]
        total = sum(q[1] for q in use)
        if left < first * .001 or not use:
            continue
        budget = left
        for q in use:
            took = min(budget * q[1] / total, q[2])
            snow[q[0]] -= took; q[2] -= took; left -= took; gone += took
            if snow[q[0]] < start * SNAP:
                gone += snow[q[0]]; snow[q[0]] = 0; q[2] = 0
    return gone

def play(tools, hp, price, shards=1180, side=0.0, log=False):
    start = hp * .6 / N ** 2; snow = [start] * (N * N); ice = hp * .4
    x, z = 16., 1.; t = bag = mw = gone = 0.; tool = tools[0]; owned = 1; power = 1.; up = 0; bought = None
    while gone < hp * FINISH:
        dt = 1 / tool.hz; t += dt / UPTIME; mw += side / 60 * dt / UPTIME
        if gone < hp * .75 and any(snow):
            here = snow[min(int(x), N - 1) * N + min(int(z), N - 1)] > 0
            if not here:
                _, nx, nz = min(((k // N + .5 - x) ** 2 + (k % N + .5 - z) ** 2 + k % N * .3, k // N + .5, k % N + .5)
                                for k in range(N * N) if snow[k] > 0)
                t += math.hypot(nx - x, nz - z) * 4 / AIM_SPEED
                x, z = nx, nz
            got = hit(snow, start, x, z, tool, power)
        elif ice > 0:
            cells = 4 / 3 * math.pi * tool.r ** 3 / 2 + 2 + math.pi * tool.r ** 2 * tool.length * .7
            got = min(tool.d * power * tool.ice, cells * hp * .4 / ICE_CELLS * .7 * min(power, MAX_SPEED_UP) * tool.ice / (tool.s * tool.hz), ice); ice -= got
        gone += got; bag += got / hp * shards
        if bag >= 60 or (owned == 1 and mw + bag >= price):
            t += TRIP; mw += bag; bag = 0
            if owned == 1 and mw >= price: mw -= price; owned = 2; tool = tools[1]; bought = t
            elif owned == 2:
                cost = 40 * 1.2 ** up
                if mw >= cost * 2.5: mw -= cost * 2.5; up += 1; power = 1 + .1 * up
    return (t + FINALE_S) / 60, (bought or 0) / 60

if __name__ == "__main__":
    for note, lighter, torch in (
            ("0.8.26, round patches", dict(radius=4.5, seconds=2), dict(radius=6.5, seconds=1.1)),
            ("0.8.27, own shapes", dict(radius=5.5, seconds=2.2, edge=.85, ice=.7), dict(radius=5, seconds=1, edge=.3, ice=1.8, length=4))):
        tools = [Tool("Lighter", damage=.375, hz=8, **lighter), Tool("Blowtorch", damage=4 / 3, hz=9, **torch)]
        a, b = play(tools, 2000, 120)
        c, _ = play(tools, 2000, 120, side=60)
        print(f"{note}: {a:.1f} min (Blowtorch at {b:.1f}), with quests {c:.1f}")
