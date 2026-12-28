# The graphics of the character builder: `looks.json` and `clothes.json`

`looks.json` holds everything about the heads and faces that is a picture: hair, headwear, beards, noses, head shapes, eyes, brows, mouths, glasses, expressions and shading. `clothes.json` holds the tops and bottoms (see the end of this page). Change the graphics only in these two files. The `.gd` files and the shader read it and need no change.

To see the result, open the project once in Godot 4.8 (or run `godot --headless --import --path .`), then draw the pictures:

```
godot --path . --script res://experiments/character_builder/sheets.gd -- <an absolute folder for the pictures> clothes
```

The last word is `heads`, `clothes` or left out for everything. It prints a line starting with `PROBLEM` for every mistake in the files, and makes `presets.png`, one picture per category, `faces.png`, `expressions.png` and `outfits.png` (every top with every kind of bottoms), all enlarged three times.

## How a character is seen

- **Fighter:** 64 x 64 pixels, the head is only about 9 pixels wide. Seen from the side, turned 26 degrees to the viewer. Large shapes and the outline count here; faces are two dark pixels.
- **Portrait:** 64 x 64 pixels, the head is about 33 pixels wide, turned halfway to the viewer. This is where faces, fringes and glasses count. Tall hair and hats make the head sit lower and up to 20% smaller.
- **Guest:** from above in the café, and from the front up close (about as big as the portrait).

Colors come from the character: skin, hair, eyes, hat, top, accent, pants, shoes. Three shades of each are made automatically.

## Shapes: `hair_top`, `hair_fringe`, `hair_back`, `headwear`, `beard`, `nose_shape`

Each entry has a `name` and `parts`. A part is a ball, or a bar with round ends:

| Key | Meaning |
| --- | --- |
| `a` | Where it starts: `[x, y, z]` |
| `b` | Where it ends. Leave it out for a ball. |
| `r` | Radius, or `[radius at a, radius at b]`. A small one makes a point. |
| `squash` | Stretches the shape: `[to the front, along the bar, to the side]`. For a ball, along is up. `[1, 0.12, 1]` is a flat disc, such as the brim of a hat. |
| `color` | `hair` (if left out), `skin`, `hat`, `trim`, `top`, `pants`, `shoes`, `dark`, `white` or `metal` |
| `mirror` | `true` makes the same part on the other side |
| `edge` | `true` draws a dark line where this part is in front of the rest, for example for the peak of a cap |

The unit is the size of the head. The middle of the head is `[0, 0, 0]`; x goes to the front of the face, y up, z to the side towards the viewer. The skull is a ball with radius 1 around `[0, 0.1, 0]`, a little narrower to the sides (0.9). Eyes are at y -0.06, brows at 0.24, the mouth at -0.66, ears at z 0.9.

A `headwear` entry can have `"covers": 0.6`: the hair above this height of the head disappears under it, and the rest shows below the rim. A closed helmet can hide hair completely with `"hides": ["hair_top", "hair_fringe"]`. A `hair_top` can hide the fringe in the same way. The three hair categories are combined freely, so every fringe has to work with every top, and every back too.

A `head_shape` has `skull`, `jaw` and `ears`, one part each. The sliders for face width and jaw change them further.

## Pixel grids: `eye_shape`, `brow_shape`, `glasses`, `mouths`

A grid is a list of rows, one letter per pixel, all rows equally long. The outer end of an eye or brow is on the **left**; the other eye is mirrored. Mouths face right.

| Letter | Pixel | Letter | Pixel |
| --- | --- | --- | --- |
| `.` | nothing | `B` `b` | brow, lighter brow |
| `K` | outline color | `M` | line of the mouth |
| `W` | white of the eye | `D` | inside of the mouth |
| `I` `i` | eye color, darker eye color | `T` | teeth |
| `H` | shine | `R` `r` | colored lips, lighter (left out for plain lips) |
| `S` `s` | skin shadow, light skin | `G` `g` | frame of the glasses, glass |
| `L` | lash (left out without lashes) | | |

- An **eye** has three sizes, `small`, `normal` and `big`, and each has three views: `full` (from the front, about 8 pixels wide for `normal`), `narrow` (the far eye of a portrait, about 6) and `side` (from the side, about 4). The first row is the upper lid and the last row the lower edge: when an expression closes the eye a little, the first row moves down over the rows below it.
- A **brow** and **glasses** have `full`, `narrow` and `side`. Glasses are centered on the eye, so the bridge is part of the grid.
- A **mouth** has the three sizes, each with `full` and `side`.

