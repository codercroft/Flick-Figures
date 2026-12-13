#!/usr/bin/env python3
"""One-off generator for the beta figure sprites (see SPRITES.md, CHANGELOG 2026-12-13).
Reads art/figures/sprites/*_roll_sheet.png, writes resources/figure_sprites/<name>.tres (+ shared roll_16 / still
animations) and sets `sprite` on resources/figures/<name>.tres. Safe to re-run (it rewrites the same files)."""
import os, re
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ART = os.path.join(ROOT, "art/figures/sprites")
OUT = os.path.join(ROOT, "resources/figure_sprites")
FIG = os.path.join(ROOT, "resources/figures")

# State variants: name -> list of draw scales (art body width of state 0 / of that state: normalises art that was drawn
# bigger or smaller, because the game already resizes Piggy Bank, Spitter and Eater).
STATES = {
    "aggro_bom": [1, 1, 1, 1], "bloodluster": [1, 1, 1], "count_downula": [1, 1, 1], "duwall": [1, 1, 1],
    "piggy_bank": [1, 232 / 282, 232 / 334], "spitter": [1, 212 / 170, 212 / 128], "eater": [1, 232 / 290, 232 / 348],
}


def write(path, text):
    with open(path, "w", newline="\n") as f:
        f.write(text)


def main():
    write(os.path.join(OUT, "roll_16.tres"),
          '[gd_resource type="Resource" script_class="SpriteAnimation" load_steps=2 format=3]\n\n'
          '[ext_resource type="Script" path="res://scripts/sprites/sprite_animation.gd" id="1_anim"]\n\n[resource]\n'
          'script = ExtResource("1_anim")\nframes = PackedInt32Array(0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15)\n'
          'fps = 14.0\nloop = 0\nrest_index = 0\n')
    write(os.path.join(OUT, "still.tres"),
          '[gd_resource type="Resource" script_class="SpriteAnimation" load_steps=2 format=3]\n\n'
          '[ext_resource type="Script" path="res://scripts/sprites/sprite_animation.gd" id="1_anim"]\n\n[resource]\n'
          'script = ExtResource("1_anim")\nframes = PackedInt32Array(0)\nfps = 14.0\nloop = 0\nrest_index = 0\n')
    names = sorted(f[:-len("_roll_sheet.png")] for f in os.listdir(ART) if f.endswith("_roll_sheet.png"))
    for name in names:
        frames = Image.open(os.path.join(ART, name + "_roll_sheet.png")).width // 400
        anim = "roll_16" if frames == 16 else "still"
        states = STATES.get(name, [])
        ext = ['[ext_resource type="Script" path="res://scripts/figure_sprite.gd" id="1_spr"]',
               '[ext_resource type="Texture2D" path="res://art/figures/sprites/%s_roll_sheet.png" id="2_tex"]' % name,
               '[ext_resource type="Resource" path="res://resources/figure_sprites/%s.tres" id="3_roll"]' % anim]
        for i in range(len(states)):
            ext.append('[ext_resource type="Texture2D" path="res://art/figures/sprites/variants/%s_state%d.png" id="s%d"]' % (name, i, i))
        body = ['script = ExtResource("1_spr")', 'texture = ExtResource("2_tex")', "frame_size = Vector2i(400, 400)",
                "circle_diameter = 231.0", "circle_offset = Vector2(0, 0)", 'animations = {\n"roll": ExtResource("3_roll")\n}',
                "smooth = true", "travel_angle_degrees = 90.0"]
        if states:
            body.append("state_textures = [%s]" % ", ".join('ExtResource("s%d")' % i for i in range(len(states))))
            body.append("state_scales = PackedFloat32Array(%s)" % ", ".join("%.4f" % s for s in states))
        write(os.path.join(OUT, name + ".tres"),
              '[gd_resource type="Resource" script_class="FigureSprite" load_steps=%d format=3]\n\n%s\n\n[resource]\n%s\n'
              % (len(ext) + 1, "\n".join(ext), "\n".join(body)))
        # point the figure at it
        fpath = os.path.join(FIG, name + ".tres")
        text = open(fpath).read()
        if "sprite = ExtResource" in text:
            continue
        sid = "9_sprite"
        line = '[ext_resource type="Resource" path="res://resources/figure_sprites/%s.tres" id="%s"]\n' % (name, sid)
        text = re.sub(r"load_steps=(\d+)", lambda m: "load_steps=%d" % (int(m.group(1)) + 1), text, count=1)
        idx = text.index("\n[sub_resource") if "\n[sub_resource" in text else text.index("\n[resource]")
        text = text[:idx] + "\n" + line.rstrip("\n") + text[idx:]
        text = re.sub(r"(\[resource\]\nscript = ExtResource\([^\n]*\)\n)", lambda m: m.group(1) + 'sprite = ExtResource("%s")\n' % sid, text, count=1)
        write(fpath, text)
        print("figure", name, "->", anim, "states", len(states))


main()
