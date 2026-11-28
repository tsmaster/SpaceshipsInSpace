#!/usr/bin/env python3
"""Print a readable timeline of a duel battle log (a .jsonl file).

Usage: tools/battle_log.py [-s] [FILE ...]   (no files: the newest log)
  -s, --summary   print only the totals, not the timeline

After the timeline comes a summary: shots, hits and damage per ship, and how
many hits the dice "should" have given (from each shot's hit chance) next to
the hits that landed, which shows how much of a result was luck.
Logs live in Godot's user folder, e.g.
  ~/.local/share/godot/app_userdata/Spaceships in Space/battle_logs/
"""
import glob
import json
import os
import sys

LOG_DIR = os.path.expanduser("~/.local/share/godot/app_userdata/Spaceships in Space/battle_logs")


def hx(h):
    return f"({h[0]},{h[1]})"


def hit_chance(need):
    """Chance of a d10 roll reaching `need` (a roll of 1 always misses)."""
    return max(0, min(10, 11 - need)) / 10 if need > 1 else 0.9


def last_hexes(events):
    """The last known hex of every ship, by name, event by event."""
    spots = {}
    for e in events:
        for sh in e.get("ships", []) if isinstance(e.get("ships"), list) else []:
            if isinstance(sh, dict) and "hex" in sh:
                spots[sh["name"]] = sh["hex"]
        if e["type"] == "move_result":
            spots[e["ship"]] = e["hex"]
        if e["type"] == "station_wakes":
            spots[e["station"]] = e["hex"]
        yield e, dict(spots)


def wreck_spots(events):
    """Where each destroyed ship lies, in order of destruction."""
    out = {}
    for e, spots in last_hexes(events):
        if e["type"] == "destroyed" and e["ship"] in spots:
            out[e["ship"]] = spots[e["ship"]]
    return out


def summarize(events):
    ships = {}
    teams = {}
    for e in events:
        if e["type"] == "battle_start":
            for sh in e["ships"]:
                if not sh.get("alive", True):
                    continue  # a hulk to salvage: not a combatant
                teams[sh["name"]] = sh["team"]
                ships[sh["name"]] = {"shots": 0, "hits": 0, "dmg": 0, "exp": 0.0, "taken": 0}
    for e in events:
        if e["type"] == "fire" and e["ship"] not in ships:
            # A ship that joined after the start (raiders, patrol, station guns).
            teams[e["ship"]] = e["side"]
            ships[e["ship"]] = {"shots": 0, "hits": 0, "dmg": 0, "exp": 0.0, "taken": 0}
        if e["type"] == "fire" and e["ship"] in ships:
            st = ships[e["ship"]]
            st["shots"] += 1
            st["exp"] += hit_chance(e["need"])
            if e["hit"]:
                st["hits"] += 1
                st["dmg"] += e["damage"]
                if e["target"] not in ships:
                    teams[e["target"]] = 1 - e["side"]
                    ships[e["target"]] = {"shots": 0, "hits": 0, "dmg": 0, "exp": 0.0, "taken": 0}
                if e["target"] in ships:
                    ships[e["target"]]["taken"] += e["damage"]
    wrecks = wreck_spots(events)
    if wrecks:
        print("Wrecks: " + ", ".join(f"{n} {hx(h)}" for n, h in wrecks.items()))
    done = [e for e in events if e["type"] == "station_inspected"]
    if done:
        print(f"Stations inspected: {len(done)} (" + ", ".join(e["station"] for e in done) + ")")
    print("Summary (side / ship: shots, hits, expected hits, damage dealt, damage taken)")
    for side in sorted(set(teams.values())):
        tot = {"shots": 0, "hits": 0, "exp": 0.0}
        for name, st in ships.items():
            if teams[name] != side:
                continue
            print(f"  s{side} {name:<12} {st['shots']:>2} shots {st['hits']:>2} hits (expected {st['exp']:.1f})  dealt {st['dmg']:>2}  taken {st['taken']:>2}")
            for k in tot:
                tot[k] += st[k]
        print(f"  s{side} total        {tot['shots']:>2} shots {tot['hits']:>2} hits (expected {tot['exp']:.1f})")
    end = [e for e in events if e["type"] in ("battle_end", "battle_abandoned")]
    if end:
        e = end[-1]
        mission = any(x["type"] == "battle_start" and x.get("mission") for x in events)
        if e["type"] == "battle_abandoned":
            print(f"  Result: abandoned ({e['reason']})")
        elif mission:
            print(f"  Result: mission {'COMPLETE' if e['winner'] == 0 else 'FAILED'} on turn {e['turn']}")
        else:
            print(f"  Result: side {e['winner']} won on turn {e['turn']}")


def show_boarding(events):
    """A plain timeline of a boarding fight, and each side's shooting."""
    stats = {}
    for e in events:
        t, who = e["type"], e.get("unit", "")
        head = f"T{e['turn']} s{e['side']} "
        if t == "move":
            print(f"{head}{who} moves {tuple(e['from'])} -> {tuple(e['to'])}")
        elif t == "door":
            print(f"{head}{who} {'opens' if e['open'] else 'closes'} door {tuple(e['a'])}-{tuple(e['b'])}")
        elif t in ("shot", "melee"):
            result = f"HIT {e['damage']} (hp {e['target_hp_after']})" if e["hit"] else "miss"
            print(f"{head}{who} {t} {e['target']} d10={e['roll']} need {e['need']}: {result}")
            st = stats.setdefault((e["side"], t), [0, 0, 0.0])
            st[0] += 1
            st[1] += e["hit"]
            st[2] += hit_chance(e["need"])
        elif t in ("alert", "down"):
            print(f"{head}{t} {who}")
        elif t == "falls_back":
            print(f"{head}{who} falls back")
        elif t == "alarm":
            print(f"{head}ALARM sounded by {who}")
    for (side, kind), (n, hits, expected) in sorted(stats.items()):
        print(f"  s{side} {kind}: {n} tries, {hits} hits (expected {expected:.1f})")
    end = [e for e in events if e["type"] in ("skirmish_end", "skirmish_abandoned")]
    if end:
        e = end[-1]
        if e["type"] == "skirmish_abandoned":
            print(f"  Result: abandoned ({e['reason']})")
        else:
            print(f"  Result: mission {'COMPLETE' if e['winner'] == 0 else 'FAILED'} on turn {e['turn']}")


