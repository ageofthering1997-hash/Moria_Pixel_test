extends Node3D
# Marktstaende in der Markthalle (17.12.2026)
# Offene Marktstaende (Markise) sowie Holz- und Steinhuetten, die vorne offen sind:
# Lebensmittel, Traenke, Edelsteine, Juwelier, Waffen, Ruestung und eine Schmiede.
# Alles aus Kloetzen mit Pixel-Texturen (16 Pixel pro Meter, harte Pixel), die Waren sind
# die Pixel-Bilder aus Leons Sammlungen (textures/markt/items), die Haendler seine Zwergen-Sprites.
# Jeder Stand ist so gebaut, dass seine offene Seite in Richtung +Z (lokal) zeigt und wird dann gedreht.

const T := "res://textures/markt/"
const ATLAS := "res://textures/markt/waren_atlas"   # alle Waren in einem Bild (.png) + Rechtecke (.json)
const PX_PER_M := 16.0                    # Texturen: 16 Pixel pro Meter

# Hallenmitte ist der Gang (x = 0). Links (x < 0) zeigen die Staende nach +X, rechts nach -X.
const ROW_X := 11.0
const LEFT := deg_to_rad(90.0)
const RIGHT := deg_to_rad(-90.0)

var _mats := {}
var _tex_cache := {}
var _flicker: Array = []                  # [Licht, Grundenergie, Phase]
var _t := 0.0
var _atlas_tex: Texture2D = null
var _atlas := {}


func _ready() -> void:
	_atlas_tex = _tex(ATLAS + ".png")
	var js = JSON.parse_string(FileAccess.get_file_as_string(ATLAS + ".json"))
	if js is Dictionary:
		_atlas = js
	_lebensmittel(Vector3(-ROW_X, 0.0, -92.0), LEFT)
	_traenke(Vector3(-ROW_X, 0.0, -112.0), LEFT)
	_edelsteine(Vector3(-ROW_X, 0.0, -133.0), LEFT)
	_juwelier(Vector3(-ROW_X, 0.0, -155.0), LEFT)
	_waffen(Vector3(ROW_X, 0.0, -92.0), RIGHT)
	_ruestung(Vector3(ROW_X, 0.0, -114.0), RIGHT)
	_schmiede(Vector3(ROW_X + 0.5, 0.0, -140.0), RIGHT)
	_carpet()
	_marktstand_stein(Vector3(ROW_X, 0.0, -80.0), RIGHT)    # 20.12.2026: neuer Marktstand (Test), am Eingang rechts (vorher links vor dem Steinhaus)
	# 21.12.2026: Haus doppelt so tief (6 -> 12 m) nach hinten, Front bleibt bei x -13 (Mitte 3 m weiter weg)
	_gebaeude(Vector3(-ROW_X - 5.0 - 3.0, 0.0, -79.0), LEFT, 10.0, 12.0, 1, true)       # 20.12.2026: Steinhaus (Test, noch ohne Tueren/Fenster), hinter dem neuen Marktstand
	# Laternenpfaehle am Gang (wie im EthrA-Bild)
	for z in [-84.0, -104.0, -124.0, -146.0, -168.0]:
		_lamp_post(Vector3(-ROW_X + 6.5, 0.0, z), 1.0)
		_lamp_post(Vector3(ROW_X - 6.5, 0.0, z - 8.0), -1.0)


func _process(delta: float) -> void:
	_t += delta
	for d in _doors:
		var o: float = move_toward(float(d[3]), float(d[4]), delta * 1.6)
		d[3] = o
		var a := deg_to_rad(90.0) * (o * o * (3.0 - 2.0 * o))
		(d[0] as Node3D).rotation.y = a
		(d[1] as Node3D).rotation.y = -a
		(d[2] as CollisionShape3D).disabled = o > 0.3
	for f in _flicker:
		var l: OmniLight3D = f[0]
		var ph: float = f[2]
		l.light_energy = float(f[1]) * (0.82 + 0.12 * sin(_t * 9.0 + ph) + 0.08 * sin(_t * 23.0 + ph * 2.0))


# ---------------- Bausteine ----------------


# Blauer Zwergen-Laeufer mit goldenem Rand im Gang (20.12.2026, Leons SpriteCook-Bild, Runen in der Mitte entfernt)
const CARPET_W := 4.0          # Breite (Laternen stehen bei x +-4,5)
const CARPET_Z0 := -72.5       # direkt hinter dem Tor der Eingangshalle
const CARPET_Z1 := -228.0      # bis kurz vor die hintere Wand


func _carpet() -> void:
	var len := CARPET_Z0 - CARPET_Z1
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _tex(T + "teppich_laeufer.jpg")
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_scale = Vector3(1.0, len / CARPET_W, 1.0)   # Bild ist quadratisch: wiederholt sich alle 4 m
	mat.roughness = 1.0
	var pm := PlaneMesh.new()
	pm.size = Vector2(CARPET_W, len)
	var mi := MeshInstance3D.new()
	mi.name = "Teppich"
	mi.mesh = pm
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.025, (CARPET_Z0 + CARPET_Z1) / 2.0)
	add_child(mi)
func _tex(path: String) -> Texture2D:
	if _tex_cache.has(path):
		return _tex_cache[path]
	var t: Texture2D = null
	if ResourceLoader.exists(path):
		t = load(path)
	else:
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null:
			t = ImageTexture.create_from_image(img)
	_tex_cache[path] = t
	return t


