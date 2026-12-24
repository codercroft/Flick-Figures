#!/usr/bin/env python3
"""Writes resources/demos/boss_*.tres (the boss demos). Run from the repo root: python3 tools/boss_demo/make_boss_demos.py
The numbers below are the tuned positions / times; edit them here (or edit the .tres files by hand) and re-run."""
import os
F = "res://resources/figures/"
KIND = {"flick": 0, "tap": 1, "creep": 6, "turn": 7, "grab": 8}

def P(fig, team, x, y, **kw):
    return dict(fig=fig, team=team, x=x, y=y, **kw)

def A(t, kind, actor=0, to=None, pt=None, power=0.0, arrive=380.0):
    return dict(t=t, kind=KIND[kind], actor=actor, to=to, pt=pt, power=power, arrive=arrive)

DEMOS = {}

def demo(name, size, loop, caption, places, actions, **flags):
    DEMOS[name] = dict(size=size, loop=loop, caption=caption, places=places, actions=actions, flags=flags)

G = "grunt"
# THE WALL: it creeps a step, then a Grunt bowls an end piece off.
demo("boss_the_wall", (900, 700), 8.0, "It creeps every turn - knock the pieces off before it reaches you",
     [P("wall_piece", 1, x, 140) for x in (60, 245, 450, 830)] + [P(G, 0, 590, 500)],
     [A(0.7, "creep", -1), A(3.4, "flick", 4, to=3, power=0.7)])
# SNIPER SQUAD
demo("boss_sniper_squad", (900, 640), 8.0, "Accurate but fragile",
     [P("sniper", 1, x, y) for x, y in ((140, 60), (330, 150), (520, 90), (720, 160), (820, 60))] + [P(G, 0, 350, 540), P(G, 0, 640, 560)],
     [A(0.6, "flick", 1, to=5, arrive=600), A(3.2, "flick", 6, to=3, arrive=300)])
# SLIPPERY JIM: 2 stacks in the demo
demo("boss_slippery_jim", (900, 640), 9.0, "Strip his stacks with small hits, then go big",
     [P("slippery_jim", 1, 700, 120, ability_values={"stacks": 2}), P(G, 0, 520, 420), P(G, 0, 640, 450), P("powerhouse", 0, 820, 560)],
     [A(0.6, "flick", 1, to=0, arrive=300), A(2.6, "flick", 2, to=0, arrive=300), A(5.0, "flick", 3, to=0, arrive=450)])
# TRANGLE
demo("boss_trangle", (900, 700), 9.0, "Hit the corners, stay out of the spin",
     [P("trangle", 1, 280, 250), P(G, 0, 130, 400), P(G, 0, 640, 600)],
     [A(0.6, "flick", 0, to=1, power=0.3), A(4.2, "flick", 2, to=0, power=1.0)], back_wall=True)
# SLIME
demo("boss_slime", (900, 700), 8.0, "Split it near the edge",
     [P("slime_large", 1, 700, 230), P(G, 0, 420, 560)],
     [A(0.7, "flick", 1, to=0, power=0.7)], back_wall=True)
# EXPANDLER
demo("boss_expandler", (900, 700), 9.0, "Break the glass early - the aura keeps growing",
     [P("expandler", 1, 520, 210), P(G, 0, 200, 640), P(G, 0, 700, 630)],
     [A(0.4, "turn", 0), A(1.4, "flick", 1, pt=(330, 20), power=0.5), A(4.6, "flick", 2, to=0, power=0.85)], glass_edges=True, glass_hits=1)
# SKULL-O-TRON
demo("boss_skull_o_tron", (900, 700), 9.0, "Break the arms first",
     [P("skull_o_tron", 1, 450, 270), P(G, 0, 200, 640), P(G, 0, 700, 640)],
     [A(0.7, "flick", 1, pt=(303, 355), power=0.55), A(4.2, "flick", 2, to=0, power=0.8)], back_wall=True)