`face` says where eyes, brows and mouth are on the head. `side_inset` moves the eye that many pixels away from the edge of the face when it is seen from the side.

## `expression`

`brow` is how many pixels the inner and the outer end of the brow move down (`[2, 0]` looks angry, `[-1, 1]` worried). `lid` is how many rows the upper lid comes down, `low` how many the lower one goes up. `mouth` is one of `mouths`.

## `shades`

`default` counts for everything, and `skin`, `hair`, `top`, `trim`, `pants`, `shoes`, `hat` or `metal` can have their own values.

- `low`, `high`: below the first the surface is in shadow, above the second it has a highlight (from about -1 to 1).
- `dark`, `light`: `[how much darker or lighter, a color to mix in, how much of it]`.
- `soft`: less shadow on a face in a portrait.
- `streaks`: strands in hair in a portrait: `[how strong, how many around the head, how much they turn from top to bottom]`.
- `far`: how much darker the far arm and leg are, `[seen from the side, seen from the front]`.

## Clothes: `top_wear` and `bottom_wear` in `clothes.json`

Clothes follow the body: they are measured along the torso, arms and legs, so they fit thin, heavy, tall and small characters and move with every pose.

- **Along the torso:** 0 is the hip joint, 0.18 the belt, 0.25 the waist, about 0.75 the chest, 1 the shoulders, 1.2 the neck.
- **Along an arm or leg:** 0 is where it starts, 1 the elbow or knee, 2 the wrist or ankle.

### Bottoms

| Key | Meaning |
| --- | --- |
| `name` | What the list shows |
| `legs` | How far down the legs are covered: 0.3 is very short, 0.8 ends above the knee, 2 at the ankle |
| `loose` | How much wider than the leg: `0.2` is 20% wider, `[0.05, 0.3]` gets wider towards the hem |
| `skirt` | A skirt around both legs, down to this height |
| `flare` | How much wider the skirt gets towards its hem: 1 is straight |
| `belt` | Color of the belt. Without it there is none. |
| `color` | `pants` if left out |
| `parts` | Pockets and so on, see below |

### Tops

A top has `layers`, from the inside out: a shirt, then the vest over it.

| Key of a layer | Meaning |
| --- | --- |
| `hem` | Where it ends on the torso: below 0.15 it hangs over the pants, 0.2 is tucked in, above 0.25 the belly shows. At most 0.5: the chest is always covered. |
| `sleeve` | How far the arm is covered: 0 or left out is sleeveless, 0.7 a short sleeve, 1.9 a long one |
| `loose` | How much wider than the body, one number or `[at the start of the sleeve and the waist, at the wrist and the chest]` |
| `shoulders` | `false` leaves the shoulders bare. Straps are `parts`. |
| `open` | `[at the hips, at the shoulders]`: how much of the front is open, 1 is all of the chest. A negative first number makes the V start higher: `[-0.6, 0.5]` is a V-neck. What is below shows: the layer below, or skin. On a body with the chest slider up, the lowest layer only ever opens at the neck. |
| `color` | `top` if left out |

The top itself can have `skirt` and `flare` for a dress, together with `"hides": ["bottom_wear"]`, and `parts`.

### `parts` of clothes

The same balls and bars as on the head, but with `"on": "torso"`, `"arm"` or `"leg"`:

- `a` and `b` are `[to the front, how far along, to the side]`. To the front and to the side, 1 is the surface of the body there. A part on an arm or leg appears on both; its side points away from the body.
- `r` is measured in the thickness of the body at that place. A ring around an arm is a bar in the middle with `r` a little over 1.
- `flat: true` cuts the ends off straight, for cuffs, collars and pockets.
- `edge: true` draws a thin darker line around a part that has the same color as what is behind it.
- `squash`, `mirror` (only on the torso) and `color` (`trim` if left out) work as on the head.

### Kids

Kids only get clothes that cover the belly and the thighs. The program checks this by the measures (`hem` at most 0.25, legs or skirt at least 0.6, a dress at least 0.7), leaves everything else out of the list for them, and changes a character that becomes a kid. An open neckline stays small on them. Clothes for adults that show skin stay sporty and plain.
