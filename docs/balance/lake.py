"""Zone 3, the frozen lake: how long is the first clear for a solo player who comes from the castle?
They arrive with every upgrade and a full Solar Lens, buy the Flamethrower as soon as they can and then its levels.
Pets, grenades, finds and events come on top. Not a timed play. Run: python docs/balance/lake.py"""
FINISH, FINALE_S, TRIP = .90, 7, 14

def play(hp=850000, shards=2500, value=360, uptime=.6, flame=150000, start=5000):
    power = yld = 1 + .1 * 25; bag = 300
    lens = 7.5 * 8 * .65 * 1.6 * 2.35; fire = 25 * 6 * 3.5
    t = gone = held = earned = 0.; coins = start; level = 0; bought = 0
    while gone < hp * FINISH:
        dps = (lens if not level else fire * (1 + .15 * (level - 1))) * power * uptime * 1.05
        t += .25; gone += dps * .25; held += dps * .25 / hp * shards * yld
        if held >= bag:
            t += TRIP; coins += held * value; earned += held * value; held = 0
            while level < 10:
                cost = flame if not level else flame * 1.2 ** (level - 1)
                if coins < cost: break
                coins -= cost; level += 1; bought = bought or t
    return (t + FINALE_S) / 60, bought / 60, round(earned), level, round(coins)

if __name__ == "__main__":
    for hp in (850000, 1000000, 1150000):
        for name, up in (("steady", .6), ("slow", .42)):
            print("%8d HP %-6s clear %4.1f min  Flamethrower at %4.1f  earned %d  level %d  left %d" % ((hp, name) + play(hp=hp, uptime=up)))
