extends CharacterBody3D
## Spielfigur: EthrA-Zwerg aus Koerperteilen (ethra_zwerg.gd) mit Moria-Kriegshammer, Kamera hinter dem Ruecken.
## Steuerung: WASD laufen, Shift rennen, Strg Ausweichrolle, Leertaste springen,
## R Hammer ziehen/wegstecken, linke Maustaste Schlag (Kombo aus 4 Schlaegen), rechte Maustaste schwerer Schlag,
## Maus dreht die Kamera (auch waehrend der Schlaege, der Zwerg dreht nicht mit), Mausrad zoomt,
## Esc gibt die Maus frei, Klick faengt sie wieder ein.
## (Alte Version mit dem Pixel-Bild-Zwerg: player_vor_ethra_zwerg.txt)

@export var speed := 2.2             # Gehen (Schritte passen sich dem Tempo an)
@export var sprint_speed := 4.2      # Rennen
@export var accel := 20.0            # wie schnell er losläuft
@export var decel := 28.0            # wie schnell er abbremst
@export var jump_velocity := 5.0
@export var gravity := 20.0
@export var mouse_sensitivity := 0.003
@export var camera_distance := 3.0
@export var camera_height := 1.05
@export var camera_fov := 60.0
@export var zoom_min := 1.6           # Mausrad: naeher ran
@export var zoom_max := 7.0           # Mausrad: weiter weg (Ueberblick im Kampf)
@export var helm := true             # Helm aufsetzen
@export var schulter_ruestung := true   # eckige Schulterplatten (aus = runde Stoff-Schultern)

const ZW_TURN := 14.0          # wie schnell sich der Zwerg in Laufrichtung dreht
const ATK_SLOW := 0.9          # waehrend eines Schlags kaum laufen

# --- Ausweichrolle ---
const ROLL_TIME := 0.5         # Dauer in Sekunden
const ROLL_SPEED := 6.0        # Tempo waehrend der Rolle
const ROLL_COOLDOWN := 0.3     # Pause nach der Rolle

var _yaw := 0.0
var _pitch := -0.18
var _pivot: Node3D
var _cam: Camera3D
var _arm: SpringArm3D
var _fig: Node3D               # der EthrA-Zwerg
var _shadow: MeshInstance3D
var _facing := 0.0             # Blickrichtung des Zwergs
var _moving := false
var _sprinting := false
var _roll_t := 0.0             # Restzeit der Rolle
var _roll_cd := 0.0
var _roll_dir := Vector3.FORWARD
var _roll_req := false


func _ready() -> void:
	# Fluessiger: Physik so oft rechnen wie der Bildschirm Bilder zeigt (mind. 60)
	var hz := DisplayServer.screen_get_refresh_rate()
	if hz > 60.0:
		Engine.physics_ticks_per_second = int(roundf(minf(hz, 240.0)))

	# Kollision (Zwerg: klein und breit)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.4
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 0.7
	add_child(col)

	# Kamera-Aufhaengung
	_pivot = Node3D.new()
	_pivot.position.y = camera_height
	add_child(_pivot)

	var arm := SpringArm3D.new()
	arm.spring_length = camera_distance
	arm.margin = 0.2
	arm.add_excluded_object(get_rid())
	_pivot.add_child(arm)
	_arm = arm

	_cam = Camera3D.new()
	_cam.current = true
	_cam.fov = camera_fov
	arm.add_child(_cam)

	# Figur aus Koerperteilen
	_fig = Node3D.new()
	_fig.set_script(load("res://ethra_zwerg.gd"))
	add_child(_fig)
	_fig.camera = _cam
	_fig.show_helmet = helm
	_fig.show_pauldrons = schulter_ruestung

	_make_shadow()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_apply_look()


func _make_shadow() -> void:
	# Schatten: flacher Pixel-Fleck unter den Fuessen
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sm.albedo_texture = _shadow_tex()
	sm.render_priority = -1
	var sq := PlaneMesh.new()
	sq.size = Vector2(0.95, 0.7)
	_shadow = MeshInstance3D.new()
	_shadow.mesh = sq
	_shadow.material_override = sm
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.position = Vector3(0.0, 0.02, 0.0)
	add_child(_shadow)