# MAD CREATOR (weak walls in the demo: one gentle flick breaks the bottom one)
demo("boss_mad_creator", (900, 900), 9.0, "Every helper flicks too - but only the Creator matters",
     [P("mad_creator", 1, 450, 290), P(G, 0, 450, 720), P(G, 0, 120, 720), P(G, 1, 780, 640)],
     [A(0.5, "flick", 0, pt=(420, 330), power=0.1), A(0.9, "flick", 3, pt=(780, 540), power=0.25), A(1.4, "flick", 1, pt=(450, 520), power=0.3),
      A(3.4, "flick", 0, pt=(600, 720), power=0.6), A(5.6, "flick", 2, to=0, power=0.7)], creator_box=True, creator_wall_health=150.0)
# FAT MAN: hands are placements 3 and 4
demo("boss_fat_man", (900, 760), 10.0, "Every touch on the stomach counts - or knock both hands off",
     [P(G, 0, 570, 650), P(G, 0, 710, 710), P(G, 0, 330, 660)],
     [A(0.5, "grab", 0), A(2.2, "flick", 1, to=4, power=0.7), A(4.4, "flick", 2, pt=(450, 200), power=0.3), A(7.0, "flick", 2, pt=(450, 200), power=0.3)], fat_man=True, fat_hits=7)

def vec(x, y):
    return "Vector2(%s, %s)" % (x, y)

def write(name, d):
    figs = []
    for p in d["places"]:
        if p["fig"] not in figs:
            figs.append(p["fig"])
    out = ['[gd_resource type="Resource" script_class="DemoScript" load_steps=%d format=3]\n' % (4 + len(figs) + len(d["places"]) + len(d["actions"])),
           '[ext_resource type="Script" path="res://scripts/demo/demo_script.gd" id="s1"]',
           '[ext_resource type="Script" path="res://scripts/demo/demo_placement.gd" id="s2"]',
           '[ext_resource type="Script" path="res://scripts/demo/demo_action.gd" id="s3"]']
    for i, f in enumerate(figs):
        out.append('[ext_resource type="Resource" path="%s%s.tres" id="f%d"]' % (F, f, i))
    out.append("")
    for i, p in enumerate(d["places"]):
        out += ['[sub_resource type="Resource" id="p%d"]' % i, 'script = ExtResource("s2")',
                'figure = ExtResource("f%d")' % figs.index(p["fig"]), 'team = %d' % p["team"], 'position = %s' % vec(p["x"], p["y"])]
        if p.get("ability_values"):
            out.append("ability_values = {%s}" % ", ".join('"%s": %s' % kv for kv in p["ability_values"].items()))
        out.append("")
    for i, a in enumerate(d["actions"]):
        out += ['[sub_resource type="Resource" id="a%d"]' % i, 'script = ExtResource("s3")', 'time = %s' % a["t"], 'kind = %d' % a["kind"], 'actor = %d' % a["actor"]]
        if a["to"] is not None:
            out.append("target_actor = %d" % a["to"])
        if a["pt"] is not None:
            out.append("target = %s" % vec(*a["pt"]))
        out += ['power = %s' % a["power"], 'arrive_speed = %s' % a["arrive"], ""]
    out += ["[resource]", 'script = ExtResource("s1")', "arena_size = %s" % vec(*d["size"]), "loop_seconds = %s" % d["loop"],
            "placements = Array[ExtResource(\"s2\")]([%s])" % ", ".join('SubResource("p%d")' % i for i in range(len(d["places"]))),
            "actions = Array[ExtResource(\"s3\")]([%s])" % ", ".join('SubResource("a%d")' % i for i in range(len(d["actions"]))),
            'caption = "%s"' % d["caption"]]
    for k, v in d["flags"].items():
        out.append("%s = %s" % (k, str(v).lower() if isinstance(v, bool) else v))
    os.makedirs("resources/demos", exist_ok=True)
    open("resources/demos/%s.tres" % name, "w").write("\n".join(out) + "\n")

for n, d in DEMOS.items():
    write(n, d)
print("wrote", len(DEMOS))
