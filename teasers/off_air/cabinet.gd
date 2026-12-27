extends Control
## Standalone presentation for an ordinary Arcade package. The editor uses
## exactly the same ShooterRuntime, campaign, controls, art and rule program.
const GAME = "res://teasers/off_air/off-air.gwgame"
const COVER = preload("res://teasers/off_air/marquee.png")
const FACE = preload("res://app/intro/VT323-Regular.ttf")
const INK = Color("090a1c")
const IVORY = Color("fff3d3")
const CORAL = Color("ff4962")
const CYAN = Color("58fce9")
const HAZE = Color("a99ec7")
const ZONES = ["NEON ROW", "BREAKER QUAY", "VOICE VAULTS", "THE UNDERLINE", "THE HEATWORKS", "THE SPIRE"]
const SOUND_FILE = "user://off-air.cfg"
var runtime: ShooterRuntime
var page := "load"
var best := 0
var result := {}
var prefs := ConfigFile.new()
var ready_at := 0
var view := TextureRect.new()
var hint := ""
var seen_ending := ""
var elapsed := 0.
var qa := false
var display_stage := 0
var originals := 0
var muted := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	qa = OS.get_cmdline_user_args().has("qa")
	if not qa:
		prefs.load(SOUND_FILE)
	best = int(prefs.get_value("game","best",0))
	muted = bool(prefs.get_value("game","mute",false))
	AudioServer.set_bus_mute(0,muted)
	view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	view.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.visible = false
	add_child(view)
	resized.connect(_fit)
	_fit()
	await get_tree().process_frame
	await get_tree().process_frame
	var errors := PackedStringArray()
	var doc := GamePackage.read_file(GAME,errors)
	if errors.is_empty():
		var prepared := ArcadeFormat.prepare(doc)
		errors = prepared.errors
		doc = prepared.document
	if errors.is_empty():
		runtime = ShooterRuntime.new()
		add_child(runtime)
		runtime.assets = doc.assets
		runtime.game_event.connect(_event)
		runtime.finished.connect(_over)
		runtime.lifecycle_changed.connect(_change)
		errors = runtime.load_game(doc.definition,GameSession.new(doc.manifest.game_id,false))
	if not errors.is_empty():
		page = "error"
		hint = errors[0]
		printerr(errors)
		return
	view.texture = runtime.get_screen_texture()
	runtime.pointer_provider = ArcadeControls.pointer_on.bind(view)
	page = "title"
	print("OFF AIR ready / ",runtime.definition.levels.size()," levels / ",runtime.music._streams.size()," music cues")

func _event(e: GameEvent) -> void:
	if e.type == &"level_start":
		display_stage = GameLevels.index_of(runtime.definition,runtime.level_id)
	if e.type == &"story" and e.data.story in ["saved","quiet"]:
		seen_ending = e.data.story

func _world() -> int:
	return GameLevels.page_of(runtime.definition,display_stage)

func _fit() -> void:
	var scale_by := minf(size.x/320., size.y/240.)
	if scale_by >= 2.0 and floorf(scale_by)/scale_by > 0.9:
		scale_by = floorf(scale_by)
	view.size = (Vector2(320,240)*scale_by).floor()
	view.position = ((size-view.size)*0.5).floor()
	queue_redraw()

func _change(_from:int,to:int) -> void:
	if to == GameLifecycle.State.PAUSED:
		page = "paused"
		view.visible = false
	if to == GameLifecycle.State.RUNNING:
		page = "game"
		view.visible = true

func begin() -> void:
	seen_ending = ""
	originals = 0
	display_stage = 0
	if not runtime.lifecycle.is_in(GameLifecycle.State.READY):
		runtime.restart()
	runtime.start()

func _over(stats: Dictionary) -> void:
	result = stats
	best = maxi(best,int(stats.score))
	_save()
	ready_at = Time.get_ticks_msec()+1200
	view.visible = false
	page = "results"

