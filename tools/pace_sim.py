"""How long does ERASE THE BOARD take to finish? (solo player, numbers copied from Shared.Config / server scripts, 2026-12-03)
Finish = in each world: clean the whole board once, then beat the boss that comes with the next board.
Usage: py tools/pace_sim.py [hand speed studs/s] [useful fraction of each swipe]
Guesses (change them here): HAND, EFF, walking distance, boss dodging time. Everything else is the game's own number."""
import sys, math, os

HAND = float(sys.argv[1]) if len(sys.argv) > 1 else 45.0   # cursor speed on the board, studs/s
EFF = float(sys.argv[2]) if len(sys.argv) > 2 else 0.5     # part of each swipe that hits fresh ink

TOOL_LOVE = 1
# SHARED SAVE (2026-12-04): cash, tools and upgrades follow the player to every world. Each world sells higher levels.
QUILL, WIPER, MOP = (int(x) for x in os.environ.get("W2TOOLS", "60000,150000,300000").split(","))
TIER = [2, 160, 200]               # C.TierPrice: price multiplier of the levels first sold in World 1 / 2 / 3
BRUSH = lambda l: 3.4 + 0.9 * l   # 2026-12-08: was 2 + l          # Brush Size value per level
# id: ((levels sold in World 1, 2, 3), baseCost cents, growth)
UPG = dict(BrushSize=((5, 9, 14), 200, 1.55), StrokeSpeed=((4, 7, 10), 300, 1.6), Reach=((3, 5, 8), 400, 1.8), Capacity=((7, 10, 14), 150, 1.5),
           WalkSpeed=((4, 6, 8), 200, 1.7), Jetpack=((1, 1, 1), 400, 1), FuelTank=((4, 6, 10), 350, 1.6), Thrust=((3, 5, 8), 450, 1.7),
           SellValue=((4, 7, 10), 500, 1.65), CompactorSpeed=((8, 8, 8), 800, 1.75), Drones=((1, 2, 4), 30000, 5), DronePower=((2, 5, 8), 40000, 1.8), DroneBattery=((2, 5, 8), 35000, 1.7))
WEAK = 0.7                       # C.OldToolMul: brush of a tool from an older world, per world behind ("old tools are weak on this ink")
LAYER = 1
TOUGH = [1, .5, .2]                 # C.InkTough: brush of every tool in each world (harder ink)
# name, price (cents, final), brush x, reach, layers, world that sells it
# World 2 haunted-library set (2026-12-05): GhostQuill -> SpellbookWiper -> PhantomMop -> GiantEraser (W1 tools hidden there)
TOOLS = [("Eraser", 0, 1, 0, 1, 1), ("Sponge", 5000, 1.5, 0, 1, 1), ("Squeegee", 30000, 2, 4, 2, 1),
         ("GhostQuill", QUILL, 2.2, 4, 2, 2), ("SpellbookWiper", WIPER, 2.4, 3, 2, 2), ("PhantomMop", MOP, 2.6, 4, 2, 2),
         ("GiantEraser", 500000, 2.8, 4, 2, 2)]
# World 3 Sumi-Ink Citadel set (2026-12-05): InkVacuum and all older tools hidden from the World 3 shop
W3P = [int(x) for x in os.environ.get("W3TOOLS", "1000000,3000000,8000000,20000000,45000000,90000000,180000000").split(",")]
W3S = list(zip([2.4,2.7,3.0,3.3,3.7,4.2,5.0], [5,5,6,6,7,7,8], [2,2,2,3,3,3,4]))
TOOLS += [(n, W3P[i], *W3S[i], 3) for i, n in enumerate("SumiBrush LanternWiper WarFan KatanaEraser KitsuneDuster RaijinMallet DragonScroll".split())]
GIANT, VAC = 6, 7
MAGIC = 4000000                  # Magic Eraser (World 2): brush x3, x2 more on World 2 ink, 3 layers
FLAT = ("CompactorSpeed", "Drones", "DronePower", "DroneBattery")   # flat = true: always the World 1 multiplier
def tier_of(k, l):               # which world first sells level l -> l+1
    return next(i for i, m in enumerate(UPG[k][0]) if l < m)
