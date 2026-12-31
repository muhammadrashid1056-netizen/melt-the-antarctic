"""All five zones in one go, solo: when is each weapon bought, and how long does every zone take?
Compares today's weapons with the lineup proposed in docs/PLAN_WEAPONS.md. RATE = HP a second at level 1 before Melt Power,
from the same measurements as wave.py, castle.py, lake.py, cavern.py and glacier.py; the new weapons' rates are targets.
A player saves for the next weapon of the zone and spends the rest on whatever pays back best.
Pets, quests, finds, Thermite and events come on top. Not a timed play. Run: python docs/balance/weapons.py"""
FINISH, FINALE = .90, 7
#        name       hp        shards value   seconds per selling trip, most HP of one Lava Cannon crater
# The shore is done once one of its two giants is free: half of the 6000 HP and 3540 shards in MeltConfig.
ZONES = [("Shore", 3000, 1770, 2, 9), ("Castle", 62000, 2590, 36, 9), ("Lake", 850000, 2500, 360, 14),
         ("Cavern", 6500000, 2500, 3000, 16), ("Mountain", 20000000, 2500, 243000, 20)]
# name: (zone, price, HP/s at level 1, most share of the zone's HP a second or None)
NOW = {"Lighter": (0, 0, 1.6, None), "Blowtorch": (0, 130, 7.6, None), "Solar Lens": (1, 8000, 62, None),
       "Flamethrower": (2, 150000, 525, None), "Plasma Drill": (3, 1200000, 3640, None), "Lava Cannon": (4, 250e6, 16320, .0021)}
# A shot can't take more than the ice in its hole, so a weapon with a cooldown needs a hole big enough for the wait. The shares
# come from: sphere volume / 64 studs a cell x 0.7 filled x HP a cell / cooldown (the mountain: measured, 0.21% at radius 26).
# Storm Coil: since 0.8.94 the Storm Ring, on top of any weapon: 1800 damage every 1.5 s (ToolConfig); the numbers below are the old weapon.
# Star Heart: a tunnel of radius 8 for 4 s and a burst of radius 12, every 6 s; Firework 5 x radius 12 every 2.5 s; Storm Coil 4 x radius 7 every 1.5 s;
# Lava Cannon radius 22 to 28 every 1 s (middle of it); Sunfall radius 44 to 72 every 45 s with the Lava Cannon used in between.
NEW = {"Lighter": (0, 0, 1.6, None), "Blowtorch": (0, 130, 7.0, None), "Ember Axe": (0, 900, 13, None),
       "Star Heart": (1, 8000, 55, .0047), "Flamethrower": (2, 150000, 450, None), "Firework Launcher": (2, 650000, 800, .0036),
       "Plasma Drill": (3, 1200000, 3300, None), "Storm Coil": (3, 5.5e6, 5600, .0058),
       "Lava Cannon": (4, 200e6, 8500, .0020), "Sunfall Staff": (4, 600e6, 17000, .0035)}

# The second weapon of a zone comes late: its levels must be cheaper, or nobody sees its stronger forms (levels 4, 7 and 10).
LEVEL_SHARE = {"Ember Axe": .3, "Firework Launcher": .22, "Storm Coil": .22, "Sunfall Staff": .12}

def run(tools, uptime):
    lv = dict(power=0, yld=0, bag=0); tool, level = "Lighter", 1; t = coins = 0.; out, wasted = [], 0
    names = list(tools)
    for z, (zone, hp, shards, value, trip) in enumerate(ZONES):
        start = t; gone = held = 0.; bought = []
        while gone < hp * FINISH:
            _, price, rate, most = tools[tool]
            hit = rate * (1 + .15 * (level - 1)) * (1 + .1 * lv["power"])
            if most: hit = min(hit, hp * most)
            step = hit * uptime * (1.15 if z < 2 else 1.05) * .25
            t += .25; gone += step; held += step / hp * shards * (1 + .1 * lv["yld"])
            ahead = [n for n in names[names.index(tool) + 1:] if tools[n][0] <= z]
            goal = tools[ahead[0]][1] if ahead else None
            if held >= 50 + 10 * lv["bag"] or (goal and coins + held * value >= goal and held > 20):
                t += trip; coins += held * value; held = 0
                while True:
                    if ahead and coins >= tools[ahead[0]][1]:
                        tool = ahead.pop(0); level = 1; coins -= tools[tool][1]; bought.append((tool, t / 60)); continue
                    cost = {k: b * 1.2 ** lv[k] for k, b in (("power", 40), ("yld", 40), ("bag", 30)) if lv[k] < 25}
                    if level < 10: cost["tool"] = max(tools[tool][1] * (LEVEL_SHARE.get(tool, 1)), 50) * 1.2 ** (level - 1)
                    worth = {"power": .1 / (1 + .1 * lv["power"]), "yld": .07, "bag": .05, "tool": .15 / (1 + .15 * (level - 1))}
                    spare = coins * (.35 if ahead else 1)
                    can = [k for k in cost if cost[k] <= spare]
                    if not can: break
                    k = max(can, key=lambda k: worth[k] / cost[k]); coins -= cost[k]
                    if k == "tool": level += 1
                    else: lv[k] += 1
        t += FINALE; coins += held * value
        out.append((zone, start / 60, t / 60, bought, tool, level, dict(lv), coins))
    return out

if __name__ == "__main__":
    for label, tools in (("NOW", NOW), ("PROPOSED", NEW)):
        for name, up in (("steady", .6), ("slow", .42)):
            print(label, name)
            for zone, a, b, bought, tool, level, lv, coins in run(tools, up):
                print("  %-9s %5.1f to %5.1f (%4.1f min)  %-62s ends with %s level %d, upgrades %s, %d left" % (zone, a, b, b - a,
                      ", ".join("%s %.0f" % x for x in bought), tool, level, "/".join(str(v) for v in lv.values()), coins))
