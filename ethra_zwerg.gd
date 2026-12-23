extends Node3D
## EthrA-Zwerg: jedes Koerperteil (Koerper, Kopf, Helm, Arme, Schulterplatten, Beine) und der Hammer ist eine flache
## Pixel-Karte mit 114 vorgerenderten Ansichten (16 Seiten x 7 Hoehen + oben/unten). Die Karten haengen an einem
## Skelett, drehen sich zur Kamera, waehlen ihre Ansicht nach dem eigenen Winkel und schreiben pro Pixel die echte
## Tiefe -> Gelenke verdecken sich pixelgenau, keine Luecken. Licht kommt von den Lampen der Szene (3 Stufen).
## Wird vom Spieler-Skript gesteuert: facing, ground_speed, move_mode, roll setzen, dann update_figure(delta).
## Alle Bewegungen (Gehen, Rennen, Ziehen, Schlaege) sind selbst gebaut, keine fremden Animationsdaten.

const DIR := "res://textures/ethra_zwerg/"
const VS := 1.0 / 28.0          # 1 Modell-Einheit = 1/28 m -> Zwerg ca. 1,4 m
const NY := 16

# --- vom Spieler gesetzt ---
var camera: Camera3D
var facing := 0.0               # Blickrichtung (rad), 0 = +Z
var ground_speed := 0.0         # tatsaechliches Tempo in m/s (Schritte passen sich an)
var move_mode := "idle"         # idle / walk / run
var roll := 0.0                 # 0..1 Fortschritt einer Ausweichrolle (0 = keine)
@export var show_helmet := true
@export var show_pauldrons := true   # eckige Schulterplatten (Ruestung); aus = runde Stoff-Schultern

# --- intern ---
var bones := {}
var parts: Array = []
var res := 1.5
var hammer: Node3D

const MODES := {
	"idle": {"f": 0.45, "leg": 0.0, "knee": 0.0, "arm": 0.05, "elbow": 0.18, "lean": 0.0, "spread": 0.13, "twist": 0.0, "v": 0.0},
	"walk": {"f": 1.05, "leg": 0.5, "knee": 0.85, "arm": 0.5, "elbow": 0.35, "lean": 0.05, "spread": 0.08, "twist": 0.1, "v": 1.0},
	"run": {"f": 1.6, "leg": 0.78, "knee": 1.35, "arm": 0.68, "elbow": 0.8, "lean": 0.24, "spread": 0.1, "twist": 0.16, "v": 1.0},
}
var P := {}
var phase := 0.0
var breath := 0.0
var clip_w := 0.0

# --- Waffe ---
var draw_t := 0.0               # 0 = Hammer auf dem Ruecken, 1 = gezogen
var draw_target := 0.0
const DRAW_TIME := 0.95
var BACK_POS := Vector3(-6.0, 14.5, -6.0) * VS
var BACK_Q := Quaternion(Vector3(0, 0, 1), 0.467)
var FIST := Vector3(0, -6.1, 0.5) * VS
const GRIP_Y := 4.6             # linke Faust sitzt am Stielende (Hammer-Raum, kurz vor dem unteren Ring)
var ARM := {}
var CARRY_DIR := Vector3(-0.5, 0.75, 0.38).normalized()
const CARRY_GRIP := 10.0 / 28.0

# --- Schlaege (eigene Schluesselposen) ---
# tor = Oberkoerper (vor/zurueck, Drehung + = links, seitlich), legL/legR = (Schwung, Spreizen, Knie),
# grip = linke Faust am Stielende (Torso-Raum, Einheiten), sp = Abstand der rechten Faust am Stiel,
# dir = Richtung zum Hammerkopf, face = Richtung der Schlagseite, spin = Drehung der ganzen Figur
var STANCE := {"tor": Vector3(0.05, 0, 0), "legL": Vector3(-0.15, 0.1, 0.25), "legR": Vector3(0.15, -0.1, 0.25),
	"grip": Vector3(9, 0.2, 5), "dir": Vector3(-11.6, 1.4, 1.6), "sp": 11.8, "face": Vector3(0, -1, 0), "spin": 0.0}