func _mat(name: String, tile_m: float = 2.0) -> StandardMaterial3D:
	var key := "%s_%s" % [name, tile_m]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(T + name + ".png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / tile_m
	m.roughness = 0.9
	_mats[key] = m
	return m


func _glow_mat(c: Color, tex_name: String = "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if tex_name != "":
		m.albedo_texture = _tex(T + tex_name + ".png")
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE
	return m


func _box(parent: Node3D, c: Vector3, s: Vector3, mat: Material, collide: bool = true, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = s
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = c
	mi.rotation = rot
	parent.add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.position = c
		body.rotation = rot
		var sh := BoxShape3D.new()
		sh.size = s
		var col := CollisionShape3D.new()
		col.shape = sh
		body.add_child(col)
		parent.add_child(body)
	return mi


# Dreieckiger Giebel (zwischen Wandoberkante und Dachfirst), Dicke in X
func _gable(parent: Node3D, x: float, y0: float, half_d: float, h: float, thick: float, mat: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t2 := thick / 2.0
	var A := [Vector3(-t2, 0, -half_d), Vector3(-t2, 0, half_d), Vector3(-t2, h, 0)]
	var B := [Vector3(t2, 0, -half_d), Vector3(t2, 0, half_d), Vector3(t2, h, 0)]
	for tri in [[A[0], A[1], A[2]], [B[0], B[2], B[1]], [A[0], A[2], B[2]], [A[0], B[2], B[0]], [A[1], B[1], B[2]], [A[1], B[2], A[2]]]:
		for v in tri:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = Vector3(x, y0, 0.0)
	parent.add_child(mi)


# Ware oder Figur als Pixel-Bild. billboard = dreht sich zur Kamera (wie die Figuren), sonst flach an der Wand.
func _item(parent: Node3D, path: String, pos: Vector3, height_m: float, billboard: bool = true, rot_z: float = 0.0) -> Sprite3D:
	var s := Sprite3D.new()
	if _atlas.has(path):                    # Ware aus dem Atlas (Name ohne Pfad)
		var rc: Array = _atlas[path]
		s.texture = _atlas_tex
		s.region_enabled = true
		s.region_rect = Rect2(rc[0], rc[1], rc[2], rc[3])
		s.pixel_size = height_m / float(rc[3])
	else:                                   # eigenes Bild (Waffen, Haendler)
		var tex := _tex(path)
		if tex == null:
			return null
		s.texture = tex
		s.pixel_size = height_m / float(tex.get_height())
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = true
	s.double_sided = true
	if billboard:
		s.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	s.position = pos + Vector3(0.0, height_m / 2.0, 0.0)
	s.rotation.z = rot_z
	parent.add_child(s)
	return s


func _items_row(parent: Node3D, names: Array, x0: float, x1: float, y: float, z: float, h: float, billboard: bool = true) -> void:
	var n := names.size()
	for i in n:
		var x := x0 if n == 1 else lerpf(x0, x1, float(i) / float(n - 1))
		var nm: String = names[i]
		_item(parent, T + nm + ".png" if nm.begins_with("waffe_") else nm, Vector3(x, y, z), h, billboard)


func _lantern(parent: Node3D, pos: Vector3, color: Color = Color(1.0, 0.78, 0.5), energy: float = 2.6, rng: float = 10.0) -> void:
	_box(parent, pos, Vector3(0.26, 0.32, 0.26), _mat("holz_dunkel", 1.0), false)
	_box(parent, pos, Vector3(0.28, 0.2, 0.2), _glow_mat(color), false)
	_box(parent, pos, Vector3(0.2, 0.2, 0.28), _glow_mat(color), false)
	_box(parent, pos + Vector3(0, 0.25, 0), Vector3(0.05, 0.2, 0.05), _mat("metall_dunkel", 1.0), false)
	var l := OmniLight3D.new()
	l.position = pos + Vector3(0, -0.1, 0)
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.3
	parent.add_child(l)
	_flicker.append([l, energy, randf() * 10.0])


func _root(pos: Vector3, rot_y: float) -> Node3D:
	var r := Node3D.new()
	r.position = pos
	r.rotation.y = rot_y
	add_child(r)
	return r


func _crate(parent: Node3D, c: Vector3, s: float = 0.6) -> void:
	_box(parent, c + Vector3(0, s / 2.0, 0), Vector3(s, s, s), _mat("holz_hell", 1.0))
	_box(parent, c + Vector3(0, s / 2.0, 0), Vector3(s + 0.04, 0.08, s + 0.04), _mat("holz_dunkel", 1.0), false)


func _barrel(parent: Node3D, c: Vector3) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.32
	mesh.bottom_radius = 0.32
	mesh.height = 0.9
	mesh.radial_segments = 10
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat("holz_balken", 1.0)
	mi.position = c + Vector3(0, 0.45, 0)
	parent.add_child(mi)
	for y in [0.15, 0.75]:
		var ring := CylinderMesh.new()
		ring.top_radius = 0.335
		ring.bottom_radius = 0.335
		ring.height = 0.06
		ring.radial_segments = 10
		var r := MeshInstance3D.new()
		r.mesh = ring
		r.material_override = _mat("metall_dunkel", 1.0)
		r.position = c + Vector3(0, y, 0)
		parent.add_child(r)
	var body := StaticBody3D.new()
	body.position = c + Vector3(0, 0.45, 0)
	var sh := CylinderShape3D.new()
	sh.radius = 0.32
	sh.height = 0.9
	var col := CollisionShape3D.new()
	col.shape = sh
	body.add_child(col)
	parent.add_child(body)


# ---------------- Staende ----------------
# Offener Marktstand mit Markise (wie Leons Bild 1): 4 Pfosten, Theke vorne, Regal hinten
func _market_stall(pos: Vector3, rot_y: float, awning: String) -> Node3D:
	var r := _root(pos, rot_y)
	var W := 4.4
	var D := 2.6
	var wood := _mat("holz_planken")
	var beam := _mat("holz_balken", 1.0)
	for sx in [-1.0, 1.0]:
		_box(r, Vector3(sx * 2.1, 1.25, 1.2), Vector3(0.18, 2.5, 0.18), beam)
		_box(r, Vector3(sx * 2.1, 1.45, -1.2), Vector3(0.18, 2.9, 0.18), beam)
	_box(r, Vector3(0, 0.375, 0.95), Vector3(W - 0.3, 0.75, 0.55), wood)                 # Theke (Zwergenhoehe)
	_box(r, Vector3(0, 0.785, 0.95), Vector3(W - 0.1, 0.07, 0.72), _mat("holz_hell"), false)
	_box(r, Vector3(0, 0.55, -1.0), Vector3(W - 0.3, 1.1, 0.45), wood)                   # Regal hinten
	_box(r, Vector3(0, 1.62, -1.1), Vector3(W - 0.3, 0.06, 0.35), _mat("holz_hell"), false)
	_box(r, Vector3(0, 2.45, 1.2), Vector3(W, 0.14, 0.14), beam, false)                  # Querbalken vorne
	var ang := 0.2
	var L := D + 1.0
	_box(r, Vector3(0, 2.72, 0.3), Vector3(W + 0.5, 0.06, L), _mat("markise_" + awning, 1.0), false, Vector3(ang, 0, 0))
	var ze := 0.3 + L / 2.0 * cos(ang)
	var ye := 2.72 - L / 2.0 * sin(ang)
	_box(r, Vector3(0, ye - 0.16, ze), Vector3(W + 0.5, 0.32, 0.04), _mat("markise_" + awning, 1.0), false)   # Volant
	_lantern(r, Vector3(1.6, 2.05, 1.35))
	return r


# --- Marktstand nach Leons Pixelbild (20.12.2026): Theke aus Bruchstein mit Holzplatte, Holzpfosten,
# blaues Stoffdach, das zwischen den Pfosten leicht durchhaengt, vorne ein gezackter Stoffrand.
# Stein = Leons SpriteCook-Bruchstein in Schreinfarbe (textures/markt/stein_bruchstein.jpg).
func _stein_mat(file: String, tile_m: float) -> StandardMaterial3D:
	var key := "jpg_%s_%s" % [file, tile_m]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(T + file)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / tile_m
	m.roughness = 0.95
	_mats[key] = m
	return m


# Holz aus Leons SpriteCook-Bildern (20.12.2026). Triplanar im eigenen Raum des Teils, damit die Maserung
# mit dem Balken laeuft: *_h.jpg = um 90 Grad gedreht fuer liegende Teile (laengs x bzw. z).
func _holz_mat(file: String, tile_m: float) -> StandardMaterial3D:
	var key := "holz_%s_%s" % [file, tile_m]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(T + file)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / tile_m
	m.roughness = 0.9
	_mats[key] = m
	return m


func _marktstand_stein(pos: Vector3, rot_y: float) -> Node3D:
	var r := _root(pos, rot_y)
	var W := 3.4
	var stone := _stein_mat("stein_bruchstein.jpg", 1.6)
	var beam := _holz_mat("holz_balken_sc.jpg", 1.2)          # stehend (Pfosten)
	var beam_h := _holz_mat("holz_balken_sc_h.jpg", 1.2)      # liegend (Quer- und Dachbalken)
	var planks := _holz_mat("holz_dielen_sc_h.jpg", 1.2)      # Thekenplatte, Ablage (Bretter laufen laengs)
	# Theke: Bruchstein-Sockel + Holzplatte (Zwergenhoehe)
	_box(r, Vector3(0, 0.4, 0.75), Vector3(W, 0.8, 1.0), stone)
	_box(r, Vector3(0, 0.05, 0.75), Vector3(W + 0.12, 0.1, 1.1), stone, false)          # Sockelkante unten
	_box(r, Vector3(0, 0.84, 0.75), Vector3(W + 0.16, 0.09, 1.16), planks, false)
	# Pfosten: vorne niedriger, hinten hoeher (Dach faellt nach vorne ab)
	for sx in [-1.0, 1.0]:
		_box(r, Vector3(sx * (W / 2.0 + 0.02), 1.2, 1.35), Vector3(0.16, 2.4, 0.16), beam)
		_box(r, Vector3(sx * (W / 2.0 + 0.02), 1.42, -0.55), Vector3(0.16, 2.84, 0.16), beam)
		_box(r, Vector3(sx * (W / 2.0 + 0.02), 2.6, 0.4), Vector3(0.1, 0.1, 2.0), beam_h, false, Vector3(0.23, 0, 0))   # Dachbalken
	_box(r, Vector3(0, 2.38, 1.35), Vector3(W + 0.2, 0.12, 0.12), beam_h, false)
	_box(r, Vector3(0, 2.82, -0.55), Vector3(W + 0.2, 0.12, 0.12), beam_h, false)
	# hintere Ablage (niedrig) mit Ware
	_box(r, Vector3(0, 0.35, -0.35), Vector3(W - 0.4, 0.7, 0.45), planks, true)
	# Stoffdach
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.17, 0.31, 0.74)
	cloth.roughness = 1.0
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	var awn := MeshInstance3D.new()
	awn.mesh = _awning_mesh(W + 0.45, Vector3(0, 2.92, -0.72), Vector3(0, 2.47, 1.55), 0.13, 0.36, 7)
	awn.material_override = cloth
	r.add_child(awn)
	# Ware: Brote/Kaese vorne, Werkzeug, Koerbe
	_items_row(r, ["essen_05", "essen_06", "essen_07", "essen_15"], -1.2, 1.2, 0.89, 0.85, 0.34)
	_items_row(r, ["kram_02", "essen_08", "kram_03"], -1.0, 1.0, 0.7, -0.35, 0.36)
	var cheese := StandardMaterial3D.new()
	cheese.albedo_color = Color(0.92, 0.58, 0.16)
	cheese.roughness = 0.8
	for i in 3:
		var cy := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.17
		cm.bottom_radius = 0.17
		cm.height = 0.1
		cm.radial_segments = 10
		cy.mesh = cm
		cy.material_override = cheese
		cy.position = Vector3(-1.35 + float(i % 2) * 0.12, 0.94 + float(i) * 0.1, 1.0)
		r.add_child(cy)
	_lantern(r, Vector3(W / 2.0 - 0.25, 2.05, 1.45))
	return r


# --- Zwergen-Steinhaus nach Leons Pixelbild (20.12.2026), erst mal ohne Tueren und Fenster ----------
# Grosse behauene Bloecke (textures/markt/stein_bloecke_gross.jpg = sein SpriteCook-Bild in Schreinfarbe),
# Sockel, Eckpfeiler + 2 Pfeiler vorne (3 Felder), Gesims in der Mitte, oben Kranzgesims mit Zinnen.
# Vorderseite = lokal +Z. Masse in Metern.
# stockwerke: 1 = nur Erdgeschoss (21.12.2026, Leons Wunsch), 2 = zweistoeckige Fassung wie vorher
# (Gesims in der Mitte, drei Fenster oben) – fuer spaeter aufgehoben: _gebaeude(pos, rot, 10, 6, 2)
func _gebaeude(pos: Vector3, rot_y: float, W: float = 10.0, D: float = 6.0, stockwerke: int = 1, keller: bool = false) -> Node3D:
	var H := 3.5 if stockwerke == 1 else 7.0
	var r := _root(pos, rot_y)
	var wall := _stein_mat("stein_bloecke_gross.jpg", 2.4)
	var trim := _stein_mat("stein_bloecke_gross.jpg", 1.2).duplicate() as StandardMaterial3D
	trim.albedo_color = Color(0.78, 0.8, 0.84)                  # Zierteile etwas dunkler
	# Sockel und Hauptkoerper
	if keller:
		# Sockel nur als Ring unter den Waenden – innen geht es in den Keller (Boden siehe _keller)
		var iw0 := W - 1.0
		var id0 := D - 1.0
		for sz in [-1.0, 1.0]:
			_box(r, Vector3(0, 0.3, sz * (id0 / 2.0 + 0.375)), Vector3(W + 0.5, 0.6, 0.75), trim)
		for sx in [-1.0, 1.0]:
			_box(r, Vector3(sx * (iw0 / 2.0 + 0.375), 0.3, 0), Vector3(0.75, 0.6, id0), trim)
	else:
		_box(r, Vector3(0, 0.3, 0), Vector3(W + 0.5, 0.6, D + 0.5), trim)
	# 21.12.2026: Haus ist innen hohl (begehbar): vier Waende 0,5 m dick, vorne Oeffnung fuer die Tuer
	var WT := 0.5
	_box(r, Vector3(0, H / 2.0, -D / 2.0 + WT / 2.0), Vector3(W, H, WT), wall)                       # hinten
	# Vorderwand in zwei Lagen (21.12.2026): aussen bis hinter die Tuer mit dem runden Bogen, innen eine
	# breitere Nische bis unter die Decke – sonst stiess die offene Tuer oben an den Steinbogen
	var zb := D / 2.0 - 0.1 - DOOR_T               # Rueckseite der geschlossenen Tuer
	var t_out := D / 2.0 - zb
	var t_in := WT - t_out
	var niche := DOOR_W / 2.0 + 0.12               # halbe Breite der Nische innen
	var niche_top := 0.6 + DOOR_H + 0.04
	var top_y := 0.6 + DOOR_H
	for sx in [-1.0, 1.0]:
		_box(r, Vector3(sx * (W / 2.0 - WT / 2.0), H / 2.0, 0), Vector3(WT, H, D - 2.0 * WT), wall)   # Seiten
		var side_w := W / 2.0 - DOOR_W / 2.0
		_box(r, Vector3(sx * (DOOR_W / 2.0 + side_w / 2.0), H / 2.0, D / 2.0 - t_out / 2.0), Vector3(side_w, H, t_out), wall)
		var side_i := W / 2.0 - niche
		_box(r, Vector3(sx * (niche + side_i / 2.0), H / 2.0, zb - t_in / 2.0), Vector3(side_i, H, t_in), wall)
	_box(r, Vector3(0, (top_y + H) / 2.0, D / 2.0 - t_out / 2.0), Vector3(DOOR_W, H - top_y, t_out), wall)    # ueber der Tuer
	_box(r, Vector3(0, (niche_top + H) / 2.0, zb - t_in / 2.0), Vector3(2.0 * niche, H - niche_top, t_in), wall)
	_door_arch_fill(r, zb, D / 2.0, wall)
	# Pfeiler: Ecken + 2 vorne (teilen die Front in 3 Felder)
	var pw := 0.7
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(r, Vector3(sx * (W / 2.0 - pw / 2.0 + 0.15), H / 2.0, sz * (D / 2.0 - pw / 2.0 + 0.15)), Vector3(pw, H, pw), trim, false)
	for px in [-W / 6.0, W / 6.0]:
		_box(r, Vector3(px, H / 2.0, D / 2.0 + 0.12), Vector3(0.55, H, 0.3), trim, false)
	# Kranzgesims oben (Gesims in der Mitte entfaellt, es gibt kein Obergeschoss mehr)
	if stockwerke >= 2:
		_box(r, Vector3(0, H * 0.48, 0), Vector3(W + 0.4, 0.28, D + 0.4), trim, true)    # Stockwerk-Gesims = Decke unten
	_box(r, Vector3(0, H + 0.15, 0), Vector3(W + 0.6, 0.3, D + 0.6), trim, true)     # Kranzgesims = Dach
	_box(r, Vector3(0, H + 0.45, 0), Vector3(W + 0.3, 0.3, D + 0.3), wall, false)
	# Zinnen rundum
	var zw := 0.8
	var gap := 0.55
	for side in 4:
		var along := W if side < 2 else D
		var n := int(floor((along + gap) / (zw + gap)))
		var start := -((n * zw + (n - 1) * gap) / 2.0) + zw / 2.0
		for i in n:
			var t := start + float(i) * (zw + gap)
			var c := Vector3.ZERO
			var sz2 := Vector3.ZERO
			if side < 2:
				c = Vector3(t, H + 0.9, (1.0 if side == 0 else -1.0) * (D / 2.0 + 0.05))
				sz2 = Vector3(zw, 0.6, 0.45)
			else:
				c = Vector3((1.0 if side == 2 else -1.0) * (W / 2.0 + 0.05), H + 0.9, t)
				sz2 = Vector3(0.45, 0.6, zw)
			_box(r, c, sz2, trim, false)
	_haus_front(r, W, D, H, trim, stockwerke)
	_haus_innen(r, W, D, H, WT, keller)
	if keller:
		_keller(r, W - 2.0 * WT, D - 2.0 * WT)
	return r


# --- Tuer zum Oeffnen + Innenraum (21.12.2026) ------------------------------------------------
# Zwei Tuerfluegel (linke/rechte Haelfte des Tuerbilds) drehen sich nach innen auf, sobald der Spieler
# davor oder dahinter steht (Area3D), und schliessen wieder, wenn er weg ist.
const DOOR_W := 1.5
const DOOR_H := 2.5
var _doors: Array = []      # [links_pivot, rechts_pivot, Kollision, offen(0..1), Ziel, Anzahl Koerper]


# Umriss oben = genau der Bogen im Tuerbild haus_tuer_sc2.png (aus dem Alpha gemessen, 21.12.2026):
# [halbe Breite, Abstand von der Oberkante] in m bei 1,5 x 2,5 m Tuer – flacher als ein Halbkreis
const DOOR_ARCH := [[0.164, 0.0], [0.193, 0.023], [0.264, 0.047], [0.316, 0.07], [0.369, 0.093], [0.439, 0.14],
	[0.495, 0.187], [0.545, 0.234], [0.583, 0.28], [0.612, 0.327], [0.647, 0.374], [0.671, 0.421],
	[0.694, 0.467], [0.709, 0.514], [0.724, 0.561], [0.75, 0.607]]


# Dreieck mit Godot-Reihenfolge (im Uhrzeigersinn von der Seite der Normale aus) – so bleibt normales
# Culling an und die Normale wird nie umgedreht (vorher: Ecke innen orange, aussen blau beleuchtet)
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b; b = c; c = t
		var tu := ub; ub = uc; uc = tu
	st.set_normal(n); st.set_uv(ua); st.add_vertex(a)
	st.set_normal(n); st.set_uv(ub); st.add_vertex(b)
	st.set_normal(n); st.set_uv(uc); st.add_vertex(c)


# Umriss einer Tuerhaelfte (side -1 links / +1 rechts) in Tuer-Koordinaten (x ab Mitte, y ab Schwelle)
func _door_outline(side: float) -> Array:
	var pts: Array = [Vector2(0.0, DOOR_H)]
	for p in DOOR_ARCH:
		pts.append(Vector2(side * float(p[0]), DOOR_H - float(p[1])))
	pts.append(Vector2(side * DOOR_W / 2.0, 0.0))
	pts.append(Vector2(0.0, 0.0))
	return pts


func _door_arch_fill(r: Node3D, z0: float, z1: float, mat: Material) -> void:
	# Ecken ueber dem Bogen schliessen (Oeffnung ist oben so rund wie die Tuer) + Laibung
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := 0.6 + DOOR_H
	var mid := Vector2(0.0, top - 0.9)
	for side in [-1.0, 1.0]:
		var corner := Vector2(side * DOOR_W / 2.0, top)
		var pts: Array = [Vector2(0.0, top)]
		for p in DOOR_ARCH:
			pts.append(Vector2(side * float(p[0]), top - float(p[1])))
		for i in pts.size() - 1:
			var p0: Vector2 = pts[i]
			var p1: Vector2 = pts[i + 1]
			_tri(st, Vector3(corner.x, corner.y, z1), Vector3(p0.x, p0.y, z1), Vector3(p1.x, p1.y, z1), Vector3(0, 0, 1))
			_tri(st, Vector3(corner.x, corner.y, z0), Vector3(p0.x, p0.y, z0), Vector3(p1.x, p1.y, z0), Vector3(0, 0, -1))
			if i == 0:
				continue          # oben flach: Decke der Oeffnung kommt von der Wand darueber
			var d := (p1 - p0).normalized()
			var n2 := Vector2(d.y, -d.x)
			if n2.dot(mid - (p0 + p1) * 0.5) < 0.0:
				n2 = -n2          # zeigt in die Oeffnung
			var nn := Vector3(n2.x, n2.y, 0)
			_tri(st, Vector3(p0.x, p0.y, z0), Vector3(p1.x, p1.y, z0), Vector3(p1.x, p1.y, z1), nn)
			_tri(st, Vector3(p0.x, p0.y, z0), Vector3(p1.x, p1.y, z1), Vector3(p0.x, p0.y, z1), nn)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	r.add_child(mi)


# Tuerfluegel als dickes 3D-Teil: vorne + hinten das Tuerbild, ringsum eine Holzkante (21.12.2026)
const DOOR_T := 0.09


func _door_leaf_mesh(side: float, face_mat: Material, edge_mat: Material) -> ArrayMesh:
	var hx := side * DOOR_W / 2.0          # Scharnier = Ursprung
	var x0 := minf(0.0, hx)
	var x1 := maxf(0.0, hx)
	var zf := DOOR_T / 2.0
	var am := ArrayMesh.new()
	# Bildflaechen (Alpha schneidet oben den Bogen aus)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [zf, -zf]:
		var n := Vector3(0, 0, 1.0 if z > 0.0 else -1.0)
		var c := [Vector2(x0, 0), Vector2(x1, 0), Vector2(x1, DOOR_H), Vector2(x0, DOOR_H)]
		var uv: Array = []
		for p in c:
			uv.append(Vector2((p.x + DOOR_W / 2.0) / DOOR_W, 1.0 - p.y / DOOR_H))
		var v: Array = []
		for p in c:
			v.append(Vector3(p.x - hx, p.y, z))
		_tri(st, v[0], v[1], v[2], n, uv[0], uv[1], uv[2])
		_tri(st, v[0], v[2], v[3], n, uv[0], uv[2], uv[3])
	st.commit(am)
	am.surface_set_material(0, face_mat)
	# Kante ringsum
	var se := SurfaceTool.new()
	se.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts := _door_outline(side)
	var cen := Vector2(side * DOOR_W / 4.0, DOOR_H * 0.45)
	for i in pts.size():
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[(i + 1) % pts.size()]
		var d := (p1 - p0).normalized()
		var n2 := Vector2(d.y, -d.x)
		if n2.dot((p0 + p1) * 0.5 - cen) < 0.0:
			n2 = -n2
		var nn := Vector3(n2.x, n2.y, 0)
		var a := Vector3(p0.x - hx, p0.y, -zf)
		var b := Vector3(p1.x - hx, p1.y, -zf)
		var c2 := Vector3(p1.x - hx, p1.y, zf)
		var d2 := Vector3(p0.x - hx, p0.y, zf)
		_tri(se, a, b, c2, nn)
		_tri(se, a, c2, d2, nn)
	se.commit(am)
	am.surface_set_material(1, edge_mat)
	return am


func _haus_innen(r: Node3D, W: float, D: float, H: float, WT: float, keller: bool = false) -> void:
	# Tuer sitzt nur 10 cm hinter der Aussenkante (vorher Wandmitte: oben sah man aussen eine dunkle Laibung)
	var fz := D / 2.0 - 0.1 - DOOR_T / 2.0
	# Tuerfluegel
	var tex := _tex(T + "haus_tuer_sc2.png")
	var face := StandardMaterial3D.new()
	face.albedo_texture = tex
	face.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	face.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	face.alpha_scissor_threshold = 0.5
	var edge := StandardMaterial3D.new()
	edge.albedo_color = Color(0.30, 0.18, 0.11)
	edge.roughness = 0.9
	var leaves: Array = []
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * DOOR_W / 2.0, 0.6, fz)
		r.add_child(pivot)
		var leaf := MeshInstance3D.new()
		leaf.mesh = _door_leaf_mesh(side, face, edge)
		pivot.add_child(leaf)
		leaves.append(pivot)
	# Kollision der geschlossenen Tuer
	var body := StaticBody3D.new()
	body.position = Vector3(0, 0.6 + DOOR_H / 2.0, fz)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(DOOR_W, DOOR_H, 0.2)
	cs.shape = bs
	body.add_child(cs)
	r.add_child(body)
	var entry := [leaves[0], leaves[1], cs, 0.0, 0.0, 0]
	_doors.append(entry)
	# Ausloeser: 2,5 m vor und hinter der Tuer
	var area := Area3D.new()
	area.position = Vector3(0, 1.6, fz)
	var acs := CollisionShape3D.new()
	var abs_ := BoxShape3D.new()
	abs_.size = Vector3(3.0, 3.0, 5.0)
	acs.shape = abs_
	area.add_child(acs)
	r.add_child(area)
	area.body_entered.connect(_on_door_enter.bind(entry))
	area.body_exited.connect(_on_door_exit.bind(entry))
	# --- Innenraum ---
	var iw := W - 2.0 * WT
	var idp := D - 2.0 * WT
	var planks := _holz_mat("holz_dielen_sc.jpg", 1.2)
	var beam_h := _holz_mat("holz_balken_sc_h.jpg", 1.2)
	var beam := _holz_mat("holz_balken_sc.jpg", 1.2)
	if not keller:
		_box(r, Vector3(0, 0.62, 0), Vector3(iw, 0.04, idp), planks, false)                  # Holzboden
	var ceil_y := 3.22
	_box(r, Vector3(0, ceil_y - 0.03, 0), Vector3(iw, 0.06, idp), planks, false)              # Holzdecke
	for i in 4:
		var bx := -iw / 2.0 + iw * (float(i) + 0.5) / 4.0
		_box(r, Vector3(bx, ceil_y - 0.16, 0), Vector3(0.2, 0.2, idp), _holz_mat("holz_balken_sc_h.jpg", 1.2), false)
	# Fenster auch innen (gleiche Hoehe wie aussen, Blick nach innen)
	var bay := W / 3.0
	for sx in [-1.0, 1.0]:
		var mi := _flat_ret(r, "haus_fenster_sc.png", Vector3(sx * bay, 2.05, D / 2.0 - WT - 0.01), Vector2(1.45, 1.9))
		mi.rotation.y = PI
	# Moebel: Tisch mit Kerze, zwei Hocker, Fass, Regal
	_box(r, Vector3(1.5, 1.38, -0.6), Vector3(1.6, 0.08, 0.9), planks)
	for lx in [-0.7, 0.7]:
		for lz in [-0.35, 0.35]:
			_box(r, Vector3(1.5 + lx, 1.0, -0.6 + lz), Vector3(0.08, 0.7, 0.08), beam, false)
	for hx in [0.7, 2.3]:
		_box(r, Vector3(hx, 0.85, 0.15), Vector3(0.35, 0.06, 0.35), planks)
		_box(r, Vector3(hx, 0.73, 0.15), Vector3(0.08, 0.25, 0.08), beam, false)
	var candle := StandardMaterial3D.new()
	candle.albedo_color = Color(1.0, 0.9, 0.6)
	candle.emission_enabled = true
	candle.emission = Color(1.0, 0.7, 0.3)
	candle.emission_energy_multiplier = 2.0
	_box(r, Vector3(1.5, 1.5, -0.6), Vector3(0.06, 0.16, 0.06), candle, false)
	var kiste := Vector3(3.4, 1.05, -3.5) if keller else Vector3(-3.4, 1.05, -1.6)       # mit Keller: weg von der Treppe
	_box(r, kiste, Vector3(0.7, 0.9, 0.7), beam_h)                                          # Fass/Kiste
	_box(r, Vector3(-1.5, 1.6, -D / 2.0 + WT + 0.2), Vector3(2.4, 2.0, 0.35), beam)           # Regal hinten
	for k in 3:
		_box(r, Vector3(-1.5, 1.0 + 0.6 * float(k), -D / 2.0 + WT + 0.4), Vector3(2.3, 0.05, 0.3), planks, false)
	var l := OmniLight3D.new()
	l.position = Vector3(0.5, 2.6, -0.3)
	l.light_color = Color(1.0, 0.7, 0.4)
	l.light_energy = 1.6
	l.omni_range = 7.5
	l.shadow_enabled = true
	r.add_child(l)
	if D > 8.0:          # tiefes Haus: zweites Raumlicht hinten
		var lb := OmniLight3D.new()
		lb.position = Vector3(0.0, 2.6, -D / 2.0 + 2.5)
		lb.light_color = Color(1.0, 0.7, 0.4)
		lb.light_energy = 1.4
		lb.omni_range = 7.0
		lb.shadow_enabled = true
		r.add_child(lb)
	var lc := OmniLight3D.new()
	lc.position = Vector3(1.5, 1.75, -0.6)
	lc.light_color = Color(1.0, 0.65, 0.3)
	lc.light_energy = 0.8
	lc.omni_range = 3.0
	r.add_child(lc)
	_flicker.append([lc, 0.8, 3.3])


func _on_door_enter(b: Node, entry: Array) -> void:
	if b is CharacterBody3D:
		entry[5] = int(entry[5]) + 1
		entry[4] = 1.0


func _on_door_exit(b: Node, entry: Array) -> void:
	if b is CharacterBody3D:
		entry[5] = maxi(0, int(entry[5]) - 1)
		if int(entry[5]) == 0:
			entry[4] = 0.0


func _flat_ret(parent: Node3D, file: String, pos: Vector3, size: Vector2) -> MeshInstance3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(T + file)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)
	return mi


# Tuer und Fenster vorne (20.12.2026): Pixel-Texturen haus_tuer.png / haus_fenster.png
# (tools/haus_tuer_fenster.py), Rundbogen mit Steinrahmen; Fenster leuchten warm.
# Unten: Tuer im Mittelfeld + je ein Fenster links/rechts; oben: drei Fenster (Mitte groesser).
func _haus_front(r: Node3D, W: float, D: float, H: float, trim: Material, stockwerke: int = 1) -> void:
	var fz := D / 2.0 + 0.02
	var bay := W / 3.0
	# Tuer: jetzt zwei Fluegel zum Oeffnen (siehe _haus_innen), 1,5 x 2,5 m; davor zwei Stufen
	_box(r, Vector3(0, 0.15, D / 2.0 + 0.65), Vector3(2.4, 0.3, 0.5), trim)
	_box(r, Vector3(0, 0.45, D / 2.0 + 0.4), Vector3(2.4, 0.3, 0.3), trim)
	# Fenster = Leons SpriteCook-Rahmen + Glas (tools/fenster_tuer_zusammensetzen.py), Seitenverhaeltnis 192:252
	var fe := "haus_fenster_sc.png"
	for sx in [-1.0, 1.0]:
		_flat(r, fe, Vector3(sx * bay, 2.05, fz), Vector2(1.45, 1.9), true)          # unten
		if stockwerke >= 2:
			_flat(r, fe, Vector3(sx * bay, 5.25, fz), Vector2(1.45, 1.9), true)      # oben seitlich
	if stockwerke >= 2:
		_flat(r, fe, Vector3(0, 5.3, fz), Vector2(1.75, 2.3), true)                 # oben Mitte
		var lo := OmniLight3D.new()
		lo.position = Vector3(0, 5.3, fz + 1.2)
		lo.light_color = Color(1.0, 0.62, 0.28)
		lo.light_energy = 0.6
		lo.omni_range = 4.5
		r.add_child(lo)
	# warmes Licht aus den Fenstern
	for p in [Vector3(-bay, 2.2, fz + 1.0), Vector3(bay, 2.2, fz + 1.0)]:
		var l := OmniLight3D.new()
		l.position = p
		l.light_color = Color(1.0, 0.62, 0.28)
		l.light_energy = 0.6
		l.omni_range = 4.5
		r.add_child(l)


# flaches Bild (Pixel-Textur mit Alpha) an einer Wand, Vorderseite +Z
func _flat(parent: Node3D, file: String, pos: Vector3, size: Vector2, glow: bool) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(T + file)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 0.9
	if glow and false:   # Eigenleuchten aus: das warme Licht vor den Fenstern reicht (mit Emission wurde der Steinrahmen hell)
		m.emission_enabled = true
		var gl := file.replace(".png", "_glow.png")
		m.emission_texture = _tex(T + gl) if ResourceLoader.exists(T + gl) or FileAccess.file_exists(T + gl) else _tex(T + file)
		m.emission = Color(1, 1, 1)
		m.emission_energy_multiplier = 0.18
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos
	parent.add_child(mi)


# Stoffdach mit Durchhang zwischen den Pfosten und gezacktem Rand vorne.
# back/front = Mitte der Hinter-/Vorderkante, sag = Durchhang, flap = Hoehe des Randes, n = Zacken
func _awning_mesh(width: float, back: Vector3, front: Vector3, sag: float, flap: float, n: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 24
	var nv := 8
	var pts := []
	for j in nv + 1:
		var v := float(j) / float(nv)
		var row := []
		for i in nu + 1:
			var u := float(i) / float(nu)
			var p := back.lerp(front, v)
			p.x = (u - 0.5) * width
			p.y -= sag * sin(PI * u) * (0.35 + 0.65 * v) + 0.05 * sin(PI * v)
			row.append(p)
		pts.append(row)
	for j in nv:
		for i in nu:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][i + 1]
			var c: Vector3 = pts[j + 1][i]
			var d: Vector3 = pts[j + 1][i + 1]
			for tri in [[a, c, b], [b, c, d]]:
				var nrm: Vector3 = ((tri[1] - tri[0]).cross(tri[2] - tri[0])).normalized()
				if nrm.y < 0.0:
					nrm = -nrm
				for p in tri:
					st.set_normal(nrm)
					st.add_vertex(p)
	# gezackter Rand vorne (haengt senkrecht)
	var edge: Array = pts[nv]
	for i in nu:
		var a: Vector3 = edge[i]
		var b: Vector3 = edge[i + 1]
		var ua := float(i) / float(nu)
		var ub := float(i + 1) / float(nu)
		var da: float = flap * (0.65 + 0.35 * abs(sin(PI * float(n) * ua)))
		var db: float = flap * (0.65 + 0.35 * abs(sin(PI * float(n) * ub)))
		var a2 := a + Vector3(0, -da, 0.02)
		var b2 := b + Vector3(0, -db, 0.02)
		for tri in [[a, a2, b], [b, a2, b2]]:
			for p in tri:
				st.set_normal(Vector3(0, 0, 1))
				st.add_vertex(p)
	return st.commit()


# Huette, vorne offen (Holz oder Stein), Satteldach, Theke vorne
func _hut(pos: Vector3, rot_y: float, wall: String, roof: String, W: float = 4.8, D: float = 3.4, H: float = 3.0, awning: String = "", counter: bool = true) -> Node3D:
	var r := _root(pos, rot_y)
	var wm := _mat(wall)
	var th := 0.35 if wall.begins_with("stein") else 0.18
	_box(r, Vector3(0, H / 2.0, -D / 2.0), Vector3(W, H, th), wm)
	for sx in [-1.0, 1.0]:
		_box(r, Vector3(sx * W / 2.0, H / 2.0, 0), Vector3(th, H, D), wm)
		_gable(r, sx * W / 2.0, H, D / 2.0 + th / 2.0, D * 0.32, th, wm)
	_box(r, Vector3(0, 0.03, 0), Vector3(W, 0.06, D), _mat("holz_dunkel"), false)        # Bretterboden
	var beam := _mat("holz_balken", 1.0)
	_box(r, Vector3(0, H - 0.15, D / 2.0), Vector3(W + 0.1, 0.3, 0.3), beam, false)      # Sturz vorne
	for sx in [-1.0, 1.0]:
		_box(r, Vector3(sx * (W / 2.0 - 0.05), H / 2.0, D / 2.0), Vector3(0.3, H, 0.3), beam)
	# Satteldach (First quer zur Oeffnung)
	var rh := D * 0.32
	var phi := atan2(rh, D / 2.0)
	var slen := sqrt(rh * rh + D * D / 4.0) + 0.6
	var rm := _mat(roof, 2.0)
	for s in [-1.0, 1.0]:
		_box(r, Vector3(0, H + rh / 2.0 + 0.08, s * D / 4.0 + s * 0.15), Vector3(W + 0.7, 0.14, slen), rm, false, Vector3(s * phi, 0, 0))
	_box(r, Vector3(0, H + rh + 0.12, 0), Vector3(W + 0.7, 0.16, 0.22), beam, false)    # Firstbalken
	# Theke
	if counter:
		_box(r, Vector3(0, 0.375, D / 2.0 - 0.45), Vector3(W - 1.2, 0.75, 0.5), _mat("holz_planken"))
		_box(r, Vector3(0, 0.785, D / 2.0 - 0.45), Vector3(W - 1.0, 0.07, 0.66), _mat("holz_hell"), false)
	if awning != "":
		_box(r, Vector3(0, H - 0.35, D / 2.0 + 0.55), Vector3(W - 0.2, 0.05, 1.2), _mat("markise_" + awning, 1.0), false, Vector3(0.35, 0, 0))
	_lantern(r, Vector3(W / 2.0 - 0.6, H - 0.55, D / 2.0 + 0.25))
	return r


func _lamp_post(pos: Vector3, dir: float) -> void:
	var r := _root(pos, 0.0)
	var beam := _mat("holz_balken", 1.0)
	_box(r, Vector3(0, 1.6, 0), Vector3(0.22, 3.2, 0.22), beam)
	_box(r, Vector3(dir * 0.45, 3.05, 0), Vector3(1.0, 0.14, 0.14), beam, false)
	_box(r, Vector3(0, 0.12, 0), Vector3(0.45, 0.24, 0.45), _mat("stein_ziegel", 1.0))
	_lantern(r, Vector3(dir * 0.82, 2.7, 0), Color(0.75, 0.88, 1.0), 2.4, 11.0)


func _merchant(parent: Node3D, sprite: String, pos: Vector3, height_m: float = 1.45) -> void:
	_item(parent, T + sprite + ".png", pos, height_m)


# ---------------- die einzelnen Haendler ----------------
func _lebensmittel(pos: Vector3, rot: float) -> void:
	var r := _market_stall(pos, rot, "rot")
	_items_row(r, ["essen_00", "essen_02", "essen_05", "essen_06", "essen_11", "essen_13"], -1.8, 1.8, 0.82, 0.95, 0.4)
	_items_row(r, ["essen_04", "essen_03", "essen_09", "essen_12", "essen_15"], -1.7, 1.7, 1.65, -1.05, 0.38)
	_items_row(r, ["essen_01", "essen_07", "essen_08", "essen_10"], -1.6, 1.6, 1.1, -0.95, 0.38)
	_crate(r, Vector3(2.75, 0, 1.0))
	_item(r, "kram_02", Vector3(2.75, 0.6, 1.0), 0.32)          # Korb
	_crate(r, Vector3(-2.75, 0, 0.9), 0.55)
	_item(r, "essen_11", Vector3(-2.75, 0.55, 0.9), 0.26)
	_barrel(r, Vector3(-2.7, 0, -0.4))


func _traenke(pos: Vector3, rot: float) -> void:
	var r := _market_stall(pos, rot, "lila")
	var p := []
	for i in 16:
		p.append("traenke_%02d" % i)
	_items_row(r, p.slice(0, 7), -1.8, 1.8, 0.82, 0.95, 0.36)
	_items_row(r, p.slice(7, 13), -1.8, 1.8, 1.65, -1.08, 0.36)
	_items_row(r, p.slice(13, 16) + ["magie_03"], -1.5, 1.5, 1.1, -0.95, 0.36)
	_barrel(r, Vector3(2.7, 0, 0.2))
	_crate(r, Vector3(-2.75, 0, 0.9), 0.5)
	_item(r, "traenke_06", Vector3(-2.75, 0.5, 0.9), 0.24)


func _edelsteine(pos: Vector3, rot: float) -> void:
	var r := _hut(pos, rot, "stein_ziegel", "dach_schiefer", 4.8, 3.4, 3.0, "gruen")
	_items_row(r, ["edelsteine_00", "edelsteine_01", "edelsteine_02", "edelsteine_03", "edelsteine_04"], -1.5, 1.5, 0.82, 1.25, 0.28)
	# Regal an der Rueckwand mit Kristallen und magischen Dingen
	_box(r, Vector3(0, 1.4, -1.45), Vector3(3.6, 0.07, 0.4), _mat("holz_hell"), false)
	_box(r, Vector3(0, 0.6, -1.45), Vector3(3.6, 0.07, 0.4), _mat("holz_hell"), false)
	_items_row(r, ["magie_00", "magie_01", "magie_02", "magie_11", "magie_15"], -1.5, 1.5, 1.44, -1.45, 0.42)
	_items_row(r, ["magie_04", "magie_05", "magie_07", "magie_08"], -1.4, 1.4, 0.64, -1.45, 0.42)
	_merchant(r, "haendler_helm", Vector3(0.6, 0.06, 0.2))


func _juwelier(pos: Vector3, rot: float) -> void:
	var r := _hut(pos, rot, "holz_dunkel", "dach_holz", 4.8, 3.4, 3.0, "blau")
	var rings := []
	for i in 9:
		rings.append("ringe_a_%02d" % i)
	for i in 16:
		rings.append("ringe_b_%02d" % i)
	# Samtkissen auf der Theke
	_box(r, Vector3(0, 0.84, 1.25), Vector3(3.4, 0.05, 0.4), _glow_mat(Color(0.18, 0.1, 0.3)), false)
	_items_row(r, rings.slice(0, 9), -1.6, 1.6, 0.86, 1.25, 0.2)
	_box(r, Vector3(0, 1.3, -1.5), Vector3(3.8, 0.07, 0.35), _mat("holz_hell"), false)
	_items_row(r, rings.slice(9, 18), -1.7, 1.7, 1.34, -1.5, 0.2)
	_items_row(r, ["magie_09", "magie_10", "kram_04", "magie_11"], -1.4, 1.4, 1.75, -1.55, 0.34, false)
	_box(r, Vector3(0, 1.72, -1.55), Vector3(3.8, 0.05, 0.3), _mat("holz_hell"), false)


func _waffen(pos: Vector3, rot: float) -> void:
	var r := _hut(pos, rot, "holz_planken", "dach_holz", 5.2, 3.4, 3.0, "braun")
	# Waffenstaender an der Rueckwand (flach an der Wand)
	var z := -1.5
	_box(r, Vector3(0, 0.55, z + 0.05), Vector3(4.2, 0.1, 0.3), _mat("holz_balken", 1.0), false)
	var w := ["schwert", "axt", "speer", "doppelaxt", "hammer", "schwert", "streitkolben", "speer"]
	var hs := [1.0, 1.1, 1.9, 1.1, 1.0, 1.0, 0.9, 1.9]
	for i in w.size():
		_item(r, T + "waffe_" + w[i] + ".png", Vector3(lerpf(-1.9, 1.9, i / 7.0), 0.55, z), hs[i], false)
	# Schilde an den Seitenwaenden
	for sx in [-1.0, 1.0]:
		var s := _item(r, T + "waffe_schild.png", Vector3(sx * 2.45, 1.4, -0.4), 0.75, false)
		if s:
			s.rotation.y = -sx * PI / 2.0
	# Theke: Schwerter und Aexte zum Anschauen
	_items_row(r, ["waffe_schwert", "waffe_axt", "waffe_streitkolben"], -1.2, 1.2, 0.82, 1.25, 0.6)
	_merchant(r, "haendler_helm", Vector3(-0.8, 0.06, 0.2))
	_barrel(r, Vector3(3.3, 0, 1.2))
	_item(r, T + "waffe_speer.png", Vector3(3.3, 0.9, 1.2), 1.6)


func _ruestung(pos: Vector3, rot: float) -> void:
	var r := _hut(pos, rot, "stein_ziegel", "dach_schiefer", 5.2, 3.6, 3.2, "")
	# Ruestungen an der Rueckwand (zwei Reihen)
	var b := []
	for i in 16:
		b.append("brust_%02d" % i)
	_items_row(r, b.slice(0, 6), -2.0, 2.0, 1.75, -1.6, 0.72, false)
	_items_row(r, b.slice(6, 12), -2.0, 2.0, 0.85, -1.6, 0.72, false)
	# Ruestungsstaender links und rechts in der Huette
	for i in 2:
		var x := -1.9 + i * 3.8
		_box(r, Vector3(x, 0.6, -0.3), Vector3(0.08, 1.2, 0.08), _mat("holz_balken", 1.0))
		_box(r, Vector3(x, 0.05, -0.3), Vector3(0.5, 0.1, 0.5), _mat("holz_dunkel", 1.0))
		_item(r, ("kleidung_00" if i == 0 else "brust_13"), Vector3(x, 0.75, -0.3), 0.85)
	_items_row(r, ["kleidung_04", "kleidung_08", "kleidung_06", "kleidung_02"], -1.5, 1.5, 0.82, 1.35, 0.45)
	_merchant(r, "haendler_helm", Vector3(0.0, 0.06, 0.3))


func _schmiede(pos: Vector3, rot: float) -> void:
	var W := 7.0
	var D := 4.8
	var H := 3.4
	var r := _hut(pos, rot, "stein_ziegel", "dach_schiefer", W, D, H, "", false)   # offen, ohne Theke: Amboss vorne
	var stone := _mat("stein_ziegel")
	# Esse mit Glut, Abzugshaube und Kamin durchs Dach
	var fx := -2.0
	_box(r, Vector3(fx, 0.5, -1.55), Vector3(2.0, 1.0, 1.4), stone)
	_box(r, Vector3(fx, 1.03, -1.5), Vector3(1.4, 0.1, 0.9), _glow_mat(Color(1.0, 0.75, 0.55), "glut"), false)
	_box(r, Vector3(fx, 2.5, -1.75), Vector3(1.8, 0.9, 1.0), stone, false)
	_box(r, Vector3(fx, H + 1.6, -1.9), Vector3(1.0, 4.4, 1.0), stone, false)
	var fire := OmniLight3D.new()
	fire.position = Vector3(fx, 1.5, -0.9)
	fire.light_color = Color(1.0, 0.45, 0.15)
	fire.light_energy = 3.5
	fire.omni_range = 10.0
	r.add_child(fire)
	_flicker.append([fire, 3.5, 1.7])
	# Amboss auf Holzklotz
	var ax := 0.6
	_box(r, Vector3(ax, 0.23, 0.6), Vector3(0.55, 0.46, 0.55), _mat("holz_dunkel", 1.0))
	_box(r, Vector3(ax, 0.6, 0.6), Vector3(0.75, 0.28, 0.32), _mat("metall_dunkel", 1.0))
	_box(r, Vector3(ax + 0.5, 0.66, 0.6), Vector3(0.3, 0.14, 0.2), _mat("metall_dunkel", 1.0), false)
	_item(r, T + "waffe_hammer.png", Vector3(ax - 0.1, 0.74, 0.6), 0.45)
	# Werkzeug an der Rueckwand, Wassertrog, Kohlekiste
	_box(r, Vector3(1.4, 2.0, -2.25), Vector3(2.6, 0.1, 0.15), _mat("holz_balken", 1.0), false)
	_items_row(r, ["waffe_zange", "waffe_hammer", "waffe_zange", "waffe_axt"], 0.4, 2.4, 1.3, -2.2, 0.7, false)
	_box(r, Vector3(2.6, 0.3, -1.4), Vector3(1.1, 0.6, 0.6), _mat("holz_planken", 1.0))
	_box(r, Vector3(2.6, 0.58, -1.4), Vector3(0.95, 0.04, 0.45), _glow_mat(Color(0.12, 0.22, 0.32)), false)
	_crate(r, Vector3(-3.9, 0, 1.6), 0.6)
	_barrel(r, Vector3(-3.9, 0, 0.6))
	# Fertige Ware auf einem kleinen Tisch vorne rechts
	_box(r, Vector3(2.4, 0.375, 1.3), Vector3(1.6, 0.75, 0.7), _mat("holz_planken", 1.0))
	_items_row(r, ["waffe_schwert", "waffe_axt", "waffe_hammer"], 1.9, 2.9, 0.75, 1.3, 0.55)
	_merchant(r, "haendler_schmied", Vector3(-0.3, 0.06, 0.5))


# =====================================================================================================
# Keller-Hoehle unter dem Steinhaus (21.12.2026, Leons Vorlage: gemuetliche Hoehlen-Stube mit
# Kerzen-Kronleuchter, Strohbett, Haengematte, Buechernischen, Faessern, Teppichen). Eigener Aufbau:
# Steintreppe links an der Wand runter, Hoehle mit unebenen Felswaenden direkt unter dem Haus.
# Koordinaten im Haus-Raum: Innenraum x ±iw/2, z ±idp/2, Haustuer vorne (+z).
# =====================================================================================================
const K_FLOOR := -3.6                 # Hoehlenboden
const K_CEIL := 0.25                  # Hoehlendecke (direkt unter dem Holzboden 0,34–0,64)
const K_TOP := 0.64                   # Fussboden oben
const K_STEPS := 15
const K_RUN := 0.42
const K_STAIR_X := [-4.5, -3.0]       # Treppe an der linken Wand
const K_STAIR_TOP_Z := 3.0            # oberste Stufe beginnt hier, es geht Richtung hinten (-z) runter
const K_HOLE_Z0 := -0.5               # Loch im Boden bis hier (danach genug Kopfhoehe unter dem Boden)
# Bettnische in der Rueckwand (21.12.2026, wie in Leons Bild: Loch im Fels ab Kniehoehe, unten Stoffdecke, darauf Stroh)
const N_CX := 1.2                     # Mitte der Nische (x)
const N_Y0 := -3.1                    # Unterkante = Kniehoehe (0,5 m ueber dem Hoehlenboden)
const N_HALF := 1.1                   # halbe Breite
const N_SIDE := 0.8                   # senkrechte Seiten bis hier ueber der Unterkante, dann Bogen
const N_ARCH := 0.7                   # Bogenhoehe
const N_DEPTH := 1.6                  # wie tief die Nische in den Fels geht


func _keller(r: Node3D, iw: float, idp: float) -> void:
	var sx0: float = K_STAIR_X[0]
	var sx1: float = K_STAIR_X[1]
	# --- Loch im Hallenboden unter dem ganzen Innenraum (Boden gehoert main.gd) ---
	var p := get_parent()
	if p != null and p.has_method("cut_market_floor"):
		var a := r.transform * Vector3(-iw / 2.0, 0, -idp / 2.0)
		var b := r.transform * Vector3(iw / 2.0, 0, idp / 2.0)
		p.cut_market_floor(minf(a.x, b.x), maxf(a.x, b.x), minf(a.z, b.z), maxf(a.z, b.z))
	var planks := _holz_mat("holz_dielen_sc.jpg", 1.2)
	var beam := _holz_mat("holz_balken_sc.jpg", 1.2)
	var beam_h := _holz_mat("holz_balken_sc_h.jpg", 1.2)
	# --- Holzboden oben mit Treppenloch (begehbar, 30 cm dick) ---
	var ft := 0.3
	var fy := K_TOP - ft / 2.0
	_box(r, Vector3(0, fy, (K_STAIR_TOP_Z + idp / 2.0) / 2.0), Vector3(iw, ft, idp / 2.0 - K_STAIR_TOP_Z), planks)
	_box(r, Vector3(0, fy, (K_HOLE_Z0 - idp / 2.0) / 2.0), Vector3(iw, ft, K_HOLE_Z0 + idp / 2.0), planks)
	_box(r, Vector3((sx1 + iw / 2.0) / 2.0, fy, (K_HOLE_Z0 + K_STAIR_TOP_Z) / 2.0), Vector3(iw / 2.0 - sx1, ft, K_STAIR_TOP_Z - K_HOLE_Z0), planks)
	# Gelaender oben um das Loch (Eingang zur Treppe vorne offen)
	var rail_h := 1.0
	for pz in [K_HOLE_Z0, (K_HOLE_Z0 + K_STAIR_TOP_Z) / 2.0, K_STAIR_TOP_Z]:
		_box(r, Vector3(sx1 + 0.05, K_TOP + rail_h / 2.0, pz), Vector3(0.12, rail_h, 0.12), beam, false)
	_box(r, Vector3(sx0 + 0.06, K_TOP + rail_h / 2.0, K_HOLE_Z0 + 0.05), Vector3(0.12, rail_h, 0.12), beam, false)
	_box(r, Vector3(sx1 + 0.05, K_TOP + rail_h, (K_HOLE_Z0 + K_STAIR_TOP_Z) / 2.0), Vector3(0.1, 0.08, K_STAIR_TOP_Z - K_HOLE_Z0 + 0.1), beam_h, false)
	_box(r, Vector3((sx0 + sx1) / 2.0, K_TOP + rail_h, K_HOLE_Z0 + 0.05), Vector3(sx1 - sx0, 0.08, 0.1), beam_h, false)
	_box(r, Vector3(sx1 + 0.05, K_TOP + rail_h * 0.5, (K_HOLE_Z0 + K_STAIR_TOP_Z) / 2.0), Vector3(0.06, 0.06, K_STAIR_TOP_Z - K_HOLE_Z0), beam_h, false)
	_box(r, Vector3((sx0 + sx1) / 2.0, K_TOP + rail_h * 0.5, K_HOLE_Z0 + 0.05), Vector3(sx1 - sx0, 0.06, 0.06), beam_h, false)
	_coll_box(r, Vector3(sx1 + 0.05, K_TOP + 0.6, (K_HOLE_Z0 + K_STAIR_TOP_Z) / 2.0), Vector3(0.12, 1.2, K_STAIR_TOP_Z - K_HOLE_Z0))
	_coll_box(r, Vector3((sx0 + sx1) / 2.0, K_TOP + 0.6, K_HOLE_Z0 + 0.05), Vector3(sx1 - sx0, 1.2, 0.12))
	# Steinrahmen unter den Lochkanten (verdeckt den Uebergang Boden -> Hoehlendecke)
	var stone := _stein_mat("stein_bloecke_gross.jpg", 2.4)
	var rim_y0 := K_CEIL - 0.45
	var rim_y1 := K_TOP - ft
	_box(r, Vector3(sx1 + 0.08, (rim_y0 + rim_y1) / 2.0, (K_HOLE_Z0 + K_STAIR_TOP_Z) / 2.0), Vector3(0.16, rim_y1 - rim_y0, K_STAIR_TOP_Z - K_HOLE_Z0 + 0.16), stone, false)
	_box(r, Vector3((sx0 + sx1) / 2.0, (rim_y0 + rim_y1) / 2.0, K_HOLE_Z0 - 0.08), Vector3(sx1 - sx0 + 0.16, rim_y1 - rim_y0, 0.16), stone, false)
	# --- Steintreppe ---
	var rise := (K_TOP - K_FLOOR) / float(K_STEPS)
	var step_mat := _stein_mat("stein_bloecke_gross.jpg", 1.6)
	for i in range(1, K_STEPS + 1):
		var ytop := K_TOP - float(i) * rise
		var za := K_STAIR_TOP_Z - float(i - 1) * K_RUN
		var zb := K_STAIR_TOP_Z - float(i) * K_RUN
		var h := ytop - K_FLOOR + 0.2
		_box(r, Vector3((sx0 + sx1) / 2.0, K_FLOOR - 0.2 + h / 2.0, (za + zb) / 2.0), Vector3(sx1 - sx0, h, za - zb + 0.01), step_mat, false)
	# unsichtbare Rampe als Lauf-Flaeche (Stufen 28 cm sind zu hoch fuer den CharacterBody)
	var z_hi := K_STAIR_TOP_Z
	var y_hi := K_TOP                # oben buendig mit dem Holzboden (sonst bleibt man an der Kante haengen)
	var z_lo := K_STAIR_TOP_Z - float(K_STEPS) * K_RUN - K_RUN * 0.5
	var y_lo := K_FLOOR
	var rlen := Vector2(z_hi - z_lo, y_hi - y_lo).length()
	var ang := atan2(y_hi - y_lo, z_hi - z_lo)
	var ramp := StaticBody3D.new()
	ramp.position = Vector3((sx0 + sx1) / 2.0, (y_hi + y_lo) / 2.0 - 0.1 / cos(ang), (z_hi + z_lo) / 2.0)
	ramp.rotation.x = -ang          # +z (oben an der Treppe) zeigt nach oben
	var rcs := CollisionShape3D.new()
	var rbs := BoxShape3D.new()
	rbs.size = Vector3(sx1 - sx0, 0.2, rlen)
	rcs.shape = rbs
	ramp.add_child(rcs)
	r.add_child(ramp)
	# Handlauf an der offenen Seite der Treppe (in der Hoehle)
	var z_bot := K_STAIR_TOP_Z - float(K_STEPS) * K_RUN
	for k in 4:
		var t := float(k) / 3.0
		var pz := lerpf(K_HOLE_Z0 - 0.3, z_bot + 0.5, t)
		var yst := K_TOP - (K_STAIR_TOP_Z - pz) / K_RUN * rise
		_box(r, Vector3(sx1 - 0.08, yst + 0.45, pz), Vector3(0.09, 0.9, 0.09), beam, false)
	var hz0 := K_HOLE_Z0 - 0.3
	var hy0 := K_TOP - (K_STAIR_TOP_Z - hz0) / K_RUN * rise + 0.9
	var hz1 := z_bot + 0.5
	var hy1 := K_TOP - (K_STAIR_TOP_Z - hz1) / K_RUN * rise + 0.9
	var hl := Vector2(hz0 - hz1, hy0 - hy1).length()
	_box(r, Vector3(sx1 - 0.08, (hy0 + hy1) / 2.0, (hz0 + hz1) / 2.0), Vector3(0.07, 0.07, hl), beam_h, false, Vector3(-atan2(hy0 - hy1, hz0 - hz1), 0, 0))
	# --- Hoehle ---
	_keller_hoehle(r, iw, idp)
	_keller_einrichtung(r, iw, idp)


func _coll_box(r: Node3D, c: Vector3, s: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = c
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = s
	cs.shape = bs
	body.add_child(cs)
	r.add_child(body)


func _fels_mat() -> StandardMaterial3D:
	if _mats.has("keller_fels"):
		return _mats["keller_fels"]
	var m := StandardMaterial3D.new()
	# 21.12.2026: Leons Wunsch – Stein im Keller in der Farbe seines Fensterbilds (dunkel-/blaugrau),
	# Moria-Felstextur umgefaerbt mit tools/keller_fels_farbe.py
	m.albedo_texture = _tex(T + "keller_fels.png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / 3.0
	m.roughness = 1.0
	_mats["keller_fels"] = m
	return m


# Umriss der Hoehle: Rechteck mit runden Ecken, links buendig mit der Treppenwand
func _keller_umriss(iw: float, idp: float) -> Array:
	var x0 := -iw / 2.0
	var x1 := iw / 2.0 - 0.1
	var z0 := -idp / 2.0 + 0.1
	var z1 := idp / 2.0 - 0.9
	var rc := 1.5
	var dense: Array = []
	var corners := [[x1 - rc, z1 - rc, 0.0], [x0 + rc, z1 - rc, PI * 0.5], [x0 + rc, z0 + rc, PI], [x1 - rc, z0 + rc, PI * 1.5]]
	for c in corners:
		for k in 13:
			var a: float = float(c[2]) + PI * 0.5 * float(k) / 12.0
			dense.append(Vector2(float(c[0]) + cos(a) * rc, float(c[1]) + sin(a) * rc))
	dense.append(dense[0])
	# gleichmaessig neu verteilen (alle ~0,3 m)
	var total := 0.0
	for i in dense.size() - 1:
		total += (dense[i + 1] - dense[i]).length()
	var n := int(total / 0.3)
	var out: Array = []
	var seg := 0
	var acc := 0.0
	for k in n:
		var target := total * float(k) / float(n)
		while seg < dense.size() - 2 and acc + (dense[seg + 1] - dense[seg]).length() < target:
			acc += (dense[seg + 1] - dense[seg]).length()
			seg += 1
		var l: float = (dense[seg + 1] - dense[seg]).length()
		var t := clampf((target - acc) / maxf(l, 0.0001), 0.0, 1.0)
		out.append(dense[seg].lerp(dense[seg + 1], t))
	return out


func _keller_hoehle(r: Node3D, iw: float, idp: float) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 2112
	noise.frequency = 0.45
	noise.fractal_octaves = 3
	var fels := _fels_mat()
	var ring := _keller_umriss(iw, idp)
	var n := ring.size()
	var cen := Vector2(0.0, -0.4)
	var rows := 16
	var y0 := K_FLOOR - 0.25
	var y1 := K_CEIL + 0.2
	var zback := -idp / 2.0 + 0.1
	# Wandstuecke vor der Bettnische: Ringpunkte auf der geraden Rueckwand nahe der Nische
	var n_idx: Array = []
	for i in n:
		var pp: Vector2 = ring[i]
		if absf(pp.y - zback) < 0.01 and absf(pp.x - N_CX) <= 1.6:
			n_idx.append(i)
	var ia: int = n_idx.min()
	var ib: int = n_idx.max()
	var k0 := 1
	var k1 := 10
	# --- Waende (zeigen nach innen, oben und unten eingezogen = rundlich) ---
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var pnt: Vector2 = ring[i]
		var tg: Vector2 = (ring[(i + 1) % n] as Vector2) - (ring[(i - 1 + n) % n] as Vector2)
		var nin := Vector2(tg.y, -tg.x).normalized()
		if nin.dot(cen - pnt) < 0.0:
			nin = -nin
		# an der Treppe glatt und senkrecht
		var w := 1.0
		if pnt.x < float(K_STAIR_X[1]) + 0.3 and pnt.y > -idp / 2.0 + 1.0:
			w = 0.0
		# um die Bettnische eben (die Nische wird genau eingepasst)
		var dn := Vector2(pnt.x - N_CX, pnt.y - zback).length()
		w = minf(w, clampf((dn - 1.8) / 1.0, 0.0, 1.0))
		for k in rows + 1:
			var y := lerpf(y0, y1, float(k) / float(rows))
			var tt := clampf((y - K_FLOOR) / (K_CEIL - K_FLOOR), 0.0, 1.0)
			var bulge := 1.0 - sin(PI * tt)
			var nz := noise.get_noise_3d(pnt.x, y * 1.3, pnt.y) * 0.5 + 0.5
			var d := w * (0.55 * pow(bulge, 1.5) + 0.45 * nz)
			var q := pnt + nin * d
			st.set_uv(Vector2(float(i), y))
			st.add_vertex(Vector3(q.x, y, q.y))
	var idx_ok := _keller_winding(ring, cen, rows)
	for i in n:
		var i2 := (i + 1) % n
		for k in rows:
			if i >= ia and i < ib and k >= k0 and k < k1:
				continue          # hier sitzt die Platte mit dem Nischen-Loch
			var a := i * (rows + 1) + k
			var b := i2 * (rows + 1) + k
			var c := i2 * (rows + 1) + k + 1
			var d2 := i * (rows + 1) + k + 1
			if idx_ok:
				st.add_index(a); st.add_index(b); st.add_index(c)
				st.add_index(a); st.add_index(c); st.add_index(d2)
			else:
				st.add_index(a); st.add_index(c); st.add_index(b)
				st.add_index(a); st.add_index(d2); st.add_index(c)
	st.generate_normals()
	var wall := MeshInstance3D.new()
	wall.mesh = st.commit()
	wall.material_override = fels
	r.add_child(wall)
	_trimesh_body(r, wall.mesh)
	var ra: Vector2 = ring[ia]
	var rb: Vector2 = ring[ib]
	_keller_nische(r, minf(ra.x, rb.x), maxf(ra.x, rb.x), lerpf(y0, y1, float(k0) / float(rows)), lerpf(y0, y1, float(k1) / float(rows)), zback, fels, noise)
	# --- Decke: Gitter mit Buckeln, Loch fuer die Treppe ---
	var step := 0.25
	var gx0 := -iw / 2.0 - 0.25
	var gz0 := -idp / 2.0 - 0.25
	var nx := int((iw + 0.5) / step) + 1
	var nzc := int((idp + 0.5) / step) + 1
	var sc := SurfaceTool.new()
	sc.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ix in nx:
		for iz in nzc:
			var x := gx0 + float(ix) * step
			var z := gz0 + float(iz) * step
			var dist_hole := maxf(maxf(float(K_STAIR_X[0]) - x, x - float(K_STAIR_X[1])), maxf(K_HOLE_Z0 - z, z - K_STAIR_TOP_Z))
			var wgt := clampf(dist_hole / 0.8, 0.0, 1.0)
			var bump := (noise.get_noise_2d(x * 0.9 + 40.0, z * 0.9) * 0.5 + 0.5)
			sc.set_uv(Vector2(x, z))
			sc.add_vertex(Vector3(x, K_CEIL - wgt * 0.55 * bump * bump, z))
	for ix in nx - 1:
		for iz in nzc - 1:
			var cx := gx0 + (float(ix) + 0.5) * step
			var cz := gz0 + (float(iz) + 0.5) * step
			if cx > float(K_STAIR_X[0]) and cx < float(K_STAIR_X[1]) and cz > K_HOLE_Z0 and cz < K_STAIR_TOP_Z:
				continue
			var a := ix * nzc + iz
			var b := (ix + 1) * nzc + iz
			var c := (ix + 1) * nzc + iz + 1
			var d3 := ix * nzc + iz + 1
			# nach unten sichtbar (Uhrzeigersinn von unten gesehen)
			sc.add_index(a); sc.add_index(c); sc.add_index(b)
			sc.add_index(a); sc.add_index(d3); sc.add_index(c)
	sc.generate_normals()
	var ceil_mi := MeshInstance3D.new()
	ceil_mi.mesh = sc.commit()
	ceil_mi.material_override = fels
	r.add_child(ceil_mi)
	# --- Boden ---
	_box(r, Vector3(0, K_FLOOR - 0.25, -0.4), Vector3(iw + 0.4, 0.5, idp + 0.4), fels)


# Umriss der Nischenoeffnung (relativ zur Mitte N_CX / N_Y0 + 0,75): unten gerade, Seiten senkrecht, oben Bogen
func _nische_innen(x: float, y: float) -> bool:
	var yr := y - N_SIDE
	if absf(x) > N_HALF or y < 0.0:
		return false
	if yr <= 0.0:
		return true
	return (x / N_HALF) * (x / N_HALF) + (yr / N_ARCH) * (yr / N_ARCH) <= 1.0


func _keller_nische(r: Node3D, px0: float, px1: float, py0: float, py1: float, zb: float, fels: Material, noise: FastNoiseLite) -> void:
	var cyr := 0.75                       # Strahlen-Mitte ueber der Unterkante
	# Winkel: gleichmaessig + die 4 Ecken der Platte
	var angs: Array = []
	for k in 56:
		angs.append(TAU * float(k) / 56.0)
	var cxw := N_CX
	var cyw := N_Y0 + cyr
	for c in [Vector2(px0, py0), Vector2(px1, py0), Vector2(px1, py1), Vector2(px0, py1)]:
		angs.append(fposmod(atan2(c.y - cyw, c.x - cxw), TAU))
	angs.sort()
	var hole: Array = []
	var rect: Array = []
	for a in angs:
		var d := Vector2(cos(a), sin(a))
		var lo := 0.0
		var hi := 3.0
		for it in 24:
			var m := (lo + hi) * 0.5
			if _nische_innen(d.x * m, cyr + d.y * m):
				lo = m
			else:
				hi = m
		hole.append(Vector2(cxw, cyw) + d * lo)
		# Schnitt des Strahls mit dem Plattenrand
		var tx := INF
		var ty := INF
		if absf(d.x) > 0.00001:
			tx = ((px1 if d.x > 0.0 else px0) - cxw) / d.x
		if absf(d.y) > 0.00001:
			ty = ((py1 if d.y > 0.0 else py0) - cyw) / d.y
		rect.append(Vector2(cxw, cyw) + d * minf(tx, ty))
	var na := angs.size()
	# Platte (Wand vor der Nische), zeigt in die Hoehle (+z)
	var sp := SurfaceTool.new()
	sp.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nz := Vector3(0, 0, 1)
	for k in na:
		var h0: Vector2 = hole[k]
		var h1: Vector2 = hole[(k + 1) % na]
		var b0: Vector2 = rect[k]
		var b1: Vector2 = rect[(k + 1) % na]
		_tri(sp, Vector3(h0.x, h0.y, zb), Vector3(b0.x, b0.y, zb), Vector3(b1.x, b1.y, zb), nz)
		_tri(sp, Vector3(h0.x, h0.y, zb), Vector3(b1.x, b1.y, zb), Vector3(h1.x, h1.y, zb), nz)
	var plate := MeshInstance3D.new()
	plate.mesh = sp.commit()
	plate.material_override = fels
	r.add_child(plate)
	_trimesh_body(r, plate.mesh)
	# Roehre nach hinten in den Fels (zeigt nach innen), hinten zu
	var J := 6
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ctr := Vector2(cxw, cyw)
	for k in na:
		var h: Vector2 = hole[k]
		var dir := (h - ctr).normalized()
		var flat := h.y < N_Y0 + 0.02
		for j in J + 1:
			var t := float(j) / float(J)
			var z := zb - N_DEPTH * t
			var off := 0.0 if flat else 0.14 * pow(t, 0.7) * (noise.get_noise_3d(h.x * 2.0, h.y * 2.0, z * 2.0) * 0.5 + 0.5)
			var q := h + dir * off
			st.add_vertex(Vector3(q.x, q.y, z))
	var a0: Vector2 = hole[0]
	var a1: Vector2 = hole[1]
	var ta := Vector3(a0.x, a0.y, zb)
	var tb := Vector3(a1.x, a1.y, zb)
	var tc := Vector3(a1.x, a1.y, zb - 0.1)
	var inward := Vector3(ctr.x - a0.x, ctr.y - a0.y, 0)
	var ok := (tb - ta).cross(tc - ta).dot(inward) < 0.0
	for k in na:
		var k2 := (k + 1) % na
		for j in J:
			var p0 := k * (J + 1) + j
			var p1 := k2 * (J + 1) + j
			var p2 := k2 * (J + 1) + j + 1
			var p3 := k * (J + 1) + j + 1
			if ok:
				st.add_index(p0); st.add_index(p1); st.add_index(p2)
				st.add_index(p0); st.add_index(p2); st.add_index(p3)
			else:
				st.add_index(p0); st.add_index(p2); st.add_index(p1)
				st.add_index(p0); st.add_index(p3); st.add_index(p2)
	st.generate_normals()
	var tube := MeshInstance3D.new()
	tube.mesh = st.commit()
	tube.material_override = fels
	r.add_child(tube)
	_trimesh_body(r, tube.mesh)
	# Rueckwand der Nische
	var sc := SurfaceTool.new()
	sc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var zbk := zb - N_DEPTH - 0.02
	for k in na:
		var h0: Vector2 = hole[k]
		var h1: Vector2 = hole[(k + 1) % na]
		_tri(sc, Vector3(ctr.x, ctr.y, zbk - 0.08), Vector3(h0.x, h0.y, zbk), Vector3(h1.x, h1.y, zbk), nz)
	var cap := MeshInstance3D.new()
	cap.mesh = sc.commit()
	cap.material_override = fels
	r.add_child(cap)


# Reihenfolge der Dreiecke so, dass die Waende nach innen zeigen (Godot: Uhrzeigersinn = vorne)
func _keller_winding(ring: Array, cen: Vector2, rows: int) -> bool:
	var p0: Vector2 = ring[0]
	var p1: Vector2 = ring[1]
	var a := Vector3(p0.x, 0, p0.y)
	var b := Vector3(p1.x, 0, p1.y)
	var c := Vector3(p1.x, 1, p1.y)
	var inward := Vector3(cen.x - p0.x, 0, cen.y - p0.y)
	return (b - a).cross(c - a).dot(inward) < 0.0


func _trimesh_body(r: Node3D, mesh: Mesh) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	r.add_child(body)


func _stoff_tex(c1: Color, c2: Color, freq: float, stretch: float = 1.0, size: int = 64) -> NoiseTexture2D:
	var nt := NoiseTexture2D.new()
	nt.width = size
	nt.height = size
	nt.seamless = true
	var fn := FastNoiseLite.new()
	fn.frequency = freq
	fn.seed = int(c1.r * 1000.0 + c2.g * 100.0)
	if stretch != 1.0:
		fn.domain_warp_enabled = false
	nt.noise = fn
	var g := Gradient.new()
	g.set_color(0, c1)
	g.set_color(1, c2)
	nt.color_ramp = g
	return nt


func _stoff_mat(c1: Color, c2: Color, freq: float = 0.12, tile: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _stoff_tex(c1, c2, freq)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE / tile
	m.roughness = 1.0
	return m


func _kerze(r: Node3D, pos: Vector3, h: float = 0.16, with_light: bool = false, energy: float = 0.5) -> void:
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color(0.95, 0.88, 0.7)
	wax.emission_enabled = true
	wax.emission = Color(0.6, 0.35, 0.12)
	wax.emission_energy_multiplier = 0.25
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.04
	cm.height = h
	cm.radial_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = wax
	mi.position = pos + Vector3(0, h / 2.0, 0)
	r.add_child(mi)
	var fl := StandardMaterial3D.new()
	fl.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fl.albedo_color = Color(1.0, 0.75, 0.3)
	var sm := SphereMesh.new()
	sm.radius = 0.025
	sm.height = 0.08
	var f := MeshInstance3D.new()
	f.mesh = sm
	f.material_override = fl
	f.position = pos + Vector3(0, h + 0.04, 0)
	r.add_child(f)
	if with_light:
		var l := OmniLight3D.new()
		l.position = pos + Vector3(0, h + 0.15, 0)
		l.light_color = Color(1.0, 0.62, 0.3)
		l.light_energy = energy
		l.omni_range = 2.8
		r.add_child(l)
		_flicker.append([l, energy, randf() * 10.0])


func _keller_einrichtung(r: Node3D, iw: float, idp: float) -> void:
	var planks := _holz_mat("holz_dielen_sc_h.jpg", 1.2)
	var beam := _holz_mat("holz_balken_sc.jpg", 1.0)
	var beam_h := _holz_mat("holz_balken_sc_h.jpg", 1.0)
	var fl := K_FLOOR
	var sx1: float = K_STAIR_X[1]
	# Holzdielen in der Mitte
	_box(r, Vector3(0.6, fl + 0.02, -0.6), Vector3(6.2, 0.04, 7.0), planks, false)
	# Teppiche: grosses Fell + Strohmatte
	var fell := _stoff_mat(Color(0.32, 0.24, 0.17), Color(0.62, 0.5, 0.36), 0.18, 0.8)
	_box(r, Vector3(0.6, fl + 0.05, -0.2), Vector3(3.0, 0.03, 2.2), fell, false)
	var stroh := _stoff_mat(Color(0.55, 0.42, 0.2), Color(0.85, 0.72, 0.4), 0.25, 0.6)
	_box(r, Vector3(1.2, fl + 0.05, -4.0), Vector3(1.6, 0.03, 0.8), stroh, false)
	# --- Kronleuchter aus einem Wagenrad mit Kerzen ---
	var kc := Vector3(0.6, -1.05, -0.4)
	var tm := TorusMesh.new()
	tm.inner_radius = 0.62
	tm.outer_radius = 0.72
	tm.rings = 24
	var wheel := MeshInstance3D.new()
	wheel.mesh = tm
	wheel.material_override = beam
	wheel.position = kc
	r.add_child(wheel)
	for k in 3:
		var a := PI * float(k) / 3.0
		_box(r, kc, Vector3(1.3, 0.05, 0.06), beam, false, Vector3(0, a, 0))
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.12, 0.11, 0.1)
	iron.metallic = 0.6
	iron.roughness = 0.6
	for k in 3:
		var a := TAU * float(k) / 3.0 + 0.3
		var top := Vector3(0.6, K_CEIL - 0.1, -0.4)
		var bot := kc + Vector3(cos(a) * 0.67, 0, sin(a) * 0.67)
		var mid := (top + bot) / 2.0
		var dv := top - bot
		var ch := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.012
		cyl.bottom_radius = 0.012
		cyl.height = dv.length()
		ch.mesh = cyl
		ch.material_override = iron
		r.add_child(ch)
		ch.look_at_from_position(mid, mid + dv, Vector3.FORWARD if absf(dv.normalized().y) > 0.99 else Vector3.UP)
		ch.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	for k in 10:
		var a := TAU * float(k) / 10.0
		_kerze(r, kc + Vector3(cos(a) * 0.67, 0.04, sin(a) * 0.67), 0.12 + 0.06 * float(k % 3) / 2.0)
	var kl := OmniLight3D.new()
	kl.position = kc + Vector3(0, 0.15, 0)
	kl.light_color = Color(1.0, 0.66, 0.34)
	kl.light_energy = 2.4
	kl.omni_range = 9.0
	kl.shadow_enabled = true
	r.add_child(kl)
	_flicker.append([kl, 2.4, 1.1])
	# --- Bett in der Nische der Rueckwand: unten Stoffdecke, darauf Stroh ---
	var zb := -idp / 2.0 + 0.1
	var ny0 := N_Y0
	var decke_mat := _stoff_mat(Color(0.42, 0.2, 0.1), Color(0.62, 0.34, 0.16), 0.22, 0.6)
	_box(r, Vector3(N_CX, ny0 + 0.02, zb - N_DEPTH / 2.0 + 0.02), Vector3(N_HALF * 2.0 - 0.02, 0.04, N_DEPTH), decke_mat, false)
	_box(r, Vector3(N_CX, ny0 - 0.17, zb + 0.025), Vector3(N_HALF * 2.0 - 0.25, 0.38, 0.03), decke_mat, false, Vector3(-0.08, 0, 0))   # haengt vorne ueber die Kante
	_box(r, Vector3(N_CX, ny0 + 0.14, zb - N_DEPTH / 2.0 + 0.05), Vector3(N_HALF * 2.0 - 0.2, 0.2, N_DEPTH - 0.25), stroh, false)
	for k in 9:
		var tuft := _box(r, Vector3(N_CX - 0.85 + 0.21 * float(k), ny0 + 0.25 + 0.02 * sin(float(k) * 3.0), zb - 0.75 + 0.45 * sin(float(k) * 2.3)), Vector3(0.38, 0.05, 0.22), stroh, false)
		tuft.rotation = Vector3(0.1 * sin(float(k)), float(k) * 0.8, 0.12 * cos(float(k) * 1.7))
	for k in 4:
		var tuft2 := _box(r, Vector3(N_CX - 0.6 + 0.4 * float(k), ny0 + 0.16, zb + 0.02), Vector3(0.3, 0.03, 0.12), stroh, false)
		tuft2.rotation = Vector3(-0.5, float(k) * 0.9, 0)
	var kissen_mat := _stoff_mat(Color(0.45, 0.16, 0.08), Color(0.7, 0.32, 0.14), 0.2, 0.5)
	for kp in [Vector3(-0.72, 0.33, -0.55), Vector3(-0.55, 0.36, -1.05)]:
		var pm := SphereMesh.new()
		pm.radius = 0.28
		pm.height = 0.28
		var pmi := MeshInstance3D.new()
		pmi.mesh = pm
		pmi.material_override = kissen_mat
		pmi.position = Vector3(N_CX, ny0, zb) + kp
		pmi.scale = Vector3(1.0, 0.65, 1.25)
		pmi.rotation.y = kp.z
		r.add_child(pmi)
	# Kerzenbord und Bild an der Rueckwand der Nische
	var nb := zb - N_DEPTH
	_box(r, Vector3(N_CX + 0.2, ny0 + 0.55, nb + 0.12), Vector3(1.2, 0.05, 0.22), _stein_mat("stein_bloecke_gross.jpg", 1.2), false)
	for k in 4:
		_kerze(r, Vector3(N_CX - 0.25 + 0.3 * float(k), ny0 + 0.575, nb + 0.12 + 0.04 * float(k % 2)), 0.1 + 0.06 * float((k * 7) % 3), k == 1, 0.8)
	var bildh := Node3D.new()
	bildh.position = Vector3(N_CX + 0.2, ny0 + 1.05, nb + 0.03)
	bildh.rotation.y = -PI / 2.0
	r.add_child(bildh)
	_bild(bildh, Vector3.ZERO, Vector2(0.75, 0.42), 1)
	# Kerzen neben dem Bett auf einer Kiste
	var kk := Vector3(3.7, fl, -2.0)
	_box(r, kk + Vector3(0, 0.3, 0), Vector3(0.55, 0.6, 0.5), beam_h)
	_kerze(r, kk + Vector3(-0.1, 0.6, -0.05), 0.22, true, 0.7)
	_kerze(r, kk + Vector3(0.08, 0.6, 0.08), 0.14)
	_kerze(r, kk + Vector3(0.12, 0.6, -0.12), 0.3)
	# --- Haengematte zwischen zwei Balken ueber dem Fell ---
	var pa := Vector3(-2.6, fl, -4.2)
	var pb := Vector3(-0.35, fl, -4.3)
	for pp in [pa, pb]:
		_box(r, pp + Vector3(0, (K_CEIL - fl) / 2.0, 0), Vector3(0.22, K_CEIL - fl, 0.22), beam)
	var ha := pa + Vector3(0.25, 2.15, 0)
	var hb := pb + Vector3(-0.25, 2.15, 0)
	var hm := SurfaceTool.new()
	hm.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 16
	var across := 6
	var side := Vector3(0, 0, 1)
	for i in seg + 1:
		var s := float(i) / float(seg)
		var ctr := ha.lerp(hb, s) + Vector3(0, -0.75 * 4.0 * s * (1.0 - s), 0)
		var half := 0.42 * sin(PI * clampf(s * 1.1 - 0.05, 0.0, 1.0)) + 0.03
		for j in across + 1:
			var u := lerpf(-1.0, 1.0, float(j) / float(across))
			hm.set_uv(Vector2(s * 4.0, u))
			hm.add_vertex(ctr + side * (u * half) + Vector3(0, 0.18 * u * u * half / 0.45, 0))
	for i in seg:
		for j in across:
			var a := i * (across + 1) + j
			var b := (i + 1) * (across + 1) + j
			hm.add_index(a); hm.add_index(b); hm.add_index(b + 1)
			hm.add_index(a); hm.add_index(b + 1); hm.add_index(a + 1)
	hm.generate_normals()
	var netz := _stoff_mat(Color(0.5, 0.36, 0.2), Color(0.78, 0.62, 0.4), 0.5, 0.4)
	netz.uv1_triplanar = false
	netz.cull_mode = BaseMaterial3D.CULL_DISABLED
	var hmi := MeshInstance3D.new()
	hmi.mesh = hm.commit()
	hmi.material_override = netz
	r.add_child(hmi)
	for e in [[ha, pa + Vector3(0.11, 2.35, 0)], [hb, pb + Vector3(-0.11, 2.35, 0)]]:
		var ea: Vector3 = e[0]
		var eb: Vector3 = e[1]
		var dv := eb - ea
		var rope := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.015
		cyl.bottom_radius = 0.015
		cyl.height = dv.length()
		rope.mesh = cyl
		rope.material_override = netz
		r.add_child(rope)
		rope.look_at_from_position((ea + eb) / 2.0, eb, Vector3.UP)
		rope.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	# --- Buecherregal an der rechten Wand ---
	var rc := Vector3(3.45, fl, 0.3)
	_box(r, rc + Vector3(0, 1.0, 0), Vector3(0.4, 2.0, 1.6), beam, true)
	var buch_farben := [Color(0.45, 0.12, 0.1), Color(0.15, 0.28, 0.18), Color(0.16, 0.2, 0.38), Color(0.5, 0.36, 0.18), Color(0.32, 0.18, 0.28), Color(0.6, 0.5, 0.3)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for sh in 3:
		var yb := 0.35 + 0.58 * float(sh)
		_box(r, rc + Vector3(-0.22, yb, 0), Vector3(0.06, 0.04, 1.5), planks, false)
		var zc := -0.68
		while zc < 0.65:
			var bw := rng.randf_range(0.05, 0.09)
			var bh := rng.randf_range(0.2, 0.32)
			var bm := StandardMaterial3D.new()
			bm.albedo_color = buch_farben[rng.randi() % buch_farben.size()]
			bm.roughness = 0.8
			var lean := 0.0 if rng.randf() > 0.15 else 0.18
			_box(r, rc + Vector3(-0.26, yb + 0.02 + bh / 2.0, zc + bw / 2.0), Vector3(0.22, bh, bw), bm, false, Vector3(lean, 0, 0))
			zc += bw + 0.01
			if rng.randf() < 0.1:
				zc += 0.12
	_kerze(r, rc + Vector3(-0.25, 2.0, 0.5), 0.18, true, 0.45)
	# --- Faesser, Korb, Sitzkissen, Beistelltisch ---
	_barrel(r, Vector3(3.3, fl, 2.6))
	_barrel(r, Vector3(2.6, fl, 3.3))
	var korb := _stoff_mat(Color(0.42, 0.3, 0.14), Color(0.66, 0.5, 0.26), 0.6, 0.3)
	var km := CylinderMesh.new()
	km.top_radius = 0.3
	km.bottom_radius = 0.24
	km.height = 0.32
	var kmi := MeshInstance3D.new()
	kmi.mesh = km
	kmi.material_override = korb
	kmi.position = Vector3(3.4, fl + 0.16, 1.6)
	r.add_child(kmi)
	var pouf := _stoff_mat(Color(0.5, 0.4, 0.28), Color(0.7, 0.58, 0.42), 0.25, 0.5)
	for pp in [Vector3(-0.4, fl + 0.2, 1.0), Vector3(1.8, fl + 0.2, 1.3)]:
		var sm := SphereMesh.new()
		sm.radius = 0.38
		sm.height = 0.42
		var smi := MeshInstance3D.new()
		smi.mesh = sm
		smi.material_override = pouf
		smi.position = pp
		r.add_child(smi)
		_coll_box(r, pp, Vector3(0.6, 0.4, 0.6))
	# Beistelltisch mit Buecherstapel und Kerze
	var tc := Vector3(-1.9, fl, 2.6)
	_box(r, tc + Vector3(0, 0.62, 0), Vector3(0.7, 0.06, 0.6), planks)
	for lx in [-0.28, 0.28]:
		for lz in [-0.23, 0.23]:
			_box(r, tc + Vector3(lx, 0.3, lz), Vector3(0.06, 0.6, 0.06), beam, false)
	for k in 3:
		var bm2 := StandardMaterial3D.new()
		bm2.albedo_color = buch_farben[(k * 2) % buch_farben.size()]
		_box(r, tc + Vector3(-0.1, 0.69 + 0.06 * float(k), 0), Vector3(0.32, 0.06, 0.24), bm2, false, Vector3(0, 0.3 * float(k), 0))
	_kerze(r, tc + Vector3(0.2, 0.65, 0.1), 0.2, true, 0.5)
	# --- an der Treppenwand (glatte Steinseite): Kerzennischen und zwei Bilder ---
	for nz in [-0.4, 1.9]:
		var ny := fl + 1.25
		_box(r, Vector3(sx1 + 0.1, ny, nz), Vector3(0.22, 0.06, 0.5), _stein_mat("stein_bloecke_gross.jpg", 1.2), false)
		_kerze(r, Vector3(sx1 + 0.12, ny + 0.03, nz - 0.1), 0.18, true, 0.4)
		_kerze(r, Vector3(sx1 + 0.12, ny + 0.03, nz + 0.12), 0.11)
	_bild(r, Vector3(sx1 + 0.03, fl + 1.95, 0.75), Vector2(0.7, 0.5), 1)
	_bild(r, Vector3(sx1 + 0.03, fl + 1.5, -1.3), Vector2(0.4, 0.5), 2)


# kleines selbst gemaltes Pixelbild (Berge mit Sonne) im Holzrahmen, an einer Flaeche die nach +x zeigt
func _bild(r: Node3D, pos: Vector3, size: Vector2, motiv: int) -> void:
	var w := 32
	var h := int(32.0 * size.y / size.x)
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = motiv * 13
	for y in h:
		for x in w:
			var t := float(y) / float(h)
			var sky := Color(0.85, 0.55, 0.3).lerp(Color(0.35, 0.3, 0.45), 1.0 - t) if motiv == 1 else Color(0.5, 0.62, 0.7).lerp(Color(0.25, 0.35, 0.5), 1.0 - t)
			img.set_pixel(x, y, sky)
	var sun := Vector2(w * 0.7, h * 0.35)
	for y in h:
		for x in w:
			if Vector2(x, y).distance_to(sun) < 3.2:
				img.set_pixel(x, y, Color(1.0, 0.85, 0.5))
	var far := []
	var near := []
	for x in w:
		far.append(h * 0.45 + sin(x * 0.35 + motiv) * h * 0.12 + rng.randf() * 1.2)
		near.append(h * 0.65 + sin(x * 0.21 + 2.0 * motiv) * h * 0.1 + rng.randf() * 1.0)
	for x in w:
		for y in h:
			if y > float(far[x]):
				img.set_pixel(x, y, Color(0.32, 0.3, 0.38))
			if y > float(near[x]):
				img.set_pixel(x, y, Color(0.2, 0.26, 0.18) if motiv == 2 else Color(0.28, 0.2, 0.16))
	var tex := ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = pos + Vector3(0.025, 0, 0)
	mi.rotation.y = PI / 2.0
	r.add_child(mi)
	var frame := _holz_mat("holz_balken_sc_h.jpg", 0.5)
	var fw := 0.05
	_box(r, pos + Vector3(0.01, size.y / 2.0 + fw / 2.0, 0), Vector3(0.04, fw, size.x + 2.0 * fw), frame, false)
	_box(r, pos + Vector3(0.01, -size.y / 2.0 - fw / 2.0, 0), Vector3(0.04, fw, size.x + 2.0 * fw), frame, false)
	_box(r, pos + Vector3(0.01, 0, size.x / 2.0 + fw / 2.0), Vector3(0.04, size.y, fw), frame, false)
	_box(r, pos + Vector3(0.01, 0, -size.x / 2.0 - fw / 2.0), Vector3(0.04, size.y, fw), frame, false)
