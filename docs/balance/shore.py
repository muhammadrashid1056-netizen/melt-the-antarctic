"""Zone 1 played once (Milestone 8b, task B5): when does a solo player buy what?
A greedy player: cheap upgrades first, then the goals in order. Assumes a tool always does its full damage, which is only true for ice: for the length of the zone use sweep.py.
Not a timed play. Run: python docs/balance/shore.py"""
import math, sys

HP, SHARDS, FINISH, FINALE_S = 2300, 1180, 0.90, 7
UPTIME = 0.6      # share of the time spent melting (aiming, walking, collecting)
TRIP = 9          # seconds to walk to the deposit and back

def run(torch, bike, egg, upgrade_share=0.45, uptime=UPTIME, log=True, side=0.0):
    t = hp_gone = mw = bag = 0.0
    lv = dict(MeltPower=0, MiningYield=0, BackpackSize=0)
    base = dict(MeltPower=40, MiningYield=40, BackpackSize=30)
    tool, tool_lv, bought, spent_up, earned = 3.0, 1, {}, 0.0, 0.0
    goals = [("Blowtorch", torch), ("Egg", egg), ("Bicycle", bike)]
    cost = lambda n: math.floor(base[n] * 1.2 ** lv[n])
    events = []
    while hp_gone < HP * FINISH:
        dps = tool * (1 + 0.1 * lv["MeltPower"])
        dt = 1.0
        d = dps * uptime * dt
        hp_gone += d
        bag += d / HP * SHARDS * (1 + 0.1 * lv["MiningYield"])
        mw += side / 60 * dt; earned += side / 60 * dt
        t += dt
        cap = 50 + 10 * lv["BackpackSize"]
        want = min([cost(n) for n in lv] + [p for _, p in goals[:1]])
        if bag >= cap or (mw + bag >= want and bag >= 0.8 * cap):
            t += TRIP; mw += bag; earned += bag; bag = 0
            while True:
                if goals and mw >= goals[0][1]:
                    n, p = goals.pop(0); mw -= p; events.append((t, n, p))
                    if n == "Blowtorch": tool = 12.0
                    continue
                n = min(lv, key=cost)
                if cost(n) <= mw and (spent_up + cost(n) <= upgrade_share * earned or not spent_up):
                    mw -= cost(n); spent_up += cost(n); events.append((t, n, cost(n))); lv[n] += 1
                    continue
                break
    mw += bag + (1 - FINISH) * SHARDS * (1 + 0.1 * lv["MiningYield"])
    t += FINALE_S
    if log:
        for e in events: print(f"  {e[0]/60:4.1f} min  {e[1]} ({e[2]})")
        print(f"  cleared at {t/60:.1f} min, {mw:.0f} Meltwater left, {lv}")
    return t

if __name__ == "__main__":
    for name, args in (("B5 prices", (250, 300, 120)), ("now (weaker first tools)", (160, 300, 120))):
        print(name); run(*args)
        print(name, "with quests, gifts and events (+60 a minute)"); run(*args, side=60)