func _save() -> void:
	prefs.set_value("game","best",best)
	prefs.set_value("game","mute",muted)
	if not qa:
		prefs.save(SOUND_FILE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and runtime and page == "game" and not qa:
		runtime.pause()

func _input(e: InputEvent) -> void:
	if not e.is_pressed() or e.is_echo():
		return
	if e is InputEventKey and e.keycode==KEY_M:
		muted = not muted
		AudioServer.set_bus_mute(0,muted)
		_save()
		return
	if e is InputEventKey and e.keycode==KEY_F11:
		get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		return
	var go:bool = e.is_action_pressed("arcade_fire") or e.is_action_pressed("ui_accept") or (e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT) or (e is InputEventJoypadButton and e.button_index==JOY_BUTTON_START)
	if page=="game" and e.is_action_pressed("arcade_pause"):
		runtime.pause()
	elif page=="paused" and (go or e.is_action_pressed("arcade_pause")):
		runtime.resume()
	elif page=="title" and go:
		begin()
	elif page=="results" and go and Time.get_ticks_msec()>=ready_at:
		begin()
	else:
		return
	get_viewport().set_input_as_handled()

func _process(dt:float) -> void:
	elapsed += dt
	if runtime and runtime.sim and runtime.sim.interpreter:
		originals = int(runtime.sim.interpreter.variables.get("originals",0))
	queue_redraw()

func _text(s:String,at:Vector2,pt:int,c:Color,width:float) -> void:
	draw_string(FACE,at.floor(),s,HORIZONTAL_ALIGNMENT_CENTER,width,pt,c)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO,size),INK)
	if page=="game":
		_rails()
		return
	var sc := minf(size.x/480.0,size.y/270.0)
	var pos := ((size-Vector2(480,270)*sc)*0.5).floor()
	draw_set_transform(pos,0,Vector2.ONE*sc)
	draw_texture(COVER,Vector2.ZERO)
	draw_set_transform(Vector2.ZERO)
	if page=="load" or page=="title":
		var notice := "TUNING IN..." if page=="load" else "PRESS START  /  SPACE"
		_text(notice,pos+Vector2(19,237)*sc,roundi(23*sc),CYAN.lerp(IVORY,(sin(elapsed*3)+1.)*.4),245*sc)
		_text("BEST %07d    M  SOUND %s" % [best,"OFF" if muted else "ON"],pos+Vector2(19,253)*sc,roundi(12*sc),HAZE,245*sc)
		return
	draw_rect(Rect2(pos,Vector2(480,270)*sc),Color("090a1cf2"))
	var rows := []
	if page=="paused":
		rows=["PAUSED", "WORLD %d    /    %s" % [_world()+1,ZONES[_world()]],"Arrows / WASD    Move and grab", "J    Hit      K    Jump      L    Spin", "Grab, then direction + hit to throw", "I    Bag      M    Audio      F11    Fullscreen", "P OR SPACE TO RESUME"]
	elif page=="results":
		rows=["BACK ON AIR" if result.outcome=="win" else "SIGNAL LOST", "SCORE %07d    BEST %07d" % [result.score,best], "ORIGINALS %d / 4    -    STAGE %s" % [originals,result.get("level","")], "MEGACITY THEME   /   DANVIBES", "TRACKER ARRANGEMENT   /   CLAUDE", "GAMECRAFTERS  /  ARCADE", "SPACE TO PLAY AGAIN"]
	else:
		rows=["COULD NOT TUNE IN",hint]
	for i in rows.size():
		var y:float = [57,88,121,142,163,184,232][i]
		var col:Color = [CORAL,CYAN,IVORY,IVORY,IVORY,HAZE,CYAN][i]
		_text(rows[i],pos+Vector2(0,y*sc),roundi((42 if i==0 else 21 if i==6 else 16)*sc),col,480*sc)

func _rails() -> void:
	var width := view.position.x
	if width<92:
		return
	var unit := minf(width/150.0,size.y/600.0)
	var left := ["OFF AIR","WORLD %d" % (_world()+1),ZONES[_world()],"STAGE "+GameLevels.number(runtime.definition,display_stage),"ORIGINALS","%d / 4" % originals,"BEST","%07d"%best]
	var right := ["FM 89.1","MOVE","WASD / D-PAD","J   HIT","K   JUMP","L   SPIN","I   BAG","P   PAUSE"]
	for side in 2:
		var x := 0.0 if side==0 else size.x-width
		var vals := left if side==0 else right
		var edge := width-2 if side==0 else x
		draw_rect(Rect2(edge,0,2,size.y),Color("391e40"))
		for i in 8:
			var ypos:float = size.y*.5+[-205,-124,-92,-60,18,53,135,170][i]*unit
			var color := CORAL if i==0 else CYAN if (i in [1,4,6] and not side) or (i==1 and side) else IVORY
			_text(vals[i],Vector2(x,ypos),roundi((31 if i==0 else 20)*unit),color,width)
		for j in 17:
			var h := (1+absf(sin(elapsed*3+j*.9))*7)*unit
			draw_rect(Rect2(x+width/2+(j-8)*5*unit,size.y*.5+210*unit-h,2*unit,h*2),HAZE if muted else CYAN)
