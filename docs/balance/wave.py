"""Zone 1 around the frozen wave: when does a new solo player buy what, and how long is the first clear?
Buys the first upgrade, then the Blowtorch, then whatever pays back best, and the bicycle when half its money is spare.
Counts tool levels, Mining Yield, the backpack and the first pet. Quests, finds and events come on top.
Not a timed play. Run: python docs/balance/wave.py"""
FINISH, FINALE_S, TRIP = 0.90, 7, 9

def play(torch=120, bike=300, shards=1770, hp=3000, uptime=.6, pet=1.1, first=30, collapse=0.0, value=1):
    t = gone = bag = coins = earned = 0.; lv = dict(power=0, yld=0, bag=0, tool=1); tool = "lighter"; log = {}; ups = 0
    base = {"lighter": .5 * 8 * .4, "torch": 2 * 9 * .42}; lvl = {"lighter": 50, "torch": torch}
    haspet = False
    def dps(l=None, tl=None):
        l = l or lv; return base[tl or tool] * (1 + .15 * (l["tool"] - 1)) * (1 + .1 * l["power"])
    def cost(k): return int((lvl[tool] if k == "tool" else {"power": 40, "yld": 40, "bag": 30}[k]) * 1.2 ** (lv[k] - (k == "tool")))
    while gone < hp * FINISH:
        step = .25; got = (dps() * uptime + (pet if haspet else 0)) * step
        gone += got * (1 + collapse); t += step; bag += got * (1 + collapse) / hp * shards * (1 + .1 * lv["yld"])
        if gone / hp * 600 > 40 and t > 60: haspet = True
        cap = 50 + 10 * lv["bag"]
        goal = first if not ups else (torch if tool == "lighter" else 1e9)
        if bag >= cap or coins + bag * value >= goal:
            t += TRIP; coins += bag * value; earned += bag * value; bag = 0
            while True:
                if not ups:
                    if coins < first: break
                    coins -= first; ups = 1; lv["bag"] += 1; log["first upgrade"] = t; continue
                if tool == "lighter":
                    if coins < torch: break
                    coins -= torch; tool = "torch"; lv["tool"] = 1; log["Blowtorch"] = t; continue
                if "bicycle" not in log and coins >= bike: coins -= bike; log["bicycle"] = t; continue
                if "bicycle" not in log and earned > torch + bike * 2.2 : break
                k = max(("power", "yld", "bag", "tool"), key=lambda k: {"power": .1 / (1 + .1 * lv["power"]), "yld": .07, "bag": .04, "tool": .15 / (1 + .15 * (lv["tool"] - 1))}[k] / cost(k))
                if coins < cost(k): break
                coins -= cost(k); lv[k] += 1; ups += 1
    return t + FINALE_S, log, ups, earned + bag * value, lv

def show(name, **kw):
    t, log, ups, earned, lv = play(**kw)
    print(f"{name:44s} clear {t/60:4.1f}  " + "  ".join(f"{k} {v/60:.1f}" for k, v in log.items()) + f"  upgrades {ups}  earned {earned:.0f}")

if __name__ == "__main__":
    for label, up in (("steady", .6), ("slow", .42)):
        show(f"{label}: 0.8.30", uptime=up)
        show(f"{label}: 0.8.31, shards worth 2", uptime=up, value=2, torch=130, bike=500)
        show(f"{label}: the same, 15% falls by itself", uptime=up, value=2, torch=130, bike=500, collapse=.15)
