class_name FighterStates
extends RefCounted
## Which frames of an own sprite a beat 'em up shows for each pose of
## [FighterArt], and which of them at what moment.

## Pose -> the sprite states that fit, best first. A sprite without any of them
## shows its idle frames and leans instead.
const FOR_POSE := {
	"walk": ["walk"], "stand": [], "stroll": ["walk"],
	"jab": ["punch"], "hook": ["punch"], "uppercut": ["punch"], "pipe": ["punch"], "wind": ["punch"], "lunge_wind": ["punch"], "lunge": ["punch"],
	"kick": ["kick", "punch"], "knee": ["kick", "punch"], "sweep": ["kick", "punch"], "spin_kick": ["kick", "punch"],
	"spin": ["special", "kick", "punch"], "shockwave": ["special", "punch"], "slam_wind": ["special", "punch"], "slam": ["special", "punch"],
	"jump": ["jump"], "jump_kick": ["jump_kick", "kick", "jump"],
	"hold": ["hold"], "hold_knee": ["kick", "hold"],
	"toss": ["throw", "punch"], "throw_wind": ["throw", "punch"], "throw": ["throw", "punch"],
	"hurt": ["hurt"], "held": ["hurt"], "fall": ["fall"], "lie": ["fall"], "rise": ["rise"], "win": ["win"],
}
## States of an attack: the first frame winds up, the second is the hit.
const ATTACKS := ["punch", "kick", "special", "throw"]


## The state to show for a pose out of [param drawn], or "" if none fits.
static func pick(pose: String, drawn: Array) -> String:
	for state in FOR_POSE.get(pose, []):
		if state in drawn:
			return state
	return ""


## Which of [param count] frames shows when [param part] (0 to 1) of the pose is
## over; an attack hits at 0.5. -1: the frames just repeat.
static func frame_of(state: String, pose: String, count: int, part: float) -> int:
	if part < 0.0:
		return -1
	if pose == "lie":
		return count - 1
	if state == "fall":
		# The last frame is for lying on the floor.
		return mini(int(part * (count - 1)), maxi(0, count - 2))
	if state in ATTACKS:
		return 0 if part < 0.5 or count == 1 else mini(1 + int((part - 0.5) * 2.0 * (count - 1)), count - 1)
	return mini(int(part * count), count - 1)
