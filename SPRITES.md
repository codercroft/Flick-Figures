# Figure sprites: format for artists

A figure can have a picture (sprite) instead of the placeholder circle. Figures without one keep the placeholder. Crazy Man is the reference: `art/figures/crazy_man_roll_sheet.png` + `resources/figure_sprites/crazy_man.tres`.

## The sheet

- One PNG, ONE ROW of equal square frames (Crazy Man: 9 frames of 272x272, 2448x272).
- Transparent background. The figure's round body should fill the frame (a few px of margin is fine).
- Frames are numbered from 0, left to right.
- Pixel art is drawn with nearest-neighbour filtering (crisp). Deliver art close to the size it is shown (a figure is roughly 90-140 px across in game) to avoid jagged downscaling; a bigger sheet works but looks rougher.
- Import: lossless, mipmaps OFF (the default for these PNGs in the project). Drop a new sheet in `art/figures/` and open the editor once so Godot imports it.

## The two resources

`FigureSprite` (`resources/figure_sprites/<name>.tres`):
- `texture`: the sheet. `frame_size`: size of one frame (px).
- `circle_diameter` / `circle_offset`: the visible round body inside the frame (0 = whole frame width). The sprite is scaled so this circle matches the figure's collision circle. Crazy Man: 268, offset (-4, 0).
- `animations`: name -> `SpriteAnimation`. The game uses "roll".
- `smooth`: linear filtering instead of nearest. `hide_label`: hide the placeholder letters and icon (default on).
- Rolling: `travel_angle_degrees` = the direction the art rolls toward when unrotated (90 = down, Crazy Man). `reference_speed` (900 px/s = normal frame rate), `min_rate` / `max_rate` (speed limits of the animation), `settle_rate`, `bounce_reverse_seconds` (a bounce briefly plays the roll backwards), `rotate_to_motion`, `upright_at_rest`, `turn_speed`.

`SpriteAnimation`: `frames` (0-based sheet indices in play order), `fps`, `loop` (LOOP, PING_PONG, ONCE), `rest_index` (frame shown at rest, -1 = last frame in the list).

## Behaviour

- At rest: the rest frame (Crazy Man's face), sprite upright.
- Moving: the roll plays, faster when the figure is faster, and the sprite turns to face its travel direction.
- Settling: the roll plays on to the rest frame, then holds.
- Team ring, selection ring, upgrade pips, equipment badges, finish and Douse tints are drawn on top of the sprite. Unflickable player figures are tinted grey.
- The deck strip, Compendium and Inventory show the rest frame.

## Adding a sprite to a figure

1. Put the sheet in `art/figures/`.
2. Duplicate `resources/figure_sprites/crazy_man.tres` and its animation file; change the texture, frame size, circle values and frame list.
3. In the figure's `.tres` (`resources/figures/`), set `sprite` to the new FigureSprite.
4. Run `godot --headless -s tools/sprite_test.gd` (needs `--fixed-fps 60`) to check the basics.

To swap art, replace the PNG with one of the same layout (or change `frame_size` / `circle_*` to match).

## State pictures (resting art that changes)

`FigureSprite.state_textures` holds single 400 px frames (same circle values); an ability returns an index from `get_sprite_state(figure)` and that picture replaces the sheet's rest frame while the figure rests (the roll does not change). `state_scales` normalises art that was drawn bigger or smaller than the sheet's body (the game resizes Piggy Bank, Spitter and Eater itself). `draw_sprite_overlay` lets an ability draw live details on the picture (Count Downula's countdown tile). `tools/make_sprite_resources.py` generates the resources from `art/figures/sprites/` (its `STATES` table lists the variants).
