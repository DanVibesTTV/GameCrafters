class_name OffAirCode
extends RefCounted
## The level codes of OFF AIR: six characters that hold the level, the quests,
## the tapes and the bag. Score is not in it, and lives are full again.
##
## A code is made from what the player brings into a level, so writing down the
## one on the wall and typing it in later starts that level the same way.

## No vowels, so no code is a word, and nothing that looks like something else.
const LETTERS := "CDFGHJKMNPQRTVWXY23456789"
const LENGTH := 6
## What the code screen offers: everything, because that is what people look for.
const WHEEL := "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
## Characters no code has, read as the ones they are mistaken for.
const LOOKALIKES := {"B": "8", "S": "5", "Z": "2"}
const LEVELS := ["oa0", "oa1", "oa2", "oa3", "oa4", "oa5", "oa6", "oa7", "oa8", "oa9", "oa10", "oa11",
	"u0", "u1", "u2", "h0", "h1", "h2", "r0", "r1", "r2"]
## The way through the game without the backup routes and the rooms.
const MAIN_WAY := ["oa0", "oa2", "oa3", "oa5", "oa6", "oa8", "u0", "u1", "u2", "h0", "h1", "h2", "oa9", "oa11"]
const TAPES := ["reel0", "reel1", "reel2", "reel3"]
## How far the two quests are that the game needs, one after the other: nothing yet,
## has the key, found the thing, used it, and the same again.
enum Quest { START, SHOPKEY, FUSE, TRAIN, PASS, FUEL, LIFT }
enum Tape { NONE, BADGE, FOUND }

const _CHECKS := 229
## Neither shares a factor with 25, so every number has its own code.
const _MIX := 87654321
const _SHIFT := 31415926


## The code for [param level], entered with what [method ShooterSim.carry_over] gives.
static func encode(level: String, carried: Dictionary) -> String:
	var items: Dictionary = carried.get("items", {})
	var variables: Dictionary = carried.get("variables", {})
	var tapes := 0
	for i in TAPES.size():
		if _has(items, TAPES[i]):
			tapes |= 1 << i
	var n := LEVELS.find(level)
	for part in [[_quest(items, variables), Quest.size()], [_tape(items, variables), Tape.size()], [tapes, 16],
			[clampi(int(variables.get("originals", 0)), 0, 4), 5], [int(_has(items, "heart")), 2],
			[clampi(int(items.get("aid", 0)), 0, 4), 5], [clampi(int(items.get("amp", 0)), 0, 2), 3]]:
		n = n * part[1] + part[0]
	n = ((n * _CHECKS + _check(n)) * _MIX + _SHIFT) % _count()
	var code := ""
	for i in LENGTH:
		code += LETTERS[n % LETTERS.length()]
		n /= LETTERS.length()
	return code


## What [member ShooterRuntime.start_with] needs for a code, or {} if there is no such code.
static func decode(code: String) -> Dictionary:
	if code.length() != LENGTH:
		return {}
	var n := 0
	for i in range(LENGTH - 1, -1, -1):
		var letter := code[i].to_upper()
		var digit := LETTERS.find(LOOKALIKES.get(letter, letter))
		if digit < 0:
			return {}
		n = n * LETTERS.length() + digit
	n = posmod(n - _SHIFT, _count()) * _inverse() % _count()
	var check := n % _CHECKS
	n /= _CHECKS
	if check != _check(n):
		return {}
	var parts := []
	for size in [3, 5, 2, 5, 16, Tape.size(), Quest.size()]:
		parts.push_front(n % size)
		n /= size
	if n >= LEVELS.size():
		return {}
	return _start(LEVELS[n], parts[0], parts[1], parts[2], parts[3], parts[4], parts[5], parts[6])


