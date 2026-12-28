# Review brief: character builder

You are reviewing a prototype. Suggest only, do not change any file.

GameCrafters is a set of browser studios for making arcade games. The character builder lets people who can't draw make a character with sliders. A simple 3D figure is rendered to pixel sprites, so every move follows by itself. The same figure should later serve as a fighter in beat 'em ups (64 x 64 sprites, seen from the side, turned 26 degrees towards the viewer), as a portrait for story texts (64 x 64), as a café guest seen from above (42 degrees), and up close in first person. It has to cover almost every genre people come up with: street, fantasy, sci-fi, horror, sports, everyday life.

## What to read

- `experiments/character_builder/README.md`: what the test showed so far
- `character.gd`: sliders, presets, and how the figure is built from rounded bars
- `figure.gdshader`: writes material, part, shade and depth as numbers
- `sprite_maker.gd`: turns them into pixels (majority vote over 3 x 3, three shades, outline, lines between parts, drawn eyes, brows and mouth)
- `studios/arcade/runtime/fighter_art.gd`: the built-in fighter with its poses, for comparison

## The pictures in this folder

- `0-presets.png`: the built-in fighter in the first row, then the slider characters
- `1-hairstyles.png`: per hairstyle the sprite, the sprite from behind, and portraits from the front, at an angle and from the side; the last row adds a beard
- `2-outfits.png`: four outfits, each in a feminine and a masculine build, in eight views and moves
- `3-face-sliders.png`: head size, face width, jaw, nose, eyes, mouth. Rows 1 and 2 at the lowest setting (masculine, feminine), rows 3 and 4 at the highest
- `4-body-sliders.png`: every body slider at both ends
- `5-cafe-guests.png`: the presets from above in four directions, and up close
- `6-shapes-large.png`: the 3D shapes in high resolution
- `7-test-page.png`: the test page

## Limits

- Godot 4.8, GDScript only, web export with the Compatibility renderer. No add-ons.
- Everything is made by code. No bought or downloaded models, so there are no license questions.
- A slider has to feel immediate in the browser, and a full set of fighter frames (26 pictures) should stay around a second.
- Later, a whole café full of these figures should run at once.
- The figures are ordinary game characters: no nudity, nothing sexualized.

## What we want from you

Look closely at the pictures first, then at the code. Answer in Markdown with these parts:

1. **Verdict** in three sentences: is this good enough to build on, and what holds it back most?
2. **Faults you can see**, each with the picture, where in it, the likely cause in the code (file and function), and the fix.
3. **Quality on the 3D side**: proportions, silhouette, joints, hands, feet, cloth, head and face shape.
4. **Quality from 3D to 2D**: shading, color ramps, outline, lines between parts, cleaning up single pixels, frames that flicker, faces and hair at sprite and portrait size.
5. **More variety**, as concrete lists with what each needs technically: face (shapes, eyes, brows, noses, mouths, ears, marks, age, facial hair, non-human), body, hairstyles, clothing by genre, and accessories. Say which ones still read at 64 x 64 and which only show in a portrait.
6. **How to structure it** so that adding a hairstyle or a piece of clothing is data and not code.
7. **Top ten**, sorted by how much they improve the result for the work, each with a rough effort (small, medium, large).

Be specific and critical. Prefer numbers (sizes, angles, thresholds, colors) over general advice.