func _shadow_tex() -> Texture2D:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	for y in 16:
		for x in 16:
			var r := Vector2((x + 0.5 - 8.0) / 8.0, (y + 0.5 - 8.0) / 8.0).length()
			var a := 0.0
			if r < 0.55:
				a = 0.75
			elif r < 0.8:
				a = 0.55
			elif r < 1.0:
				a = 0.3
			img.set_pixel(x, y, Color(0.02, 0.02, 0.05, a))
	return ImageTexture.create_from_image(img)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch = clamp(_pitch - event.relative.y * mouse_sensitivity, -1.35, 0.6)
		_apply_look()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_CTRL:
			_roll_req = true
		elif event.keycode == KEY_R:
			_fig.toggle_draw()                       # Hammer ziehen bzw. wegstecken
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			# Mausrad: Kamera naeher / weiter weg
			var z := -0.35 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.35
			_arm.spring_length = clampf(_arm.spring_length + z, zoom_min, zoom_max)
		elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # erster Klick faengt nur die Maus ein
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_attack("hit")
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_attack("heavy")


func _attack(kind: String) -> void:
	if _roll_t > 0.0:
		return
	# Schlag geht dorthin, wohin er schaut; haelt man WASD, dreht er sich zuerst in diese Richtung
	var dir := _input_dir()
	if dir.length() > 0.0 and not _fig.is_attacking():
		_facing = atan2(dir.x, dir.z)
	_fig.request_attack(kind)


func _input_dir() -> Vector3:
	var input := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		input.y += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		input.x += 1.0
	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _yaw)
	return dir.normalized() if dir.length() > 0.0 else Vector3.ZERO


func _apply_look() -> void:
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)


func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W):
		input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_S):
		input.y += 1.0
	if Input.is_physical_key_pressed(KEY_A):
		input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_D):
		input.x += 1.0

	var dir := Vector3(input.x, 0.0, input.y).rotated(Vector3.UP, _yaw)
	if dir.length() > 0.0:
		dir = dir.normalized()

	_sprinting = Input.is_physical_key_pressed(KEY_SHIFT)
	var s := sprint_speed if _sprinting else speed
	var attacking: bool = _fig.is_attacking()
	s *= 1.0 - ATK_SLOW * float(_fig.atk_w)

	# weich anfahren und abbremsen statt sofort volle Geschwindigkeit
	var hv := Vector2(velocity.x, velocity.z)
	var tv := Vector2(dir.x, dir.z) * s
	hv = hv.move_toward(tv, (accel if tv.length() > 0.0 else decel) * delta)

	# Ausweichrolle (Strg): in Laufrichtung, im Stand nach vorne
	_roll_cd = maxf(_roll_cd - delta, 0.0)
	if _roll_req and _roll_t <= 0.0 and _roll_cd <= 0.0 and is_on_floor() and not attacking:
		_roll_dir = dir if dir.length() > 0.0 else Vector3(sin(_facing), 0.0, cos(_facing))
		_facing = atan2(_roll_dir.x, _roll_dir.z)
		_roll_t = ROLL_TIME
	_roll_req = false
	if _roll_t > 0.0:
		_roll_t -= delta
		hv = Vector2(_roll_dir.x, _roll_dir.z) * ROLL_SPEED
		if _roll_t <= 0.0:
			_roll_cd = ROLL_COOLDOWN
			hv = hv.normalized() * minf(hv.length(), s)

	velocity.x = hv.x
	velocity.z = hv.y

	if not is_on_floor():
		velocity.y -= gravity * delta
	elif _roll_t <= 0.0 and not attacking and Input.is_physical_key_pressed(KEY_SPACE):
		velocity.y = jump_velocity

	move_and_slide()

	# Zwerg dreht sich weich in Laufrichtung. Beim Schlagen dreht die Kamera ihn NICHT mit (Kamera frei),
	# mit WASD kann man ihn waehrend der Schlaege langsam in eine Richtung lenken.
	var hs := Vector2(velocity.x, velocity.z).length()
	_moving = hs > 0.4
	if dir.length() > 0.0 and _roll_t <= 0.0:
		var turn := ZW_TURN * (0.35 if attacking else 1.0)
		_facing = lerp_angle(_facing, atan2(dir.x, dir.z), clampf(turn * delta, 0.0, 1.0))


func _process(delta: float) -> void:
	if _fig == null:
		return
	var hs := Vector2(velocity.x, velocity.z).length()
	_fig.facing = _facing
	_fig.ground_speed = hs if is_on_floor() else 0.0
	if _moving and _roll_t <= 0.0:
		_fig.move_mode = "run" if (_sprinting and hs > speed + 0.4) else "walk"
	else:
		_fig.move_mode = "idle"
	_fig.roll = clampf(1.0 - _roll_t / ROLL_TIME, 0.0, 1.0) if _roll_t > 0.0 else 0.0
	_fig.show_helmet = helm
	_fig.show_pauldrons = schulter_ruestung
	_fig.update_figure(minf(delta, 0.05))
	# Schatten wird beim Laufen etwas kleiner/groesser
	var k := 1.0 - 0.08 * float(_fig.P["v"]) * absf(sin(float(_fig.phase) * 2.0))
	_shadow.scale = Vector3(k, 1.0, k)