static func _start(level: String, quest: int, tape: int, tapes: int, originals: int, heart: int, aid: int, amp: int) -> Dictionary:
	var items := {}
	var variables := {"originals": float(originals)}
	var unlocked := {}
	# Whom the player met (level -> placed NPC), and who got what they wanted.
	var npcs := {}
	var helped := []
	for i in TAPES.size():
		if tapes & (1 << i):
			items[TAPES[i]] = 1
	for entry in [["heart", heart], ["aid", aid], ["amp", amp], ["shopkey", int(quest == Quest.SHOPKEY)], ["fuse", int(quest == Quest.FUSE)],
			["pass", int(quest == Quest.PASS)], ["fuel", int(quest == Quest.FUEL)], ["badge", int(tape == Tape.BADGE)], ["lullaby", int(tape == Tape.FOUND)]]:
		if entry[1] > 0:
			items[entry[0]] = entry[1]
	if quest >= Quest.SHOPKEY:
		variables["under"] = 1.0
		npcs["u0"] = {"at-odile": {"met": true}}
	if quest >= Quest.FUSE:
		variables["fused"] = 1.0
		unlocked["oa0"] = ["shop"]
		npcs["r0"] = {"at-dial": {"met": true, "helped": true}}
		helped.append("dial")
	if quest >= Quest.TRAIN:
		variables["train"] = 1.0
		unlocked["u0"] = ["train-a", "train-b"]
		npcs["u0"]["at-odile"]["helped"] = true
		helped.append("odile")
	if quest >= Quest.PASS:
		variables["works"] = 1.0
		npcs["h0"] = {"at-wren": {"met": true}}
	if quest >= Quest.FUEL:
		variables["fueled"] = 1.0
		unlocked["oa3"] = ["yard"]
	if quest >= Quest.LIFT:
		unlocked["h0"] = ["lift-a", "lift-b"]
		npcs["h0"]["at-wren"]["helped"] = true
		helped.append("wren")
	if tape == Tape.FOUND:
		variables["sung"] = 1.0
		unlocked["oa6"] = ["letters"]
		unlocked["u1"] = ["up-cold"]
	return {"level": level, "carried": {"items": items, "variables": variables}, "unlocked": unlocked, "npcs": npcs, "helped": helped, "done": _done(level, quest, tape)}


## The levels the map shows as finished. Which backup routes were used is not in the code.
static func _done(level: String, quest: int, tape: int) -> Array:
	var reached := MAIN_WAY.find(level)
	if reached < 0 and level.begins_with("oa"):  # a backup route starts after the level before it
		reached = MAIN_WAY.find("oa%d" % (int(level.trim_prefix("oa")) + 1))
	for step in [[Quest.SHOPKEY, "u1"], [Quest.PASS, "h1"]]:
		if quest >= step[0]:
			reached = maxi(reached, MAIN_WAY.find(step[1]))
	var done := MAIN_WAY.slice(0, maxi(reached, 0))
	for room in [["r0", quest >= Quest.FUSE], ["r1", quest >= Quest.FUEL], ["r2", tape == Tape.FOUND]]:
		if room[1]:
			done.append(room[0])
	return done


static func _quest(items: Dictionary, variables: Dictionary) -> int:
	if variables.get("fueled", 0):
		return Quest.FUEL if _has(items, "fuel") else Quest.LIFT
	# Whoever ran past Odile or Wren has no key yet, and finds it on the way back.
	if _has(items, "pass") or variables.get("works", 0):
		return Quest.PASS
	if variables.get("fused", 0):
		return Quest.FUSE if _has(items, "fuse") else Quest.TRAIN
	return Quest.SHOPKEY if _has(items, "shopkey") or variables.get("under", 0) else Quest.START


static func _tape(items: Dictionary, variables: Dictionary) -> int:
	if variables.get("sung", 0):
		return Tape.FOUND
	return Tape.BADGE if _has(items, "badge") else Tape.NONE


static func _has(items: Dictionary, item: String) -> bool:
	return items.get(item, 0) > 0


static func _count() -> int:
	return int(pow(LETTERS.length(), LENGTH))


static func _check(n: int) -> int:
	return (n * 97 + n / _CHECKS * 31 + 57) % _CHECKS


## The number that undoes [constant _MIX].
static func _inverse() -> int:
	var a := _MIX % _count()
	var b := _count()
	var x := 1
	var y := 0
	while b != 0:
		var q := a / b
		var rest := a - q * b
		a = b
		b = rest
		rest = x - q * y
		x = y
		y = rest
	return posmod(x, _count())