var OWN := {
	# 1: Seitwaertsschlag, holt ueber die rechte Schulter aus und zieht nach links durch
	"a1": {"dur": 1.05, "keys": [{"t": 0.0},
		{"t": 0.30, "tor": Vector3(0.05, -0.6, 0.05), "legL": Vector3(-0.35, 0.12, 0.3), "legR": Vector3(0.3, -0.1, 0.35), "grip": Vector3(-3, 9, 2), "dir": Vector3(-0.4, 0.6, -0.7), "sp": 5.0, "face": Vector3(-0.7, 0, 0.4)},
		{"t": 0.47, "ease": "in", "tor": Vector3(0.15, 0.3, -0.05), "grip": Vector3(-2, 6, 5), "dir": Vector3(0.5, 0.1, 0.85), "sp": 4.0, "face": Vector3(0.85, 0, -0.5)},
		{"t": 0.62, "tor": Vector3(0.12, 0.7, 0), "grip": Vector3(2, 6, 3), "dir": Vector3(0.9, -0.1, -0.4), "sp": 4.0, "face": Vector3(-0.4, 0, -0.9)},
		{"t": 1.0}]},
	# 2: Rueckhand, holt ueber die linke Schulter aus und zieht nach rechts durch
	"a2": {"dur": 1.0, "keys": [{"t": 0.0},
		{"t": 0.14, "grip": Vector3(3, 7, 8), "dir": Vector3(0.15, 0.8, 0.58), "sp": 5.0, "face": Vector3(0.9, 0, -0.3)},
		{"t": 0.28, "tor": Vector3(0.05, 0.6, 0), "legL": Vector3(0.25, 0.12, 0.35), "legR": Vector3(-0.3, -0.1, 0.3), "grip": Vector3(2, 7, 4), "dir": Vector3(0.4, 0.6, -0.7), "sp": 4.0, "face": Vector3(0.7, 0, 0.4)},
		{"t": 0.45, "ease": "in", "tor": Vector3(0.15, -0.3, 0.05), "grip": Vector3(1, 6, 6), "dir": Vector3(-0.5, 0.1, 0.85), "sp": 4.0, "face": Vector3(-0.85, 0, -0.5)},
		{"t": 0.6, "tor": Vector3(0.1, -0.7, 0), "grip": Vector3(-2, 6, 4), "dir": Vector3(-0.9, -0.1, -0.4), "sp": 5.0, "face": Vector3(0.4, 0, -0.9)},
		{"t": 1.0}]},
	# 3: Ueberkopf-Hieb nach vorne unten
	"a3": {"dur": 1.15, "keys": [{"t": 0.0},
		{"t": 0.15, "grip": Vector3(-2, 9, 8), "dir": Vector3(-0.5, 0.85, 0.15), "sp": 4.0, "face": Vector3(0, 0, 1)},
		{"t": 0.32, "tor": Vector3(-0.25, -0.15, 0), "legL": Vector3(-0.25, 0.1, 0.2), "legR": Vector3(0.2, -0.1, 0.2), "grip": Vector3(-4, 15, 3), "dir": Vector3(-0.3, 0.88, -0.37), "sp": 4.0, "face": Vector3(0, 0.4, 0.92)},
		{"t": 0.47, "ease": "in", "tor": Vector3(0.45, 0, 0), "legL": Vector3(-0.45, 0.12, 0.7), "legR": Vector3(0.35, -0.1, 0.6), "grip": Vector3(0, 5, 6), "dir": Vector3(0, -0.8, 0.6), "sp": 3.0, "face": Vector3(0, -0.6, -0.8)},
		{"t": 0.66, "tor": Vector3(0.4, 0, 0)},
		{"t": 1.0}]},
	# 4: Aufwaertsschlag (Abschluss der Kombo)
	"a4": {"dur": 1.2, "keys": [{"t": 0.0},
		{"t": 0.3, "tor": Vector3(0.3, -0.5, 0.1), "legL": Vector3(-0.4, 0.15, 0.6), "legR": Vector3(0.3, -0.1, 0.55), "grip": Vector3(-1, 2, 6), "dir": Vector3(-0.4, -0.75, 0.5), "sp": 4.0, "face": Vector3(-0.2, 0.5, 0.85)},
		{"t": 0.5, "ease": "in", "tor": Vector3(-0.15, 0.4, -0.05), "legL": Vector3(-0.3, 0.1, 0.15), "legR": Vector3(0.25, -0.1, 0.1), "grip": Vector3(0, 12, 5), "dir": Vector3(0.3, 0.85, 0.4), "sp": 3.0, "face": Vector3(0, 0.4, -0.85)},
		{"t": 0.68, "tor": Vector3(-0.1, 0.6, 0), "grip": Vector3(1, 13, 2), "dir": Vector3(0.5, 0.4, -0.75), "face": Vector3(0, 0.9, 0.45)},
		{"t": 1.0}]},
	# schwer 1: Ueberkopf-Schmettern bis auf den Boden
	"h1": {"dur": 1.7, "keys": [{"t": 0.0},
		{"t": 0.15, "grip": Vector3(-2, 9, 8), "dir": Vector3(-0.5, 0.85, 0.15), "sp": 3.0, "face": Vector3(0, 0, 1)},
		{"t": 0.33, "tor": Vector3(-0.3, 0, 0), "legL": Vector3(-0.2, 0.12, 0.15), "legR": Vector3(0.15, -0.12, 0.15), "grip": Vector3(-4, 15, 3), "dir": Vector3(-0.3, 0.9, -0.3), "sp": 3.0, "face": Vector3(0, 0.32, 0.95)},
		{"t": 0.45, "tor": Vector3(-0.36, 0, 0), "grip": Vector3(-4, 16, 2), "dir": Vector3(-0.3, 0.85, -0.43), "face": Vector3(0, 0.45, 0.89)},
		{"t": 0.57, "ease": "in", "tor": Vector3(0.6, 0, 0), "legL": Vector3(-0.6, 0.15, 1.0), "legR": Vector3(0.5, -0.15, 0.9), "grip": Vector3(0, 4, 6), "dir": Vector3(0, -0.9, 0.45), "face": Vector3(0, -0.45, -0.9)},
		{"t": 0.8, "tor": Vector3(0.55, 0, 0)},
		{"t": 1.0}]},
	# schwer 2: Rundumschlag (ganze Drehung)
	"h2": {"dur": 1.6, "keys": [{"t": 0.0},
		{"t": 0.25, "tor": Vector3(0.05, -0.7, 0), "legL": Vector3(-0.3, 0.2, 0.45), "legR": Vector3(0.25, -0.2, 0.45), "grip": Vector3(-3, 7, 3), "dir": Vector3(-0.95, 0.1, -0.3), "sp": 4.0, "face": Vector3(-0.3, 0, 0.95)},
		{"t": 0.32, "tor": Vector3(0.1, -0.2, 0), "grip": Vector3(-2, 6, 5), "dir": Vector3(-0.9, 0.05, 0.4), "face": Vector3(0.4, 0, 0.9), "spin": 0.0},
		{"t": 0.75, "ease": "lin", "spin": TAU},
		{"t": 0.88, "tor": Vector3(0.12, 0.4, 0), "grip": Vector3(1, 6, 5), "dir": Vector3(0.8, 0, 0.6), "face": Vector3(0.6, 0, -0.8)},
		{"t": 0.94, "grip": Vector3(7, 4, 7), "dir": Vector3(0.6, 0.3, 0.74), "sp": 7.0, "face": Vector3(0, -1, 0.4)},
		{"t": 1.0, "spin": TAU}]},
}
const COMBO := ["a1", "a2", "a3", "a4"]
const HEAVY := ["h1", "h2"]
var atk := {}                   # laufender Schlag {name, t, dur}, leer = keiner
var atk_queue := ""
var combo_idx := 0
var heavy_idx := 0
var atk_w := 0.0                # wie stark der Schlag gerade die Haltung bestimmt (0..1)
var AP := {}                    # aktuelle Schlag-Pose
var CP := {}                    # aktuelle Trage-Pose
var SH_L := Vector3(7.3, 10.2, 0)
var SH_R := Vector3(-7.3, 10.2, 0)
const REACH := 12.2
const LEG_LEN := 16.3          # Huefte bis Sohle (Einheiten); 17.12.: Oberschenkel 2 laenger (vorher 14,3)
var FOOT_PTS := [Vector3(0, -7.3, -1.6) * VS, Vector3(0, -7.3, 4.3) * VS]

const SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque, specular_disabled;
uniform sampler2D tC : source_color, filter_nearest, repeat_disable;
uniform sampler2D tD : filter_nearest, repeat_disable;
uniform vec2 uCell;
uniform float uVS = 0.0357142857;

void fragment() {
	vec2 uv = vec2((uCell.x + UV.x) / 16.0, (uCell.y + UV.y) / 8.0);
	vec4 c = texture(tC, uv);
	if (c.a < 0.5) {
		discard;
	}
	vec3 d = floor(texture(tD, uv).rgb * 255.0 + 0.5);
	// echte Tiefe pro Pixel: Punkt entlang der Blicklinie verschieben
	float dep = (d.r - 128.0) / 4.0 * uVS;
	vec3 vp = VERTEX + normalize(-VERTEX) * dep;
	vec4 cl = PROJECTION_MATRIX * vec4(vp, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	DEPTH = clamp(cl.z / cl.w * 0.5 + 0.5, 0.0, 1.0);
#else
	DEPTH = clamp(cl.z / cl.w, 0.0, 1.0);
#endif
	ALBEDO = c.rgb;
	if (d.g > 0.5) {
		vec2 nxy = (d.gb - 128.0) / 126.0;
		vec3 n = vec3(nxy, sqrt(max(0.0, 1.0 - dot(nxy, nxy))));
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	} else {
		NORMAL = vec3(0.0, 0.0, 1.0);   // Umriss
	}
}

void light() {
	// Pixel-Licht in 3 harten Stufen (wie EthrA)
	float l = dot(NORMAL, LIGHT);
	float b = l > 0.6 ? 1.0 : (l > 0.12 ? 0.74 : 0.3);
	DIFFUSE_LIGHT += b * ATTENUATION * LIGHT_COLOR / PI;
}
"""


func _ready() -> void:
	P = MODES["idle"].duplicate()
	for k in OWN:   # fehlende Werte: erste/letzte Pose = Kampfstand, sonst wie die vorige Pose
		var K: Array = OWN[k]["keys"]
		for i in K.size():
			var base: Dictionary = STANCE if (i == 0 or i == K.size() - 1) else K[i - 1]
			for f in ["tor", "legL", "legR", "grip", "dir", "sp", "face", "spin"]:
				if not K[i].has(f):
					K[i][f] = base[f]
	ARM = {
		"reachR": {"o": Vector3(-3.4, 0, -0.15), "u": -2.1},
		"carryR": arm_ik(-1.0, Vector3(-8.9, 4.2, 2.4), Vector3(-1, -0.3, -1)),
	}
	# Kampfstand: Arme aussen am Koerper vorbei (gleiche Pruefung wie bei den Schlaegen)
	var hg := [Vector3(9.0, 0.2, 5.0), Vector3(-2.6, 1.6, 6.6)]
	var hp := _arms_clear(hg)
	ARM["holdL"] = arm_ik(1.0, hg[0], hp[0])
	ARM["holdR"] = arm_ik(-1.0, hg[1], hp[1])
	_build()


func _load_png(path: String) -> Texture2D:
	# direkt von der Platte (Ordner hat .gdignore, damit Godot die Daten-Bilder nicht komprimiert)
	var img := Image.new()
	var err := img.load_png_from_buffer(FileAccess.get_file_as_bytes(path))
	if err != OK:
		push_error("EthrA-Zwerg: Bild fehlt " + path)
		return null
	return ImageTexture.create_from_image(img)


func _build() -> void:
	var meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "meta.json"))
	if meta == null:
		push_error("EthrA-Zwerg: meta.json fehlt in " + DIR)
		return
	res = float(meta["res"])
	var shader := Shader.new()
	shader.code = SHADER
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	for m in meta["parts"]:
		var nm: String = m["name"]
		var b := Node3D.new()
		b.name = nm
		b.rotation_order = EULER_ORDER_XYZ
		if m["weapon"]:
			b.top_level = true
			add_child(b)
			hammer = b
		else:
			var o: Array = m["offset"]
			b.position = Vector3(o[0], o[1], o[2]) * VS
			var par = m["parent"]
			(self if par == null else bones[par]).add_child(b)
		bones[nm] = b
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("tC", _load_png(DIR + nm + "_c.png"))
		mat.set_shader_parameter("tD", _load_png(DIR + nm + "_d.png"))
		mat.set_shader_parameter("uVS", VS)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.top_level = true
		mi.extra_cull_margin = 2.0
		add_child(mi)
		parts.append({"name": nm, "bone": b, "mesh": mi, "mat": mat, "S": float(m["S"])})


# ---------------- Steuerung von aussen ----------------
func toggle_draw() -> void:
	draw_target = 0.0 if draw_target > 0.5 else 1.0


func is_drawn() -> bool:
	return draw_target > 0.5


func is_attacking() -> bool:
	return not atk.is_empty()


func request_attack(kind: String) -> void:
	if draw_target < 0.5:
		toggle_draw()                       # erst Waffe ziehen
	if not atk.is_empty() or draw_t < 0.98:
		atk_queue = kind                    # waehrend eines Schlags: naechsten merken (Kombo)
		return
	_start_attack(kind)


func update_figure(dt: float) -> void:
	if parts.is_empty():
		return
	_pose(dt)
	_weapons()
	_place_cards()


# ---------------- Hilfen ----------------
static func sstep(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func arm_ik(side: float, target: Vector3, pole: Vector3) -> Dictionary:
	# Hand an Zielpunkt (Torso-Raum, Einheiten) -> Drehung fuer Ober- und Unterarm
	var S := Vector3(7.3 * side, 10.2, 0)
	var a := 6.4
	var b := 6.12
	var toT := target - S
	var d := minf(toT.length(), a + b - 0.05)
	var dir := toT.normalized()
	var cosA := (a * a + d * d - b * b) / (2.0 * a * maxf(d, 0.01))
	var sinA := sqrt(maxf(0.0, 1.0 - cosA * cosA))
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var E := S + dir * (a * cosA) + perp * (a * sinA)
	var H := S + dir * d
	var bone := (E - S).normalized()
	var f := (H - E).normalized()
	var Y := -bone
	var Z := f - bone * f.dot(bone)
	if Z.length_squared() < 1e-8:
		Z = perp
	Z = Z.normalized()
	var X := Y.cross(Z)
	var bas := Basis(X, Y, Z).orthonormalized()
	return {"o": bas.get_euler(EULER_ORDER_XYZ), "q": bas.get_rotation_quaternion(),
		"u": -acos(clampf(bone.dot(f), -1.0, 1.0))}


func _blend_arm(o: Node3D, u: Node3D, pose: Dictionary, w: float) -> void:
	if w <= 0.0:
		return
	o.rotation += (pose["o"] - o.rotation) * w
	u.rotation.x += (pose["u"] - u.rotation.x) * w


static func vslerp(a: Vector3, b: Vector3, u: float) -> Vector3:
	var va := a.normalized()
	var vb := b.normalized()
	if va.dot(vb) < -0.999:
		vb = (vb + Vector3(0, 0.01, 0.01)).normalized()
	if va.dot(vb) > 0.99999:
		return va
	var q := Quaternion(va, vb)
	return Quaternion.IDENTITY.slerp(q, u) * va


static func arc_lerp(a: Vector3, b: Vector3, u: float) -> Vector3:
	# Faust laeuft im Bogen um den Koerper statt quer hindurch
	var C := Vector3(0, 7, 0)
	var va := a - C
	var vb := b - C
	var la := va.length()
	var lb := vb.length()
	return vslerp(va, vb, u) * (la + (lb - la) * u) + C


func _own_pose(nm: String, tn: float) -> Dictionary:
	var K: Array = OWN[nm]["keys"]
	var i := 0
	while i < K.size() - 2 and tn > K[i + 1]["t"]:
		i += 1
	var A: Dictionary = K[i]
	var B: Dictionary = K[i + 1]
	var u := clampf((tn - A["t"]) / (B["t"] - A["t"]), 0.0, 1.0)
	var ease: String = B.get("ease", "")
	if ease == "in":
		u = u * u
	elif ease != "lin":
		u = sstep(u)
	return {"tor": A["tor"].lerp(B["tor"], u), "legL": A["legL"].lerp(B["legL"], u), "legR": A["legR"].lerp(B["legR"], u),
		"grip": arc_lerp(A["grip"], B["grip"], u), "dir": vslerp(A["dir"], B["dir"], u), "face": vslerp(A["face"], B["face"], u),
		"sp": lerpf(A["sp"], B["sp"], u), "spin": lerpf(A["spin"], B["spin"], u)}


func _carry_pose() -> Dictionary:
	# Gehen/Laufen mit Waffe: Stiel schraeg vor der Brust, Kopf ueber der rechten Schulter, wippt im Schritt
	var run := move_mode == "run"
	var bb := sin(phase * 2.0) * (0.8 if run else 0.5)
	var sw := sin(phase) * (0.6 if run else 0.4)
	return {"grip": Vector3(4 + sw, 4 + bb, 6.5), "dir": Vector3(-0.55, 0.75, 0.3), "sp": 6.0, "face": Vector3(-0.8, -0.6, 0)}


func _apply_own_body(p: Dictionary, w: float) -> void:
	var tor: Vector3 = p["tor"]
	var qT := Basis.from_euler(tor, EULER_ORDER_YXZ).get_rotation_quaternion()
	bones["torso"].quaternion = bones["torso"].quaternion.slerp(qT, w)
	var qH := Basis.from_euler(Vector3(-tor.x * 0.5, -tor.y * 0.35, -tor.z * 0.5), EULER_ORDER_XYZ).get_rotation_quaternion()
	bones["head"].quaternion = bones["head"].quaternion.slerp(qH, w)
	for s in ["L", "R"]:
		var g: Vector3 = p["leg" + s]
		var o: Node3D = bones["leg" + s + "_o"]
		var u: Node3D = bones["leg" + s + "_u"]
		o.rotation.x += (g.x - o.rotation.x) * w
		o.rotation.z += (g.y - o.rotation.z) * w
		u.rotation.x += (g.z - u.rotation.x) * w


# Koerper (Torso-Raum, Einheiten) als Ellipsoide: Rumpf mit Mantel, Kopf mit Helm -> der Hammer darf da nicht durch
var BODY := [[Vector3(0, 4.6, 0.3), Vector3(7.7, 9.8, 5.8)], [Vector3(0, 18.8, 0.4), Vector3(6.0, 6.0, 5.6)]]


func _reach_fix(g: Array) -> void:
	# g = [linke Faust, rechte Faust]; ausserhalb der Armreichweite beide heranziehen
	for it in 4:
		for k in 2:
			var s: Vector3 = SH_L if k == 0 else SH_R
			var v: Vector3 = g[k] - s
			var e := v.length() - REACH
			if e > 0.0:
				var mv := v.normalized() * -e
				g[0] += mv
				g[1] += mv


func _solve_grip(p: Dictionary) -> Array:
	# Haende + Stielrichtung so anpassen, dass der Hammer aussen am Koerper vorbei geht
	var gL: Vector3 = p["grip"]
	var d: Vector3 = (p["dir"] as Vector3).normalized()
	var sp: float = p["sp"]
	var g := [gL, gL + d * sp]
	for it in 24:
		g[1] = g[0] + d * sp
		_reach_fix(g)
		var f: Vector3 = p["face"]
		f -= d * f.dot(d)
		if f.length_squared() > 1e-6:
			f = f.normalized()
		var T := Vector3.ZERO
		var nT := 0
		var Rr := Vector3.ZERO
		var nR := 0
		var samples := []
		var s := -3.5
		while s <= 35.5:
			samples.append(Vector2(s, 0))
			s += 1.5
		for o in [-8.5, -4.5, 4.5, 8.5]:
			samples.append(Vector2(28.7, o))   # Hammerkopf links/rechts
		for sm in samples:
			var pt: Vector3 = g[0] + d * sm.x + f * sm.y
			for E in BODY:
				var c: Vector3 = E[0]
				var q: Vector3 = (pt - c) / (E[1] as Vector3)
				var k := q.length()
				if k >= 1.0:
					continue
				var push: Vector3 = ((pt - c) / maxf(k, 0.25) + c) - pt
				if push.length() > 5.0:
					push = push.normalized() * 5.0
				if absf(sm.x) < 4.0:
					T += push
					nT += 1
				else:   # Stiel drehen: Spitze bzw. Stielende vom Koerper weg
					var tgt: Vector3 = ((pt + push - f * sm.y - g[0]) * signf(sm.x)).normalized()
					Rr += tgt - d
					nR += 1
		if nT == 0 and nR == 0:
			break
		if nT > 0:
			g[0] += T * (0.8 / nT)
		if nR > 0:
			d = (d + Rr * (0.8 / nR)).normalized()
	g[1] = g[0] + d * sp
	_reach_fix(g)
	p["sdir"] = d                       # geloeste Richtung fuer den Hammer
	return g


static func arm_pts(side: float, target: Vector3, pole: Vector3) -> Array:
	# Schulter, Ellbogen, Hand (Torso-Raum) fuer ein Handziel - gleiche Rechnung wie arm_ik
	var S := Vector3(7.3 * side, 10.2, 0)
	var a := 6.4
	var b := 6.12
	var toT := target - S
	var d := minf(toT.length(), a + b - 0.05)
	var dir := toT.normalized()
	var cosA := (a * a + d * d - b * b) / (2.0 * a * maxf(d, 0.01))
	var sinA := sqrt(maxf(0.0, 1.0 - cosA * cosA))
	var perp := (pole - dir * pole.dot(dir)).normalized()
	return [S, S + dir * (a * cosA) + perp * (a * sinA), S + dir * d]


const ARM_CLEAR := 1.0          # Arm-Mitte bleibt mind. so weit (Einheiten) ausserhalb von Rumpf/Kopf


static func arm_cost(P3: Array) -> Array:
	# [Summe Eindringen, schlimmster Punkt, Eindringen dort]; Oberarm erst ab der Mitte (Schulter sitzt am Rumpf)
	var sum := 0.0
	var worst := Vector3.ZERO
	var wpen := 0.0
	for i in 13:
		var t := i / 12.0
		for k in 2:
			if k == 0 and t < 0.5:
				continue
			var pt: Vector3 = (P3[0] as Vector3).lerp(P3[1], t) if k == 0 else (P3[1] as Vector3).lerp(P3[2], t)
			var pen := ARM_CLEAR - torso_sd(pt)
			if pen > 0.0:
				sum += pen
				if pen > wpen:
					wpen = pen
					worst = pt
	return [sum, worst, wpen]


func _arm_pole(side: float, target: Vector3, pole0: Vector3) -> Vector3:
	# Ellbogen so drehen, dass der Arm aussen am Koerper vorbei geht (moeglichst nah an der normalen Haltung)
	var S := Vector3(7.3 * side, 10.2, 0)
	var ax := (target - S).normalized()
	var best := pole0
	var bc := 1e9
	for i in 13:
		var ang := (i - 6) * 0.26
		var pole := pole0.rotated(ax, ang)
		var c: float = arm_cost(arm_pts(side, target, pole))[0] + absf(ang) * 0.4
		if c < bc:
			bc = c
			best = pole
	return best


func _arms_clear(g: Array) -> Array:
	# 1) Ellbogen ausweichen lassen, 2) wenn der Unterarm trotzdem im Koerper steckt: beide Faeuste (mit Hammer)
	#    ein Stueck vom Koerper weg schieben. Gibt die Pole fuer links/rechts zurueck.
	var pL := Vector3(1, -0.6, -0.4)
	var pR := Vector3(-1, -0.6, -0.4)
	for it in 14:
		pL = _arm_pole(1.0, g[0], Vector3(1, -0.6, -0.4))
		pR = _arm_pole(-1.0, g[1], Vector3(-1, -0.6, -0.4))
		var cL := arm_cost(arm_pts(1.0, g[0], pL))
		var cR := arm_cost(arm_pts(-1.0, g[1], pR))
		var c: Array = cL if cL[2] >= cR[2] else cR
		if c[2] <= 0.05:
			break
		var pt: Vector3 = c[1]
		var e := 0.05
		var n := Vector3(torso_sd(pt + Vector3(e, 0, 0)) - torso_sd(pt - Vector3(e, 0, 0)),
			torso_sd(pt + Vector3(0, e, 0)) - torso_sd(pt - Vector3(0, e, 0)),
			torso_sd(pt + Vector3(0, 0, e)) - torso_sd(pt - Vector3(0, 0, e)))
		n.y *= 0.3                                   # lieber nach vorne/aussen als hoch/runter
		if n.length_squared() < 1e-8:
			n = Vector3(0, 0, 1)
		var mv := n.normalized() * (float(c[2]) + 0.1)
		g[0] += mv
		g[1] += mv
		_reach_fix(g)
	return [pL, pR]


func _apply_own_arms(p: Dictionary, w: float) -> void:
	# linke Faust am Stielende, rechte Faust weiter vorne am Stiel
	var g := _solve_grip(p)
	# Ueberblenden ueber die Handpositionen (nicht ueber die Gelenk-Drehungen): sonst schwingt der Arm beim
	# Ein-/Ausblenden quer durch den Koerper
	if w < 1.0:
		var T: Node3D = bones["torso"]
		var hL := T.to_local(bones["armL_u"].to_global(FIST)) / VS
		var hR := T.to_local(bones["armR_u"].to_global(FIST)) / VS
		g[0] = hL.lerp(g[0], w)
		g[1] = hR.lerp(g[1], w)
		w = minf(1.0, w * 4.0)
	var poles := _arms_clear(g)
	var Lh := arm_ik(1.0, g[0], poles[0])
	var R := arm_ik(-1.0, g[1], poles[1])
	var QX := func(a: float) -> Quaternion: return Quaternion(Vector3(1, 0, 0), a)
	bones["armR_o"].quaternion = bones["armR_o"].quaternion.slerp(R["q"], w)
	bones["armR_u"].quaternion = bones["armR_u"].quaternion.slerp(QX.call(R["u"]), w)
	bones["armL_o"].quaternion = bones["armL_o"].quaternion.slerp(Lh["q"], w)
	bones["armL_u"].quaternion = bones["armL_u"].quaternion.slerp(QX.call(Lh["u"]), w)


func _hammer_q(p: Dictionary, torso_q: Quaternion) -> Quaternion:
	var Y: Vector3 = -(torso_q * (p.get("sdir", p["dir"]) as Vector3).normalized())
	var X: Vector3 = torso_q * (p["face"] as Vector3)
	X -= Y * X.dot(Y)
	if X.length_squared() < 1e-6:
		X = Vector3(0, 1, 0) - Y * Y.y
	X = X.normalized()
	var Z := X.cross(Y)
	return Basis(X, Y, Z).orthonormalized().get_rotation_quaternion()


# ---------------- Schlaege ----------------
func _start_attack(kind: String) -> void:
	var nm: String
	if kind == "heavy":
		nm = HEAVY[heavy_idx % 2]
		heavy_idx += 1
		combo_idx = 0
	else:
		nm = COMBO[combo_idx % 4]
		combo_idx += 1
	atk = {"name": nm, "t": 0.0, "dur": OWN[nm]["dur"]}
	atk_queue = ""


func _update_attack(dt: float) -> void:
	if atk.is_empty() and atk_queue != "" and draw_t >= 0.98:
		_start_attack(atk_queue)
	if not atk.is_empty():
		atk["t"] += dt
		var tn: float = atk["t"] / atk["dur"]
		# Kombo: naechster Schlag darf ab 55 % starten
		if atk_queue != "" and tn > 0.55:
			var k := atk_queue
			atk = {}
			_start_attack(k)
			_update_attack(0.0)
			return
		if tn >= 1.0:
			atk = {}
			if atk_queue == "":
				combo_idx = 0
	var target := 0.0
	if not atk.is_empty():
		target = minf(1.0, minf(atk["t"] / 0.1, (atk["dur"] - atk["t"]) / 0.2))
	atk_w += (target - atk_w) * (1.0 if not atk.is_empty() else minf(1.0, dt * 8.0))
	if not atk.is_empty():
		AP = _own_pose(atk["name"], atk["t"] / atk["dur"])


# ---------------- Pose pro Bild ----------------
func _pose(dt: float) -> void:
	var M: Dictionary = MODES.get(move_mode, MODES["idle"])
	for k in P:
		P[k] += (M[k] - P[k]) * minf(1.0, dt * 6.0)
	draw_t += signf(draw_target - draw_t) * minf(absf(draw_target - draw_t), dt / DRAW_TIME)
	# Schritte passend zum echten Tempo (keine rutschenden Fuesse)
	var stride := 4.0 * LEG_LEN * VS * sin(P["leg"]) * 0.92
	var f: float = P["f"]
	if P["v"] > 0.3 and stride > 0.05 and ground_speed > 0.1:
		f = lerpf(f, ground_speed / stride, clampf(P["v"], 0.0, 1.0))
	phase += dt * f * TAU
	breath += dt * 2.2
	var s := sin(phase)
	var c := cos(phase)
	var B := bones
	# Beine (+x = Fuss nach hinten), Knie beugt beim Vorschwingen
	B["legL_o"].rotation = Vector3(-P["leg"] * s, 0, 0)
	B["legR_o"].rotation = Vector3(P["leg"] * s, 0, 0)
	B["legL_u"].rotation = Vector3(P["knee"] * pow(maxf(0.0, c), 1.4) + 0.04, 0, 0)
	B["legR_u"].rotation = Vector3(P["knee"] * pow(maxf(0.0, -c), 1.4) + 0.04, 0, 0)
	var stance := sstep((draw_t - 0.5) / 0.5) * (1.0 - minf(1.0, P["v"]))   # Kampfstand im Stehen
	B["legL_o"].rotation.z = 0.04 + 0.1 * stance
	B["legR_o"].rotation.z = -0.04 - 0.1 * stance
	B["legL_o"].rotation.x += -0.12 * stance
	B["legR_o"].rotation.x += 0.1 * stance
	B["legL_u"].rotation.x += 0.18 * stance
	B["legR_u"].rotation.x += 0.22 * stance
	# Arme gegengleich
	var br := sin(breath) * (1.0 - minf(1.0, P["v"]))
	B["armL_o"].rotation = Vector3(P["arm"] * s, 0, P["spread"] + br * 0.03)
	B["armR_o"].rotation = Vector3(-P["arm"] * s, 0, -P["spread"] - br * 0.03)
	B["armL_u"].rotation = Vector3(-(P["elbow"] + P["elbow"] * 0.6 * maxf(0.0, -s)), 0, 0)
	B["armR_u"].rotation = Vector3(-(P["elbow"] + P["elbow"] * 0.6 * maxf(0.0, s)), 0, 0)
	# Koerper
	B["torso"].rotation = Vector3(P["lean"] + br * 0.015 + 0.08 * stance, P["twist"] * s - 0.12 * stance, 0)
	B["head"].rotation = Vector3(-P["lean"] * 0.6 + br * 0.02, -P["twist"] * s * 0.8, 0)
	# Waffe: Trage-Haltung beim Gehen/Laufen, Schlaege
	_update_attack(dt)
	var mvW := sstep(minf(1.0, P["v"]))
	var holdW0 := sstep((draw_t - 0.42) / 0.5)
	clip_w = holdW0 * mvW * (1.0 - atk_w)
	B["torso"].rotation.x += (0.08 if move_mode == "run" else 0.05) * clip_w
	if atk_w > 0.0 and not AP.is_empty():
		_apply_own_body(AP, atk_w)
	# ganze Figur: Blickrichtung, Drehung beim Rundumschlag, Rolle um die Koerpermitte
	var spin := 0.0
	if not atk.is_empty() and not AP.is_empty():
		spin = AP["spin"]
	var tr := Transform3D(Basis(Vector3.UP, facing + spin), Vector3.ZERO)
	if roll > 0.0:
		var mid := Vector3(0, 0.5, 0)
		tr = tr * Transform3D(Basis.IDENTITY, mid) * Transform3D(Basis(Vector3.RIGHT, roll * TAU), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -mid)
	transform = tr
	# Fuesse auf den Boden setzen
	B["torso"].position.y = LEG_LEN * VS
	var min_y := 1e9
	for n in ["legL_u", "legR_u"]:
		for fp in FOOT_PTS:
			min_y = minf(min_y, to_local(B[n].to_global(fp)).y)
	B["torso"].position.y -= min_y
	B["torso"].position.y += P["v"] * (0.05 if P["f"] > 1.3 else 0.012) * maxf(0.0, sin(phase * 2.0))


func _weapons() -> void:
	var B := bones
	var p := draw_t
	var reachW := sstep(p / 0.42) if p < 0.42 else 1.0 - sstep((p - 0.42) / 0.35)
	var holdW := sstep((p - 0.42) / 0.5)
	_blend_arm(B["armR_o"], B["armR_u"], ARM["reachR"], reachW)
	var mv := sstep(minf(1.0, P["v"]))
	_blend_arm(B["armR_o"], B["armR_u"], ARM["holdR"], holdW * (1.0 - mv))
	_blend_arm(B["armR_o"], B["armR_u"], ARM["carryR"], holdW * mv)
	_blend_arm(B["armL_o"], B["armL_u"], ARM["holdL"], holdW * (1.0 - mv))
	B["armR_o"].rotation.x += 0.12 * sin(phase) * mv * holdW * (1.0 - clip_w)
	CP = _carry_pose() if clip_w > 0.0 else {}
	if not CP.is_empty():
		_apply_own_arms(CP, clip_w)
	if atk_w > 0.0 and not AP.is_empty():
		_apply_own_arms(AP, atk_w)
	var tQ: Quaternion = B["torso"].global_transform.basis.get_rotation_quaternion()
	var wPos: Vector3 = B["torso"].to_global(BACK_POS)
	var wQ: Quaternion = tQ * BACK_Q
	if p > 0.4:
		# Haltung: linke Faust am Griff, Stiel durch die rechte Faust, Hacke oben, Schlagseite unten
		var hPos: Vector3 = B["armL_u"].to_global(FIST)
		var rPos: Vector3 = B["armR_u"].to_global(FIST)
		var hDir := (hPos - rPos).normalized()
		var up0: Vector3 = tQ * Vector3(0, 0, 1)
		up0 = (up0 - hDir * up0.dot(hDir)).normalized()
		var hQ := Basis(hDir.cross(up0), hDir, up0).orthonormalized().get_rotation_quaternion()
		hPos -= hDir * (GRIP_Y * VS)                              # Faust am Stielende
		# einhaendige Trage-Haltung (nur Uebergang)
		var cY: Vector3 = -(tQ * CARRY_DIR)
		var cZ: Vector3 = tQ * Vector3(0, 0, 1)
		cZ = (cZ - cY * cZ.dot(cY)).normalized()
		var cQ := Basis(cY.cross(cZ), cY, cZ).orthonormalized().get_rotation_quaternion()
		var cPos := rPos + cY * CARRY_GRIP
		hPos = hPos.lerp(cPos, mv * (1.0 - clip_w))
		hQ = hQ.slerp(cQ, mv * (1.0 - clip_w))
		for pair in [[CP, clip_w], [AP, atk_w]]:
			var PP: Dictionary = pair[0]
			var ww: float = pair[1]
			if ww > 0.0 and not PP.is_empty():
				var q3 := _hammer_q(PP, tQ)
				var back := q3 * Vector3(0, 1, 0)
				var lPos: Vector3 = B["armL_u"].to_global(FIST)
				hPos = hPos.lerp(lPos - back * (GRIP_Y * VS), ww)
				hQ = hQ.slerp(q3, ww)
		# 1) rechte Hand packt den Griff, 2) zieht ihn ueber die Schulter nach vorne, 3) linke Hand greift mit
		var grab := sstep((p - 0.4) / 0.08)
		var turn := sstep((p - 0.44) / 0.36)
		var slide := sstep((p - 0.78) / 0.22)
		wPos = wPos.lerp(rPos, grab).lerp(hPos, slide)
		wQ = wQ.slerp(hQ, turn)
	hammer.global_transform = Transform3D(Basis(wQ), wPos)



# ---------------- Koerper-Form fuer die Arme (Torso-Raum, Einheiten; wie die Teile im Generator) ----------------
static func _sd_rbox(p: Vector3, c: Vector3, h: Vector3, r: float) -> float:
	var q := (p - c).abs() - (h - Vector3(r, r, r))
	return Vector3(maxf(q.x, 0.0), maxf(q.y, 0.0), maxf(q.z, 0.0)).length() + minf(maxf(q.x, maxf(q.y, q.z)), 0.0) - r


static func torso_sd(p: Vector3) -> float:
	var d := _sd_rbox(p, Vector3(0, 7.0, 0), Vector3(6.4, 5.2, 4.1), 2.6)            # Brust
	d = minf(d, _sd_rbox(p, Vector3(0, 3.2, 0.5), Vector3(6.7, 3.2, 4.6), 2.8))      # Bauch
	d = minf(d, _sd_rbox(p, Vector3(0, -1.8, 0.1), Vector3(6.9, 3.2, 4.7), 1.6))     # Mantel
	d = minf(d, _sd_rbox(p, Vector3(0, 1.3, 0.3), Vector3(7.2, 1.15, 5.0), 0.8))     # Guertel
	d = minf(d, (p - Vector3(0, 18.8, 0.4)).length() - 6.0)                           # Kopf mit Helm (grob)
	return d


func arm_pen_debug() -> Array:
	# groesste Eindringtiefe je Arm (Einheiten), Arm-Radius 2,0
	var out := []
	for s in ["L", "R"]:
		var o: Node3D = bones["arm" + s + "_o"]
		var u: Node3D = bones["arm" + s + "_u"]
		var T: Node3D = bones["torso"]
		var S := T.to_local(o.global_position) / VS
		var E := T.to_local(u.global_position) / VS
		var H := T.to_local(u.to_global(FIST)) / VS
		var worst := 0.0
		for i in 11:
			var t := i / 10.0
			for seg in [[S, E, 0.45], [E, H, 0.0]]:
				var a: Vector3 = seg[0]
				var b: Vector3 = seg[1]
				if t < seg[2]:
					continue
				var pt := a.lerp(b, t)
				worst = maxf(worst, 2.0 - torso_sd(pt))
		out.append(worst)
	return out


func arm_pen_split() -> Array:
	var out := []
	for s in ["L", "R"]:
		var T: Node3D = bones["torso"]
		var o: Node3D = bones["arm" + s + "_o"]
		var u: Node3D = bones["arm" + s + "_u"]
		var S := T.to_local(o.global_position) / VS
		var E := T.to_local(u.global_position) / VS
		var H := T.to_local(u.to_global(FIST)) / VS
		var up := -99.0
		var fo := -99.0
		for i in 13:
			var t := i / 12.0
			if t >= 0.5:
				up = maxf(up, ARM_CLEAR - torso_sd(S.lerp(E, t)))
			fo = maxf(fo, ARM_CLEAR - torso_sd(E.lerp(H, t)))
		out.append(up)
		out.append(fo)
	return out


# ---------------- Karten ausrichten + Ansicht waehlen ----------------
func _place_cards() -> void:
	if camera == null:
		camera = get_viewport().get_camera_3d()
		if camera == null:
			return
	var camP := camera.global_position
	for p in parts:
		var mi: MeshInstance3D = p["mesh"]
		var nm: String = p["name"]
		var vis := true
		if nm == "helmet":
			vis = show_helmet
		elif nm == "hair":
			vis = not show_helmet          # wilde Haare nur ohne Helm
		elif nm == "armL_p" or nm == "armR_p":
			vis = show_pauldrons
		mi.visible = vis
		if not vis:
			continue
		var bone: Node3D = p["bone"]
		var gt := bone.global_transform
		var Pw := gt.origin
		var Qw := gt.basis.get_rotation_quaternion()
		var d := (camP - Pw).normalized()
		var dl := Qw.inverse() * d
		var pitch := rad_to_deg(asin(clampf(dl.y, -1.0, 1.0)))
		var cx := 0
		var cy := 0
		var pole := false
		if pitch > 78.75:
			cx = 0; cy = 7; pole = true
		elif pitch < -78.75:
			cx = 1; cy = 7; pole = true
		else:
			cy = clampi(int(roundf(pitch / 22.5)) + 3, 0, 6)
			var yaw := rad_to_deg(atan2(dl.x, dl.z))
			cx = posmod(int(roundf(yaw / 22.5)), NY)
		(p["mat"] as ShaderMaterial).set_shader_parameter("uCell", Vector2(cx, cy))
		var U := Qw * (Vector3(0, 0, 1) if pole else Vector3(0, 1, 0))
		var Y := U - d * U.dot(d)
		if Y.length_squared() < 1e-8:
			Y = Vector3(0, 1, 0)
		Y = Y.normalized()
		var X := Y.cross(d).normalized()
		var sc: float = p["S"] * VS / res
		mi.global_transform = Transform3D(Basis(X * sc, Y * sc, d * sc), Pw)