def show(path, timeline=True):
    print(f"== {os.path.basename(path)}")
    with open(path) as f:
        events = [json.loads(line) for line in f if line.strip()]
    if events and events[0]["type"] == "skirmish_start":
        show_boarding(events)
        print()
        return
    if timeline:
        print_timeline(events)
    summarize(events)
    print()


def print_timeline(events):
    for e, spots in last_hexes(events):
        t, who = e["type"], e.get("ship", "")
        head = f"T{e['turn']} s{e['side']} "
        if t == "battle_start":
            ships = ", ".join(f"{s['name']} {hx(s['hex'])} f{s['facing']} hp{s['hp']}" for s in e["ships"])
            print(f"{head}START seed={e['seed']} rules=v{e['rules_version']}: {ships}")
            if e.get("stations"):
                print("   hidden states: " + ", ".join(f"{st['name']}={st['state']}" for st in e["stations"]))
        elif t == "move":
            path_txt = " ".join(hx(p) for p in e["path"])
            turn = f", turns in place to facing {e['turn_to']}" if e.get("turn_to", -1) >= 0 else ""
            print(f"{head}{who} moves {hx(e['from'])} -> {path_txt} speed {e['speed']}, turns {e['turns']}/{e['budget']}{turn}")
        elif t == "stunt_check":
            print(f"{head}  stunt check d10={e['roll']} +skill {e['skill']} = {e['total']} vs {e['difficulty']}: {e['hazards']} hazard(s)")
        elif t == "hazard":
            print(f"{head}  hazard: {e['name']}")
        elif t == "move_result":
            print(f"{head}  now at {hx(e['hex'])} facing {e['facing']} hp {e['hp']}")
        elif t == "fire":
            result = f"HIT {e['damage']} (hp {e['target_hp_after']})" if e["hit"] else "miss"
            print(f"{head}{who} fires at {e['target']} range {e['distance']} d10={e['roll']} need {e['need']} tail+{e['tail_bonus']}: {result}")
        elif t == "side_start":
            print(f"\n--- Turn {e['turn']}, side {e['side']} ---")
            print(f"{head}-- " + ", ".join(f"{s['name']} {hx(s['hex'])} f{s['facing']} hp{s['hp']}" for s in e["ships"]))
        elif t == "activate":
            print(f"{head}-> {who} takes the next activation")
        elif t == "scan":
            print(f"{head}scan {e['station']}: {e['progress']} of {e['of']}")
        elif t == "scan_broken":
            print(f"{head}scan of {e['station']} broken (left range)")
        elif t == "station_wakes":
            print(f"{head}{e['station']} is hijacked: guns up at {hx(e['hex'])}")
        elif t == "station_inspected":
            print(f"{head}{e['station']} INSPECTED ({e['how']}): {e['state']}")
        elif t == "ambush":
            print(f"{head}AMBUSH at {e['station']}: {', '.join(e['ships'])} appear")
        elif t == "salvage":
            print(f"{head}SALVAGED {e['wreck']}: {e['cargo']} cargo ({e['haul']}/{e['quota']})")
        elif t == "raiders_arrive":
            print(f"{head}RAIDERS near {hx(e['hex'])}: {', '.join(e['ships'])} appear")
        elif t == "patrol_move":
            print(f"{head}patrols to " + ", ".join(f"{s['ship']} {hx(s['hex'])} f{s['facing']}" for s in e["ships"]))
        elif t == "spotted":
            print(f"{head}SPOTTED by {', '.join(e['ships'])}: {e['progress']} of {e['of']}")
        elif t == "scan_lost":
            print(f"{head}slipped out of view")
        elif t == "patrols_hostile":
            print(f"{head}PATROLS HOSTILE ({e['why']})")
        elif t == "patrol_arrives":
            print(f"{head}{e['ship']} arrives at {hx(e['hex'])}")
        elif t == "destroyed":
            where = f", wreck at {hx(spots[who])}" if who in spots else ""
            print(f"{head}destroyed {who}{where}")
        elif t in ("hold_fire", "hold_position", "wobble"):
            print(f"{head}{t.replace('_', ' ')} {who}")
        elif t in ("battle_end", "battle_abandoned"):
            extra = f"winner side {e['winner']}" if t == "battle_end" else e["reason"]
            print(f"{head}{t.upper()}: {extra}")


def main():
    args = sys.argv[1:]
    quiet = any(a in ("-s", "--summary") for a in args)
    paths = [a for a in args if not a.startswith("-")]
    paths = paths or sorted(glob.glob(os.path.join(LOG_DIR, "*.jsonl")), key=os.path.getmtime)[-1:]
    if not paths:
        sys.exit("No battle logs found.")
    for p in paths:
        show(p, not quiet)


if __name__ == "__main__":
    main()
