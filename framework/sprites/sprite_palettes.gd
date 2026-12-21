class_name SpritePalettes
extends RefCounted
## The limited palettes PixelStudio offers beside the color wheel: 16 colors
## each, so a game's sprites keep one retro look.

const PALETTES := {
	"arcade16": {"label": "Arcade 16", "colors": [
		"0b0d1f", "3a3f5c", "8d99ae", "ffffff", "5a1e3c", "ef476f", "ff8a5b", "ffd166",
		"14532d", "2fa866", "7ae582", "b8f2c9", "1b3a8a", "3a86ff", "5fd3f3", "c77dff"]},
	"cafe16": {"label": "Café 16", "colors": [
		"2b1b17", "4e342e", "7b4f3a", "a9745b", "d7a779", "f3ddb8", "fff8e7", "8c2f39",
		"d1495b", "f2a65a", "edc967", "5b7553", "93b48b", "2f4858", "5c8a99", "b497bd"]},
	"handheld16": {"label": "Handheld greens 16", "colors": [
		"0a1a0f", "10261a", "163224", "1e402c", "284f35", "335f3f", "3f7049", "4d8253",
		"5d945d", "6fa668", "83b774", "98c882", "aed792", "c4e5a5", "daf1bb", "effbd6"]},
}


static func colors(id: String) -> Array[Color]:
	var out: Array[Color] = []
	for c in PALETTES.get(id, {}).get("colors", []):
		out.append(Color(c))
	return out


## The palette color that looks closest to [param color]. Without a palette
## the color stays as it is.
static func nearest(id: String, color: Color) -> Color:
	var best := color
	var best_d := INF
	for c in colors(id):
		# Green differences are the easiest to see, blue ones the hardest.
		var d := 3.0 * pow(c.r - color.r, 2) + 4.0 * pow(c.g - color.g, 2) + 2.0 * pow(c.b - color.b, 2)
		if d < best_d:
			best_d = d
			best = c
	return best