# jet=1: assumes a free jetpack in World 3 (its board starts 52 studs up, so a new player there cannot earn the first $4)
# board ink measured in Studio; h0/h1 = board bottom/top above the floor; dist = average walk board <-> SELL pad
WORLDS = [dict(n="World 1", px=278400, ink=379155, val=1, h0=0, h1=116, dist=190, boss="cannon"),
          dict(n="World 2", px=484500, ink=1129753, val=5, h0=4, h1=194, dist=370, boss=1500, reward=300000),
          dict(n="World 3", px=586500, ink=1650267, val=15, h0=52, h1=282, dist=430, jet=1, boss=2400, reward=800000)]


def run(p, w, log=None, st0=None):
    wi = WORLDS.index(w)
    st0 = st0 or {}
    lv = {k: (v[0][wi] if p["maxed"] else st0.get("lv", {}).get(k, 0)) for k, v in UPG.items()}
    lv["CompactorSpeed"] = 0 if not p["maxed"] else 8   # crew upgrade: starts over in every server
    tool = max(i for i, x in enumerate(TOOLS) if x[5] <= wi + 1) if p["maxed"] else st0.get("tool", 0)
    lv["Jetpack"] = max(lv["Jetpack"], w.get("jet", 0))
    cash, t, left = float(st0.get("cash", 0)), 0.0, w["ink"]
    queue = qval = 0.0
    depth = w["ink"] / w["px"]
    spent = 0

    magic = [(p["maxed"] and wi >= 1) or st0.get("magic", False)]

    def stats():
        pw, rch, st = TOOLS[tool][2], TOOLS[tool][3], TOOLS[tool][4]
        if magic[0] and (wi == 1 or tool < VAC): pw, rch, st = (6 if wi == 1 else 3), 5, 3
        own = 2 if magic[0] and (wi == 1 or tool < VAC) else TOOLS[tool][5]
        pw *= WEAK ** (wi + 1 - own) * TOUGH[wi]
        st = max(1, st - (wi + 1 - own) * LAYER)   # old tools also wipe fewer layers per pass
        r = max(1, BRUSH(lv["BrushSize"]) * pw * p["radius"] * 0.3 * (1.5 if wi == 0 else 1))   # solo few-player brush bonus, World 1 only (2026-12-09, agy; World-1-only by Claude)
        hand = HAND * 2.5 * 2 * r * EFF * min(st, depth) * (1.0 if st < depth else 1.0)
        hand /= 1 if depth <= st else 1.0
        F, T = (4 + 2 * lv["FuelTank"]) / p["drain"], (16 + 3 * lv["Thrust"]) * p["thrust"]
        reach = 16 + 2 * lv["Reach"] + rch + 5
        return r, hand, F, T, reach

    def duty(frac):
        """share of the time spent wiping when working at height fraction frac (0 = bottom); 0 = cannot get there"""
        r, hand, F, T, reach = stats()
        h = w["h0"] + (w["h1"] - w["h0"]) * frac - reach
        if h <= 0: return 1.0
        if not lv["Jetpack"] or h / T >= F - 0.3: return 0.0
        up, hover = h / T, (F - h / T) / 0.35
        return hover / (up + hover + 2 + h / 45)

    def next_buy():
        c = []
        if wi >= 1 and tool >= GIANT and not magic[0]: c.append((MAGIC, "MAGIC"))
        for k, (mx, b, g) in UPG.items():
            if lv[k] < mx[wi] and not (k in ("FuelTank", "Thrust") and not lv["Jetpack"]) and not (k in ("DronePower", "DroneBattery") and not lv["Drones"]):
                c.append((b * g ** lv[k] * TIER[0 if k in FLAT else tier_of(k, lv[k])], k))
        if tool < len(TOOLS) - 1 and TOOLS[tool + 1][5] <= wi + 1: c.append((TOOLS[tool + 1][1], "TOOL"))
        # TOOL_LOVE: how much more than other upgrades players want the next tool (1 = always buy the cheapest thing)
        return min(c, key=lambda x: x[0] / (TOOL_LOVE if x[1] in ("TOOL", "MAGIC") else 1)) if c else None

    first_max = None
    while left > 0:
        done = 1 - left / w["ink"]
        d = duty(done)                       # players clean bottom to top
        r, hand, F, T, reach = stats()
        cap = 500 * 1.5 ** lv["Capacity"] * p["cap"]
        dr = (lv["Drones"] + p["drone"]) * (28 * min(depth, 3) / (0.3 * math.ceil(depth) + 0.8)) * 0.7
        slow = 0.5 if done > 0.95 else 1.0   # hunting the last specks
        if d == 0 and dr == 0 and lv["FuelTank"] == 0 and not p["buys"]:
            return dict(t=None, done=done)
        rate = hand * d * slow
        take = min(cap, left) if rate > 0 else 0
        work = take / rate if rate > 0 else 20
        trip = work + (0 if p["autosell"] else 2 * w["dist"] / (16 + 2 * lv["WalkSpeed"]))
        take += min(left - take, dr * trip)
        left -= take
        t += trip
        queue += take; qval += take * w["val"]
        step = min(queue, 60 * 1.35 ** lv["CompactorSpeed"] * trip)
        if queue > 0:
            v = qval * step / queue; queue -= step; qval -= v
            cash += v * (1 + .15 * lv["SellValue"]) * p["sell"]
        if p["buys"]:
            while True:
                n = next_buy()
                if not n:
                    first_max = first_max or t
                    break
                if cash < n[0]: break
                cash -= n[0]; spent += n[0]
                if n[1] == "MAGIC": magic[0] = True
                elif n[1] == "TOOL": tool += 1
                else: lv[n[1]] += 1
        if t > 400 * 3600: return dict(t=None, done=1 - left / w["ink"])
    board = t
    r, hand, F, T, reach = stats()
    cap = 500 * 1.5 ** lv["Capacity"] * p["cap"]
    if w["boss"] == "cannon":   # 4 shots, each 2 buckets (a bucket counts at most 8000)
        need = max(400, 2 * min(cap, 8000))
        fight = 4 * (need / hand + 2 * 2 * 60 / (16 + 2 * lv["WalkSpeed"]) + 10) * 1.3
    else:                       # rub the weak point: ~8 hits/s, open ~45% of the time
        fight = w["boss"] / (8 * .45 * math.ceil((TOOLS[tool][4] + p["slayer"]) * p["bossmul"])) + 20
    t += 20 + fight
    return dict(t=t, board=board, fight=fight, tool=TOOLS[tool][0], first_max=first_max, cash=cash, spent=spent,
                carry=dict(lv=lv, tool=tool, magic=magic[0], cash=cash + (w.get("reward", 0) if p["buys"] else 0)), magic=magic[0], lv=lv)


