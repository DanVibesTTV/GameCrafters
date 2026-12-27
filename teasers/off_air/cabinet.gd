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
var board: OffAirBoard
## The code of the level being played, and the furthest one, which "Continue" takes.
var code := ""
var saved := ""
## The menu on the title and after a game: ids, and the one that is picked.
var menu := []
var picked := 0
## Where the menu and the code screen can be clicked: [Rect2, what it does].
var spots := []
## The code screen: the characters, the one being changed, and what went wrong.
var typed := ""
var slot := 0
var refused := ""
var stick := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	qa = OS.get_cmdline_user_args().has("qa")
	if not qa:
		prefs.load(SOUND_FILE)
	best = int(prefs.get_value("game","best",0))
	saved = str(prefs.get_value("game","code",""))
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
		board = OffAirBoard.new(doc.assets.sprites)
		runtime.level_opening.connect(_opening)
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
	_title()
	print("OFF AIR ready / ",runtime.definition.levels.size()," levels / ",runtime.music._streams.size()," music cues")

## Every level gets its code on the wall, before its art is loaded.
func _opening(id: String, carried: Dictionary) -> void:
	code = OffAirCode.encode(id,carried)
	board.write(runtime.assets.sprites,code)
	if id != "oa0" or not carried.is_empty():
		saved = code
		_save()

func _title() -> void:
	page = "title"
	_make_menu()

func _make_menu() -> void:
	menu = ["new","code"]
	if not OffAirCode.decode(saved).is_empty():
		menu.push_front("continue")
	picked = 0

func _menu_text(id: String) -> String:
	if id=="continue":
		return "CONTINUE  "+GameLevels.number(runtime.definition,GameLevels.index_of(runtime.definition,OffAirCode.decode(saved).level))
	return "NEW GAME" if id=="new" else "ENTER LEVEL CODE"

func _choose(id: String) -> void:
	if id=="new":
		begin()
	elif id=="continue":
		begin(OffAirCode.decode(saved))
	else:
		page = "code"
		typed = saved if OffAirCode.decode(saved).size()>0 else OffAirCode.LETTERS[0].repeat(OffAirCode.LENGTH)
		slot = 0
		refused = ""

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

## [param from]: what a level code stands for, or {} for a new game.
func begin(from := {}) -> void:
	seen_ending = ""
	originals = 0
	display_stage = GameLevels.index_of(runtime.definition,from.get("level","oa0"))
	runtime.start_with = from
	runtime.restart()
	runtime.start()

func _over(stats: Dictionary) -> void:
	result = stats
	best = maxi(best,int(stats.score))
	if stats.outcome=="win":
		saved = ""
	_save()
	_make_menu()
	ready_at = Time.get_ticks_msec()+1200
	view.visible = false
	page = "results"

