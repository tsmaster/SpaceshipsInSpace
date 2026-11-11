#!/usr/bin/env python3
"""Print a readable timeline of a duel battle log (a .jsonl file).

Usage: tools/battle_log.py [FILE ...]   (no arguments: the newest log)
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


def show(path):
    print(f"== {os.path.basename(path)}")
    with open(path) as f:
        events = [json.loads(line) for line in f if line.strip()]
    for e in events:
        t, who = e["type"], e.get("ship", "")
        head = f"T{e['turn']} s{e['side']} "
        if t == "battle_start":
            ships = ", ".join(f"{s['name']} {hx(s['hex'])} f{s['facing']} hp{s['hp']}" for s in e["ships"])
            print(f"{head}START seed={e['seed']} rules=v{e['rules_version']}: {ships}")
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
            print(f"{head}-- " + ", ".join(f"{s['name']} {hx(s['hex'])} f{s['facing']} hp{s['hp']}" for s in e["ships"]))
        elif t == "activate":
            print(f"{head}-> {who} takes the next activation")
        elif t in ("hold_fire", "hold_position", "destroyed", "wobble"):
            print(f"{head}{t.replace('_', ' ')} {who}")
        elif t in ("battle_end", "battle_abandoned"):
            extra = f"winner side {e['winner']}" if t == "battle_end" else e["reason"]
            print(f"{head}{t.upper()}: {extra}")
    print()


def main():
    paths = sys.argv[1:] or sorted(glob.glob(os.path.join(LOG_DIR, "*.jsonl")))[-1:]
    if not paths:
        sys.exit("No battle logs found.")
    for p in paths:
        show(p)


if __name__ == "__main__":
    main()
