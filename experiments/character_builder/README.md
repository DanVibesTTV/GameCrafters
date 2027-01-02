# Character builder slider test

This is a throwaway experiment, not product code and not part of any release (`experiments/` is left out of the exports). It asks one question: do characters made with sliders, from a simple 3D figure, look good as pixel sprites next to the built-in fighter?

- `character.gd` holds the sliders, presets and colors. It builds the figure from rounded bars, in the poses of `FighterArt`.
- `looks.json` holds the graphics of heads and faces: hair, headwear, beards, eyes, expressions, shading. `LOOKS.md` explains it, `looks.gd` reads and checks it, and `sheets.gd` draws pictures of everything in it.
- `clothes.json` holds the tops and bottoms, which can be combined freely. `clothes.gd` puts them on the body, also explained in `LOOKS.md`.
- `framing.gd` makes sure that every pose and portrait fits into its picture.
- `figure.gdshader` and `sprite_maker.gd` render the figure in 3D and turn it into pixels: three shades per color, an outline, dark lines between limbs, and a face drawn on top.
- `try_out.gd` makes PixelStudio sprites (format v3, all frame types) and puts them into a small beat 'em up level.
- `main.tscn` is the page with the sliders. Open it in Godot and press F6.

## What it showed

- The body sliders work at sprite size, and every pose follows by itself. A full set of fighter frames takes about 0.7 seconds on a slow computer without a graphics card.
- Eyes, brows and mouth have to be drawn as pixels. As 3D shapes they turn into white specks at sprite size.
- Face sliders hardly show on a fighter, whose head is about 9 pixels wide. From one end to the other, "Eyes" changed 2 pixels of the standing sprite, "Mouth" 1 and "Nose" 7. In the 64 x 64 portrait it is 116, 9 and 30.
- Big characters did not fit into 64 x 64 in every pose. Now a frame that reaches over the edge is moved by a few pixels, and the very tallest characters are drawn up to about 10% smaller, in all frames alike. Portraits make room for tall hair and hats.
- Colors written by an unshaded 3D shader do not come out exactly when they are dark, so the shader's numbers start at 64.
- Walking looks jerky with the four frames a sprite can have per move today (`SpriteFormat.MAX_FRAMES`): a leg joint turns up to 76 degrees from one frame to the next. The built-in fighter's six frames need 58 and eight need 31, because the longest swing gets a frame in the middle. The test level puts the longer walk into the running game; saved sprites would need a higher limit.
