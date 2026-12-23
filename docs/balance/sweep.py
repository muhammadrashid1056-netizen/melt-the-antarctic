"""Zone 1 played once by a new solo player: breaking the frozen wave (MeltField, MeltConfig.Fields[1]). A structure has a
fixed amount of HP, and a tool removes damage x hits x Power until the finale. Collapses, pets and quests come on top.
Not a timed play. Run: python docs/balance/sweep.py"""

FINISH, FINALE_S = 0.90, 7
UPTIME, TRIP = 0.7, 9  # share of the time spent breaking ice; seconds to the deposit and back

def play(lighter, torch, hp, shards, price=120):
    """lighter, torch: HP a second at level 1. Returns minutes to clear, and minutes to the Blowtorch."""
    t = bag = coins = gone = 0.; power = 1.; up = 0; bought = None; step = .25
    while gone < hp * FINISH:
        got = (torch if bought else lighter) * power * step
        gone += got; t += step / UPTIME; bag += got / hp * shards
        if bag >= 60 or (not bought and coins + bag >= price):
            t += TRIP; coins += bag; bag = 0
            if not bought and coins >= price:
                coins -= price; bought = t
            elif bought:
                cost = 40 * 1.2 ** up * 2.5  # Melt Power, with the rest spent on other upgrades
                if coins >= cost:
                    coins -= cost; up += 1; power = 1 + .1 * up
    return (t + FINALE_S) / 60, bought / 60

if __name__ == "__main__":
    for note, lighter, torch, hp, shards in (
            ("0.8.28", .5 * 8 * .75, 2 * 9 * .7, 2000, 1180),
            ("0.8.29, wider wave, weaker tools", .5 * 8 * .4, 2 * 9 * .42, 3000, 1770)):
        a, b = play(lighter, torch, hp, shards)
        print(f"{note}: {a:.1f} min (Blowtorch at {b:.1f})")