func _save() -> void:
	prefs.set_value("game","best",best)
	prefs.set_value("game","mute",muted)
	prefs.set_value("game","code",saved)
	if not qa:
		prefs.save(SOUND_FILE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and runtime and page == "game" and not qa:
		runtime.pause()

func _input(e: InputEvent) -> void:
	if e is InputEventJoypadMotion and absf(e.axis_value)<0.3:
		stick = false
	if not e.is_pressed() or (e.is_echo() and page!="code"):
		return
	if page=="code":
		_code_input(e)
		get_viewport().set_input_as_handled()
		return
	if e is InputEventKey and e.keycode==KEY_M:
		muted = not muted
		AudioServer.set_bus_mute(0,muted)
		_save()
		return
	if e is InputEventKey and e.keycode==KEY_F11:
		get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		return
	var click: bool = e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT
	var go:bool = e.is_action_pressed("arcade_fire") or e.is_action_pressed("ui_accept") or click or (e is InputEventJoypadButton and e.button_index==JOY_BUTTON_START)
	if page=="game" and e.is_action_pressed("arcade_pause"):
		runtime.pause()
	elif page=="paused" and (go or e.is_action_pressed("arcade_pause")):
		runtime.resume()
	elif page=="title" or (page=="results" and Time.get_ticks_msec()>=ready_at):
		var step := _direction(e)
		if step.y:
			picked = posmod(picked+step.y,menu.size())
		elif click:
			for s in spots:
				if s[0].has_point(e.position):
					_choose(s[1])
					break
		elif go:
			_choose(menu[picked])
		else:
			return
	else:
		return
	get_viewport().set_input_as_handled()

## The direction of a key, the d-pad or the stick, or ZERO. The stick counts once until it is let go.
func _direction(e: InputEvent) -> Vector2i:
	if e is InputEventJoypadMotion:
		if stick or absf(e.axis_value)<0.6 or not e.axis in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
			return Vector2i.ZERO
		stick = true
		return Vector2i(int(signf(e.axis_value)),0) if e.axis==JOY_AXIS_LEFT_X else Vector2i(0,int(signf(e.axis_value)))
	var ways := {KEY_LEFT:Vector2i.LEFT,KEY_RIGHT:Vector2i.RIGHT,KEY_UP:Vector2i.UP,KEY_DOWN:Vector2i.DOWN}
	if page!="code":
		ways.merge({KEY_W:Vector2i.UP,KEY_S:Vector2i.DOWN})
	if e is InputEventKey:
		return ways.get(e.keycode,Vector2i.ZERO)
	if e is InputEventJoypadButton:
		return {JOY_BUTTON_DPAD_LEFT:Vector2i.LEFT,JOY_BUTTON_DPAD_RIGHT:Vector2i.RIGHT,JOY_BUTTON_DPAD_UP:Vector2i.UP,JOY_BUTTON_DPAD_DOWN:Vector2i.DOWN}.get(e.button_index,Vector2i.ZERO)
	return Vector2i.ZERO

func _code_input(e: InputEvent) -> void:
	var step := _direction(e)
	if step.x:
		slot = clampi(slot+step.x,0,OffAirCode.LENGTH-1)
	elif step.y:
		_turn(slot,-step.y)
	elif e is InputEventKey:
		if e.keycode==KEY_ESCAPE:
			_leave_code()
		elif e.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_SPACE]:
			if not e.is_echo():
				_try_code()
		elif e.keycode==KEY_BACKSPACE:
			slot = maxi(slot-1,0)
		elif e.unicode>0 and OffAirCode.LETTERS.contains(char(e.unicode).to_upper()):
			typed[slot] = char(e.unicode).to_upper()
			slot = mini(slot+1,OffAirCode.LENGTH-1)
			refused = ""
	elif e is InputEventJoypadButton:
		if e.button_index in [JOY_BUTTON_A,JOY_BUTTON_START]:
			_try_code()
		elif e.button_index==JOY_BUTTON_B:
			_leave_code()
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT:
		for s in spots:
			if s[0].has_point(e.position):
				s[1].call()
				return

func _turn(at: int, by: int) -> void:
	slot = at
	typed[at] = OffAirCode.LETTERS[posmod(OffAirCode.LETTERS.find(typed[at])+by,OffAirCode.LETTERS.length())]
	refused = ""

func _try_code() -> void:
	var from := OffAirCode.decode(typed)
	if from.is_empty():
		refused = "NO SIGNAL ON THIS CODE"
	else:
		begin(from)

func _leave_code() -> void:
	_title()

func _process(dt:float) -> void:
	elapsed += dt
	if runtime and runtime.sim and runtime.sim.interpreter:
		originals = int(runtime.sim.interpreter.variables.get("originals",0))
	queue_redraw()

func _text(s:String,at:Vector2,pt:int,c:Color,width:float) -> void:
	draw_string(FACE,at.floor(),s,HORIZONTAL_ALIGNMENT_CENTER,width,pt,c)