FREE = dict(maxed=False, buys=True, radius=1, cap=1, sell=1, drone=0, autosell=False, drain=1, thrust=1, slayer=0, bossmul=1)
# every gamepass + Mosasaurus with 2x Pet Power + Void Eraser class + max gem upgrades
PAID = dict(FREE, radius=1.2 * 1.16, cap=2 * 1.6, sell=1 + 1 + .25 + .4 + .5,  # cash bonuses add up: 2x Cash, VIP, pet, Gem Polish
             drone=1, autosell=True, drain=.5, thrust=1.35, slayer=3, bossmul=1.5)
PROFILES = [("buys nothing at all", dict(FREE, buys=False)), ("free player, buys upgrades", FREE),
            ("all Robux + best pet/class, buys upgrades", PAID), ("everything maxed from second 0", dict(PAID, maxed=True))]


def hm(s): return "cannot finish" if s is None else "%dh%02dm" % (s // 3600, s % 3600 // 60) if s >= 3600 else "%.1f min" % (s / 60)


if __name__ == "__main__":
    print("hand %.0f studs/s, useful %.0f%%" % (HAND, EFF * 100))
    for name, p in PROFILES:
        print("\n==", name)
        tot, st = 0, None
        for w in WORLDS:
            r = run(p, w, None, st)
            if r["t"] is None:
                print("  %s: stuck at %d%% of the board" % (w["n"], r["done"] * 100)); tot = None; break
            tot += r["t"]
            st = r["carry"]
            print("  %s: %s (board %s, boss %s) tool %s, all upgrades bought at %s, cash left $%s" % (w["n"], hm(r["t"]), hm(r["board"]), hm(r["fight"]), r["tool"] + (" +Magic" if r["magic"] else ""), hm(r["first_max"]) if r["first_max"] else "never", format(int(r["cash"] / 100), ",")))
            print("      " + " ".join("%s%d" % (k[:6], v) for k, v in r["lv"].items()))
        print("  TOTAL", hm(tot))
