"""Zone 4, the ice cavern: how long is the first clear for a solo player who comes from the lake?
They arrive with every upgrade and a full Flamethrower, buy the Plasma Drill as soon as they can and then its levels.
Pets, grenades, finds and events come on top. Not a timed play. Run: python docs/balance/cavern.py"""
FINISH, FINALE_S, TRIP = .90, 7, 16

def play(hp, shards=2500, value=3000, uptime=.6, drill=1200000, start=300000):
    power = yld = 1 + .1 * 25; bag = 300
    fire = 25 * 6 * 3.5 * 2.35; bore = 1664 * 1.25 * 2.5 * .7  # part of a bore hits air between the pillars
    t = gone = held = earned = 0.; coins = start; level = 0; bought = 0
    while gone < hp * FINISH:
        dps = (fire if not level else bore * (1 + .15 * (level - 1))) * power * uptime * 1.05
        t += .25; gone += dps * .25; held += dps * .25 / hp * shards * yld
        if held >= bag:
            t += TRIP; coins += held * value; earned += held * value; held = 0
            while level < 10:
                cost = drill if not level else drill * 1.2 ** (level - 1)
                if coins < cost: break
                coins -= cost; level += 1; bought = bought or t
    return (t + FINALE_S) / 60, bought / 60, round(earned), level, round(coins)

if __name__ == "__main__":
    for hp in (5e6, 6.5e6, 8e6):
        for name, up in (("steady", .6), ("slow", .42)):
            print("%8d HP %-6s clear %4.1f min  Plasma Drill at %4.1f  earned %d  level %d  left %d" % ((hp, name) + play(hp, uptime=up)))