## The menu, a row for each choice, with the middle of the first one at [param at].
func _draw_menu(at: Vector2,row: float,pt: int,width: float) -> void:
	spots.clear()
	for i in menu.size():
		var y := at.y+i*row
		var on := i==picked
		_text(("> %s <" if on else "%s") % _menu_text(menu[i]),Vector2(at.x,y),pt,CYAN.lerp(IVORY,(sin(elapsed*3)+1.)*.4) if on else HAZE,width)
		spots.append([Rect2(at.x,y-row*.75,width,row),menu[i]])

func _draw_code(pos: Vector2,sc: float) -> void:
	spots.clear()
	_text("LEVEL CODE",pos+Vector2(0,48)*sc,roundi(36*sc),CORAL,480*sc)
	_text("It hangs on a wall where every level starts",pos+Vector2(0,72)*sc,roundi(16*sc),IVORY,480*sc)
	for i in OffAirCode.LENGTH:
		var x := 105.0+i*46+(10 if i>2 else -10)
		var box := Rect2(pos+Vector2(x,108)*sc,Vector2(40,50)*sc)
		draw_rect(box,Color("1a2c4c") if i==slot else Color("14142f"))
		draw_rect(box,CYAN if i==slot else HAZE,false,maxf(1.0,sc))
		_text(typed[i],pos+Vector2(x,149)*sc,roundi(48*sc),IVORY if i==slot else CYAN,40*sc)
		for up in [true,false]:
			var mid := pos+Vector2(x+20,97 if up else 169)*sc
			var d := (-5.0 if up else 5.0)*sc
			draw_colored_polygon(PackedVector2Array([mid+Vector2(-7*sc,-d*.5),mid+Vector2(7*sc,-d*.5),mid+Vector2(0,d)]),CYAN if i==slot else HAZE)
			spots.append([Rect2(mid-Vector2(20,11)*sc,Vector2(40,22)*sc),_turn.bind(i,1 if up else -1)])
		spots.append([box,func(): slot = i])
	_text(refused if refused else "Type it, or use the arrows",pos+Vector2(0,200)*sc,roundi(16*sc),CORAL if refused else HAZE,480*sc)
	for b in [["START  /  ENTER",250.0,CYAN,_try_code],["BACK  /  ESC",90.0,HAZE,_leave_code]]:
		_text(b[0],pos+Vector2(b[1],234)*sc,roundi(21*sc),b[2],140*sc)
		spots.append([Rect2(pos+Vector2(b[1],214)*sc,Vector2(140,30)*sc),b[3]])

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
		if page=="load":
			_text("TUNING IN...",pos+Vector2(19,240)*sc,roundi(23*sc),CYAN,245*sc)
			return
		_draw_menu(pos+Vector2(19,(226 if menu.size()==3 else 231))*sc,12*sc,roundi(16*sc),245*sc)
		_text("BEST %07d    M  SOUND %s" % [best,"OFF" if muted else "ON"],pos+Vector2(19,259)*sc,roundi(10*sc),HAZE,245*sc)
		return
	draw_rect(Rect2(pos,Vector2(480,270)*sc),Color("090a1cf2"))
	if page=="code":
		_draw_code(pos,sc)
		return
	var rows := []
	if page=="paused":
		rows=["PAUSED", "WORLD %d    /    %s" % [_world()+1,ZONES[_world()]],"Arrows / WASD    Move and grab", "J    Hit      K    Jump      L    Spin", "Grab, then direction + hit to throw", "I    Bag      M    Audio      F11    Fullscreen      CODE  %s %s" % [code.left(3),code.right(3)], "P OR SPACE TO RESUME"]
	elif page=="results":
		rows=["BACK ON AIR" if result.outcome=="win" else "SIGNAL LOST", "SCORE %07d    BEST %07d" % [result.score,best], "ORIGINALS %d / 4    -    STAGE %s" % [originals,result.get("level","")], "MEGACITY THEME   /   DANVIBES", "TRACKER ARRANGEMENT   /   CLAUDE"]
		if result.outcome!="win":
			rows[3] = "LEVEL CODE  %s %s" % [code.left(3),code.right(3)]
			rows.pop_back()
		_draw_menu(pos+Vector2(0,196)*sc,22*sc,roundi(21*sc),480*sc)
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
