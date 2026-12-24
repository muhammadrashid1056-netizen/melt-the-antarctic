"""Zone 2, the ice castle: how long is the first clear for a solo player who comes from the shore with a Blowtorch?
Buys the Solar Lens first (8,000), then whatever upgrade or tool level is cheapest for what it adds.
Pets, quests, finds and events come on top. Not a timed play. Run: python docs/balance/castle.py"""
FINISH, FINALE_S, TRIP = .90, 7, 9

def play(hp=55000, shards=2300, value=36, uptime=.6, power=5, yld=4, bag=6, torch=5, collapse=.15, start=300):
    lv = dict(power=power, yld=yld, bag=bag, tool=torch); tool = "torch"
    base = {"torch": 2 * 9 * .42, "lens": 7.5 * 8 * .65 * 1.6}; price = {"torch": 130, "lens": 8000}  # 1.6: mostly hot
    t = gone = held = earned = 0.; coins = start; log = {}
    cost = lambda k: int((price[tool] if k == "tool" else {"power": 40, "yld": 40, "bag": 30}[k]) * 1.2 ** (lv[k] - (k == "tool")))
    while gone < hp * FINISH:
        dps = base[tool] * (1 + .15 * (lv["tool"] - 1)) * (1 + .1 * lv["power"]) * uptime * (1 + collapse)
        t += .25; gone += dps * .25; held += dps * .25 / hp * shards * (1 + .1 * lv["yld"])
        if held >= 50 + 10 * lv["bag"]:
            t += TRIP; coins += held * value; earned += held * value; held = 0
            while True:
                caps = dict(power=25, yld=25, bag=25, tool=10)
                ks = [k for k in lv if lv[k] < caps[k]]
                worth = {"power": .1 / (1 + .1 * lv["power"]), "yld": .07, "bag": .05, "tool": .15 / (1 + .15 * (lv["tool"] - 1))}
                if not ks: break
                k = max(ks, key=lambda k: worth[k] / cost(k))
                if tool == "torch" and coins >= 8000:
                    coins -= 8000; tool = "lens"; lv["tool"] = 1; log["Solar Lens"] = t; continue
                if coins < cost(k) or (tool == "torch" and cost(k) > 400): break
                coins -= cost(k); lv[k] += 1
    return (t + FINALE_S) / 60, {k: round(v / 60, 1) for k, v in log.items()}, round(earned), lv

if __name__ == "__main__":
    for hp in (40000, 55000, 70000):
        for name, up in (("steady", .6), ("slow", .42)):
            c, log, earned, lv = play(hp=hp, uptime=up)
            print(f"{hp:6d} HP {name:6s} clear {c:4.1f} min  {log}  earned {earned}  {lv}")
