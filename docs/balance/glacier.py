"""Zone 5, the ice mountain: how long is the first clear for a solo player who comes from the cavern?
They arrive with every upgrade, a Plasma Drill at level 9 and a few million coins, buy the Lava Cannon as soon as they can
and then its levels. A shot can take no more than the ice in its crater: measured in Studio, 0.21% of the mountain at a
radius of 26 studs (CRATER). Ice that falls because it was cut loose is not counted, so a real clear is quicker. Pets, grenades, finds and events come on top. Not a timed play. Run: python docs/balance/glacier.py"""
FINISH, FINALE_S, TRIP, CRATER = .90, 7, 20, .0021

def play(hp, shards=2500, value=243000, uptime=.6, lava=250000000, damage=2400, start=2900000):
    power = yld = 1 + .1 * 25; bag = 300
    drill = 1664 * 1.25 * 2.5 * .85 * (1 + .15 * 9); shot = damage * 8 * .85  # part of a shot hits air
    t = gone = held = 0.; coins = start; level = 0; bought = 0
    while gone < hp * FINISH:
        dps = (drill if not level else min(shot * (1 + .15 * (level - 1)), hp * CRATER / power)) * power * uptime * 1.05
        t += .25; gone += dps * .25; held += dps * .25 / hp * shards * yld
        if held >= bag:
            t += TRIP; coins += held * value; held = 0
            while level < 10:
                cost = lava if not level else lava * 1.2 ** (level - 1)
                if coins < cost: break
                coins -= cost; level += 1; bought = bought or t
    return (t + FINALE_S) / 60, bought / 60, level, round(coins)

if __name__ == "__main__":
    for hp in (15e6, 20e6, 25e6):
        for name, up in (("steady", .6), ("slow", .42)):
            print("%9d HP %-6s clear %4.1f min  Lava Cannon at %4.1f  level %d  left %d" % ((hp, name) + play(hp, uptime=up)))
