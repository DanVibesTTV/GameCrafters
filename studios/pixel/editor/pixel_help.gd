class_name PixelHelp
extends HelpWindow
## Help for PixelStudio: mostly which way a sprite has to face in each kind of
## game, because the drawing itself does not tell.


func _init() -> void:
	super("PixelStudio help")
	if Edition.pinball:
		_add_pinball_topics()
	else:
		_add_arcade_topics()
	add_topic("Reference image", [
		"\"Reference image…\" on the left loads a PNG or JPEG from your computer, for example a photo or a sketch, so you can trace it%s. It is only for you: it is never part of the sprite or the game, and it is gone when you close the editor." % ("" if Edition.pinball else ". That helps most with buildings and stages"),
		table([
			["Adjust", "The image is on top. Drag it to move it, and drag its corners or edges to scale it. Arrow keys move it by one pixel."],
			["Draw", "The image is locked behind your pixels. Picking a tool switches to this as well."],
			["Opacity", "how strongly the image shows"],
			["Keep proportions", "Turn it off to stretch the image."],
			["Stay in front", "keeps the image over your pixels while you draw"],
			["Fit image", "puts the whole image back into the canvas"],
			["Close", "takes the image away. Your drawing stays."],
		]),
		"The color picker also takes colors from the image. The image stays in place when you go to another frame%s, so you can trace a whole animation over it." % ("" if Edition.pinball else ", frame type or layer"),
	])
	add_topic("Frames and keys", [
		"Up to %d frames make a small animation%s. \"Frames per second\" sets how fast %s. \"Show previous frame\" shows the frame before faintly, which helps to keep movements small." % ([SpriteFormat.MAX_FRAMES]
			+ (["", "it plays"] if Edition.pinball else [", and every frame type has its own", "all of them play"])),
		table([
			["Left click", "use the tool"],
			["Right click", "erase"],
			["Mouse wheel, + and -", "zoom"],
			["Middle button, or Space and drag", "move the picture"],
			["0", "show the whole picture"],
			["B, E, R, G, I", "pencil, eraser, box, fill, color picker"],
			["Ctrl+Z, Ctrl+Y, Ctrl+S", "undo, redo, save"],
		]),
		"After you save a sprite again, games you have open in the %s editor pick up the new version." % Edition.builder(),
	])


func _add_pinball_topics() -> void:
	add_topic("Sprites on a table", [
		"Save your sprite, go to Pinball and select a part. Pick the sprite there under \"Look\". These parts can wear one: bumpers, targets, rollovers, holes, posts and lights. The part \"Picture\" is only the sprite, painted on the table.",
		"The sprite sits in the middle of its part and shows at the size you draw it. What the ball hits stays the part's own: change that with \"Size\" or \"Length\".",
		table([
			["Bumpers", "about 34 x 34 for the normal size"],
			["Lights, rollovers", "about 14 x 14"],
			["Pictures", "up to 64 x 64. Put several side by side for a bigger one."],
		]),
		"Lights, targets and rollovers can have three images: one for off, one for lit and one for blinking. Without the others, the first one gets brighter when it is lit.",
		"\"Image turned\" turns a sprite to any angle on the table, so you only draw it once.",
		"\"Open…\" also lists the pre-made sprites of the table Midnight Circuit. They open as copies, so repaint them as you like.",
	])


func _add_arcade_topics() -> void:
	add_topic("Which way to draw", [
		"Games show your sprite the way you drew it. So draw it facing the way it should fly:",
		FacingGuide.new(),
		"In Wave Survival, \"Turns\" is a checkbox under My sprites in the Arcade editor. With it on, the game turns the sprite in eight directions for you, and it has to face up. With it off, the sprite always looks as you drew it, so a round enemy can face any way.",
		"In a Beat 'em up, draw everyone facing right, the player and the enemies. The game mirrors them when they walk to the left.",
		"Blocks and background tiles are never turned.",
	])
	add_topic("Fighters", [
		"For a Beat 'em up, press New and pick a fighter, or set \"Frame types for\" to Fighter. \"Fighter with every frame type drawn\" is the quickest start: repaint it and keep what you like.",
		"Every frame type but Idle is optional. If one is missing, the game takes the next best, or leans the idle picture.",
		table(SpriteFormat.STATES_OF[SpriteFormat.FIGHTER].map(func(s): return [SpriteFormat.STATES[s], PixelEditor.STATE_TIPS[s]])),
		"Keep the feet at the same height on the canvas in every frame. The game puts the lower edge of the Idle picture on the floor.",
	])
	add_topic("Stages", [
		"A stage is the look of a segment in a Beat 'em up. Press New and start from a built-in look or an empty stage. Save it, then pick it in the Arcade editor under Stage, as the look of a segment.",
		"It has up to four layers, from back to front:",
		table(SpriteFormat.STAGE_LAYERS.map(func(s): return [SpriteFormat.STATES.get(s, "Street"), PixelEditor.STAGE_TIPS[s]])),
		"The picture repeats sideways for as long as the segment is. \"Repeat sideways\" shows how its right edge meets its left edge, and you can draw across them.",
		"The background passes slowly and the foreground fast, which makes the street look deep. When the player comes into a segment, all layers begin at their left edge, as you drew them.",
		"Signs, doors, lamps and other single things are easier as small sprites. In the Arcade editor, add them under My sprites as a Decoration and place them on the stage, as often as you like. That also hides that the wall repeats.",
		"Paint big areas with Box, Fill and a wide brush, then zoom in for the details.",
	])
	add_topic("Frame types", [
		"Frame types are optional pictures for moving. These are the ones for ships and enemies that fly; fighters have a page of their own. Games show them by themselves, and use Idle for every type you leave out. A new one starts as a copy of what you see, so you only draw what changes.",
		table([
			["Idle", "standing still, and whenever a type is missing"],
			["Forward, Back", "moving the way it faces, or away from it"],
			["Left, Right", "moving sideways, for example a ship that leans over"],
			["Turning", "turning on the spot, in Wave Survival"],
		]),
		"[b]Where that is on the screen[/b]",
		table([
			["Ship, scrolling up", "Forward is up, Left is left, Right is right"],
			["Enemy, scrolling up", "Forward is down, Left is left, Right is right"],
			["Ship, side-scroller", "Forward is right, Left is up, Right is down"],
			["Enemy, side-scroller", "Forward is left, Left is up, Right is down"],
			["Wave Survival", "With \"Turns\": seen from where it faces, and everything is drawn facing up.\nWithout: Forward is up, Left is left, Right is right"],
		]),
		"Keep the sprite at the same place on the canvas in every frame type, so it does not jump. \"Flip\" mirrors one, for example to make Right from a copy of Left.",
	])
	add_topic("Sizes", [
		table([
			["Fighters", "about 24 x 44, on a canvas of 48 or 64"],
			["Ships, enemies", "16 to 32 pixels look good. They show at the size you draw them. Empty space around the drawing does not count."],
			["Bosses", "48 to 64 pixels"],
			["Stages", "240 high and 80 to 320 wide. One screen is 320 x 240."],
			["Blocks", "16 x 16. Other sizes are squeezed or stretched to fit."],
			["Background tiles", "Any size. The tile repeats in all directions, so its left edge should match its right edge, and its top its bottom."],
		]),
		"An enemy's hit size comes from its drawing, and you can change it in the Arcade editor. Your ship always keeps its small hit area, however big you draw it.",
	])
