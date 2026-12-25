class_name PinballText
extends RefCounted
## Texts with values in them, for messages and for text on the table. A name in
## braces stands for a value: "Hurry! {time.Jackpot}" counts down a timer.
##
##   {score} {balls} {multiplier}   the game's own numbers
##   {time.<timer>}                 seconds left, 0 when it doesn't run
##   {part} {timer}                 in messages: the part or timer the rule is about
##   {added}                        in messages: points this rule added so far
##   {<variable>}                   any rule variable, also "kick.Red bumper"

const FONT: Font = preload("res://app/intro/VT323-Regular.ttf")
const GAME := ["score", "balls", "multiplier"]
## Known only while a rule runs.
const FROM_RULE := ["part", "timer", "added"]
const TIME := "time."

static var _pattern := RegEx.create_from_string("\\{([^{}]+)\\}")


## The names in braces.
static func names(text: String) -> Array:
	return _pattern.search_all(text).map(func(m): return m.get_string(1))


## Fills in what only the running rule knows. The rest stays, so a message on the
## screen keeps counting.
static func from_rule(text: String, context: Dictionary) -> String:
	for key in FROM_RULE:
		text = text.replace("{%s}" % key, String(context.get(key, "")))
	return text


static func fill(text: String, sim: PinballSim) -> String:
	for name in names(text):
		text = text.replace("{%s}" % name, _written(value(name, sim)))
	return text


static func value(name: String, sim: PinballSim) -> float:
	match name:
		"score": return sim.score
		"balls": return sim.balls_left
		"multiplier": return sim.multiplier
	if name.begins_with(TIME):
		return ceilf(sim.timers().get(name.trim_prefix(TIME), 0.0))
	return float(sim.interpreter.variables.get(name, 0.0))


## True if the text has values and all of them are 0.
static func is_all_zero(text: String, sim: PinballSim) -> bool:
	var used := names(text)
	return not used.is_empty() and used.all(func(n): return is_zero_approx(value(n, sim)))


## What the editor shows, where no game runs.
static func sample(text: String) -> String:
	return _pattern.sub(text, "99", true)


static func size(text: String, font_size: int) -> Vector2:
	return Vector2(FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x, font_size * 0.7)


static func _written(number: float) -> String:
	var rounded := snappedf(number, 0.1)
	if is_equal_approx(rounded, roundf(rounded)):
		return ("-" if rounded < 0.0 else "") + PinballView.commas(absi(roundi(rounded)))
	return "%.1f" % rounded
