@tool
extends RefCounted
## Six roles, in display sRGB. The material consumes linear triplets.
## Tip shadow, tip, outer volume, root, thin edge, luminous centre.
const AQUA := ["500ca6", "6c43fc", "00aaff", "00f6cb", "62f6ff", "defffc"]
const SCARLET := ["5b063d", "af0c5f", "ff0030", "ff190b", "ff7641", "fff0cf"]
const AMBER := ["641526", "b52413", "ff510b", "ff9912", "ffd03b", "fff7ae"]
const NAMES := [&"dusk", &"crest", &"mantle", &"heart", &"rim", &"pearl"]

static func ramp(is_ember: bool, mode: int, chosen: Color, swatches: Array[Color]) -> Array[Color]:
	var out: Array[Color] = []
	if mode == 3:
		return swatches
	if mode == 2:
		var h := chosen.h
		# Warm hues shade towards wine, cool hues towards indigo.
		var sign_hue := -1.0 if (h < 0.34 or h > 0.84) else 1.0
		var shifts := [0.128, 0.089, 0.039, 0.0, -0.039, -0.08]
		var chroma := [0.91,0.91,0.99,1.0,0.62,0.15]
		var value := [0.47,0.84,0.99,1.0,1.0,1.0]
		for i in 6:
			out.append(Color.from_hsv(fposmod(h+sign_hue*float(shifts[i]), 1.0),
					chosen.s*float(chroma[i]), float(value[i])*chosen.v))
	else:
		var tones: Array = SCARLET if mode == 1 else (AMBER if is_ember else AQUA)
		for hex in tones:
			out.append(Color(hex))
	return out
