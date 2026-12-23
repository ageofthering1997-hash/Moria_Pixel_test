extends Node3D
## Baut eine grosse dunkle Moria-Testhalle komplett per Code:
## Boden (Pixel-Textur, nahtlos gekachelt), Waende, zwei Saeulenreihen,
## blaue Kristall-Lichter und eine Spielfigur mit Third-Person-Kamera.

# --- Einstellungen zum Anpassen -------------------------------------------
# Welche Boden-Textur benutzt wird (Dateien liegen im Ordner textures/):
const FLOOR_TEXTURE := "res://textures/boden_b_kante.png"
# Wie viele Meter eine Textur-Kachel in der Welt deckt (kleiner = feinere Pixel):
const TILE_METERS := 2.0
# Grosse der Halle in Metern (X = Breite, Y = Laenge):
const HALL_SIZE := Vector2(40.0, 120.0)
const FLOOR_MARGIN := 4.0   # Boden ragt so viel ueber die Hallenkante (unter die Waende)
const PILLAR_HEIGHT := 26.0   # Zielhoehe; das FBX wird automatisch skaliert
const PILLAR_SPACING := 14.0
const PILLAR_X := 10.0
const PILLAR_MESH := "res://models/sm_dw_pillar_a.fbx"
const PILLAR_TEXTURE := "res://textures/saeule_stein_pixel.png"   # Alternativen: saeule_obsidian_pixel.png, saeule_obsidian.png, saeule_erebor.png
const PILLAR_TEX_SCALE := 0.3      # Kachel ca. 3,3 m
const PILLAR_BRIGHTNESS := 1.35
const PILLAR_LINES := true          # helle Kantenlinie auf den Stufen (nur Farbe, das Modell bleibt unveraendert)
const PILLAR_LINE_WIDTH := 0.07     # Breite der Linie in Metern
const PILLAR_LINE_GAIN := 1.55      # wie viel heller die Linie ist (1.0 = unsichtbar, 2.0 = sehr hell)
const PILLAR_EDGE_SHADER := """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float brightness = 1.0;
uniform float tex_scale = 0.3;
uniform float line_width = 0.05;
uniform float line_gain = 1.5;
varying vec3 tri_pos;
varying vec3 tri_nrm;
varying vec3 edge_d;
varying flat vec2 edge_info;

void vertex() {
	tri_pos = VERTEX * tex_scale;
	tri_nrm = abs(NORMAL);
	edge_d = COLOR.rgb;
	edge_info = UV2;
}

void fragment() {
	vec3 bl = tri_nrm / max(tri_nrm.x + tri_nrm.y + tri_nrm.z, 0.0001);
	vec3 c = texture(albedo_tex, tri_pos.yz).rgb * bl.x
		+ texture(albedo_tex, tri_pos.xz).rgb * bl.y
		+ texture(albedo_tex, tri_pos.xy).rgb * bl.z;
	float fl = floor(edge_info.x + 0.5);
	bool b0 = mod(fl, 2.0) >= 1.0;
	bool b1 = mod(floor(fl / 2.0), 2.0) >= 1.0;
	bool b2 = fl >= 4.0;
	bool on_line = (b0 && edge_d.r < line_width) || (b1 && edge_d.g < line_width) || (b2 && edge_d.b < line_width);
	if (on_line && edge_info.y > 0.5) {
		c *= line_gain;
	}
	ALBEDO = c * brightness;
	ROUGHNESS = 0.95;
}
"""
const PILLAR_WIDTH := 6.6     # Fallbackbreite fuer Bounds und Kollision (Meter)
# Felswand: Stuecke aus den umgewandelten Cave-Modellen (models/fels_a.obj, fels_b.obj)
const ROCK_A := "res://models/fels_a.obj"   # 10.3 m breit, 13.2 m hoch (Originalgroesse)
const ROCK_B := "res://models/fels_b.obj"   # 8.1 m breit, 15.4 m hoch
const ROCK_TEXTURE := "res://textures/osttor_fels.png"   # Moria-Felstextur aus dem Spiel (vorher saeule_stein.png)
const ROCK_BRIGHTNESS := 1.3
const WALL_H := 30.0          # Hoehe der Felswand in Metern
const ROCK_DEPTH := 0.7       # 1.0 = Originaltiefe, kleiner = flacher
const ROCK_OVERLAP := 1.5     # Ueberlappung der Stuecke in Metern
const ROCK_SINK := 2.5        # so tief stehen die Felsstuecke im Boden (keine Luecke unten)
# ---------------------------------------------------------------------------

var _stone_material: StandardMaterial3D
var _pillar_material: StandardMaterial3D
var _pillar_source: Resource
var _pillar_edge_material: ShaderMaterial
var _line_mesh_cache: Dictionary = {}
var _pillar_world_width: float = PILLAR_WIDTH
var _rock_material: StandardMaterial3D
var _rock_meshes: Array[Mesh] = []
var _rock_scales: Array[float] = []


func _ready() -> void:
	_stone_material = StandardMaterial3D.new()
	_stone_material.albedo_color = Color(0.24, 0.25, 0.27)  # dunkelgrau, nicht zu dunkel
	_stone_material.roughness = 0.95

	# Saeulen-Material: Pixel-Steintextur, "triplanar" = wird von allen Seiten
	# auf das Modell projiziert, daher keine UV-Karte noetig.
	_pillar_material = StandardMaterial3D.new()
	var pillar_tex = _load_tex(PILLAR_TEXTURE)
	_pillar_material.albedo_texture = pillar_tex
	_pillar_material.albedo_color = Color(PILLAR_BRIGHTNESS, PILLAR_BRIGHTNESS, PILLAR_BRIGHTNESS)
	_pillar_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_pillar_material.uv1_triplanar = true
	_pillar_material.uv1_scale = Vector3(PILLAR_TEX_SCALE, PILLAR_TEX_SCALE, PILLAR_TEX_SCALE)
	_pillar_material.roughness = 0.95
	_pillar_source = load(PILLAR_MESH)
	# Kantenlinien: gleiche Textur, Shader hellt nur die Stufenkanten leicht auf
	var edge_shader := Shader.new()
	edge_shader.code = PILLAR_EDGE_SHADER
	_pillar_edge_material = ShaderMaterial.new()
	_pillar_edge_material.shader = edge_shader
	_pillar_edge_material.set_shader_parameter("albedo_tex", pillar_tex)
	_pillar_edge_material.set_shader_parameter("brightness", PILLAR_BRIGHTNESS)
	_pillar_edge_material.set_shader_parameter("tex_scale", PILLAR_TEX_SCALE)
	_pillar_edge_material.set_shader_parameter("line_gain", PILLAR_LINE_GAIN)

	# Felswand-Material: dunkelgrauer Stein, von allen Seiten projiziert (4 m pro Kachel)
	_rock_material = StandardMaterial3D.new()
	_rock_material.albedo_texture = _load_tex(ROCK_TEXTURE)
	_rock_material.albedo_color = Color(ROCK_BRIGHTNESS, ROCK_BRIGHTNESS, ROCK_BRIGHTNESS)
	_rock_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	_rock_material.uv1_triplanar = true
	_rock_material.uv1_scale = Vector3(0.2, 0.2, 0.2)   # Felstextur: eine Kachel ca. 5 Modell-Einheiten (an den Felsen ca. 12 m)
	_rock_material.roughness = 0.95
	_rock_material.cull_mode = BaseMaterial3D.CULL_DISABLED   # von beiden Seiten sichtbar, kein Durchsehen
	_rock_meshes.append(load(ROCK_A))
	_rock_meshes.append(load(ROCK_B))
	# Skalierung, damit jedes Stueck genau WALL_H hoch wird
	_rock_scales.append((WALL_H + ROCK_SINK) / 13.17)
	_rock_scales.append((WALL_H + ROCK_SINK) / 15.37)

	_setup_environment()
	_build_floor()
	_build_walls()
	_add_osttor()                       # Tor am Ende der Halle
	_add_osttor(-OSTTOR_Z, PI)          # gleiches Tor auf der Startseite, gedreht
	_build_ceiling()
	_build_pillars()
	_build_far_gate_glow()
	#_build_next_room()   # kleiner Raum mit Saeulen - ersetzt durch die Markthalle (17.12.2026)
	_build_market_hall()
	_build_outdoor()
	_fill_around_tunnel(1.0)
	_fill_around_tunnel(-1.0)
	# Alte Figuren (Goblin 3D, 2D-Ork, Ritter, 3D-Ork) sind entfernt, der Code dafuer ist noch da.
	# Ork aus Sprite-Koerperteilen auf einem Skelett (Aufbau wie bei EthrA)
	#_add_ork48(Vector3(-6.0, 0.0, 34.0), Vector3(6.0, 0.0, 34.0))   # (11.12.2026 entfernt, ersetzt durch den neuen Ork)   # neuer Ork (SpriteCook, 8 Richtungen), laeuft quer durch die Halle hin und her
	#_add_ork48(Vector3(8.0, 0.0, 26.0), Vector3.INF, ORK_AXT_DIR, true)   # (11.12.2026 entfernt, ersetzt durch den neuen Ork)   # boeser Ork zum Testen: dreht sich zum Spieler und kommt auf ihn zu
	_add_ork48(Vector3(-6.0, 0.0, 30.0), Vector3(6.0, 0.0, 30.0), ORK_LIEB_DIR, false, ORK_LIEB_SC, 0.7)   # lieber Ork im EthrA-Look, laeuft hin und her
	_spawn_player()


# Laedt ein Bild auch dann, wenn Godot es noch nicht importiert hat (direkt von der Festplatte)
func _load_tex(path: String) -> Texture2D:
	var tex = load(path)
	if tex != null:
		return tex as Texture2D
	var img := Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null or img.is_empty():
		push_error("Textur nicht gefunden: " + path)
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _setup_environment() -> void:
	var env := Environment.new()
	# Himmel (nur draussen sichtbar, die Halle ist rundum geschlossen)
	# Winternacht (17.12.2026): dunkelblauer Himmel statt Tageshimmel
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.005, 0.015, 0.05)
	sky_mat.sky_horizon_color = Color(0.03, 0.09, 0.22)
	sky_mat.ground_horizon_color = Color(0.03, 0.09, 0.22)
	sky_mat.ground_bottom_color = Color(0.01, 0.03, 0.08)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = _night_sky_material()     # 19.12.: Mond + ziehende Wolken (vorher sky_mat)
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	sky.radiance_size = Sky.RADIANCE_SIZE_256      # Echtzeit-Himmel braucht 256
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.30, 0.36, 0.46)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.04, 0.06, 0.09)
	env.fog_density = 0.004
	env.fog_sky_affect = 0.0
	# Dunst fuer die blauen Lichter draussen (Dichte und Leuchten werden in _update_winter je nach Ort gesetzt)
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color(0.4, 0.6, 1.0)
	env.volumetric_fog_length = 48.0
	env.glow_enabled = true
	env.glow_intensity = 0.0
	env.glow_bloom = 0.05
	_env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# Mond statt Sonne (Winternacht, blau); wirft Schatten, deshalb bleibt es in der geschlossenen Halle dunkel
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 25.0, 0.0)
	sun.rotation_degrees = Vector3(-30.0, 25.0, 0.0)   # tiefer Mond: Schneehubbel werfen Licht und Schatten
	sun.basis = Basis.looking_at(-MOON_DIR.normalized())   # 19.12.: Licht kommt vom sichtbaren Mond ueber dem Abhang
	sun.light_color = Color(0.3, 0.5, 1.0)
	sun.light_energy = 0.4
	sun.light_volumetric_fog_energy = 0.4
	_sun = sun
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	add_child(sun)


func _build_floor() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = load(FLOOR_TEXTURE)
	# Nearest = harte Pixel, nichts wird weichgezeichnet.
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var floor_size := HALL_SIZE + Vector2(FLOOR_MARGIN * 2.0, FLOOR_MARGIN * 2.0)
	mat.uv1_scale = Vector3(floor_size.x / TILE_METERS, floor_size.y / TILE_METERS, 1.0)
	mat.roughness = 0.9

	var mesh := PlaneMesh.new()
	mesh.size = floor_size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)

	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(floor_size.x, 1.0, floor_size.y)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = -0.5
	body.add_child(col)
	add_child(body)


func _add_box(size: Vector3, pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _stone_material
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)


func _build_walls() -> void:
	# Linke/rechte Wand und Stirnwaende; Vorderseite zeigt jeweils in die Halle.
	_add_rock_line(Vector3(-HALL_SIZE.x / 2.0, 0.0, 0.0), deg_to_rad(90.0), HALL_SIZE.y)
	_add_rock_line(Vector3(HALL_SIZE.x / 2.0, 0.0, 0.0), deg_to_rad(-90.0), HALL_SIZE.y)
	# Stirnwaende mit Oeffnung fuer die Durchgaenge der Tore
	_add_rock_wall_gap(Vector3(0.0, 0.0, -HALL_SIZE.y / 2.0), 0.0, HALL_SIZE.x, GAP_W)
	_add_rock_wall_gap(Vector3(0.0, 0.0, HALL_SIZE.y / 2.0), PI, HALL_SIZE.x, GAP_W)


# hole_min/hole_max (Welt-Koordinaten): Bereich, der aus der Felswand ausgeschnitten wird (Sicht und Kollision)
func _add_rock_line(origin: Vector3, rot_y: float, length: float, height_mul: float = 1.0, box_extra: float = 4.0, hole_min: Vector3 = Vector3.ZERO, hole_max: Vector3 = Vector3.ZERO, mat: Material = null) -> void:
	var root := Node3D.new()
	root.position = origin
	root.rotation.y = rot_y
	add_child(root)
	if mat == null:
		mat = _rock_material
	var has_hole := hole_max.x > hole_min.x
	# Loch in lokale Koordinaten der Wand umrechnen
	var inv := Basis(Vector3.UP, -rot_y)
	var la := inv * (hole_min - origin)
	var lb := inv * (hole_max - origin)
	var lmin := Vector3(minf(la.x, lb.x), minf(la.y, lb.y), minf(la.z, lb.z))
	var lmax := Vector3(maxf(la.x, lb.x), maxf(la.y, lb.y), maxf(la.z, lb.z))
	var wall_h := WALL_H * height_mul + ROCK_SINK
	var ybot := -ROCK_SINK
	var ytop := WALL_H * height_mul
	if has_hole:
		# Fuell-Wand in drei Teilen: links, rechts und ueber dem Loch
		var x0 := -(length + box_extra) / 2.0
		var x1 := (length + box_extra) / 2.0
		_wall_box(root, Vector3((x0 + lmin.x) / 2.0, (ybot + ytop) / 2.0, -1.6), Vector3(lmin.x - x0, wall_h, 2.0))
		_wall_box(root, Vector3((lmax.x + x1) / 2.0, (ybot + ytop) / 2.0, -1.6), Vector3(x1 - lmax.x, wall_h, 2.0))
		# ueber dem Loch erst ab GAP_H (dort ist der Gang mit seiner schraegen Decke zu Ende)
		_wall_box(root, Vector3((lmin.x + lmax.x) / 2.0, (GAP_H + ytop) / 2.0, -1.6), Vector3(lmax.x - lmin.x, ytop - GAP_H, 2.0))
	else:
		# Dunkle Fuell-Wand hinter den Felsstuecken: reicht bis unter den Boden, schliesst alle Luecken.
		_wall_box(root, Vector3(0.0, (ybot + ytop) / 2.0, -1.6), Vector3(length + box_extra, wall_h, 2.0))

	# Felsstuecke nebeneinander (A, B, A, B ...), je ROCK_OVERLAP ueberlappend.
	# Die Anzahl wird so gewaehlt, dass die Stuecke die Wandlaenge fast ohne Dehnung fuellen.
	var base_w := [10.34 * _rock_scales[0], 8.07 * _rock_scales[1]]
	var best_n := 1
	var best_f := 0.0
	var best_diff := 1000.0
	var sum_w := 0.0
	for n in range(1, 12):
		sum_w += base_w[(n - 1) % 2]
		var f := (length + ROCK_OVERLAP * (n - 1)) / sum_w
		if absf(f - 1.0) < best_diff:
			best_diff = absf(f - 1.0)
			best_n = n
			best_f = f
	var cursor := -length / 2.0
	for i in best_n:
		var k := i % 2
		var w: float = base_w[k] * best_f      # Breite nach Streckung in Laengsrichtung
		var mi := MeshInstance3D.new()
		mi.mesh = _rock_meshes[k]
		mi.material_override = mat
		mi.position = Vector3(cursor + w / 2.0, -ROCK_SINK, 0.0)
		var sc := Vector3(_rock_scales[k] * best_f, _rock_scales[k] * height_mul, ROCK_DEPTH)
		mi.scale = sc
		root.add_child(mi)
		# Kollision folgt exakt der sichtbaren Felsflaeche (Koerper bekommt keine Skalierung,
		# deshalb werden die Dreiecke vorher skaliert).
		var faces: PackedVector3Array = _rock_meshes[k].get_faces()
		for j in faces.size():
			var p := faces[j]
			faces[j] = Vector3(p.x * sc.x, p.y * sc.y, p.z * sc.z)
		if has_hole:
			# Dreiecke im Loch aus der Kollision entfernen, damit man durchgehen kann
			var kept := PackedVector3Array()
			for j in range(0, faces.size(), 3):
				var c: Vector3 = mi.position + (faces[j] + faces[j + 1] + faces[j + 2]) / 3.0
				var inside := c.x > lmin.x and c.x < lmax.x and c.y > lmin.y and c.y < lmax.y and c.z > lmin.z and c.z < lmax.z
				if not inside:
					kept.append(faces[j])
					kept.append(faces[j + 1])
					kept.append(faces[j + 2])
			faces = kept
		var cshape := ConcavePolygonShape3D.new()
		cshape.set_faces(faces)
		cshape.backface_collision = true
		var cbody := StaticBody3D.new()
		cbody.position = mi.position
		var ccol := CollisionShape3D.new()
		ccol.shape = cshape
		cbody.add_child(ccol)
		root.add_child(cbody)
		cursor += w - ROCK_OVERLAP


func _wall_box(parent: Node3D, center: Vector3, size: Vector3) -> void:
	if size.x <= 0.01 or size.y <= 0.01:
		return
	var body := StaticBody3D.new()
	body.position = center
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = _rock_material
	body.add_child(mi)
	# Kollision etwas dicker, Vorderkante knapp hinter dem Fels (wie bisher)
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, size.y, 3.0)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.0, -0.4)
	body.add_child(col)
	parent.add_child(body)


# Felsmaterial wie _rock_material, schneidet aber einen Bereich (Welt-Koordinaten) unsichtbar heraus
const ROCK_HOLE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float tex_scale = 0.2;
uniform float brightness = 1.8;
uniform vec3 hole_min;
uniform vec3 hole_max;
varying vec3 obj_pos;
varying vec3 obj_nrm;
varying vec3 world_pos;

void vertex() {
	obj_pos = VERTEX * tex_scale * vec3(1.0, -1.0, 1.0);   // wie Godots Triplanar-Projektion
	obj_nrm = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (all(greaterThan(world_pos, hole_min)) && all(lessThan(world_pos, hole_max))) {
		discard;
	}
	vec3 bl = abs(obj_nrm);
	bl /= max(bl.x + bl.y + bl.z, 0.0001);
	vec3 c = texture(albedo_tex, obj_pos.zy * vec2(-1.0, 1.0)).rgb * bl.x
		+ texture(albedo_tex, obj_pos.xz).rgb * bl.y
		+ texture(albedo_tex, obj_pos.xy).rgb * bl.z;
	ALBEDO = c * brightness;
	ROUGHNESS = 0.95;
}
"""


func _make_hole_material(hmin: Vector3, hmax: Vector3) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = ROCK_HOLE_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("albedo_tex", _rock_material.albedo_texture)
	m.set_shader_parameter("tex_scale", _rock_material.uv1_scale.x)
	m.set_shader_parameter("brightness", pow((ROCK_BRIGHTNESS + 0.055) / 1.055, 2.4))
	m.set_shader_parameter("hole_min", hmin)
	m.set_shader_parameter("hole_max", hmax)
	return m


func _build_pillars() -> void:
	var z := -HALL_SIZE.y / 2.0 + 8.0
	var index := 0
	while z <= HALL_SIZE.y / 2.0 - 8.0:
		for side in [-1.0, 1.0]:
			var x: float = PILLAR_X * side
			_add_pillar(Vector3(x, 0.0, z))
			# Warmes Licht wie im Goblin-Projekt (Fackeln/Feuer), damit der Stein grau statt blau wirkt
			_add_warm_light(Vector3(x - side * 4.4, 2.6, z))
			# Blaues Kristall-Licht an jeder zweiten Saeule (zur Hallenmitte hin)
			if index % 2 == 0:
				_add_crystal_light(Vector3(x - side * (_pillar_world_width / 2.0 + 0.6), 3.0, z))
		z += PILLAR_SPACING
		index += 1


func _apply_pillar_material(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = _pillar_material
	for child in node.get_children():
		_apply_pillar_material(child)


func _collect_pillar_bounds(node: Node, parent_transform: Transform3D, state: Dictionary) -> void:
	var local_transform := Transform3D.IDENTITY
	if node is Node3D:
		local_transform = (node as Node3D).transform
	var transform_to_root := parent_transform * local_transform

	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var transformed_bounds: AABB = transform_to_root * mesh_instance.get_aabb()
			if not state["found"]:
				state["bounds"] = transformed_bounds
				state["found"] = true
			else:
				var previous_bounds: AABB = state["bounds"]
				state["bounds"] = previous_bounds.merge(transformed_bounds)

	for child in node.get_children():
		_collect_pillar_bounds(child, transform_to_root, state)


func _add_pillar(pos: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = pos

	var model_root: Node3D
	if _pillar_source is PackedScene:
		var instantiated: Node = (_pillar_source as PackedScene).instantiate()
		if not (instantiated is Node3D):
			push_error("Das FBX muss eine Node3D-Szene enthalten.")
			return
		model_root = instantiated as Node3D
	elif _pillar_source is Mesh:
		var mesh_instance := MeshInstance3D.new()
		mesh_instance.mesh = _pillar_source as Mesh
		model_root = mesh_instance
	else:
		push_error("Das Pfeilermodell konnte nicht geladen werden: " + PILLAR_MESH)
		return

	_apply_pillar_material(model_root)
	var bounds_state := {"found": false, "bounds": AABB()}
	_collect_pillar_bounds(model_root, Transform3D.IDENTITY, bounds_state)
	var model_bounds: AABB
	if bounds_state["found"]:
		model_bounds = bounds_state["bounds"]
	else:
		model_bounds = AABB(
			Vector3(-PILLAR_WIDTH / 2.0, 0.0, -PILLAR_WIDTH / 2.0),
			Vector3(PILLAR_WIDTH, PILLAR_HEIGHT, PILLAR_WIDTH)
		)

	var scale_factor := PILLAR_HEIGHT / maxf(model_bounds.size.y, 0.001)
	var scaled_size := model_bounds.size * scale_factor
	_pillar_world_width = maxf(scaled_size.x, scaled_size.z)

	var normalized_root := Node3D.new()
	normalized_root.scale = Vector3.ONE * scale_factor
	normalized_root.position = Vector3(
		-(model_bounds.position.x + model_bounds.size.x / 2.0) * scale_factor,
		-model_bounds.position.y * scale_factor,
		-(model_bounds.position.z + model_bounds.size.z / 2.0) * scale_factor
	)
	normalized_root.add_child(model_root)
	if PILLAR_LINES:
		_apply_edge_lines(model_root, Transform3D.IDENTITY, scale_factor)
	body.add_child(normalized_root)

	var shape := BoxShape3D.new()
	shape.size = Vector3(
		maxf(scaled_size.x * 0.85, 0.2),
		PILLAR_HEIGHT,
		maxf(scaled_size.z * 0.85, 0.2)
	)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = PILLAR_HEIGHT / 2.0
	body.add_child(col)
	add_child(body)


# --- Kantenlinien auf den Stufen (nur Farbe) ----------------------------------
# Das Modell bleibt geometrisch identisch. Es wird nur eine Kopie des Meshes mit zusaetzlichen
# Vertex-Daten gebaut: je Dreieck der Abstand zu seinen harten Kanten. Der Shader hellt auf
# nach oben zeigenden Flaechen einen schmalen Streifen entlang jeder harten Kante leicht auf.

func _apply_edge_lines(node: Node, parent_transform: Transform3D, scale_factor: float) -> void:
	var local_transform := Transform3D.IDENTITY
	if node is Node3D:
		local_transform = (node as Node3D).transform
	var to_root := parent_transform * local_transform
	var children := node.get_children()
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			var key: int = mi.mesh.get_instance_id()
			if not _line_mesh_cache.has(key):
				_line_mesh_cache[key] = _build_edge_mesh(mi.mesh)
			var em: ArrayMesh = _line_mesh_cache[key]
			if em != null:
				var world_scale: float = maxf(to_root.basis.get_scale().x * scale_factor, 0.00001)
				var mat := _pillar_edge_material.duplicate() as ShaderMaterial
				mat.set_shader_parameter("line_width", PILLAR_LINE_WIDTH / world_scale)
				mi.mesh = em
				mi.material_override = mat
	for child in children:
		_apply_edge_lines(child, to_root, scale_factor)


func _build_edge_mesh(mesh: Mesh) -> ArrayMesh:
	var aabb := mesh.get_aabb()
	var size := aabb.size
	var up := 0
	if size.y > size[up]:
		up = 1
	if size.z > size[up]:
		up = 2
	var q: float = maxf(maxf(size.x, size.y), size.z) * 0.00001
	if q <= 0.0:
		return null
	var out := ArrayMesh.new()
	for s in range(mesh.get_surface_count()):
		var arrays := mesh.surface_get_arrays(s)
		var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var sn := PackedVector3Array()
		if arrays[Mesh.ARRAY_NORMAL] != null:
			sn = arrays[Mesh.ARRAY_NORMAL]
		var order := PackedInt32Array()
		if arrays[Mesh.ARRAY_INDEX] != null:
			order = arrays[Mesh.ARRAY_INDEX]
		else:
			for i in range(sv.size()):
				order.append(i)
		var tri_count: int = order.size() / 3
		# 1) Dreiecksnormalen und Kanten-Verzeichnis
		var tri_n: Array = []
		var tri_pts: Array = []
		var edge_map := {}
		for t in range(tri_count):
			var ia := order[t * 3]
			var ib := order[t * 3 + 1]
			var ic := order[t * 3 + 2]
			var n: Vector3
			if sn.size() == sv.size():
				n = (sn[ia] + sn[ib] + sn[ic]).normalized()
			else:
				n = (sv[ia] - sv[ic]).cross(sv[ia] - sv[ib]).normalized()
			tri_n.append(n)
			tri_pts.append([sv[ia], sv[ib], sv[ic]])
			var idx := [ia, ib, ic]
			for e in range(3):
				var p1: Vector3 = sv[idx[(e + 1) % 3]]
				var p2: Vector3 = sv[idx[(e + 2) % 3]]
				var k1 := Vector3i((p1 / q).round())
				var k2 := Vector3i((p2 / q).round())
				var ek: String
				if k1 < k2:
					ek = str(k1) + "|" + str(k2)
				else:
					ek = str(k2) + "|" + str(k1)
				if not edge_map.has(ek):
					edge_map[ek] = []
				(edge_map[ek] as Array).append(t)
		# 2) neue, nicht indizierte Daten
		var ov := PackedVector3Array()
		var on := PackedVector3Array()
		var oc := PackedColorArray()
		var ou := PackedVector2Array()
		for t in range(tri_count):
			var idx := [order[t * 3], order[t * 3 + 1], order[t * 3 + 2]]
			var pts: Array = [sv[idx[0]], sv[idx[1]], sv[idx[2]]]
			var area2: float = ((pts[1] - pts[0]) as Vector3).cross(pts[2] - pts[0]).length()
			var flags := 0
			var alt: Array = [0.0, 0.0, 0.0]
			for e in range(3):
				var p1: Vector3 = pts[(e + 1) % 3]
				var p2: Vector3 = pts[(e + 2) % 3]
				var elen: float = p1.distance_to(p2)
				if elen > 0.0000001:
					alt[e] = area2 / elen
				var k1 := Vector3i((p1 / q).round())
				var k2 := Vector3i((p2 / q).round())
				var ek: String
				if k1 < k2:
					ek = str(k1) + "|" + str(k2)
				else:
					ek = str(k2) + "|" + str(k1)
				for other in (edge_map[ek] as Array):
					if other != t and (tri_n[t] as Vector3).dot(tri_n[other] as Vector3) < 0.6:
						# nur AUSSENkanten: die Nachbarflaeche geht von der Kante nach unten weg
						var third := Vector3.ZERO
						for pp in (tri_pts[other] as Array):
							var kk := Vector3i(((pp as Vector3) / q).round())
							if kk != k1 and kk != k2:
								third = pp as Vector3
						var mid_up: float = (p1[up] + p2[up]) * 0.5
						if third[up] < mid_up - q * 4.0:
							flags |= (1 << e)
						elif (tri_n[other] as Vector3)[up] > 0.6 and (pts[e] as Vector3)[up] < mid_up - q * 4.0:
							flags |= (1 << e)   # Oberkante der Stufenwand (von unten gut sichtbar)
						break
			var upface := 0.0
			if flags != 0:
				upface = 1.0   # Linie nur auf Dreiecken mit Aussenkante (Stufenflaeche oder obere Wandkante)
			for k in range(3):
				ov.append(pts[k])
				if sn.size() == sv.size():
					on.append(sn[idx[k]])
				else:
					on.append(tri_n[t])
				var col := Color(0.0, 0.0, 0.0, 1.0)
				col[k] = alt[k]
				oc.append(col)
				ou.append(Vector2(float(flags), upface))
		var out_arrays := []
		out_arrays.resize(Mesh.ARRAY_MAX)
		out_arrays[Mesh.ARRAY_VERTEX] = ov
		out_arrays[Mesh.ARRAY_NORMAL] = on
		out_arrays[Mesh.ARRAY_COLOR] = oc
		out_arrays[Mesh.ARRAY_TEX_UV2] = ou
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out_arrays)
	return out


func _add_warm_light(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 1.0
	light.omni_range = 16.0
	add_child(light)


# --- Felsdecke: gleiche Felsstuecke und Textur wie die Waende -------------------
const CEILING_H := WALL_H          # Hoehe der Decke (Oberkante der Waende)
const CEILING_DROP := 0.8          # wie weit die Felsbrocken nach unten haengen (1.0 = ca. 3,5 m)


func _build_ceiling(center_z: float = 0.0, length: float = HALL_SIZE.y) -> void:
	# Durchgehende Platte als Abschluss (keine Luecken nach oben)
	var slab := StaticBody3D.new()
	slab.position = Vector3(0.0, CEILING_H + 1.0, center_z)
	var box := BoxMesh.new()
	box.size = Vector3(HALL_SIZE.x + 8.0, 2.0, length + 8.0)
	var smi := MeshInstance3D.new()
	smi.mesh = box
	smi.material_override = _rock_material
	slab.add_child(smi)
	var shape := BoxShape3D.new()
	shape.size = box.size
	var col := CollisionShape3D.new()
	col.shape = shape
	slab.add_child(col)
	add_child(slab)
	# Felsbrocken liegend unter der Platte, Vorderseite zeigt nach unten
	var i := 0
	var z := center_z - length / 2.0 + 2.0
	while z < center_z + length / 2.0:
		for x in [-15.0, -5.0, 5.0, 15.0]:
			var k := i % 2
			var mi := MeshInstance3D.new()
			mi.mesh = _rock_meshes[k]
			mi.material_override = _rock_material
			mi.rotation = Vector3(PI / 2.0, 0.0, 0.0)   # Modell-Hoehe -> Hallenlaenge, Vorderseite -> unten
			mi.scale = Vector3(10.6 / (10.34 if k == 0 else 8.07), 13.0 / (13.17 if k == 0 else 15.37), CEILING_DROP)
			mi.position = Vector3(x, CEILING_H + 0.3, z)
			add_child(mi)
			i += 1
		i += 1
		z += 12.0


# --- Oeffnungen, Aussenwelt und naechster Raum ---------------------------------
const GAP_W := 9.0            # Breite der Wandoeffnung fuer einen Tor-Durchgang
const GAP_H := 9.2            # Hoehe der Oeffnung (darueber liegt ein Felsstueck)
const TUNNEL_LEN := 14.04     # Laenge eines Tor-Durchgangs
const OUT_GATE_Z := 79.78     # Aussentor (Ausgang ins Freie), Vorderseite zeigt nach draussen
const ROOM2_NEAR_Z := -71.5   # Wand des naechsten Raums auf der Torseite
const ROOM2_LEN := 60.0
const VALLEY_END_Z := 340.0   # Ende des Tals draussen (19.12.: 300 -> 340, Schneegebiet liegt hinter der Bruecke)
const VALLEY_HALF_W := 100.0  # halbe Breite des Tals


# Felswand mit Oeffnung in der Mitte (fuer einen Tor-Durchgang)
func _add_rock_wall_gap(center: Vector3, rot_y: float, length: float, gap: float, height_mul: float = 1.0, top_depth: float = ROCK_DEPTH) -> void:
	var b := Basis(Vector3.UP, rot_y)
	var seg := (length - gap) / 2.0
	for s in [-1.0, 1.0]:
		var local := Vector3(s * (gap / 2.0 + seg / 2.0), 0.0, 0.0)
		_add_rock_line(center + b * local, rot_y, seg, height_mul, 0.0)
	# Felsstueck ueber der Oeffnung
	var h := WALL_H * height_mul - GAP_H
	var root := Node3D.new()
	root.position = center
	root.rotation.y = rot_y
	add_child(root)
	var mi := MeshInstance3D.new()
	mi.mesh = _rock_meshes[1]
	mi.material_override = _rock_material
	mi.scale = Vector3((gap + 3.0) / 8.07, (h + 1.0) / 15.37, top_depth)
	mi.position = Vector3(0.0, GAP_H, 0.0)
	root.add_child(mi)
	var back := StaticBody3D.new()
	back.position = Vector3(0.0, GAP_H + h / 2.0, -1.6)
	var bm := BoxMesh.new()
	bm.size = Vector3(gap + 1.0, h, 2.0)
	var bmi := MeshInstance3D.new()
	bmi.mesh = bm
	bmi.material_override = _rock_material
	back.add_child(bmi)
	var shape := BoxShape3D.new()
	shape.size = bm.size
	var col := CollisionShape3D.new()
	col.shape = shape
	back.add_child(col)
	root.add_child(back)


func _add_floor_at(center_z: float, size: Vector2, tex_path: String, tile_m: float) -> Array:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _load_tex(tex_path)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.uv1_scale = Vector3(size.x / tile_m, size.y / tile_m, 1.0)
	mat.roughness = 0.95
	var mesh := PlaneMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = Vector3(0.0, 0.0, center_z)
	add_child(mi)
	var body := StaticBody3D.new()
	body.position = Vector3(0.0, -0.5, center_z)
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 1.0, size.y)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)
	return [mi, body, center_z, size, tile_m]


# Loch in den Boden der Markthalle schneiden (21.12.2026, fuer den Keller unter dem Steinhaus in markt.gd):
# Boden wird durch 4 Stuecke rund um das Rechteck ersetzt, Texturraster bleibt genau gleich.
var _market_floor: Array = []


func cut_market_floor(hx0: float, hx1: float, hz0: float, hz1: float) -> void:
	if _market_floor.size() < 5:
		return
	var mi: MeshInstance3D = _market_floor[0]
	var body: StaticBody3D = _market_floor[1]
	var cz: float = _market_floor[2]
	var size: Vector2 = _market_floor[3]
	var tile: float = _market_floor[4]
	var X0 := -size.x / 2.0
	var X1 := size.x / 2.0
	var Z0 := cz - size.y / 2.0
	var Z1 := cz + size.y / 2.0
	var src: StandardMaterial3D = mi.material_override
	mi.queue_free()
	body.queue_free()
	_market_floor = []
	for rc in [[X0, hx0, Z0, Z1], [hx1, X1, Z0, Z1], [hx0, hx1, Z0, hz0], [hx0, hx1, hz1, Z1]]:
		var sx: float = float(rc[1]) - float(rc[0])
		var sz: float = float(rc[3]) - float(rc[2])
		if sx <= 0.0 or sz <= 0.0:
			continue
		var m := src.duplicate() as StandardMaterial3D
		m.uv1_scale = Vector3(sx / tile, sz / tile, 1.0)
		m.uv1_offset = Vector3((float(rc[0]) - X0) / tile, (float(rc[2]) - Z0) / tile, 0.0)
		var pm := PlaneMesh.new()
		pm.size = Vector2(sx, sz)
		var pmi := MeshInstance3D.new()
		pmi.mesh = pm
		pmi.material_override = m
		var c := Vector3((float(rc[0]) + float(rc[1])) / 2.0, 0.0, (float(rc[2]) + float(rc[3])) / 2.0)
		pmi.position = c
		add_child(pmi)
		var b := StaticBody3D.new()
		b.position = c + Vector3(0, -0.5, 0)
		var bs := BoxShape3D.new()
		bs.size = Vector3(sx, 1.0, sz)
		var cs := CollisionShape3D.new()
		cs.shape = bs
		b.add_child(cs)
		add_child(b)


# Naechster Raum hinter dem Tor am Ende der Halle
func _build_next_room() -> void:
	var cz := ROOM2_NEAR_Z - ROOM2_LEN / 2.0
	_add_floor_at(cz, Vector2(HALL_SIZE.x + 8.0, ROOM2_LEN + 8.0), FLOOR_TEXTURE, TILE_METERS)
	_add_rock_line(Vector3(-HALL_SIZE.x / 2.0, 0.0, cz), deg_to_rad(90.0), ROOM2_LEN)
	_add_rock_line(Vector3(HALL_SIZE.x / 2.0, 0.0, cz), deg_to_rad(-90.0), ROOM2_LEN)
	_add_rock_wall_gap(Vector3(0.0, 0.0, ROOM2_NEAR_Z), PI, HALL_SIZE.x, GAP_W)
	_add_rock_line(Vector3(0.0, 0.0, ROOM2_NEAR_Z - ROOM2_LEN), 0.0, HALL_SIZE.x)
	# Tor auf der Raumseite (gleiches Osttor, zeigt in den neuen Raum)
	_add_osttor(OSTTOR_Z - 2.0 * TUNNEL_LEN, PI)
	_build_ceiling(cz, ROOM2_LEN)
	# Saeulen und Licht
	var idx := 0
	for z in [cz + 14.0, cz, cz - 14.0]:
		for side in [-1.0, 1.0]:
			var x: float = PILLAR_X * side
			_add_pillar(Vector3(x, 0.0, z))
			_add_warm_light(Vector3(x - side * 4.4, 2.6, z))
			if idx % 2 == 0:
				_add_crystal_light(Vector3(x - side * (_pillar_world_width / 2.0 + 0.6), 3.0, z))
		idx += 1
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 6.0, ROOM2_NEAR_Z - ROOM2_LEN + 4.0)
	glow.light_color = Color(1.0, 0.55, 0.25)
	glow.light_energy = 4.0
	glow.omni_range = 26.0
	add_child(glow)


# Draussen: Tal mit Wiese, Sonne und Bergwaenden
func _build_outdoor() -> void:
	# Ausgangstor: zweites Osttor, Durchgang schliesst an den Durchgang des Starttors an
	_add_osttor(OUT_GATE_Z, 0.0, true)   # von draussen kein Torbogen: Gang endet buendig in der Bergwand
	var cliff_z := OUT_GATE_Z - 8.3     # Bergwand direkt hinter dem Felsen des Ausgangstors
	# Bergwand durchgehend, nur die Gangoeffnung wird herausgeschnitten (gleiche Felsstruktur rundum)
	var hmin := Vector3(-2.13, -3.0, cliff_z - 3.0)
	var hmax := Vector3(2.13, 5.93, cliff_z + 5.0)
	# 20.12.2026: alte Felswand am Tor entfernt - das Tor sitzt jetzt in der Felswand des Matterhorns
	if not MATTERHORN:
		_add_rock_line(Vector3(0.0, 0.0, cliff_z), 0.0, VALLEY_HALF_W * 2.0, 1.8, 4.0, hmin, hmax, _make_hole_material(hmin, hmax))
	# Seitenwaende und Ende des Tals
	var vlen := VALLEY_END_Z - cliff_z
	var vcz := (VALLEY_END_Z + cliff_z) / 2.0
	# links (vom Tor aus rechts) keine Felswand mehr, sondern die Klippe (19.12.2026)
	#_add_rock_line(Vector3(-VALLEY_HALF_W, 0.0, vcz), deg_to_rad(90.0), vlen, 1.8)
	_add_rock_line(Vector3(VALLEY_HALF_W, 0.0, vcz), deg_to_rad(-90.0), vlen, RANGE_FOOT)   # 20.12.: niedriger, dahinter steigt die Bergkette an
	#_add_rock_line(Vector3(0.0, 0.0, VALLEY_END_Z), PI, VALLEY_HALF_W * 2.0, 1.8)   # Talende: jetzt in _build_cliff_side
	_build_cliff_side()
	# Wiese (Textur aus dem Spiel: tgras_roh23) - ersetzt durch Schnee (17.12.2026)
	#var gz0 := HALL_SIZE.y / 2.0 + FLOOR_MARGIN
	#_add_floor_at((gz0 + VALLEY_END_Z + 6.0) / 2.0, Vector2(VALLEY_HALF_W * 2.0 + 12.0, VALLEY_END_Z + 6.0 - gz0), "res://textures/gras.png", 4.0)
	_build_winter()


# Fuellt den Raum zwischen zwei Waenden neben und ueber einem Tor-Durchgang mit Fels,
# damit man durch keine Spalte nach draussen oder ins Leere schauen kann.
# s = 1.0: Startseite (Halle -> draussen), s = -1.0: andere Seite (Halle -> naechster Raum)
func _fill_around_tunnel(s: float) -> void:
	var near_hidden := 59.1     # hinter dem Felsen des Hallentors (unsichtbar)
	var near_wall := 61.0       # hinter den Felsstuecken der Hallenwand
	var far_hidden := 72.5      # hinter dem Felsen des zweiten Tors
	if s > 0.0:
		far_hidden = 70.3       # draussen: Ausgang ohne Torfelsen -> hinter der Bergwand enden
	var far_wall := 70.3        # vor den Felsstuecken der zweiten Wand
	for side in [-1.0, 1.0]:
		# schmaler Streifen direkt neben dem Gang (von beiden Torfelsen verdeckt)
		_rock_box(Vector3(side * 4.65, 15.0, s * (near_hidden + far_hidden) / 2.0), Vector3(2.7, 34.0, far_hidden - near_hidden))   # 3.3 bis 6.0 m: liegt direkt an der Gangwand an
		# breiter Block weiter aussen (hinter den Felsstuecken beider Waende)
		_rock_box(Vector3(side * 15.5, 15.0, s * (near_wall + far_wall) / 2.0), Vector3(19.0, 34.0, far_wall - near_wall))
	# Stoss der beiden Gaenge (5. Saeule): Saeule verbreitern und oben einen Querbalken, damit kein Spalt bleibt
	var joint_mat := _pillar_material.duplicate() as StandardMaterial3D
	joint_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var jz := s * (-OSTTOR_Z + TUNNEL_LEN)
	for side in [-1.0, 1.0]:
		_solid_box(Vector3(side * 2.7, 4.5, jz), Vector3(1.4, 9.0, 1.8), joint_mat)
	_solid_box(Vector3(0.0, 8.9, jz), Vector3(6.8, 1.2, 1.8), joint_mat)
	# ueber dem Gang: unten bis zur Hoehe der Torfelsen, oben hinter den Felsstuecken
	_rock_box(Vector3(0.0, (9.15 + 14.5) / 2.0, s * (near_hidden + far_hidden) / 2.0), Vector3(8.0, 14.5 - 9.15, far_hidden - near_hidden))
	_rock_box(Vector3(0.0, (14.5 + 32.0) / 2.0, s * (near_wall + far_wall) / 2.0), Vector3(8.0, 32.0 - 14.5, far_wall - near_wall))


func _mat_box_local(parent: Node3D, center: Vector3, size: Vector3, mat: Material) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = center
	parent.add_child(mi)


func _rock_piece_local(parent: Node3D, k: int, pos: Vector3, sc: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _rock_meshes[k]
	mi.material_override = _rock_material
	mi.position = pos
	mi.scale = sc
	parent.add_child(mi)


func _rock_box_local(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = _rock_material
	mi.position = center
	parent.add_child(mi)


func _solid_box(center: Vector3, size: Vector3, mat: Material) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)


func _rock_box(center: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = center
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = _rock_material
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)


# --- Goblin mit Armbrust (Pixel-Art-Figur, dreht sich immer zur Kamera) ---------
const GOBLIN_SPRITE := "res://textures/goblin_armbrust.png"
const GOBLIN_HEIGHT := 1.5      # Groesse in Metern


func _add_goblin_sprite(pos: Vector3) -> void:
	var tex := _load_tex(GOBLIN_SPRITE)
	if tex == null:
		return
	var body := StaticBody3D.new()
	body.position = pos
	add_child(body)
	var spr := Sprite3D.new()
	spr.texture = tex
	spr.pixel_size = GOBLIN_HEIGHT / float(tex.get_height())
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.shaded = true
	spr.double_sided = true
	spr.position = Vector3(0.0, GOBLIN_HEIGHT / 2.0, 0.0)
	body.add_child(spr)
	# Kollision, damit man nicht durch ihn hindurchlaeuft
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = GOBLIN_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, GOBLIN_HEIGHT / 2.0, 0.0)
	body.add_child(col)


# --- Goblin mit Armbrust als 3D-Modell (aus Rodin, Textur auf Pixel-Look gebracht) ---
const GOBLIN3D_MESH := "res://models/goblin3d.obj"
const GOBLIN3D_TEX := "res://textures/goblin3d_pixel.png"
const GOBLIN3D_HEIGHT := 1.5    # Groesse in Metern (Modell ist 1.9 m hoch)


func _add_goblin3d(pos: Vector3, rot_y: float = 0.0) -> bool:
	var mesh := _load_obj_mesh(GOBLIN3D_MESH)
	if mesh == null:
		return false
	var m := StandardMaterial3D.new()
	m.albedo_texture = _load_tex(GOBLIN3D_TEX)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST   # harte Pixel
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.85
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.scale = Vector3.ONE * (GOBLIN3D_HEIGHT / 1.902)
	body.add_child(mi)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = GOBLIN3D_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, GOBLIN3D_HEIGHT / 2.0, 0.0)
	body.add_child(col)
	return true


# --- Ork-Krieger als 3D-Modell (aus Rodin, T-Pose, Textur auf Pixel-Look gebracht) ---
const ORC3D_MESH := "res://models/orc3d.obj"
const ORC3D_TEX := "res://textures/orc3d_pixel.png"
const ORC3D_HEIGHT := 2.1       # Groesse in Metern (Modell ist 1.75 m hoch)


func _add_orc3d(pos: Vector3, rot_y: float = 0.0) -> bool:
	var mesh := _load_obj_mesh(ORC3D_MESH)
	if mesh == null:
		return false
	var m := StandardMaterial3D.new()
	m.albedo_texture = _load_tex(ORC3D_TEX)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST   # harte Pixel
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.8
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.scale = Vector3.ONE * (ORC3D_HEIGHT / 1.754)
	body.add_child(mi)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = ORC3D_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, ORC3D_HEIGHT / 2.0, 0.0)
	body.add_child(col)
	return true


# --- Neuer Ork als 3D-Modell (aus den SpriteCook-Bildern gebaut, Pixel-Textur vom Sprite) ---
const ORK3D_MESH := "res://models/ork3d.obj"
const ORK3D_TEX := "res://textures/ork3d_pixel.png"
const ORK3D_HEIGHT := 2.1     # gewuenschte Hoehe in Metern (Modell ist 2,06 m hoch)


func _add_ork3d(pos: Vector3, rot_y: float = 0.0) -> bool:
	var mesh := _load_obj_mesh(ORK3D_MESH)
	if mesh == null:
		return false
	var m := StandardMaterial3D.new()
	m.albedo_texture = _load_tex(ORK3D_TEX)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST   # harte Pixel
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.8
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.scale = Vector3.ONE * (ORK3D_HEIGHT / 2.06)
	body.add_child(mi)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = ORK3D_HEIGHT
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, ORK3D_HEIGHT / 2.0, 0.0)
	body.add_child(col)
	return true


# --- Pixel-Kamera fuer 3D-Figuren (Stil wie EthrA) ------------------------------
# Jede Figur steht in einer eigenen kleinen Welt (SubViewport) und wird dort von einer
# Kamera in sehr niedriger Aufloesung gefilmt. Das Bild wird mit harten Pixeln als
# aufrechte Tafel in die Halle gestellt. Die Kamera dreht sich so, wie der Spieler auf
# die Figur schaut, deshalb sieht man die Figur von allen Seiten.
const PIXEL_CHAR_RES := 96          # Pixel des Kamerabilds (hoeher = feiner)
const PIXEL_CHAR_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : filter_nearest;
uniform vec2 px = vec2(0.01, 0.01);
uniform vec3 outline_col = vec3(0.01, 0.01, 0.11);
uniform bool use_outline = true;
uniform int pal_size = 0;
uniform vec3 pal[80];
vec3 to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz)), 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(normalize(cross(INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}
void fragment() {
	vec4 c = texture(tex, UV);
	vec3 s = c.rgb;
	if (c.a < 0.5) {
		float a = max(max(texture(tex, UV + vec2(px.x, 0.0)).a, texture(tex, UV - vec2(px.x, 0.0)).a),
					  max(texture(tex, UV + vec2(0.0, px.y)).a, texture(tex, UV - vec2(0.0, px.y)).a));
		if (a < 0.5 || !use_outline) {
			discard;
		}
		s = outline_col;   // dunkler Umriss wie bei einem gezeichneten Sprite
	} else if (pal_size > 0) {
		// nur Farben aus dem Sprite benutzen
		float best = 1e9;
		vec3 bc = s;
		for (int i = 0; i < pal_size; i++) {
			vec3 d = pal[i] - c.rgb;
			float e = dot(d, d);
			if (e < best) {
				best = e;
				bc = pal[i];
			}
		}
		s = bc;
	}
	ALBEDO = to_lin(s);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
"""
var _pixel_chars: Array = []   # [Koerper, Kamera in der Mini-Welt, Hoehe der Bildmitte]
var _pixel_shader: Shader = null


func _add_pixel_char(model: Node3D, pos: Vector3, rot_y: float, height_m: float, res: int = PIXEL_CHAR_RES, palette: PackedVector3Array = PackedVector3Array()) -> Node3D:
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)
	var view := height_m * 1.3       # Bildausschnitt in Metern (etwas Rand fuer Waffen)
	var mid := height_m * 0.5
	# Mini-Welt mit der Figur
	var vp := SubViewport.new()
	vp.size = Vector2i(res, res)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	body.add_child(vp)
	vp.add_child(model)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = view
	cam.near = 0.05
	cam.far = 40.0
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam.environment = env
	vp.add_child(cam)
	cam.current = true
	cam.position = Vector3(0.0, mid, 10.0)
	# Licht kommt immer von links oben, wie bei gezeichneten Figuren
	var key := DirectionalLight3D.new()
	key.light_energy = 1.0
	key.rotation_degrees = Vector3(-35.0, -40.0, 0.0)
	cam.add_child(key)
	# Tafel in der Halle, zeigt das Kamerabild
	if _pixel_shader == null:
		_pixel_shader = Shader.new()
		_pixel_shader.code = PIXEL_CHAR_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = _pixel_shader
	sm.set_shader_parameter("tex", vp.get_texture())
	sm.set_shader_parameter("px", Vector2(1.0 / res, 1.0 / res))
	if palette.size() > 0:
		sm.set_shader_parameter("pal", palette)
		sm.set_shader_parameter("pal_size", mini(palette.size(), 80))
	var quad := QuadMesh.new()
	quad.size = Vector2(view, view)
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.material_override = sm
	mi.position = Vector3(0.0, mid, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = height_m
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, height_m / 2.0, 0.0)
	body.add_child(col)
	_pixel_chars.append([body, cam, mid])
	return body


func _update_pixel_chars(cam: Camera3D) -> void:
	for e in _pixel_chars:
		var body: Node3D = e[0]
		var pc: Camera3D = e[1]
		var mid: float = e[2]
		var center := body.global_position + Vector3(0.0, mid, 0.0)
		# Blickrichtung des Spielers im Raum der Figur
		var d: Vector3 = body.global_transform.basis.inverse() * (cam.global_position - center)
		var yaw := atan2(d.x, d.z)
		var elev := clampf(atan2(d.y, Vector2(d.x, d.z).length()), deg_to_rad(-10.0), deg_to_rad(40.0))
		var dir := Vector3(sin(yaw) * cos(elev), sin(elev), cos(yaw) * cos(elev))
		pc.position = Vector3(0.0, mid, 0.0) + dir * 10.0
		pc.look_at(Vector3(0.0, mid, 0.0), Vector3.UP)


func _add_ork3d_pixel(pos: Vector3, rot_y: float = 0.0) -> void:
	var mesh := _load_obj_mesh(ORK3D_MESH)
	if mesh == null:
		return
	var m := StandardMaterial3D.new()
	m.albedo_texture = _load_tex(ORK3D_TEX)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.scale = Vector3.ONE * (ORK3D_HEIGHT / 2.06)
	_add_pixel_char(mi, pos, rot_y, ORK3D_HEIGHT)


# --- Neuer Ork (Rodin-Modell mit Skelett) durch die Pixel-Kamera --------------
# Auf das Modell sind die Pixel aus den SpriteCook-Bildern (vorne, hinten, Seite)
# uebertragen. Gerendert wird ohne weiches Licht, nur mit Farben aus dem Sprite.
const ORK_NEU_GLB := "res://models/ork_neu.glb"
const ORK_NEU_TEX := "res://textures/ork_neu_pixel.png"
const ORK_NEU_RES := 90          # Pixel des Kamerabilds -> Figur ca. 69 Pixel hoch, genau wie der Sprite
const ORK_NEU_OUTLINE_3D := false   # true = zusaetzliche dunkle Linien um Arme/Kopf
const ORK_NEU_HEIGHT := 1.9      # Hoehe in Metern (Modell ist 1,9 m hoch)
const ORK_NEU_PALETTE := [Vector3(0.004, 0.004, 0.016), Vector3(0.004, 0.004, 0.031), Vector3(0.004, 0.004, 0.110), Vector3(0.004, 0.004, 0.122), Vector3(0.008, 0.004, 0.035), Vector3(0.008, 0.004, 0.114), Vector3(0.012, 0.008, 0.078), Vector3(0.055, 0.098, 0.216), Vector3(0.086, 0.055, 0.106), Vector3(0.102, 0.102, 0.216), Vector3(0.122, 0.251, 0.396), Vector3(0.129, 0.239, 0.380), Vector3(0.141, 0.247, 0.376), Vector3(0.157, 0.310, 0.455), Vector3(0.161, 0.169, 0.247), Vector3(0.176, 0.125, 0.125), Vector3(0.176, 0.129, 0.125), Vector3(0.180, 0.322, 0.475), Vector3(0.184, 0.129, 0.129), Vector3(0.184, 0.129, 0.165), Vector3(0.188, 0.141, 0.176), Vector3(0.192, 0.208, 0.259), Vector3(0.192, 0.329, 0.482), Vector3(0.196, 0.212, 0.263), Vector3(0.196, 0.220, 0.267), Vector3(0.204, 0.380, 0.537), Vector3(0.212, 0.384, 0.541), Vector3(0.216, 0.196, 0.180), Vector3(0.220, 0.392, 0.561), Vector3(0.231, 0.196, 0.180), Vector3(0.235, 0.200, 0.184), Vector3(0.286, 0.176, 0.110), Vector3(0.290, 0.302, 0.353), Vector3(0.294, 0.306, 0.357), Vector3(0.298, 0.188, 0.129), Vector3(0.302, 0.184, 0.133), Vector3(0.302, 0.314, 0.365), Vector3(0.302, 0.478, 0.643), Vector3(0.318, 0.227, 0.216), Vector3(0.322, 0.227, 0.208), Vector3(0.329, 0.235, 0.224), Vector3(0.333, 0.541, 0.722), Vector3(0.349, 0.549, 0.718), Vector3(0.369, 0.573, 0.745), Vector3(0.373, 0.231, 0.149), Vector3(0.384, 0.396, 0.443), Vector3(0.392, 0.408, 0.459), Vector3(0.400, 0.416, 0.459), Vector3(0.400, 0.420, 0.435), Vector3(0.408, 0.255, 0.176), Vector3(0.412, 0.259, 0.180), Vector3(0.447, 0.459, 0.502), Vector3(0.455, 0.294, 0.200), Vector3(0.455, 0.467, 0.510), Vector3(0.467, 0.482, 0.525), Vector3(0.494, 0.494, 0.494), Vector3(0.502, 0.337, 0.188), Vector3(0.506, 0.376, 0.235), Vector3(0.506, 0.702, 0.812), Vector3(0.518, 0.337, 0.192), Vector3(0.522, 0.525, 0.557), Vector3(0.522, 0.553, 0.588), Vector3(0.522, 0.710, 0.808), Vector3(0.529, 0.729, 0.843), Vector3(0.533, 0.573, 0.604), Vector3(0.557, 0.624, 0.659), Vector3(0.576, 0.424, 0.224), Vector3(0.580, 0.447, 0.216), Vector3(0.584, 0.639, 0.678), Vector3(0.608, 0.663, 0.702), Vector3(0.612, 0.486, 0.220), Vector3(0.663, 0.682, 0.620), Vector3(0.706, 0.702, 0.627), Vector3(0.729, 0.608, 0.443), Vector3(0.749, 0.643, 0.467), Vector3(0.804, 0.804, 0.706), Vector3(0.882, 0.886, 0.820)]
const TOON_SHADER := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D albedo_tex : filter_nearest;
uniform vec3 light_dir = vec3(-0.5, 0.6, 0.65);
uniform vec3 steps = vec3(1.0, 1.0, 1.0);   // Helligkeit hell / mittel / dunkel (1,1,1 = Schatten nur aus der Textur)
vec3 to_lin(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}
void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	float nl = dot(normalize(NORMAL), normalize(light_dir));
	float b = nl > 0.3 ? steps.x : (nl > -0.15 ? steps.y : steps.z);   // hoechstens 3 Lichtstufen
	ALBEDO = to_lin(clamp(col * b, 0.0, 1.0));
}
"""
const HULL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_front;
uniform float grow = 0.03;
void vertex() {
	VERTEX += NORMAL * grow;   // Huelle etwas groesser -> dunkle Linien um Kopf, Arme, Beine
}
void fragment() {
	ALBEDO = vec3(0.0008, 0.0008, 0.012);
}
"""


func _add_ork_neu(pos: Vector3, rot_y: float = 0.0, anim: String = "idle") -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(ORK_NEU_GLB), state)
	if err != OK:
		push_error("ork_neu.glb konnte nicht geladen werden: " + str(err))
		return
	var scene: Node = doc.generate_scene(state)
	if scene == null or not (scene is Node3D):
		return
	var model := scene as Node3D
	var toon := ShaderMaterial.new()
	var ts := Shader.new()
	ts.code = TOON_SHADER
	toon.shader = ts
	toon.set_shader_parameter("albedo_tex", _load_tex(ORK_NEU_TEX))
	var hull := ShaderMaterial.new()
	var hs := Shader.new()
	hs.code = HULL_SHADER
	hull.shader = hs
	if ORK_NEU_OUTLINE_3D:
		toon.next_pass = hull
	_set_material_all(model, toon)
	var pal := PackedVector3Array()
	for c in ORK_NEU_PALETTE:
		pal.append(c)
	_add_pixel_char(model, pos, rot_y, ORK_NEU_HEIGHT, ORK_NEU_RES, pal)
	# Animation erst starten, wenn das Modell in der Szene ist
	var ap := _find_anim_player(model)
	if ap != null and ap.has_animation(anim):
		ap.get_animation(anim).loop_mode = Animation.LOOP_LINEAR
		ap.play(anim)


func _set_material_all(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for c in node.get_children():
		_set_material_all(c, mat)


# --- Ork aus Sprite-Koerperteilen (Aufbau wie bei EthrA) -----------------------
# Der Sprite von SpriteCook ist in Koerperteile zerschnitten (Kopf, Oberkoerper, Huefte,
# Oberarme, Unterarme mit Hand, Oberschenkel, Unterschenkel mit Stiefel), fuer 4 Ansichten.
# Jedes Teil haengt an einem Knochen des Rodin-Skeletts. Das Skelett spielt die
# Animation ab (unsichtbar), die Teile folgen ihm als flache Pixelbilder.
const ORK_TEILE_DIR := "res://textures/ork_teile/"
const ORK_TEILE_CANVAS := 96     # Bildgroesse in Pixeln
const ORK_TEILE_FEET := 90.0     # Pixel-Zeile des Bodens im Bild
const ORK_TEILE_FRAMES := 8      # Idle-Animation aus dem SpriteCook-Sprite: 8 Bilder
const ORK_TEILE_FPS := 8.0
const ORK_SKELETT_GLB := "res://models/ork_skelett.glb"   # nur das Skelett (ohne Rodin-Animationen)
const ORK_TEILE_BONES := {"hips": ["Hips", "Spine"], "torso": ["Spine2", "Neck"], "head": ["Head", ""], "arm_l": ["LeftArm", "LeftForeArm"], "arm_r": ["RightArm", "RightForeArm"], "forearm_l": ["LeftForeArm", "LeftHand"], "forearm_r": ["RightForeArm", "RightHand"], "thigh_l": ["LeftUpLeg", "LeftLeg"], "thigh_r": ["RightUpLeg", "RightLeg"], "shin_l": ["LeftLeg", "LeftFoot"], "shin_r": ["RightLeg", "RightFoot"]}
const ORK_TEILE_VIEWS := {
	"front": {"yaw": -28.0, "scale": 36.3181, "ox": 40.863, "oy": 76.000, "parts": {"hips": [27, 42, 38.984, 53.231, 26, 24], "torso": [36, 31, 39.188, 38.207, 17, 15], "head": [24, 5, 39.952, 27.480, 33, 27], "arm_l": [49, 25, 49.623, 36.856, 10, 20], "arm_r": [18, 23, 29.750, 37.375, 21, 23], "forearm_l": [53, 41, 51.709, 43.492, 10, 20], "forearm_r": [16, 40, 24.821, 42.407, 15, 24], "thigh_l": [41, 55, 45.626, 55.525, 14, 10], "thigh_r": [28, 56, 32.470, 55.809, 9, 9], "shin_l": [43, 64, 47.433, 63.567, 15, 11], "shin_r": [25, 63, 30.883, 63.733, 14, 13]}},
	"front_m": {"yaw": 28.0, "scale": 36.3181, "ox": 36.916, "oy": 76.000, "parts": {"hips": [25, 42, 38.476, 53.231, 26, 23], "torso": [26, 31, 38.452, 38.207, 17, 15], "head": [21, 5, 37.667, 27.480, 33, 27], "arm_l": [41, 23, 49.656, 36.856, 20, 23], "arm_r": [19, 25, 27.937, 37.375, 10, 19], "forearm_l": [47, 42, 52.663, 43.492, 15, 20], "forearm_r": [15, 41, 25.083, 42.407, 10, 22], "thigh_l": [40, 53, 44.392, 55.525, 13, 12], "thigh_r": [23, 56, 31.937, 55.809, 12, 9], "shin_l": [39, 64, 46.011, 63.567, 14, 12], "shin_r": [20, 64, 30.865, 63.733, 18, 11]}},
	"back": {"yaw": 166.0, "scale": 36.3181, "ox": 37.931, "oy": 76.000, "parts": {"hips": [25, 40, 38.993, 53.231, 28, 26], "torso": [31, 24, 38.835, 38.207, 19, 22], "head": [21, 4, 38.447, 27.480, 35, 22], "arm_l": [18, 24, 27.144, 36.856, 17, 22], "arm_r": [47, 24, 49.521, 37.375, 13, 19], "forearm_l": [15, 42, 24.582, 43.492, 11, 20], "forearm_r": [52, 40, 54.333, 42.407, 10, 22], "thigh_l": [23, 53, 31.906, 55.525, 13, 13], "thigh_r": [42, 55, 46.159, 55.809, 12, 10], "shin_l": [22, 64, 29.975, 63.567, 15, 12], "shin_r": [41, 64, 47.752, 63.733, 13, 12]}},
	"back_m": {"yaw": -158.0, "scale": 36.3181, "ox": 39.708, "oy": 76.000, "parts": {"hips": [25, 40, 38.504, 53.231, 27, 26], "torso": [26, 24, 38.501, 38.207, 19, 22], "head": [22, 4, 39.129, 27.480, 35, 22], "arm_l": [17, 24, 26.832, 36.856, 14, 21], "arm_r": [43, 24, 49.406, 37.375, 17, 22], "forearm_l": [16, 43, 23.791, 43.492, 10, 19], "forearm_r": [49, 40, 52.666, 42.407, 14, 24], "thigh_l": [24, 55, 32.200, 55.525, 9, 11], "thigh_r": [40, 55, 45.368, 55.809, 13, 10], "shin_l": [24, 64, 30.476, 63.567, 14, 12], "shin_r": [41, 63, 46.558, 63.733, 15, 13]}}
}
var _teile_chars: Array = []     # Dictionary je Figur


func _add_ork_teile(pos: Vector3, rot_y: float = 0.0, anim: String = "idle") -> void:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(ORK_SKELETT_GLB), state)
	if err != OK:
		push_error("ork_skelett.glb konnte nicht geladen werden: " + str(err))
		return
	var scene: Node = doc.generate_scene(state)
	if scene == null or not (scene is Node3D):
		return
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)
	# Skelett mit Animation, das 3D-Modell selbst bleibt unsichtbar
	var model := scene as Node3D
	_hide_meshes(model)
	body.add_child(model)
	var skel := _find_skeleton(model)
	if skel == null:
		push_error("Kein Skelett im Ork-Modell gefunden")
		return
	# Bewegung kommt nur aus den Sprite-Bildern (Idle von SpriteCook), das Skelett steht still
	# Jedes Koerperteil ist ein eigenes flaches Pixelbild im Raum
	var tex := {}       # Ansicht -> Teil -> Textur
	for vn in ORK_TEILE_VIEWS:
		tex[vn] = {}
		for p in ORK_TEILE_VIEWS[vn]["parts"]:
			tex[vn][p] = _load_tex(ORK_TEILE_DIR + vn + "_" + p + "_idle.png")
	var quads := {}
	var bones := {}
	for p in ORK_TEILE_BONES:
		var m := StandardMaterial3D.new()
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.roughness = 1.0
		m.metallic_specular = 0.0
		m.uv1_scale = Vector3(1.0 / ORK_TEILE_FRAMES, 1.0, 1.0)   # ein Bild aus dem Streifen
		var mi := MeshInstance3D.new()
		mi.mesh = QuadMesh.new()
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(mi)
		quads[p] = mi
		var bn: Array = ORK_TEILE_BONES[p]
		bones[p] = [skel.find_bone(bn[0]), skel.find_bone(bn[1]) if bn[1] != "" else -1]
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = 1.9
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.95, 0.0)
	body.add_child(col)
	_teile_chars.append({"body": body, "skel": skel, "quads": quads, "bones": bones, "tex": tex, "view": ""})


func _hide_meshes(node: Node) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).visible = false
	for c in node.get_children():
		_hide_meshes(c)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null


func _update_teile_chars(cam: Camera3D) -> void:
	for ch in _teile_chars:
		var body: Node3D = ch["body"]
		var skel: Skeleton3D = ch["skel"]
		# aus welcher Richtung schaut der Spieler auf den Ork?
		var d: Vector3 = body.global_transform.affine_inverse() * cam.global_position
		var yaw := rad_to_deg(atan2(d.x, d.z))
		var best := ""
		var best_diff := 999.0
		for vn in ORK_TEILE_VIEWS:
			var diff := absf(wrapf(yaw - float(ORK_TEILE_VIEWS[vn]["yaw"]), -180.0, 180.0))
			if diff < best_diff:
				best_diff = diff
				best = vn
		var v: Dictionary = ORK_TEILE_VIEWS[best]
		var vy := deg_to_rad(float(v["yaw"]))
		var vdir := Vector3(sin(vy), 0.0, cos(vy))              # Blickrichtung der Ansicht (im Ork-Raum)
		var rgt := (-vdir).cross(Vector3.UP).normalized()
		var sc: float = v["scale"]                              # Pixel pro Meter
		# Richtung zur echten Kamera (waagerecht) und ihre Rechts-Richtung in der Welt
		var origin := body.global_position
		var to_cam := cam.global_position - origin
		to_cam.y = 0.0
		var n: Vector3 = to_cam.normalized() if to_cam.length() > 0.001 else Vector3.BACK
		var rc := Vector3.UP.cross(n)
		var frame_i := int(Time.get_ticks_msec() / 1000.0 * ORK_TEILE_FPS) % ORK_TEILE_FRAMES
		for p in ch["quads"]:
			var mi: MeshInstance3D = ch["quads"][p]
			if not v["parts"].has(p):
				mi.visible = false
				continue
			mi.visible = true
			var pm: Array = v["parts"][p]
			var t: Texture2D = ch["tex"][best][p]
			var mat := mi.material_override as StandardMaterial3D
			var fw := float(pm[4])
			var fh := float(pm[5])
			if ch["view"] != best:
				mat.albedo_texture = t
				(mi.mesh as QuadMesh).size = Vector2(fw / sc, fh / sc)
			mat.uv1_offset = Vector3(float(frame_i) / ORK_TEILE_FRAMES, 0.0, 0.0)
			var bi: Array = ch["bones"][p]
			var rest: Transform3D = skel.get_bone_global_rest(bi[0])
			var now: Transform3D = skel.get_bone_global_pose(bi[0])
			var delta := now * rest.affine_inverse()
			var vb: Vector3
			if bi[1] >= 0:
				vb = skel.get_bone_global_rest(bi[1]).origin - rest.origin
			else:
				vb = rest.basis.y * 0.2
			var vn3 := delta.basis * vb
			var a0 := Vector2(vb.dot(rgt), -vb.y)
			var a1 := Vector2(vn3.dot(rgt), -vn3.y)
			var ang := 0.0
			if a0.length() > 0.02 * vb.length() and a1.length() > 0.02 * vb.length():
				ang = wrapf(a1.angle() - a0.angle(), -PI, PI)
				if absf(ang) < deg_to_rad(4.0):
					ang = 0.0           # kleine Drehungen weglassen, dann bleiben die Pixel sauber
			# Knochen-Position: seitlich und hoch auf das Pixelraster der Ansicht, Tiefe echt
			var o := now.origin
			# so verschieben, dass die linke obere Ecke des Bildes genau auf einem Pixel liegt
			var xpx := o.dot(rgt) * sc + float(pm[0]) - float(pm[2])
			var ypx := float(v["oy"]) - o.y * sc + float(pm[1]) - float(pm[3])
			var xv := (o.dot(rgt) * sc + (roundf(xpx) - xpx)) / sc
			var yv := (o.y * sc - (roundf(ypx) - ypx)) / sc
			var zv := o.dot(vdir)
			var pivot := origin + rc * xv + Vector3.UP * yv     # erst flach wie im Sprite anordnen
			# Bildmitte relativ zum Drehpunkt (Pixel -> Meter, y nach oben)
			var off := Vector2((float(pm[0]) + fw / 2.0 - float(pm[2])) / sc, -(float(pm[1]) + fh / 2.0 - float(pm[3])) / sc)
			var a := -ang
			var bx := rc * cos(a) + Vector3.UP * sin(a)
			var by := -rc * sin(a) + Vector3.UP * cos(a)
			var center := pivot + bx * off.x + by * off.y
			# dann jedes Teil entlang der Sichtlinie nach vorne/hinten schieben (echte Tiefe).
			# Von der Kamera aus sieht es dadurch genau gleich aus -> keine Luecken, egal von wo man schaut.
			var cpos := cam.global_position
			var dist := (pivot - cpos).length()
			var f := 1.0
			if dist > 0.01:
				f = clampf((dist - zv) / dist, 0.5, 1.5)
			mi.global_transform = Transform3D(Basis(bx * f, by * f, n), cpos + (center - cpos) * f)
		ch["view"] = best


# --- Ork wie bei EthrA: 8 Richtungen + Ansicht von oben, jede in Koerperteile geschnitten ---
# Jede Ansicht (vorne, schraeg vorne, Seite, schraeg hinten, hinten, gespiegelt, von oben)
# ist in 11 Koerperteile zerlegt. Im Spiel wird die Ansicht nach dem Blickwinkel gewaehlt.
# Jedes Teil ist ein flaches Pixelbild in seiner echten Tiefe; von der Kamera aus liegen
# die Teile genau so zusammen wie im Bild (keine Luecken).
const ORK8_DIR := "res://textures/ork16/"   # 16 Richtungen (d00 = vorne, je 22,5 Grad weiter)
const ORK8_TOP_ELEV := 40.0     # ab diesem Kamerawinkel (Grad, von oben) die Ansicht von oben zeigen
const ORK8_SC := 27.370   # Pixel pro Meter
# je Teil: [x0, y0, Breite, Hoehe, Tiefe, Gelenk-x, Gelenk-y] in Pixeln der Ansicht
const ORK8_VIEWS := {
	"d00": {"yaw": 0.0, "pitch": 0.0, "ox": 29.80, "oy": 57.00, "parts": {"hips": [19, 28, 22, 21, 0.185, 29.9, 39.51], "torso": [23, 17, 14, 17, 0.247, 29.88, 36.23], "head": [17, 4, 26, 19, 0.276, 29.82, 22.54], "arm_l": [32, 14, 16, 23, 0.079, 39.4, 26.93], "arm_r": [12, 14, 16, 22, 0.03, 21.24, 27.33], "forearm_l": [37, 30, 13, 18, 0.066, 41.67, 32.03], "forearm_r": [10, 26, 13, 25, -0.027, 18.02, 31.2], "thigh_l": [30, 37, 12, 12, 0.14, 35.29, 41.27], "thigh_r": [19, 39, 9, 10, 0.065, 24.24, 41.49], "shin_l": [30, 45, 15, 12, 0.127, 36.76, 47.45], "shin_r": [15, 45, 13, 12, 0.033, 23.13, 47.58]}},
	"d01": {"yaw": -22.5, "pitch": 0.0, "ox": 30.73, "oy": 56.00, "parts": {"hips": [20, 28, 21, 21, 0.188, 30.0, 38.84], "torso": [24, 17, 15, 16, 0.243, 29.99, 35.62], "head": [17, 4, 26, 19, 0.281, 30.04, 22.19], "arm_l": [33, 14, 13, 22, -0.032, 38.99, 26.5], "arm_r": [13, 13, 17, 23, 0.149, 21.98, 26.89], "forearm_l": [37, 28, 11, 17, -0.087, 40.96, 31.5], "forearm_r": [12, 26, 13, 21, 0.127, 18.38, 30.68], "thigh_l": [31, 37, 11, 12, 0.061, 35.35, 40.57], "thigh_r": [20, 38, 10, 11, 0.147, 24.56, 40.78], "shin_l": [31, 45, 14, 10, 0.046, 36.81, 46.63], "shin_r": [17, 44, 12, 12, 0.108, 23.37, 46.76]}},
	"d02": {"yaw": -45.0, "pitch": 0.0, "ox": 30.97, "oy": 56.00, "parts": {"hips": [17, 28, 23, 20, 0.215, 29.47, 38.84], "torso": [25, 17, 15, 16, 0.221, 29.48, 35.62], "head": [17, 4, 25, 19, 0.282, 29.63, 22.19], "arm_l": [34, 16, 10, 18, -0.118, 37.32, 26.5], "arm_r": [13, 13, 18, 22, 0.239, 22.68, 26.89], "forearm_l": [37, 29, 9, 16, -0.213, 38.83, 31.5], "forearm_r": [13, 29, 11, 18, 0.281, 18.98, 30.68], "thigh_l": [28, 37, 13, 12, -0.016, 34.4, 40.57], "thigh_r": [20, 40, 8, 8, 0.228, 24.65, 40.78], "shin_l": [29, 44, 15, 11, -0.026, 35.74, 46.63], "shin_r": [18, 43, 13, 13, 0.19, 23.47, 46.76]}},
	"d03": {"yaw": -67.5, "pitch": 0.0, "ox": 31.18, "oy": 56.00, "parts": {"hips": [20, 28, 20, 20, 0.254, 29.05, 38.84], "torso": [20, 17, 22, 19, 0.217, 29.08, 35.62], "head": [19, 4, 22, 22, 0.295, 29.32, 22.19], "arm_l": [35, 17, 8, 13, -0.229, 35.02, 26.5], "arm_r": [15, 15, 17, 20, 0.326, 24.12, 26.89], "forearm_l": [36, 27, 8, 18, -0.288, 35.94, 31.5], "forearm_r": [15, 29, 12, 18, 0.418, 20.65, 30.68], "thigh_l": [26, 38, 14, 13, -0.076, 33.1, 40.57], "thigh_r": [21, 40, 9, 8, 0.292, 25.3, 40.78], "shin_l": [27, 44, 15, 12, -0.086, 34.2, 46.63], "shin_r": [20, 43, 11, 13, 0.268, 24.23, 46.76]}},
	"d04": {"yaw": -90.0, "pitch": 0.0, "ox": 31.14, "oy": 57.00, "parts": {"hips": [19, 27, 21, 22, 0.364, 28.54, 39.51], "torso": [19, 16, 21, 21, 0.236, 28.6, 36.23], "head": [23, 4, 20, 24, 0.225, 28.95, 22.54], "arm_l": [18, 15, 8, 18, -0.046, 24.88, 26.93], "arm_r": [25, 18, 15, 16, 0.542, 32.49, 27.33], "forearm_l": [19, 32, 4, 7, 0.067, 23.41, 32.03], "forearm_r": [28, 29, 11, 18, 0.606, 32.05, 31.2], "thigh_l": [24, 38, 10, 12, 0.402, 27.23, 41.27], "thigh_r": [31, 39, 6, 11, 0.417, 30.5, 41.49], "shin_l": [23, 50, 8, 7, 0.417, 26.87, 47.45], "shin_r": [28, 47, 12, 10, 0.397, 30.5, 47.58]}},
	"d05": {"yaw": -112.5, "pitch": 0.0, "ox": 29.92, "oy": 56.00, "parts": {"hips": [18, 27, 20, 21, 0.35, 27.42, 38.84], "torso": [18, 16, 20, 20, 0.248, 27.48, 35.62], "head": [22, 4, 19, 21, 0.224, 27.82, 22.19], "arm_l": [17, 13, 8, 20, -0.105, 23.46, 26.5], "arm_r": [25, 17, 13, 17, 0.541, 31.62, 26.89], "forearm_l": [17, 29, 5, 12, -0.301, 21.94, 31.5], "forearm_r": [28, 29, 9, 18, 0.607, 31.35, 30.68], "thigh_l": [21, 42, 7, 8, 0.252, 25.91, 40.57], "thigh_r": [25, 37, 10, 10, 0.413, 29.57, 40.78], "shin_l": [20, 45, 8, 11, -0.095, 25.49, 46.63], "shin_r": [25, 44, 14, 12, 0.417, 29.63, 46.76]}},
	"d06": {"yaw": -135.0, "pitch": 0.0, "ox": 32.79, "oy": 57.00, "parts": {"hips": [21, 27, 20, 22, 0.371, 30.72, 39.51], "torso": [21, 16, 20, 21, 0.303, 30.78, 36.23], "head": [19, 4, 22, 19, 0.244, 31.07, 22.54], "arm_l": [17, 11, 11, 23, -0.102, 24.29, 26.93], "arm_r": [31, 18, 11, 17, 0.524, 37.07, 27.33], "forearm_l": [17, 29, 8, 14, -0.198, 22.28, 32.03], "forearm_r": [35, 29, 9, 17, 0.566, 37.95, 31.2], "thigh_l": [22, 43, 11, 8, 0.089, 27.67, 41.27], "thigh_r": [30, 39, 11, 9, 0.399, 34.39, 41.49], "shin_l": [21, 45, 13, 12, -0.029, 26.83, 47.45], "shin_r": [30, 45, 13, 12, 0.417, 34.81, 47.58]}},
	"d07": {"yaw": -157.5, "pitch": 0.0, "ox": 32.46, "oy": 57.00, "parts": {"hips": [21, 28, 21, 21, 0.372, 30.89, 39.84], "torso": [21, 18, 19, 20, 0.34, 30.93, 36.62], "head": [17, 5, 24, 19, 0.232, 31.17, 23.19], "arm_l": [15, 13, 13, 23, -0.01, 23.23, 27.5], "arm_r": [33, 18, 10, 16, 0.49, 38.22, 27.89], "forearm_l": [15, 29, 10, 22, -0.119, 21.06, 32.5], "forearm_r": [37, 30, 9, 15, 0.505, 39.84, 31.68], "thigh_l": [20, 42, 14, 9, 0.037, 26.99, 41.57], "thigh_r": [31, 39, 12, 13, 0.377, 35.32, 41.78], "shin_l": [18, 45, 17, 12, 0.009, 25.92, 47.63], "shin_r": [31, 48, 11, 9, 0.403, 35.97, 47.76]}},
	"d08": {"yaw": -180.0, "pitch": 0.0, "ox": 29.37, "oy": 56.00, "parts": {"hips": [19, 29, 21, 20, 0.363, 29.51, 38.84], "torso": [22, 17, 15, 17, 0.376, 29.52, 35.62], "head": [16, 4, 27, 19, 0.184, 29.55, 22.19], "arm_l": [12, 17, 15, 19, 0.293, 20.19, 26.5], "arm_r": [32, 18, 14, 17, 0.281, 37.94, 26.89], "forearm_l": [10, 28, 12, 15, 0.213, 18.02, 31.5], "forearm_r": [36, 26, 13, 18, 0.22, 41.27, 30.68], "thigh_l": [18, 36, 12, 12, 0.228, 24.15, 40.57], "thigh_r": [29, 37, 11, 12, 0.27, 35.08, 40.78], "shin_l": [15, 44, 13, 12, 0.19, 22.68, 46.63], "shin_r": [31, 44, 12, 12, 0.279, 36.21, 46.76]}},
	"d09": {"yaw": 157.5, "pitch": 0.0, "ox": 28.11, "oy": 56.00, "parts": {"hips": [16, 27, 23, 23, 0.37, 29.51, 38.84], "torso": [19, 17, 20, 17, 0.357, 29.5, 35.62], "head": [17, 4, 26, 19, 0.21, 29.36, 22.19], "arm_l": [15, 17, 13, 16, 0.44, 21.45, 26.5], "arm_r": [32, 14, 13, 20, 0.084, 36.51, 26.89], "forearm_l": [13, 30, 9, 13, 0.448, 19.86, 31.5], "forearm_r": [36, 27, 10, 17, -0.011, 40.22, 30.68], "thigh_l": [16, 36, 15, 14, 0.325, 24.48, 40.57], "thigh_r": [29, 38, 12, 10, 0.146, 34.44, 40.78], "shin_l": [17, 44, 13, 12, 0.3, 23.12, 46.63], "shin_r": [26, 44, 15, 12, 0.135, 35.64, 46.76]}},
	"d10": {"yaw": 135.0, "pitch": 0.0, "ox": 27.91, "oy": 56.00, "parts": {"hips": [17, 27, 22, 22, 0.364, 29.6, 38.84], "torso": [19, 17, 20, 20, 0.341, 29.58, 35.62], "head": [17, 4, 25, 19, 0.218, 29.41, 22.19], "arm_l": [16, 17, 13, 18, 0.468, 22.22, 26.5], "arm_r": [32, 13, 12, 21, 0.032, 35.91, 26.89], "forearm_l": [14, 30, 9, 13, 0.5, 20.87, 31.5], "forearm_r": [36, 27, 9, 21, -0.076, 39.59, 30.68], "thigh_l": [17, 36, 11, 12, 0.35, 24.88, 40.57], "thigh_r": [30, 39, 10, 9, 0.114, 34.15, 40.78], "shin_l": [17, 44, 14, 12, 0.325, 23.59, 46.63], "shin_r": [26, 44, 15, 12, 0.087, 35.32, 46.76]}},
	"d11": {"yaw": 112.5, "pitch": 0.0, "ox": 28.27, "oy": 56.00, "parts": {"hips": [19, 27, 21, 21, 0.346, 30.78, 38.84], "torso": [21, 17, 19, 19, 0.245, 30.74, 35.62], "head": [18, 4, 19, 20, 0.216, 30.44, 22.19], "arm_l": [20, 17, 15, 18, 0.535, 26.86, 26.5], "arm_r": [33, 15, 8, 18, -0.137, 33.75, 26.89], "forearm_l": [19, 30, 10, 15, 0.608, 26.52, 31.5], "forearm_r": [36, 28, 6, 12, -0.281, 36.76, 30.68], "thigh_l": [22, 36, 10, 12, 0.399, 27.79, 40.57], "thigh_r": [28, 42, 11, 8, 0.067, 33.33, 40.78], "shin_l": [19, 44, 13, 12, 0.375, 26.98, 46.63], "shin_r": [27, 44, 12, 12, -0.047, 34.22, 46.76]}},
	"d12": {"yaw": 90.0, "pitch": 0.0, "ox": 29.15, "oy": 57.00, "parts": {"hips": [20, 28, 22, 22, 0.319, 31.79, 39.84], "torso": [22, 17, 19, 20, 0.23, 31.74, 36.62], "head": [18, 5, 19, 22, 0.212, 31.43, 23.19], "arm_l": [22, 18, 15, 18, 0.53, 29.01, 27.5], "arm_r": [34, 16, 8, 17, -0.107, 33.69, 27.89], "forearm_l": [20, 31, 12, 15, 0.62, 28.96, 32.5], "forearm_r": [37, 29, 5, 9, -0.322, 36.39, 31.68], "thigh_l": [24, 37, 6, 13, 0.414, 29.41, 41.57], "thigh_r": [27, 37, 12, 13, 0.365, 33.68, 41.78], "shin_l": [20, 47, 10, 10, 0.382, 28.77, 47.63], "shin_r": [27, 47, 13, 10, -0.066, 34.45, 47.76]}},
	"d13": {"yaw": 67.5, "pitch": 0.0, "ox": 27.68, "oy": 57.00, "parts": {"hips": [19, 28, 20, 21, 0.266, 29.83, 39.51], "torso": [19, 17, 20, 19, 0.231, 29.77, 36.23], "head": [17, 4, 22, 21, 0.277, 29.47, 22.54], "arm_l": [28, 17, 15, 18, 0.35, 35.96, 26.93], "arm_r": [19, 20, 5, 10, 0.008, 23.75, 27.33], "forearm_l": [32, 30, 11, 16, 0.458, 37.9, 32.03], "forearm_r": [17, 29, 7, 15, -0.295, 23.03, 31.2], "thigh_l": [28, 40, 11, 9, 0.327, 32.68, 41.27], "thigh_r": [21, 40, 11, 11, -0.053, 26.35, 41.49], "shin_l": [27, 45, 12, 12, 0.319, 33.47, 47.45], "shin_r": [17, 45, 16, 12, -0.123, 25.98, 47.58]}},
	"d14": {"yaw": 45.0, "pitch": 0.0, "ox": 27.45, "oy": 57.00, "parts": {"hips": [19, 29, 21, 20, 0.239, 29.12, 39.84], "torso": [19, 15, 20, 19, 0.236, 29.07, 36.62], "head": [18, 5, 21, 19, 0.285, 28.82, 23.19], "arm_l": [29, 17, 15, 19, 0.286, 36.53, 27.5], "arm_r": [16, 18, 8, 18, -0.172, 21.98, 27.89], "forearm_l": [33, 31, 11, 15, 0.365, 38.67, 32.5], "forearm_r": [15, 29, 8, 15, -0.293, 20.51, 31.68], "thigh_l": [29, 40, 9, 9, 0.287, 32.85, 41.57], "thigh_r": [20, 40, 12, 11, -0.062, 24.84, 41.78], "shin_l": [28, 45, 11, 12, 0.279, 33.87, 47.63], "shin_r": [16, 45, 17, 12, -0.107, 24.24, 47.76]}},
	"d15": {"yaw": 22.5, "pitch": 0.0, "ox": 28.92, "oy": 57.00, "parts": {"hips": [20, 28, 23, 21, 0.215, 30.1, 39.51], "torso": [20, 17, 15, 17, 0.247, 30.06, 36.23], "head": [17, 4, 24, 19, 0.277, 29.86, 22.54], "arm_l": [29, 14, 17, 22, 0.222, 38.72, 26.93], "arm_r": [15, 17, 11, 18, -0.109, 21.98, 27.33], "forearm_l": [37, 31, 10, 14, 0.269, 41.03, 32.03], "forearm_r": [14, 29, 9, 16, -0.201, 19.76, 31.2], "thigh_l": [31, 40, 10, 9, 0.24, 34.67, 41.27], "thigh_r": [20, 39, 10, 10, -0.023, 25.05, 41.49], "shin_l": [31, 48, 11, 9, 0.229, 35.92, 47.45], "shin_r": [17, 45, 16, 11, -0.06, 24.22, 47.58]}}
}
# je Teil: Gelenk (x,y,z) und Knochen-Ende (x,y,z) in Metern, Ruhehaltung
const ORK8_BONES := {"hips": [-0.005, 0.627, -0.101, -0.006, 0.745, -0.099], "torso": [-0.006, 0.745, -0.099, -0.007, 1.235, -0.086], "head": [-0.007, 1.235, -0.086, -0.007, 1.485, -0.086], "arm_l": [0.335, 1.078, -0.117, 0.415, 0.895, -0.144], "arm_r": [-0.313, 1.064, -0.063, -0.435, 0.925, -0.123], "forearm_l": [0.415, 0.895, -0.144, 0.496, 0.616, -0.049], "forearm_r": [-0.435, 0.925, -0.123, -0.491, 0.608, -0.106], "thigh_l": [0.191, 0.564, -0.080, 0.244, 0.342, -0.074], "thigh_r": [-0.209, 0.556, -0.100, -0.250, 0.338, -0.115], "shin_l": [0.244, 0.342, -0.074, 0.254, 0.166, -0.080], "shin_r": [-0.250, 0.338, -0.115, -0.258, 0.172, -0.134]}
const ORK8_WALK_SPEED := 1.2   # Meter pro Sekunde
const ORK8_IDLE_TIME := 2.5    # Sekunden stehen bleiben am Ende des Weges
var _ork8_chars: Array = []


func _add_ork8(pos_a: Vector3, pos_b: Vector3 = Vector3.INF) -> void:
	if pos_b == Vector3.INF:
		pos_b = pos_a
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.position = pos_a
	add_child(body)
	var tex := {}
	var quads := {}
	for vn in ORK8_VIEWS:
		tex[vn] = {}
		for p in ORK8_VIEWS[vn]["parts"]:
			tex[vn][p] = _load_tex(ORK8_DIR + vn + "_" + p + ".png")
			if not quads.has(p):
				var m := StandardMaterial3D.new()
				m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				m.alpha_scissor_threshold = 0.5
				m.cull_mode = BaseMaterial3D.CULL_DISABLED
				m.roughness = 1.0
				m.metallic_specular = 0.0
				var mi := MeshInstance3D.new()
				mi.mesh = QuadMesh.new()
				mi.material_override = m
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				body.add_child(mi)
				quads[p] = mi
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = 1.9
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.95, 0.0)
	body.add_child(col)
	var walking := pos_a.distance_to(pos_b) > 0.1
	_ork8_chars.append({"body": body, "quads": quads, "tex": tex, "view": "",
		"a": pos_a, "b": pos_b, "target": pos_b, "mode": "walk" if walking else "idle",
		"wait": ORK8_IDLE_TIME, "t": 0.0, "last": Time.get_ticks_msec() / 1000.0})


# Drehung eines Teils um sein Gelenk (Achse: seitlich durch den Koerper)
func _ork8_rot(piv: Vector3, a: float, roll: float = 0.0) -> Transform3D:
	var bas := Basis(Vector3.RIGHT, a) * Basis(Vector3.BACK, roll)
	return Transform3D(bas, piv - bas * piv)


func _ork8_bone(p: String) -> Vector3:
	var b: Array = ORK8_BONES[p]
	return Vector3(b[0], b[1], b[2])


# Haltung aller Teile (im Raum des Orks) fuer "walk" oder "idle"
func _ork8_pose(mode: String, t: float) -> Dictionary:
	var bob := 0.0
	var lean := 0.0
	var nod := 0.0
	var th_l := 0.0
	var th_r := 0.0
	var sh_l := 0.0
	var sh_r := 0.0
	var ar_l := 0.0
	var ar_r := 0.0
	var fa_l := 0.0
	var fa_r := 0.0
	var lift_l := 0.0      # Fuss anheben (sieht man von vorne/hinten)
	var lift_r := 0.0
	var sway := 0.0        # Koerper leicht seitlich
	var roll := 0.0        # Arme schwingen etwas nach aussen
	if mode == "walk":
		var ph := t * TAU * 1.3
		var sn := sin(ph)
		bob = 0.035 * absf(cos(ph))
		lean = 0.08
		nod = -0.04
		th_l = -0.5 * sn
		th_r = 0.5 * sn
		sh_l = 0.7 * maxf(0.0, sn)
		sh_r = 0.7 * maxf(0.0, -sn)
		ar_l = 0.3 * sn
		ar_r = -0.3 * sn
		fa_l = -0.15
		fa_r = -0.15
		lift_l = 0.14 * maxf(0.0, sn)
		lift_r = 0.14 * maxf(0.0, -sn)
		sway = 0.03 * sn
		roll = 0.14 * sn
	else:
		var br := sin(t * TAU * 0.45)      # langsames Atmen
		bob = 0.03 if br > 0.0 else 0.0
		ar_l = 0.04 * br
		ar_r = 0.04 * br
		fa_l = -0.05 - 0.04 * br
		fa_r = -0.05 - 0.04 * br
	var T := {}
	var hips := Transform3D(Basis(), Vector3(sway, bob, 0.0))
	T["hips"] = hips
	T["torso"] = hips * _ork8_rot(_ork8_bone("torso"), lean)
	T["head"] = T["torso"] * _ork8_rot(_ork8_bone("head"), nod)
	T["arm_l"] = T["torso"] * _ork8_rot(_ork8_bone("arm_l"), ar_l, roll)
	T["forearm_l"] = T["arm_l"] * _ork8_rot(_ork8_bone("forearm_l"), fa_l)
	T["arm_r"] = T["torso"] * _ork8_rot(_ork8_bone("arm_r"), ar_r, roll)
	T["forearm_r"] = T["arm_r"] * _ork8_rot(_ork8_bone("forearm_r"), fa_r)
	T["thigh_l"] = hips * Transform3D(Basis(), Vector3(0.0, lift_l, 0.0)) * _ork8_rot(_ork8_bone("thigh_l"), th_l)
	T["shin_l"] = T["thigh_l"] * _ork8_rot(_ork8_bone("shin_l"), sh_l)
	T["thigh_r"] = hips * Transform3D(Basis(), Vector3(0.0, lift_r, 0.0)) * _ork8_rot(_ork8_bone("thigh_r"), th_r)
	T["shin_r"] = T["thigh_r"] * _ork8_rot(_ork8_bone("shin_r"), sh_r)
	return T


func _update_ork8_chars(cam: Camera3D) -> void:
	var cpos := cam.global_position
	var now := Time.get_ticks_msec() / 1000.0
	for ch in _ork8_chars:
		var body: Node3D = ch["body"]
		var dt: float = clampf(now - float(ch["last"]), 0.0, 0.1)
		ch["last"] = now
		ch["t"] = float(ch["t"]) + dt
		# --- hin und her laufen, an den Enden kurz stehen bleiben ---
		var a: Vector3 = ch["a"]
		var b: Vector3 = ch["b"]
		if a.distance_to(b) > 0.1:
			if ch["mode"] == "walk":
				var to: Vector3 = ch["target"] - body.position
				to.y = 0.0
				var dist := to.length()
				if dist < 0.05:
					ch["mode"] = "idle"
					ch["wait"] = ORK8_IDLE_TIME
				else:
					body.position += to.normalized() * minf(ORK8_WALK_SPEED * dt, dist)
					body.rotation.y = atan2(to.x, to.z)
			else:
				ch["wait"] = float(ch["wait"]) - dt
				if float(ch["wait"]) <= 0.0:
					ch["target"] = a if (ch["target"] as Vector3).is_equal_approx(b) else b
					ch["mode"] = "walk"
		var pose := _ork8_pose(ch["mode"], ch["t"])
		var origin := body.global_position
		var mid := origin + Vector3.UP * 0.95
		# --- passende Ansicht nach Blickwinkel ---
		var d: Vector3 = body.global_transform.affine_inverse() * cpos
		var yaw := rad_to_deg(atan2(d.x, d.z))
		var elev := rad_to_deg(atan2(d.y - 0.95, Vector2(d.x, d.z).length()))
		var best := ""
		var best_diff := 999.0
		for vn in ORK8_VIEWS:
			if float(ORK8_VIEWS[vn]["pitch"]) > 0.0:
				continue
			var diff := absf(wrapf(yaw - float(ORK8_VIEWS[vn]["yaw"]), -180.0, 180.0))
			if diff < best_diff:
				best_diff = diff
				best = vn
		if ch["mode"] == "idle" and elev > ORK8_TOP_ELEV and ORK8_VIEWS.has("top") and absf(wrapf(yaw - float((ORK8_VIEWS.get("top", {}) as Dictionary).get("yaw", 0.0)), -180.0, 180.0)) < 35.0:
			best = "top"
		var v: Dictionary = ORK8_VIEWS[best]
		# Achsen der Ansicht (im Raum des Orks)
		var vy := deg_to_rad(float(v["yaw"]))
		var vp := deg_to_rad(float(v["pitch"]))
		var vdir := Vector3(sin(vy) * cos(vp), sin(vp), cos(vy) * cos(vp))
		var vr := (-vdir).cross(Vector3.UP).normalized()
		var vu := vr.cross(-vdir)
		# Ebene zur Kamera
		var n: Vector3 = cpos - mid
		if n.length() < 0.001:
			continue
		n = n.normalized()
		var rc := Vector3.UP.cross(n)
		if rc.length() < 0.001:
			rc = body.global_transform.basis.x
		rc = rc.normalized()
		var uc := n.cross(rc).normalized()
		var ox: float = v["ox"]
		var oy: float = v["oy"]
		for p in ch["quads"]:
			var mi: MeshInstance3D = ch["quads"][p]
			if not v["parts"].has(p):
				mi.visible = false
				continue
			mi.visible = true
			var pm: Array = v["parts"][p]
			var w := float(pm[2])
			var h := float(pm[3])
			if ch["view"] != best:
				(mi.material_override as StandardMaterial3D).albedo_texture = ch["tex"][best][p]
				(mi.mesh as QuadMesh).size = Vector2(w / ORK8_SC, h / ORK8_SC)
			# Bewegung des Gelenks und Drehung des Knochens in dieser Ansicht
			var bn: Array = ORK8_BONES[p]
			var pr := Vector3(bn[0], bn[1], bn[2])
			var vb := Vector3(bn[3], bn[4], bn[5]) - pr
			var xf: Transform3D = pose[p]
			var mv := (xf * pr) - pr
			var vn3 := xf.basis * vb
			var dx := roundf(mv.dot(vr) * ORK8_SC)
			var dy := roundf(-mv.dot(vu) * ORK8_SC)
			var a0 := Vector2(vb.dot(vr), -vb.dot(vu))
			var a1 := Vector2(vn3.dot(vr), -vn3.dot(vu))
			var ang := 0.0
			if a0.length() > 0.15 * vb.length() and a1.length() > 0.15 * vb.length():
				ang = wrapf(a1.angle() - a0.angle(), -PI, PI)
				if absf(ang) < deg_to_rad(3.0):
					ang = 0.0
			var depth := float(pm[4]) + mv.dot(vdir)
			# Bildmitte des Teils: um das Gelenk gedreht
			var gx := float(pm[5]) + dx
			var gy := float(pm[6]) + dy
			var o := Vector2(float(pm[0]) + w / 2.0 - float(pm[5]), float(pm[1]) + h / 2.0 - float(pm[6]))
			var cs := cos(ang)
			var sn := sin(ang)
			var cx := gx + o.x * cs - o.y * sn
			var cy := gy + o.x * sn + o.y * cs
			var pos := origin + rc * ((cx - ox) / ORK8_SC) + uc * ((oy - cy) / ORK8_SC)
			var bx := rc * cs - uc * sn
			var by := rc * sn + uc * cs
			# entlang der Sichtlinie in die echte Tiefe schieben (sieht von der Kamera aus gleich aus)
			var dist2 := (pos - cpos).length()
			var f := 1.0
			if dist2 > 0.01:
				f = clampf((dist2 - depth) / dist2, 0.5, 1.5)
			mi.global_transform = Transform3D(Basis(bx * f, by * f, n), cpos + (pos - cpos) * f)
		ch["view"] = best


# --- Ork-Krieger mit Skelett und Idle-Animation (GLB aus Rodin, Pixel-Textur eingebaut) ---
const ORC_ANIM_GLB := "res://models/orc_animiert.glb"


func _add_orc_animated(pos: Vector3, rot_y: float = 0.0, height: float = 2.1) -> bool:
	# GLB direkt von der Festplatte laden (funktioniert auch ohne Import im Editor)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(ProjectSettings.globalize_path(ORC_ANIM_GLB), state)
	if err != OK:
		push_error("Ork-GLB konnte nicht geladen werden: " + str(err))
		return false
	var scene: Node = doc.generate_scene(state)
	if scene == null or not (scene is Node3D):
		return false
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y
	add_child(body)
	var model := scene as Node3D
	model.scale = Vector3.ONE * (height / 1.754)
	body.add_child(model)
	# harte Pixel auf allen Flaechen des Modells
	_set_nearest(model)
	# Kollision
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = height
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, height / 2.0, 0.0)
	body.add_child(col)
	# Idle-Animation in Schleife abspielen
	var ap := _find_anim_player(model)
	if ap != null:
		var names := ap.get_animation_list()
		if names.size() > 0:
			var anim := ap.get_animation(names[0])
			anim.loop_mode = Animation.LOOP_LINEAR
			ap.play(names[0])
	return true


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for c in node.get_children():
		var r := _find_anim_player(c)
		if r != null:
			return r
	return null


func _set_nearest(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.mesh != null:
			for s in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(s)
				if mat is BaseMaterial3D:
					var m2 := (mat as BaseMaterial3D).duplicate() as BaseMaterial3D
					m2.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
					m2.cull_mode = BaseMaterial3D.CULL_DISABLED
					mi.set_surface_override_material(s, m2)
	for c in node.get_children():
		_set_nearest(c)


# --- 2D-Pixelfiguren mit Animation (Sprite-Sheet, Figur dreht sich zur Kamera) ------
# sheet: Bild mit allen Animations-Bildern nebeneinander, gleich gross (frame_w x frame_h)
# char_px: wie viele Pixel die Figur im Bild hoch ist, height_m: wie gross sie im Spiel sein soll
# feet_row: Pixel-Zeile, in der die Fuesse stehen
func _add_sprite_char(sheet: String, frame_w: int, frame_h: int, frames: int, fps: float, pos: Vector3, char_px: float, height_m: float, feet_row: float) -> AnimatedSprite3D:
	var tex := _load_tex(sheet)
	if tex == null:
		return null
	var sf := SpriteFrames.new()
	sf.set_animation_loop("default", true)
	sf.set_animation_speed("default", fps)
	for i in frames:
		var at := AtlasTexture.new()
		at.atlas = tex
		at.region = Rect2(i * frame_w, 0, frame_w, frame_h)
		sf.add_frame("default", at)
	var body := StaticBody3D.new()
	body.position = pos
	add_child(body)
	var spr := AnimatedSprite3D.new()
	spr.sprite_frames = sf
	spr.pixel_size = height_m / char_px
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.shaded = true
	spr.double_sided = true
	spr.position = Vector3(0.0, (feet_row - frame_h / 2.0) * spr.pixel_size, 0.0)   # Fuesse auf dem Boden
	body.add_child(spr)
	spr.play("default")
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = height_m
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, height_m / 2.0, 0.0)
	body.add_child(col)
	return spr


# --- Ork als 2D-Pixelfigur mit Richtungen (SpriteCook: vorn / hinten / Seite) ----------
# Je nachdem, von wo die Kamera schaut, wird Vorder-, Rueck- oder Seitenansicht gezeigt.
const ORK_DIR := "res://textures/ork/"
const ORK_FRAME := 82          # Bildgroesse in Pixeln (neuer schlanker Ork)
const ORK_CHAR_PX := 76.0      # Figurhoehe im Bild (Pixel)
const ORK_FEET_ROW := 79.5     # Pixel-Zeile der Fuesse
var _dir_sprites: Array = []   # [Node3D, AnimatedSprite3D, Name der Animation ("idle"/"walk")]


func _add_ork_sprite(pos: Vector3, rot_y: float = 0.0, height_m: float = 2.1) -> void:
	var sf := SpriteFrames.new()
	sf.remove_animation("default")
	for anim in ["idle", "walk"]:
		for d in ["down", "up", "right"]:
			var tex := _load_tex(ORK_DIR + "ork_" + anim + "_" + d + ".png")
			if tex == null:
				continue
			var nm: String = anim + "_" + d
			sf.add_animation(nm)
			sf.set_animation_loop(nm, true)
			sf.set_animation_speed(nm, 8.0)
			for i in tex.get_width() / ORK_FRAME:
				var at := AtlasTexture.new()
				at.atlas = tex
				at.region = Rect2(i * ORK_FRAME, 0, ORK_FRAME, ORK_FRAME)
				sf.add_frame(nm, at)
	if not sf.has_animation("idle_down"):
		return
	var body := StaticBody3D.new()
	body.position = pos
	body.rotation.y = rot_y      # Blickrichtung des Orks (0 = schaut nach +z)
	add_child(body)
	var spr := AnimatedSprite3D.new()
	spr.sprite_frames = sf
	spr.pixel_size = height_m / ORK_CHAR_PX
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spr.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	spr.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	spr.shaded = true
	spr.double_sided = true
	spr.position = Vector3(0.0, (ORK_FEET_ROW - ORK_FRAME / 2.0) * spr.pixel_size, 0.0)
	body.add_child(spr)
	spr.play("idle_down")
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = height_m
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, height_m / 2.0, 0.0)
	body.add_child(col)
	_dir_sprites.append([body, spr, "idle"])


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for e in _dir_sprites:
		var body: Node3D = e[0]
		var spr: AnimatedSprite3D = e[1]
		# Kamera-Position im Blickraum des Orks: +z = vor ihm, -z = hinter ihm
		var d: Vector3 = body.global_transform.affine_inverse() * cam.global_position
		var ang := rad_to_deg(atan2(d.x, d.z))
		var dir := "right"
		var flip := false
		if absf(ang) < 50.0:
			dir = "down"           # Kamera vor ihm -> Gesicht
		elif absf(ang) > 130.0:
			dir = "up"             # Kamera hinter ihm -> Ruecken
		else:
			flip = d.x > 0.0       # Seitenansicht, fuer die andere Seite gespiegelt
		var nm: String = e[2] + "_" + dir
		if spr.animation != nm and spr.sprite_frames.has_animation(nm):
			var f := spr.frame
			spr.play(nm)
			spr.frame = f
		spr.flip_h = flip
	_update_pixel_chars(cam)
	_update_teile_chars(cam)
	_update_ork8_chars(cam)
	_update_ork48_chars(cam)
	_update_winter(cam)
	_update_footprints(_delta)


# --- Moria-Osttor (Modell dbmgate2 aus Age of the Ring, ohne Treppe) ----------
# Tor mit Durchgang im Fels, an der Stirnwand am Ende der Halle.
const OSTTOR_Z := -51.7      # Vorderkante des Tors (Rueckseite des Felsens liegt an der Wand)


const OUT_CUT := 7.28   # Aussentor: so viel vom Tor (ab Vorderkante) wird abgeschnitten -> buendig mit der Bergwand


# outside_cut = true: Tor ohne Torbogen und Torfelsen, Gang endet buendig in der Bergwand
func _add_osttor(z_pos: float = OSTTOR_Z, rot_y: float = 0.0, outside_cut: bool = false) -> void:
	var root := Node3D.new()
	root.position = Vector3(0.0, 0.03, z_pos)   # minimal hoeher, damit der Torboden nicht mit dem Hallenboden flackert
	root.rotation.y = rot_y
	add_child(root)
	var z0 := 0.0                 # Beginn des Gangs (lokal)
	if outside_cut:
		z0 = -OUT_CUT
	var glen := TUNNEL_LEN + z0   # Laenge des sichtbaren Gangs
	# Fliesenboden im Durchgang (gleicher Boden wie in der Halle)
	var gang_mat := StandardMaterial3D.new()
	gang_mat.albedo_texture = _load_tex(FLOOR_TEXTURE)
	gang_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	gang_mat.uv1_scale = Vector3(5.2 / TILE_METERS, glen / TILE_METERS, 1.0)
	gang_mat.roughness = 0.9
	var gang_plane := PlaneMesh.new()
	gang_plane.size = Vector2(5.2, glen)
	var gang_mi := MeshInstance3D.new()
	gang_mi.mesh = gang_plane
	gang_mi.material_override = gang_mat
	gang_mi.position = Vector3(0.0, 0.04, z0 - glen / 2.0)
	root.add_child(gang_mi)
	# begehbarer Boden im Durchgang (der alte Torboden wurde aus dem Modell entfernt)
	var gang_body := StaticBody3D.new()
	gang_body.position = Vector3(0.0, -0.46, z0 - glen / 2.0)
	var gang_shape := BoxShape3D.new()
	gang_shape.size = Vector3(7.2, 1.0, glen)
	var gang_col := CollisionShape3D.new()
	gang_col.shape = gang_shape
	gang_body.add_child(gang_col)
	root.add_child(gang_body)
	# warmes Licht im Durchgang
	var inner := OmniLight3D.new()
	inner.position = Vector3(0.0, 5.0, z0 - glen / 2.0)
	inner.light_color = Color(1.0, 0.55, 0.25)
	inner.light_energy = 3.0
	inner.omni_range = 16.0
	if outside_cut:
		# Ausgang nach draussen: warmes Licht bleibt im Gang, draussen nur die blaue Winternacht (17.12.2026)
		inner.omni_range = 7.0
		inner.omni_attenuation = 1.6
	root.add_child(inner)
	# Torbogen in der Farbe der Saeulen (gleiche Steintextur und Helligkeit)
	var tor_mat := _pillar_material.duplicate() as StandardMaterial3D
	tor_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# hinter den Fugen zwischen Gangwand und schraeger Decke: Stein statt dunkler Luecke
	if outside_cut:
		# nur beim Ausgang nach draussen: Stein hinter den Fugen (innen bleibt der Torbogen wie im Original)
		var fl := TUNNEL_LEN + z0
		for side in [-1.0, 1.0]:
			_mat_box_local(root, Vector3(side * 2.675, 4.6, z0 - fl / 2.0), Vector3(1.25, 9.2, fl), tor_mat)
		_mat_box_local(root, Vector3(0.0, 9.15, z0 - fl / 2.0), Vector3(4.5, 0.4, fl), tor_mat)
	if outside_cut:
		_add_mesh_piece(root, "res://models/osttor_tor_aussen.obj", "res://textures/osttor_tor.png", 1.3, tor_mat)
		return
	# Fels um das Tor (gleiche Moria-Felstextur wie die Waende)
	_add_mesh_piece(root, "res://models/osttor_fels.obj", "res://textures/osttor_fels.png", 1.3)
	_add_mesh_piece(root, "res://models/osttor_tor.obj", "res://textures/osttor_tor.png", 1.3, tor_mat)
	# warmes Licht vor dem Tor
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 6.0, 4.0)
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 2.5
	light.omni_range = 18.0
	root.add_child(light)


func _add_mesh_piece(parent: Node3D, mesh_path: String, tex_path: String, bright: float, mat_override: Material = null) -> void:
	var mesh := _load_obj_mesh(mesh_path)
	if mesh == null:
		push_error("Modell nicht gefunden: " + mesh_path)
		return
	var m: Material = mat_override
	if m == null:
		var sm := StandardMaterial3D.new()
		sm.albedo_texture = _load_tex(tex_path)
		sm.albedo_color = Color(bright, bright, bright)
		sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		sm.cull_mode = BaseMaterial3D.CULL_DISABLED
		sm.roughness = 0.95
		m = sm
	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	body.add_child(mi)
	var sh := ConcavePolygonShape3D.new()
	sh.set_faces(mesh.get_faces())
	sh.backface_collision = true
	var col := CollisionShape3D.new()
	col.shape = sh
	body.add_child(col)
	parent.add_child(body)


# Laedt ein OBJ auch dann, wenn Godot es noch nicht importiert hat (liest die Datei selbst)
func _load_obj_mesh(path: String) -> Mesh:
	var res = load(path)
	if res is Mesh:
		return res as Mesh
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var pv := PackedVector3Array()
	var pt := PackedVector2Array()
	var pn := PackedVector3Array()
	var ov := PackedVector3Array()
	var ot := PackedVector2Array()
	var on := PackedVector3Array()
	while not f.eof_reached():
		var line := f.get_line()
		if line.begins_with("v "):
			var a := line.split(" ", false)
			pv.append(Vector3(float(a[1]), float(a[2]), float(a[3])))
		elif line.begins_with("vt "):
			var a := line.split(" ", false)
			pt.append(Vector2(float(a[1]), 1.0 - float(a[2])))
		elif line.begins_with("vn "):
			var a := line.split(" ", false)
			pn.append(Vector3(float(a[1]), float(a[2]), float(a[3])))
		elif line.begins_with("f "):
			var a := line.split(" ", false)
			for i in range(1, 4):
				var idx := a[i].split("/")
				ov.append(pv[int(idx[0]) - 1])
				ot.append(pt[int(idx[1]) - 1])
				on.append(pn[int(idx[2]) - 1])
	f.close()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = ov
	arr[Mesh.ARRAY_TEX_UV] = ot
	arr[Mesh.ARRAY_NORMAL] = on
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


func _add_crystal_light(pos: Vector3) -> void:
	var light := OmniLight3D.new()
	light.position = pos
	light.light_color = Color(0.45, 0.75, 1.0)
	light.light_energy = 3.0
	light.omni_range = 16.0
	add_child(light)

	var mesh := SphereMesh.new()
	mesh.radius = 0.25
	mesh.height = 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.8, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.75, 1.0)
	mat.emission_energy_multiplier = 3.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)


func _build_far_gate_glow() -> void:
	# Warmes Licht am Ende der Halle, wie in den Moria-Referenzbildern.
	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 5.0, -HALL_SIZE.y / 2.0 + 4.0)
	light.light_color = Color(1.0, 0.55, 0.25)
	light.light_energy = 6.0
	light.omni_range = 30.0
	add_child(light)


func _spawn_player() -> void:
	var player := CharacterBody3D.new()
	player.set_script(load("res://player.gd"))
	player.position = Vector3(0.0, 1.0, HALL_SIZE.y / 2.0 - 16.0)   # vor dem Tor auf der Startseite
	add_child(player)
	_player = player


# --- Ork mit 8 Richtungen aus SpriteCook (48x48, auf 64x64 Leinwand gelegt) ---
const ORK48_DIR := "res://textures/ork48/"
const ORK48_DIRS := ["south", "south-east", "east", "north-east", "north", "north-west", "west", "south-west"]
const ORK48_SC := 23.0          # Pixel pro Meter (Figur ca. 44 px hoch = 1,9 m)
const ORK48_CANVAS := 64.0      # Leinwand der Bilder
const ORK48_GROUND := 54.0      # Zeile der Fusssohlen in der Leinwand
const ORK48_WALK_FRAMES := 8
const ORK48_WALK_FPS := 6.0
const ORK48_TILT := 0.55        # Anteil, um den sich die Figur nach hinten zur Kamera neigt, wenn man von oben schaut
const ORK48_SHADOW := Vector2(1.2, 0.9)   # Schatten unter den Fuessen (Breite, Tiefe in Metern)
const ORK48_LIFT := 0.6         # Bild so weit Richtung Kamera schieben, damit Teile unter der Fusslinie (Axtblatt) nicht im Boden verschwinden
var _ork48_chars: Array = []
var _player: Node3D = null
const ORK_BOESE_DIR := "res://textures/ork_boese/"
const ORK_AXT_DIR := "res://textures/ork_axt/"      # boeser Ork mit Axt und Schild (PixelLab, 10.12.2026)
const ORK_LIEB_DIR := "res://textures/ork_lieb/"    # lieber Ork im EthrA-Look (PixelLab 32px, 11.12.2026)
const ORK_LIEB_SC := 18.0         # Pixel pro Meter fuer die 32px-Orks (Figur ca. 29 px hoch = 1,6 m)
const ORK48_AGGRO := 12.0         # ab dieser Entfernung bemerkt der boese Ork den Spieler
const ORK48_STOP := 1.8           # so nah kommt er heran
const ORK48_TURN := 6.0           # wie schnell er sich zum Spieler dreht
const ORK48_CHASE_SPEED := 1.6


func _add_ork48(pos_a: Vector3, pos_b: Vector3 = Vector3.INF, tex_dir: String = ORK48_DIR, enemy: bool = false, sc: float = ORK48_SC, shadow_k: float = 1.0) -> void:
	if pos_b == Vector3.INF:
		pos_b = pos_a
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	body.position = pos_a
	add_child(body)
	var tex := {}
	for dn in ORK48_DIRS:
		tex[dn] = _load_tex(tex_dir + str(dn) + ".png")
	var walk := {}
	for dn in ORK48_DIRS:
		var frames: Array = []
		for i in 16:   # so viele Laufbilder wie vorhanden (blauer Ork 8, Ork mit Axt 6)
			var wp := tex_dir + "walk_" + str(dn) + "_%d.png" % i
			if not (ResourceLoader.exists(wp) or FileAccess.file_exists(wp)):
				break
			frames.append(_load_tex(wp))
		walk[dn] = frames
	# Zwischenansichten (22,5 Grad versetzt), nur wenn vorhanden: zw_1 = zwischen south und south-east usw.
	var zw := {}
	for k in range(1, 16, 2):
		var zp := tex_dir + "zw_%d.png" % k
		if ResourceLoader.exists(zp) or FileAccess.file_exists(zp):
			zw[k] = _load_tex(zp)
	var m := StandardMaterial3D.new()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Ausrichtung zur Kamera passiert per Code (_update_ork48_chars), mit leichter Neigung von oben
	m.roughness = 1.0
	m.metallic_specular = 0.0
	m.albedo_texture = tex["south"]
	var q := QuadMesh.new()
	var s := ORK48_CANVAS / sc
	q.size = Vector2(s, s)
	q.center_offset = Vector3(0.0, (ORK48_GROUND - ORK48_CANVAS / 2.0) / sc, 0.0)   # Fuesse auf dem Boden
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	# Schatten: flacher Pixel-Fleck auf dem Boden, laeuft mit der Figur mit
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sm.albedo_texture = _ork48_shadow_tex()
	sm.render_priority = -1
	var sq := PlaneMesh.new()
	sq.size = ORK48_SHADOW * shadow_k
	var shadow := MeshInstance3D.new()
	shadow.mesh = sq
	shadow.material_override = sm
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position = Vector3(0.0, 0.02, 0.0)
	body.add_child(shadow)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.45
	shape.height = 1.9
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position = Vector3(0.0, 0.95, 0.0)
	body.add_child(col)
	var walking := pos_a.distance_to(pos_b) > 0.1
	_ork48_chars.append({"body": body, "mi": mi, "mat": m, "tex": tex, "walk": walk, "zw": zw, "shadow": shadow, "shown": null, "enemy": enemy,
		"a": pos_a, "b": pos_b, "target": pos_b, "mode": "walk" if walking else "idle",
		"wait": ORK8_IDLE_TIME, "t": 0.0, "last": Time.get_ticks_msec() / 1000.0})


func _update_ork48_chars(cam: Camera3D) -> void:
	var cpos := cam.global_position
	var now := Time.get_ticks_msec() / 1000.0
	for ch in _ork48_chars:
		var body: Node3D = ch["body"]
		var dt: float = clampf(now - float(ch["last"]), 0.0, 0.1)
		ch["last"] = now
		ch["t"] = float(ch["t"]) + dt
		# --- hin und her laufen, an den Enden kurz stehen bleiben ---
		var a: Vector3 = ch["a"]
		var b: Vector3 = ch["b"]
		if bool(ch["enemy"]):
			_ork48_enemy_ai(ch, body, dt)
		elif a.distance_to(b) > 0.1:
			if ch["mode"] == "walk":
				var to: Vector3 = ch["target"] - body.position
				to.y = 0.0
				var dist := to.length()
				if dist < 0.05:
					ch["mode"] = "idle"
					ch["wait"] = ORK8_IDLE_TIME
				else:
					body.position += to.normalized() * minf(ORK8_WALK_SPEED * dt, dist)
					body.rotation.y = atan2(to.x, to.z)
			else:
				ch["wait"] = float(ch["wait"]) - dt
				if float(ch["wait"]) <= 0.0:
					ch["target"] = a if (ch["target"] as Vector3).is_equal_approx(b) else b
					ch["mode"] = "walk"
		# --- Richtung nach Blickwinkel: Kamera vor ihm = south, rechts von ihm = west usw. ---
		var d: Vector3 = body.global_transform.affine_inverse() * cpos
		var yaw := rad_to_deg(atan2(d.x, d.z))
		var idx := posmod(int(roundf(-yaw / 45.0)), 8)
		var dn: String = ORK48_DIRS[idx]
		var t2: Texture2D = ch["tex"][dn]
		# im Stand: feinere Drehung mit Zwischenansicht, falls es eine gibt
		var i16 := posmod(int(roundf(-yaw / 22.5)), 16)
		if ch["mode"] != "walk" and i16 % 2 == 1 and (ch["zw"] as Dictionary).has(i16):
			t2 = ch["zw"][i16]
		var bob := 0.0
		if ch["mode"] == "walk":
			var wf: Array = ch["walk"][dn]
			if wf.size() > 0:
				var fr := int(float(ch["t"]) * ORK48_WALK_FPS) % wf.size()
				t2 = wf[fr]   # Laufbilder in allen 8 Richtungen
		if ch["shown"] != t2:
			(ch["mat"] as StandardMaterial3D).albedo_texture = t2
			ch["shown"] = t2
		# zur Kamera drehen und von oben leicht nach hinten neigen (Drehpunkt an den Fuessen)
		var mi: MeshInstance3D = ch["mi"]
		var to_cam := cpos - body.global_position
		var horiz := Vector2(to_cam.x, to_cam.z).length()
		var elev := atan2(to_cam.y - 1.0, maxf(horiz, 0.01))
		var tilt := clampf(elev, 0.0, deg_to_rad(80.0)) * ORK48_TILT
		var face := atan2(to_cam.x, to_cam.z)
		var gt := mi.global_transform
		# entlang der Blicklinie zur Kamera verschieben und passend verkleinern: sieht auf dem Bildschirm gleich aus, liegt aber ueber dem Boden
		var dist := maxf(to_cam.length(), ORK48_LIFT + 0.5)
		var k := (dist - ORK48_LIFT) / dist
		gt.basis = (Basis(Vector3.UP, face) * Basis(Vector3.RIGHT, -tilt)).scaled(Vector3(k, k, k))
		gt.origin = body.global_position + Vector3(0.0, bob, 0.0) + to_cam / dist * ORK48_LIFT
		mi.global_transform = gt
		# Schatten beim Laufen leicht mitpulsieren lassen
		var shd: MeshInstance3D = ch["shadow"]
		var pulse := 1.0
		if ch["mode"] == "walk":
			pulse = 0.94 + 0.06 * absf(cos(float(ch["t"]) * ORK48_WALK_FPS * PI / 4.0))
		shd.scale = Vector3(pulse, 1.0, pulse)


# Boeser Ork: dreht sich weich zum Spieler und kommt auf ihn zu, bleibt kurz vor ihm stehen
func _ork48_enemy_ai(ch: Dictionary, body: Node3D, dt: float) -> void:
	ch["mode"] = "idle"
	if _player == null or not is_instance_valid(_player):
		return
	var to: Vector3 = _player.global_position - body.global_position
	to.y = 0.0
	var dist := to.length()
	if dist > ORK48_AGGRO or dist < 0.01:
		return
	var want := atan2(to.x, to.z)
	body.rotation.y = lerp_angle(body.rotation.y, want, clampf(ORK48_TURN * dt, 0.0, 1.0))
	if dist > ORK48_STOP:
		body.position += to.normalized() * minf(ORK48_CHASE_SPEED * dt, dist - ORK48_STOP)
		ch["mode"] = "walk"


# Pixel-Schatten (16x16, harte Stufen wie Pixel-Art), wird einmal erzeugt und geteilt
var _ork48_shadow_cache: ImageTexture = null
func _ork48_shadow_tex() -> ImageTexture:
	if _ork48_shadow_cache != null:
		return _ork48_shadow_cache
	var n := 16
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := (float(x) + 0.5 - n / 2.0) / (n / 2.0)
			var dy := (float(y) + 0.5 - n / 2.0) / (n / 2.0)
			var r := sqrt(dx * dx + dy * dy)
			var a := 0.0
			if r < 0.55:
				a = 0.75
			elif r < 0.8:
				a = 0.55
			elif r < 1.0:
				a = 0.3
			img.set_pixel(x, y, Color(0.02, 0.02, 0.05, a))
	_ork48_shadow_cache = ImageTexture.create_from_image(img)
	return _ork48_shadow_cache


# --- Winter draussen: Schnee, Schneefall, Nacht in Blau, blaue Lichter (17.12.2026) -----------------
# Vorbild: Leons Videos (verschneiter Wald bei Nacht, alles tiefblau, Dunst, Schneefall, blaue Lampe).
# Draussen = alles vor der Bergwand (z groesser als OUT_START_Z). Im Berg schneit es nicht.
const OUT_START_Z := 71.5          # Bergwand: ab hier ist man draussen
const BRIDGE_LEN := 40.0           # 19.12.: Steinbruecke vom Tor ueber die Schlucht zum Schneegebiet
const SNOW_Z0 := OUT_START_Z + BRIDGE_LEN   # hier beginnt das Schneegebiet (Kante zur Schlucht)
const SNOW_STEP := 1.0             # Rasterabstand des Schneebodens (Meter)
const SNOW_PATH_W := 4.6           # Breite des Wegs zum Tor
const SNOW_PATH_EDGE := 0.8        # Rand des Wegs (Schneewall)
const SNOW_DEPTH := 0.55           # so viel tiefer liegt der Weg als der Schnee daneben
const SNOW_BUMPS := 0.75           # Hoehe der Unebenheiten (Hubbel, Verwehungen)
const SNOW_TEXTURE := "res://textures/schnee.png"
const SNOW_TILE_M := 2.0           # eine Kachel der Schneetextur = 2 m
const SNOWFALL_AMOUNT := 7000      # Schneeflocken um die Kamera
const SNOWFALL_BOX := Vector3(24.0, 12.0, 24.0)
const BLUE_LIGHT_COLOR := Color(0.4, 0.68, 1.0)
const BLUE_LIGHT_ENERGY := 20.0
const BLUE_LIGHT_RANGE := 13.0
# Stimmung: [drinnen, draussen] - wird nach der Kameraposition ueberblendet (im Tor-Gang weich)
const AMBIENT_IN := Color(0.30, 0.36, 0.46)
const AMBIENT_OUT := Color(0.02, 0.17, 0.58)
const AMBIENT_E_IN := 0.7
const AMBIENT_E_OUT := 0.55
const FOG_IN := Color(0.04, 0.06, 0.09)
const FOG_OUT := Color(0.02, 0.10, 0.30)
const FOG_D_IN := 0.004
const FOG_D_OUT := 0.0045          # 19.12.: duenner, damit man ins Tal schauen kann (vorher 0,013)

var _env: Environment = null
var _sun: DirectionalLight3D = null
var _snowfall: GPUParticles3D = null
var _snow_noise: FastNoiseLite = null
var _snow_noise2: FastNoiseLite = null

const SNOWFLAKE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float out_z = 71.5;
uniform vec4 flake_color : source_color = vec4(0.78, 0.86, 1.0, 1.0);
varying float wz;
void vertex() {
	// Flocke dreht sich immer zur Kamera
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	wz = MODEL_MATRIX[3].z;
	if (distance(MODEL_MATRIX[3].xyz, INV_VIEW_MATRIX[3].xyz) < 1.2) {
		VERTEX = vec3(0.0);   // direkt vor der Kamera keine riesigen Flocken
	}
}
void fragment() {
	if (wz < out_z) {
		discard;   // im Berg schneit es nicht
	}
	ALBEDO = flake_color.rgb;
}
"""


# Weg zum Tor: geht gerade aus dem Tor heraus und schwingt dann sanft durchs Tal
func _snow_path_x(z: float) -> float:
	var z2 := z - BRIDGE_LEN                # Weg wie vorher, nur um die Bruecke nach hinten versetzt
	var w := clampf((z2 - 84.0) / 26.0, 0.0, 1.0)
	w = w * w * (3.0 - 2.0 * w)
	return 11.0 * sin((z2 - 84.0) / 34.0) * w


func _snow_height(x: float, z: float) -> float:
	var d := absf(x - _snow_path_x(z))
	var m := clampf((d - SNOW_PATH_W / 2.0) / SNOW_PATH_EDGE, 0.0, 1.0)
	m = m * m * (3.0 - 2.0 * m)                          # 0 = auf dem Weg, 1 = tiefer Schnee daneben
	var bump := _snow_noise.get_noise_2d(x, z) * 0.5 + 0.5
	var fine := _snow_noise2.get_noise_2d(x, z)
	var h := SNOW_DEPTH + bump * SNOW_BUMPS + fine * 0.07
	# Verwehungen: an den Talwaenden und an der Bergwand liegt mehr Schnee
	h += 1.6 * clampf((absf(x) - 82.0) / 18.0, 0.0, 1.0)
	h += 1.4 * clampf((z - VALLEY_END_Z + 25.0) / 25.0, 0.0, 1.0)
	# Weg: festgetretener Schnee, nur leicht uneben; im Tor-Gang genau auf Hoehe des Gangbodens
	# Weg: festgetretener Schnee, vorne genau auf Hoehe der Bruecke
	var path_h := fine * 0.03 * clampf((z - SNOW_Z0 - 6.5) / 6.0, 0.0, 1.0)
	var hh := lerpf(path_h, h, m)
	# zur Klippe und zur Schlucht vorne hin rundet sich der Schnee ab (Kante); der Weg bleibt auf Brueckenhoehe
	var e := clampf((CLIFF_X + 7.0 - x) / 8.0, 0.0, 1.0)
	var ef := clampf((SNOW_Z0 + 7.0 - z) / 8.0, 0.0, 1.0)
	return hh - e * e * 1.8 - ef * ef * 1.8 * m


func _build_snow_ground() -> void:
	_snow_noise = FastNoiseLite.new()
	_snow_noise.seed = 17
	_snow_noise.frequency = 0.09
	_snow_noise.fractal_octaves = 3
	_snow_noise2 = FastNoiseLite.new()
	_snow_noise2.seed = 5
	_snow_noise2.frequency = 0.35
	var x0 := CLIFF_X - 1.0                         # Schnee endet an der Klippe (19.12.: vorher Talwand)
	var z0 := SNOW_Z0 - 1.0                          # 19.12.: Schnee erst hinter der Bruecke (vorher ab der Bergwand)
	var nx := int(round((VALLEY_HALF_W + 6.0 - x0) / SNOW_STEP)) + 1
	var nz := int(round((VALLEY_END_Z + 6.0 - z0) / SNOW_STEP)) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = _snow_height(x0 + i * SNOW_STEP, z0 + j * SNOW_STEP)
	# Gitter-Mesh mit weichen Normalen, Weg etwas dunkler/blauer (festgetreten)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	verts.resize(nx * nz)
	norms.resize(nx * nz)
	uvs.resize(nx * nz)
	cols.resize(nx * nz)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			var x := x0 + i * SNOW_STEP
			var z := z0 + j * SNOW_STEP
			verts[k] = Vector3(x, hs[k], z)
			var hl := hs[j * nx + maxi(i - 1, 0)]
			var hr := hs[j * nx + mini(i + 1, nx - 1)]
			var hd := hs[maxi(j - 1, 0) * nx + i]
			var hu := hs[mini(j + 1, nz - 1) * nx + i]
			norms[k] = Vector3(hl - hr, 2.0 * SNOW_STEP, hd - hu).normalized()
			uvs[k] = Vector2(x, z) / SNOW_TILE_M
			var d := absf(x - _snow_path_x(z))
			var m := clampf((d - SNOW_PATH_W / 2.0) / SNOW_PATH_EDGE, 0.0, 1.0)
			# Weg festgetreten (etwas dunkler), Boeschung am Wegrand im Schatten, tiefer Schnee hell
			var bank := 1.0 - absf(m - 0.5) * 2.0
			cols[k] = Color(0.60, 0.68, 0.88).lerp(Color(1, 1, 1), m).darkened(0.35 * bank)
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			idx.append_array([a, a + 1, a + nx, a + 1, a + nx + 1, a + nx])
	# 19.12.: Schneekante zur Schlucht (vorne) und zur Klippe (links): Rand unregelmaessig (keine gerade Linie)
	# und eine Schnee-"Schuerze", die unter die Kante zurueck bis hinter die Felsen reicht (kein Luftspalt,
	# keine sichtbaren geraden Felskanten)
	var wig := FastNoiseLite.new()
	wig.seed = 31
	wig.frequency = 0.12
	var edges := [[], []]
	for i in nx:
		edges[0].append(i)                  # vordere Kante (j = 0)
	for j in nz:
		edges[1].append(j * nx)             # Kante zur Klippe (i = 0)
	# Rand nach aussen ausfransen (am Weg/an der Bruecke gerade lassen)
	for e in 2:
		for k in edges[e]:
			var v: Vector3 = verts[k]
			var dpath := absf(v.x - _snow_path_x(v.z))
			var keep_straight := clampf((dpath - SNOW_PATH_W / 2.0 - 1.5) / 3.0, 0.0, 1.0) if e == 0 else 1.0
			var off := (0.6 + 0.6 * wig.get_noise_2d(v.x + v.z, 7.0 * e)) * 1.4 * keep_straight
			if e == 0:
				v.z -= off
			else:
				v.x -= off
			verts[k] = v
	var rows := [[0.0, 0.0, 0.0], [1.4, 0.5, 0.15], [3.5, 1.6, 0.3], [7.5, 3.2, 0.45]]   # [tiefer, nach innen, dunkler]
	for e in 2:
		var en := Vector3(0.0, 0.0, -1.0) if e == 0 else Vector3(-1.0, 0.0, 0.0)
		var inward := Vector3(0.0, 0.0, 1.0) if e == 0 else Vector3(1.0, 0.0, 0.0)
		var first := verts.size()
		var list: Array = edges[e]
		for k in list:
			var top: Vector3 = verts[k]
			var jag := wig.get_noise_2d(top.x * 3.0 + top.z * 3.0, 50.0 + e) * 0.5
			for r in rows:
				var down: float = float(r[0]) * (1.0 + jag * (1.0 if float(r[0]) > 0.0 else 0.0))
				var p: Vector3 = top - Vector3(0.0, down, 0.0) + inward * float(r[1])
				verts.append(p)
				norms.append((en + Vector3(0.0, -0.3 if float(r[0]) > 0.0 else 0.4, 0.0)).normalized())
				uvs.append(uvs[k] + Vector2(0.0, float(r[0]) / SNOW_TILE_M))
				cols.append(cols[k].darkened(float(r[2])))
		var nr := rows.size()
		for n in list.size() - 1:
			for r in nr - 1:
				var p: int = first + n * nr + r
				var q: int = p + nr
				idx.append_array([p, q, p + 1, q, q + 1, p + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _load_tex(SNOW_TEXTURE)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.85
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.layers = SNOW_LAYER              # nur der Schnee bekommt Fussabdruecke
	add_child(mi)
	# Kollision: Hoehenfeld mit denselben Werten (man laeuft im Weg tiefer als im Schnee daneben)
	var shape := HeightMapShape3D.new()
	shape.map_width = nx
	shape.map_depth = nz
	shape.map_data = hs
	var body := StaticBody3D.new()
	body.position = Vector3(x0 + (nx - 1) * SNOW_STEP / 2.0, 0.0, z0 + (nz - 1) * SNOW_STEP / 2.0)
	body.scale = Vector3(SNOW_STEP, 1.0, SNOW_STEP)
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	add_child(body)


func _build_snowfall() -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = SNOWFALL_BOX
	pm.direction = Vector3(0.15, -1.0, 0.05)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.7
	pm.initial_velocity_max = 1.3
	pm.gravity = Vector3(0.12, -0.35, 0.05)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.6
	pm.turbulence_noise_scale = 6.0
	pm.turbulence_influence_min = 0.02
	pm.turbulence_influence_max = 0.08
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var sh := Shader.new()
	sh.code = SNOWFLAKE_SHADER
	var fm := ShaderMaterial.new()
	fm.shader = sh
	fm.set_shader_parameter("out_z", OUT_START_Z)
	quad.material = fm
	var p := GPUParticles3D.new()
	p.amount = SNOWFALL_AMOUNT
	p.lifetime = 16.0
	p.preprocess = 16.0
	p.local_coords = false
	p.process_material = pm
	p.draw_pass_1 = quad
	p.visibility_aabb = AABB(-SNOWFALL_BOX * 2.0, SNOWFALL_BOX * 4.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = Vector3(0.0, 8.0, OUT_START_Z + 20.0)
	add_child(p)
	_snowfall = p


func _add_blue_light(pos: Vector3) -> void:
	# nur das blaue Licht (Lampen/Lichtquellen kommen spaeter dazu)
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = BLUE_LIGHT_COLOR
	l.light_energy = BLUE_LIGHT_ENERGY
	l.omni_range = BLUE_LIGHT_RANGE
	l.omni_attenuation = 1.7
	l.light_volumetric_fog_energy = 5.0
	add_child(l)


func _build_winter() -> void:
	_build_snow_ground()
	_foot_textures()
	_build_snowfall()
	# blaue Lichter an manchen Stellen am Weg (abwechselnd links/rechts)
	var side := 1.0
	for z0 in [86.0, 112.0, 141.0, 175.0, 212.0, 252.0]:
		var z: float = z0 + BRIDGE_LEN
		var x := _snow_path_x(z) + side * (SNOW_PATH_W / 2.0 + 1.2)
		_add_blue_light(Vector3(x, _snow_height(x, z) + 2.8, z))
		_blue_light_xz.append(Vector2(x, z))
		side = -side
	_build_fir_trees()     # 19.12.2026: Tannen auf dem Schnee (nicht auf dem Weg)


func _update_winter(cam: Camera3D) -> void:
	if _env == null:
		return
	var cz := cam.global_position.z
	var t := clampf((cz - 62.0) / 14.0, 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)          # 0 = im Berg, 1 = draussen
	_env.ambient_light_color = AMBIENT_IN.lerp(AMBIENT_OUT, t)
	_env.ambient_light_energy = lerpf(AMBIENT_E_IN, AMBIENT_E_OUT, t)
	_env.fog_light_color = FOG_IN.lerp(FOG_OUT, t)
	_env.fog_density = lerpf(FOG_D_IN, FOG_D_OUT, t)
	_env.fog_sky_affect = lerpf(0.0, 0.12, t)        # 19.12.: Himmel mit Mond und Wolken bleibt sichtbar (vorher 0,85)
	_env.fog_height = -95.0
	_env.fog_height_density = lerpf(0.0, 0.02, t)    # Taeler unter der Klippe fuellen sich mit Nebel
	_env.volumetric_fog_density = lerpf(0.0, 0.006, t)
	_env.glow_intensity = lerpf(0.0, 0.7, t)
	# 20.12.: Berge nur sichtbar, wenn man (fast) draussen ist (sonst schimmern sie durch Ritzen in den Hallen)
	for mn in _mountain_nodes:
		mn.visible = t > 0.01
	if _snowfall != null:
		_snowfall.visible = cz > 50.0
		_snowfall.global_position = cam.global_position + Vector3(0.0, 3.0, 0.0)


# --- Tannen oben auf dem Schnee (19.12.2026) --------------------------------------------------------
# Modelle aus Leons Paket "realistic fir trees pack" (models/tannen/tannen.glb): 9 Tannen (3 gross, 3 mittel,
# 3 klein) mit je 4 Detailstufen (LOD0..LOD2 + Billboard). Nah: LOD1, mittel: LOD2, weit: Billboard.
# Verteilt als lockerer Wald links und rechts vom Weg; auf dem Weg, direkt daneben, vor dem Tor und an den
# blauen Lichtern bleibt frei. Zwischen Weg und Klippe nur wenige Baeume, damit Tal und Mond sichtbar bleiben.
# Auf den Aesten liegt etwas Schnee (eigener Shader, oben liegende Flaechen werden weiss).
const TANNEN_GLB := "res://models/tannen/tannen.glb"
const TANNEN_ABSTAND := 9.0          # mittlerer Abstand der Baeume im Wald (Meter) (20.12.: 5,5 -> 6,5 -> 9, Baeume sind groesser)
const TANNEN_GROESSE := 3.0          # 20.12.2026: alle Tannen 3x so gross wie im Modell (erst 1,5, dann doppelt; grosse jetzt ca. 24-28 m)
const TANNEN_STAMM := 1.8            # 20.12.2026: Stamm zusaetzlich so viel dicker (nur der Stamm, nicht die Aeste)
const TANNEN_WEG_FREI := 2.5         # so viel bleibt neben dem Weg (ab dem Schneewall) mindestens frei
const TANNEN_KLIPPE_DICHTE := 0.8    # zwischen Weg und Klippe nur so viele Baeume (Anteil) (20.12.: 0,3 -> 0,8, Leon: rechts zu wenig)
const TANNEN_KLIPPE_FREI := 6.0      # Abstand zur Klippenkante
const TANNEN_SCHNEE := 0.85          # wie viel Schnee auf den Aesten liegt (0 = keiner)
const TANNEN_LOD_NAH := 80.0         # bis hier LOD1 (fein)  (20.12.: 35 -> 50 -> 80, Baeume groesser)
const TANNEN_LOD_WEIT := 180.0       # bis hier LOD2, danach Billboard  (85 -> 120 -> 180)
const TANNEN_ARTEN := [0.16, 0.16, 0.13, 0.14, 0.14, 0.12, 0.05, 0.05, 0.05]   # Haeufigkeit: gross 1-3, mittel 1-3, klein 1-3

const TANNE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_normal = true;
uniform float snow = 0.6;
uniform float snow_flat = 0.0;     // Billboards: fester Schneeanteil (haben keine nach oben zeigenden Flaechen)
uniform vec4 snow_col : source_color = vec4(0.80, 0.86, 1.0, 1.0);
uniform float stamm = 1.0;         // Rinde: Stamm (nah an der Mittelachse) so viel dicker, Aeste aussen bleiben
varying float wy;
float h21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
void vertex() {
	if (stamm != 1.0) {
		float r = length(VERTEX.xz);
		VERTEX.xz *= mix(stamm, 1.0, smoothstep(0.25, 0.75, r));
	}
	wy = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}
void fragment() {
	vec4 a = texture(albedo_tex, UV);
	float up = FRONT_FACING ? wy : -wy;
	float s = clamp(smoothstep(-0.05, 0.55, up) * snow + snow_flat, 0.0, 1.0);
	s *= smoothstep(0.1, 0.45, h21(floor(UV * 40.0)) + 0.3);   // Schnee in Flecken
	ALBEDO = mix(a.rgb, snow_col.rgb, s);
	ALPHA = a.a;
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = mix(0.92, 0.6, s);
}
"""

var _blue_light_xz: Array[Vector2] = []
var _tanne_shader: Shader = null
var _tanne_mats := {}


func _tanne_xform(root: Node, n: Node) -> Transform3D:
	var x := Transform3D.IDENTITY
	while n != null and n != root:
		if n is Node3D:
			x = (n as Node3D).transform * x
		n = n.get_parent()
	return x


func _tanne_material(src: Material, is_bark: bool, is_billboard: bool) -> Material:
	if _tanne_mats.has(src):
		return _tanne_mats[src]
	var m: Material = src
	var std := src as StandardMaterial3D
	if std != null:
		if _tanne_shader == null:
			_tanne_shader = Shader.new()
			_tanne_shader.code = TANNE_SHADER
		var sm := ShaderMaterial.new()
		sm.shader = _tanne_shader
		sm.set_shader_parameter("albedo_tex", std.albedo_texture)
		sm.set_shader_parameter("has_normal", std.normal_texture != null)
		if std.normal_texture != null:
			sm.set_shader_parameter("normal_tex", std.normal_texture)
		sm.set_shader_parameter("snow", 0.0 if is_bark else TANNEN_SCHNEE)
		sm.set_shader_parameter("stamm", TANNEN_STAMM if is_bark else 1.0)
		sm.set_shader_parameter("snow_flat", TANNEN_SCHNEE * 0.35 if is_billboard else 0.0)
		m = sm
	_tanne_mats[src] = m
	return m


# Liest die 9 Tannen mit ihren Detailstufen aus dem Modell: je Art {lods: [[[Mesh, Material, Transform3D], ...], ...], r, h}
func _load_tannen_arten() -> Array:
	var arten := []
	if not ResourceLoader.exists(TANNEN_GLB):
		push_warning("Tannen-Modell fehlt: " + TANNEN_GLB)
		return arten
	var sc: Node = (load(TANNEN_GLB) as PackedScene).instantiate()
	var root: Node = sc.find_child("RootNode", true, false)
	if root == null:
		sc.free()
		return arten
	for grp in root.get_children():
		var lods := []
		var r := 1.0
		var h := 1.0
		for lod_node in grp.get_children():
			var parts := []
			var box := AABB()
			var first := true
			var mis := []
			for c in lod_node.get_children():
				if c is MeshInstance3D:
					mis.append(c)
			for mi in mis:
				var bx: AABB = _tanne_xform(sc, mi) * (mi as MeshInstance3D).mesh.get_aabb()
				box = bx if first else box.merge(bx)
				first = false
			if mis.is_empty():
				continue
			var off := Vector3(box.get_center().x, 0.0, box.get_center().z)
			for mi in mis:
				var mesh: Mesh = (mi as MeshInstance3D).mesh
				var nm := String(mi.name)
				var mat := _tanne_material(mesh.surface_get_material(0), nm.contains("Bark"), nm.contains("Billboard"))
				parts.append([mesh, mat, Transform3D(Basis.IDENTITY, -off) * _tanne_xform(sc, mi)])
			lods.append(parts)
			if lods.size() == 1:
				r = maxf(box.size.x, box.size.z) * 0.5
				h = box.size.y
		if lods.size() >= 4:
			arten.append({"lods": lods, "r": r, "h": h})
	sc.free()
	return arten


func _build_fir_trees() -> void:
	var arten := _load_tannen_arten()
	if arten.is_empty():
		return
	var forest := Node3D.new()
	forest.name = "Tannen"
	add_child(forest)
	var body := StaticBody3D.new()
	forest.add_child(body)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1912
	var weights: Array = TANNEN_ARTEN.duplicate()
	var wsum := 0.0
	for w in weights:
		wsum += float(w)
	var x0 := CLIFF_X + TANNEN_KLIPPE_FREI
	var x1 := VALLEY_HALF_W - 3.0
	var z0 := SNOW_Z0 + 3.0
	var z1 := VALLEY_END_Z - 4.0
	var count := 0
	var z := z0
	while z < z1:
		var x := x0
		while x < x1:
			var px := x + rng.randf_range(-0.45, 0.45) * TANNEN_ABSTAND
			var pz := z + rng.randf_range(-0.45, 0.45) * TANNEN_ABSTAND
			x += TANNEN_ABSTAND
			# Art auswuerfeln
			var pick := rng.randf() * wsum
			var ai := 0
			while ai < weights.size() - 1 and pick > float(weights[ai]):
				pick -= float(weights[ai])
				ai += 1
			ai = mini(ai, arten.size() - 1)
			var sc := rng.randf_range(0.8, 1.25) * TANNEN_GROESSE
			var yaw := rng.randf() * TAU
			var keep := rng.randf()
			if px < x0 or px > x1 or pz < z0 or pz > z1:
				continue
			var wx := _snow_path_x(pz)
			var crown: float = float(arten[ai]["r"]) * sc
			# Weg und Wegrand frei
			if absf(px - wx) < SNOW_PATH_W / 2.0 + SNOW_PATH_EDGE + TANNEN_WEG_FREI + crown * 0.7:
				continue
			# zwischen Weg und Klippe nur wenige Baeume
			if px < wx and keep > TANNEN_KLIPPE_DICHTE:
				continue
			# einzelne Lichtungen
			if keep > 0.88:
				continue
			# Platz vor dem Tor
			if pz < SNOW_Z0 + 20.5 and absf(px) < 10.0:
				continue
			# nicht in die blauen Lichter
			var near_light := false
			for lp in _blue_light_xz:
				if lp.distance_to(Vector2(px, pz)) < 2.5 + crown * 0.5:
					near_light = true
			if near_light:
				continue
			var y := _snow_height(px, pz) - 0.25          # Stamm steckt etwas im Schnee
			var base := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sc), Vector3(px, y, pz))
			var lods: Array = arten[ai]["lods"]
			var ranges := [[0.0, TANNEN_LOD_NAH], [TANNEN_LOD_NAH, TANNEN_LOD_WEIT], [TANNEN_LOD_WEIT, 0.0]]
			var use := [1, 2, 3]                            # LOD1 nah, LOD2 mittel, Billboard weit
			for k in 3:
				for part in lods[use[k]]:
					var mi := MeshInstance3D.new()
					mi.mesh = part[0]
					mi.material_override = part[1]
					mi.transform = base * (part[2] as Transform3D)
					mi.visibility_range_begin = ranges[k][0]
					mi.visibility_range_end = ranges[k][1]
					mi.visibility_range_begin_margin = 2.0
					mi.visibility_range_end_margin = 2.0
					if k == 2:
						mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					forest.add_child(mi)
			# Stamm zum Anstossen (kleine Baeumchen nicht)
			if float(arten[ai]["h"]) * TANNEN_GROESSE > 2.5:
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = 0.22 * sc * TANNEN_STAMM
				cyl.height = 4.0 * TANNEN_GROESSE / 1.5
				cs.shape = cyl
				cs.position = Vector3(px, y + 2.0 * TANNEN_GROESSE / 1.5, pz)
				body.add_child(cs)
			count += 1
		z += TANNEN_ABSTAND
	print("Tannen gesetzt: ", count)


# --- Steinbruecke vom Tor ueber die Schlucht zum Schneegebiet (19.12.2026) ----------------------
# Das Schneegebiet beginnt erst BRIDGE_LEN Meter hinter der Bergwand. Dazwischen liegt eine tiefe Schlucht
# (Grund wie das Tal unter der Klippe, nach -X offen). Eine gerade Steinbruecke, so breit wie der Weg,
# fuehrt vom Tor hinueber: Bogen darunter, kleine Steinmauer als Gelaender, etwas Schnee obendrauf.
const BRIDGE_RISE := 9.0           # Bogen: in der Mitte so viel hoeher als an den Enden
const BRIDGE_DECK := 1.3           # Dicke der Bruecke ueber dem Bogenscheitel
const BRIDGE_WALL_H := 0.75        # Hoehe der Gelaendermauer ueber dem Weg
const BRIDGE_WALL_T := 0.45        # Dicke der Gelaendermauer
const BRIDGE_TEX := "res://textures/markt/stein_ziegel.png"

const BRIDGE_SHADER := """
shader_type spatial;
uniform sampler2D tex : source_color, filter_nearest_mipmap, repeat_enable;
uniform float tile = 2.5;          // eine Kachel (8 Steinreihen) = so viele Meter
uniform vec4 tint : source_color = vec4(1.0);
uniform float snow = 0.6;          // Schnee auf waagerechten Flaechen
uniform vec4 snow_col : source_color = vec4(0.82, 0.88, 1.0, 1.0);
varying vec3 wp;
varying vec3 wn;
float h21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 b = pow(abs(wn), vec3(6.0));
	b /= (b.x + b.y + b.z);
	vec3 c = texture(tex, wp.zy / tile).rgb * b.x + texture(tex, wp.xz / tile).rgb * b.y + texture(tex, wp.xy / tile).rgb * b.z;
	c *= tint.rgb;
	float s = smoothstep(0.6, 0.9, wn.y) * snow;
	s *= step(0.45, h21(floor(wp.xz * 8.0)) * 0.6 + h21(floor(wp.xz * 2.0)) * 0.6);   // Schnee in Flecken (16 px/m)
	ALBEDO = mix(c, snow_col.rgb, s);
	ROUGHNESS = 0.92;
}
"""

var _bridge_shader: Shader = null


func _bridge_mat(snow: float, tint: Color = Color(1, 1, 1)) -> ShaderMaterial:
	if _bridge_shader == null:
		_bridge_shader = Shader.new()
		_bridge_shader.code = BRIDGE_SHADER
	var m := ShaderMaterial.new()
	m.shader = _bridge_shader
	m.set_shader_parameter("tex", _load_tex(BRIDGE_TEX))
	m.set_shader_parameter("snow", snow)
	m.set_shader_parameter("tint", tint)
	return m


# Unterkante des Brueckenkoerpers (Bogen): an den Enden tief, in der Mitte hoch
func _bridge_under_y(z: float) -> float:
	var u := clampf((z - OUT_START_Z) / BRIDGE_LEN, 0.0, 1.0)
	var k := 2.0 * u - 1.0
	return -BRIDGE_DECK - BRIDGE_RISE * k * k


# Laengsgestreckter Koerper mit Bogen unten (Rechteck-Querschnitt, Unterkante folgt dem Bogen)
func _bridge_body_mesh(half_w: float, z0: float, z1: float, top_y: float, under_off: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	for i in n:
		var za := lerpf(z0, z1, float(i) / n)
		var zb := lerpf(z0, z1, float(i + 1) / n)
		var ya := _bridge_under_y(za) + under_off
		var yb := _bridge_under_y(zb) + under_off
		for sx in [-1.0, 1.0]:
			var x: float = sx * half_w
			var nrm := Vector3(sx, 0.0, 0.0)
			var q := [Vector3(x, ya, za), Vector3(x, top_y, za), Vector3(x, top_y, zb), Vector3(x, yb, zb)]
			var tri := [0, 1, 2, 0, 2, 3] if sx > 0.0 else [0, 2, 1, 0, 3, 2]
			for t in tri:
				st.set_normal(nrm)
				st.add_vertex(q[t])
		# Unterseite
		var dn := Vector3(0.0, -(zb - za), yb - ya).normalized()
		if dn.y > 0.0:
			dn = -dn
		var qb := [Vector3(-half_w, ya, za), Vector3(half_w, ya, za), Vector3(half_w, yb, zb), Vector3(-half_w, yb, zb)]
		for t in [0, 1, 2, 0, 2, 3]:
			st.set_normal(dn)
			st.add_vertex(qb[t])
		# Oberseite
		var qt := [Vector3(-half_w, top_y, za), Vector3(half_w, top_y, za), Vector3(half_w, top_y, zb), Vector3(-half_w, top_y, zb)]
		for t in [0, 2, 1, 0, 3, 2]:
			st.set_normal(Vector3.UP)
			st.add_vertex(qt[t])
	return st.commit()


func _bridge_box(parent: Node3D, c: Vector3, sz: Vector3, mat: Material) -> void:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = c
	parent.add_child(mi)


func _build_bridge() -> void:
	var cliff_z := OUT_GATE_Z - 8.3
	var floor_y := -CLIFF_DROP
	var gw := VALLEY_HALF_W - CLIFF_X + 8.0                 # Breite der Schlucht (Klippe bis rechte Talwand)
	var gcx := (CLIFF_X + VALLEY_HALF_W) / 2.0 + 2.0
	# Schluchtwaende: Bergwand unter dem Tor bis ganz runter, Vorderkante des Schneegebiets, rechte Talwand
	# (19.12.: unter dem Tor-Ausgang nur bis unter den Bogen, sonst ragen Felsstuecke in den Ausgang)
	var bw := SNOW_PATH_W / 2.0 + BRIDGE_WALL_T + 3.0
	var lx0 := CLIFF_X - 6.0
	var rx1 := VALLEY_HALF_W + 6.0
	if not MATTERHORN:   # 20.12.2026: unter dem Tor jetzt die Felswand des Matterhorns
		_add_rock_line(Vector3((lx0 - bw) / 2.0, floor_y - 6.0, cliff_z), 0.0, -bw - lx0, (CLIFF_DROP + 6.0) / WALL_H)
		_add_rock_line(Vector3((bw + rx1) / 2.0, floor_y - 6.0, cliff_z), 0.0, rx1 - bw, (CLIFF_DROP + 6.0) / WALL_H)
		var arch_end := -BRIDGE_DECK - BRIDGE_RISE
		_add_rock_line(Vector3(0.0, floor_y - 6.0, cliff_z), 0.0, 2.0 * bw, (arch_end - 1.5 - (floor_y - 6.0)) / WALL_H)
		_rock_box(Vector3(0.0, (arch_end - 2.0) / 2.0, cliff_z - 1.0), Vector3(2.0 * bw + 2.0, -(arch_end - 2.0), 2.0))   # schliesst die Luecke neben dem Brueckenkopf
	_add_rock_line(Vector3(gcx, floor_y - 6.0, SNOW_Z0 + 2.0), PI, gw, CLIFF_DROP / WALL_H)
	_rock_box(Vector3(gcx, -6.4, SNOW_Z0 + 4.75), Vector3(gw, 10.0, 7.5))       # unter der abgerundeten Schneekante (Oberkante -1,4), hinter der Schnee-Schuerze
	_add_rock_line(Vector3(VALLEY_HALF_W, floor_y - 6.0, (cliff_z + SNOW_Z0) / 2.0), deg_to_rad(-90.0), BRIDGE_LEN + 8.0, (CLIFF_DROP + 6.0) / WALL_H)
	# unsichtbare Absperrung an der Schneekante (ausser an der Bruecke)
	var half := SNOW_PATH_W / 2.0 + BRIDGE_WALL_T
	for side in [-1.0, 1.0]:
		var xa: float = half if side > 0.0 else CLIFF_X - 2.0
		var xb: float = VALLEY_HALF_W + 2.0 if side > 0.0 else -half
		var bar := StaticBody3D.new()
		bar.position = Vector3((xa + xb) / 2.0, 2.0, SNOW_Z0 - 0.6)
		var bs := BoxShape3D.new()
		bs.size = Vector3(xb - xa, 8.0, 0.4)
		var bc := CollisionShape3D.new()
		bc.shape = bs
		bar.add_child(bc)
		add_child(bar)
	# Bruecke
	var root := StaticBody3D.new()
	root.name = "Steinbruecke"
	add_child(root)
	var z0 := OUT_START_Z - 1.0            # beginnt in der Bergwand
	var z1 := SNOW_Z0 + 1.5                # endet unter dem Schnee
	var w := SNOW_PATH_W / 2.0 + BRIDGE_WALL_T
	var body := MeshInstance3D.new()
	body.mesh = _bridge_body_mesh(w, z0, z1, 0.0, 0.0)
	body.material_override = _bridge_mat(0.45)
	root.add_child(body)
	# Fahrbahn: gleicher Steinboden wie in der Bergfestung (Platten 2 m, am Weltraster ausgerichtet wie die Halle)
	var deck_mat := StandardMaterial3D.new()
	deck_mat.albedo_texture = _load_tex(FLOOR_TEXTURE)
	deck_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	deck_mat.uv1_triplanar = true
	deck_mat.uv1_world_triplanar = true
	deck_mat.uv1_scale = Vector3.ONE / TILE_METERS
	deck_mat.roughness = 0.95
	var deck := PlaneMesh.new()
	deck.size = Vector2(SNOW_PATH_W, z1 - z0)
	var dmi := MeshInstance3D.new()
	dmi.mesh = deck
	dmi.material_override = deck_mat
	dmi.position = Vector3(0.0, 0.01, (z0 + z1) / 2.0)
	root.add_child(dmi)
	# Bogenring (etwas vorstehende, dunklere Steine entlang der Bogenkante)
	var ring := MeshInstance3D.new()
	ring.mesh = _bridge_ring_mesh(w + 0.12, OUT_START_Z, SNOW_Z0, 0.9)
	ring.material_override = _bridge_mat(0.0, Color(0.72, 0.74, 0.82))
	root.add_child(ring)
	# Gelaendermauern mit Abdeckplatten und Pfeilern an den Enden
	var wall_mat := _bridge_mat(0.0)
	var cap_mat := _bridge_mat(0.9, Color(0.85, 0.86, 0.92))
	var wz0 := OUT_START_Z + 0.3
	var wz1 := SNOW_Z0 + 0.8
	var wl := wz1 - wz0
	for side in [-1.0, 1.0]:
		var x: float = side * (SNOW_PATH_W / 2.0 + BRIDGE_WALL_T / 2.0)
		_bridge_box(root, Vector3(x, BRIDGE_WALL_H / 2.0 - 0.06, (wz0 + wz1) / 2.0), Vector3(BRIDGE_WALL_T, BRIDGE_WALL_H - 0.12, wl), wall_mat)
		_bridge_box(root, Vector3(x, BRIDGE_WALL_H - 0.06, (wz0 + wz1) / 2.0), Vector3(BRIDGE_WALL_T + 0.12, 0.12, wl), cap_mat)
		for pz in [wz0 + 0.35, wz1 - 0.35]:
			_bridge_box(root, Vector3(x, (BRIDGE_WALL_H + 0.35) / 2.0, pz), Vector3(BRIDGE_WALL_T + 0.2, BRIDGE_WALL_H + 0.35, 0.7), wall_mat)
			_bridge_box(root, Vector3(x, BRIDGE_WALL_H + 0.41, pz), Vector3(BRIDGE_WALL_T + 0.3, 0.12, 0.8), cap_mat)
		# Kollision: Mauer hoeher als sichtbar, damit man nicht herunterfallen kann
		var wc := CollisionShape3D.new()
		var wb := BoxShape3D.new()
		wb.size = Vector3(BRIDGE_WALL_T, 3.0, wl)
		wc.shape = wb
		wc.position = Vector3(x, 1.5, (wz0 + wz1) / 2.0)
		root.add_child(wc)
	# Kollision der Fahrbahn
	var dc := CollisionShape3D.new()
	var db := BoxShape3D.new()
	db.size = Vector3(2.0 * w, 1.0, z1 - z0)
	dc.shape = db
	dc.position = Vector3(0.0, -0.5, (z0 + z1) / 2.0)
	root.add_child(dc)


# Bogenring: schmales Band entlang der Bogen-Unterkante auf beiden Seiten
func _bridge_ring_mesh(half_w: float, z0: float, z1: float, band: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 48
	for i in n:
		var za := lerpf(z0, z1, float(i) / n)
		var zb := lerpf(z0, z1, float(i + 1) / n)
		var ya := _bridge_under_y(za)
		var yb := _bridge_under_y(zb)
		for sx in [-1.0, 1.0]:
			var x: float = sx * half_w
			var q := [Vector3(x, ya, za), Vector3(x, ya + band, za), Vector3(x, yb + band, zb), Vector3(x, yb, zb)]
			var tri := [0, 1, 2, 0, 2, 3] if sx > 0.0 else [0, 2, 1, 0, 3, 2]
			for t in tri:
				st.set_normal(Vector3(sx, 0.0, 0.0))
				st.add_vertex(q[t])
			# Unterkante des Rings
			var qb := [Vector3(x - sx * 0.12, ya, za), Vector3(x, ya, za), Vector3(x, yb, zb), Vector3(x - sx * 0.12, yb, zb)]
			var trb := [0, 1, 2, 0, 2, 3] if sx > 0.0 else [0, 2, 1, 0, 3, 2]
			for t in trb:
				st.set_normal(Vector3.DOWN)
				st.add_vertex(qb[t])
	return st.commit()


# --- Fussspuren im Schnee (17.12.2026) ------------------------------------------------------------
# Jeder Abdruck entsteht genau dort, wo der Zwerg einen Fuss aufsetzt (aus der Laufanimation).
# Abdruecke sind Decals, die nur auf den Schnee projiziert werden (nicht auf Figuren); neuer Schnee
# deckt sie langsam wieder zu.
const FOOT_MAX := 400               # so viele Abdruecke hoechstens gleichzeitig (aelteste verschwinden)
const FOOT_FADE_START := 60.0       # nach so vielen Sekunden beginnt der Schnee sie zuzudecken
const FOOT_FADE_TIME := 60.0        # so lange dauert das Zudecken
const FOOT_SIZE := Vector3(0.19, 0.6, 0.30)
const SNOW_LAYER := 2               # Sichtbarkeits-Ebene des Schneebodens (nur die bekommt Abdruecke)
var _foot_tex := {}
var _foot_prints: Array = []        # [Decal, Geburtszeit]
var _foot_state := {}               # je Fuss: auf dem Boden?, letzter Abdruck
var _time := 0.0


func _foot_textures() -> void:
	for s in ["l", "r"]:
		_foot_tex[s] = _load_tex("res://textures/fussspur_%s.png" % s)
		_foot_tex[s + "_n"] = _load_tex("res://textures/fussspur_%s_n.png" % s)


func _add_footprint(pos: Vector3, yaw: float, side: String) -> void:
	var d := Decal.new()
	d.size = FOOT_SIZE
	d.texture_albedo = _foot_tex[side]
	d.texture_normal = _foot_tex[side + "_n"]
	d.cull_mask = SNOW_LAYER
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.normal_fade = 0.3
	d.position = pos
	d.rotation.y = yaw + PI          # Spitze des Abdrucks zeigt in Laufrichtung
	add_child(d)
	_foot_prints.append([d, _time])
	if _foot_prints.size() > FOOT_MAX:
		var old: Decal = _foot_prints.pop_front()[0]
		old.queue_free()


func _update_footprints(delta: float) -> void:
	_time += delta
	# langsam zuschneien
	while not _foot_prints.is_empty() and _time - float(_foot_prints[0][1]) > FOOT_FADE_START + FOOT_FADE_TIME:
		var old: Decal = _foot_prints.pop_front()[0]
		old.queue_free()
	for e in _foot_prints:
		var age: float = _time - float(e[1])
		if age > FOOT_FADE_START:
			(e[0] as Decal).albedo_mix = 1.0 - (age - FOOT_FADE_START) / FOOT_FADE_TIME
	if _player == null or not is_instance_valid(_player):
		return
	var fig = _player.get("_fig")
	if fig == null or fig.bones.is_empty():
		return
	# Fusssohlen (Mitte zwischen Ferse und Spitze) in der Welt
	var feet := {}
	for s in ["l", "r"]:
		var b: Node3D = fig.bones["leg" + s.to_upper() + "_u"]
		feet[s] = b.to_global(Vector3(0.0, -7.3, 1.35) / 28.0)
	var low: float = minf(feet["l"].y, feet["r"].y)
	for s in ["l", "r"]:
		var p: Vector3 = feet[s]
		var st: Dictionary = _foot_state.get(s, {"down": true, "last": Vector3.INF})
		var down: bool = p.y - low < 0.03 and p.y - _player.global_position.y < 0.12
		var outside: bool = p.z > SNOW_Z0 - 0.5          # nur auf dem Schnee (nicht auf der Bruecke)
		if down and not st["down"] and outside and fig.roll <= 0.0:
			if (st["last"] as Vector3).distance_to(p) > 0.25:
				var gy := _snow_height(p.x, p.z)
				_add_footprint(Vector3(p.x, gy, p.z), fig.facing, s)
				st["last"] = p
		st["down"] = down
		_foot_state[s] = st


# --- Riesige Markthalle hinter der Eingangshalle, ohne Saeulen (17.12.2026) ------------------------
# Ersetzt den kleinen Raum mit Saeulen (_build_next_room, noch vorhanden, wird nicht mehr aufgerufen).
# Man kommt durch das Tor am Ende der Eingangshalle hinein; Waende, Boden und Decke wie in der Eingangshalle.
const MARKET_W := 100.0            # Breite (Eingangshalle: 40)
const MARKET_LEN := 160.0          # Laenge (Eingangshalle: 120)
const MARKET_H_MUL := 1.7          # Hoehe: 1,7 x Wandhoehe = ca. 51 m (Eingangshalle: 30 m)
const MARKET_LIGHT_STEP := 16.0    # Abstand der warmen Lichter an den Waenden


func _build_wide_ceiling(center_z: float, length: float, width: float, height: float) -> void:
	# Durchgehende Felsplatte + haengende Felsbrocken (wie _build_ceiling, aber fuer jede Breite/Hoehe)
	var slab := StaticBody3D.new()
	slab.position = Vector3(0.0, height + 1.0, center_z)
	var box := BoxMesh.new()
	box.size = Vector3(width + 8.0, 2.0, length + 8.0)
	var smi := MeshInstance3D.new()
	smi.mesh = box
	smi.material_override = _rock_material
	slab.add_child(smi)
	var shape := BoxShape3D.new()
	shape.size = box.size
	var col := CollisionShape3D.new()
	col.shape = shape
	slab.add_child(col)
	add_child(slab)
	var i := 0
	var z := center_z - length / 2.0 + 2.0
	while z < center_z + length / 2.0:
		var x := -width / 2.0 + 5.0
		while x < width / 2.0:
			var k := i % 2
			var mi := MeshInstance3D.new()
			mi.mesh = _rock_meshes[k]
			mi.material_override = _rock_material
			mi.rotation = Vector3(PI / 2.0, 0.0, 0.0)
			mi.scale = Vector3(10.6 / (10.34 if k == 0 else 8.07), 13.0 / (13.17 if k == 0 else 15.37), CEILING_DROP * 1.3)
			mi.position = Vector3(x, height + 0.3, z)
			add_child(mi)
			i += 1
			x += 10.0
		i += 1
		z += 12.0


func _build_market_hall() -> void:
	var cz := ROOM2_NEAR_Z - MARKET_LEN / 2.0
	var far_z := ROOM2_NEAR_Z - MARKET_LEN
	var h := WALL_H * MARKET_H_MUL
	_market_floor = _add_floor_at(cz, Vector2(MARKET_W + 8.0, MARKET_LEN + 8.0), FLOOR_TEXTURE, TILE_METERS)
	_add_rock_line(Vector3(-MARKET_W / 2.0, 0.0, cz), deg_to_rad(90.0), MARKET_LEN, MARKET_H_MUL)
	_add_rock_line(Vector3(MARKET_W / 2.0, 0.0, cz), deg_to_rad(-90.0), MARKET_LEN, MARKET_H_MUL)
	_add_rock_wall_gap(Vector3(0.0, 0.0, ROOM2_NEAR_Z), PI, MARKET_W, GAP_W, MARKET_H_MUL)
	_add_rock_line(Vector3(0.0, 0.0, far_z), 0.0, MARKET_W, MARKET_H_MUL)
	# Tor auf der Hallenseite (gleiches Osttor wie bisher, zeigt in die Markthalle)
	_add_osttor(OSTTOR_Z - 2.0 * TUNNEL_LEN, PI)
	_build_wide_ceiling(cz, MARKET_LEN, MARKET_W, h)
	# Licht ohne Saeulen: warme Feuer und blaue Kristalle an den Waenden entlang ...
	var idx := 0
	var z := ROOM2_NEAR_Z - 10.0
	while z > far_z + 6.0:
		for side in [-1.0, 1.0]:
			var x: float = side * (MARKET_W / 2.0 - 3.0)
			_add_warm_light(Vector3(x, 2.6, z))
			if idx % 2 == 0:
				_add_crystal_light(Vector3(x, 3.0, z - MARKET_LIGHT_STEP / 2.0))
		z -= MARKET_LIGHT_STEP
		idx += 1
	# ... an der Stirnwand gegenueber ...
	for x in [-30.0, -10.0, 10.0, 30.0]:
		_add_warm_light(Vector3(x, 2.6, far_z + 3.0))
	# ... und schwaches warmes Licht hoch oben, damit man die Groesse der Halle sieht
	for gz in [cz + 60.0, cz + 20.0, cz - 20.0, cz - 60.0]:
		for gx in [-30.0, 0.0, 30.0]:
			var l := OmniLight3D.new()
			l.position = Vector3(gx, h * 0.55, gz)
			l.light_color = Color(1.0, 0.62, 0.35)
			l.light_energy = 3.5
			l.omni_range = 55.0
			l.omni_attenuation = 0.8
			add_child(l)
	# Licht am Tor, damit man den Eingang von weitem findet
	var glow := OmniLight3D.new()
	glow.position = Vector3(0.0, 6.0, ROOM2_NEAR_Z - 5.0)
	glow.light_color = Color(1.0, 0.55, 0.25)
	glow.light_energy = 3.0
	glow.omni_range = 22.0
	add_child(glow)
	# Marktstaende, Huetten und Schmiede (eigene Datei markt.gd)
	var markt := Node3D.new()
	markt.name = "Markt"
	markt.set_script(load("res://markt.gd"))
	add_child(markt)


# --- Klippe rechts vor dem Tor, tiefes Tal mit Tannen, Berge und Mond in der Ferne (19.12.2026) ------
# Wenn man aus dem Berg kommt, ist rechts (Richtung -X) keine Felswand mehr, sondern eine Klippe.
# Darunter wie in Leons Video: verschneite Waldhaenge, Nebelmeer in den Taelern, dahinter Bergruecken,
# die im blauen Dunst verschwinden (alles echtes Gelaende, kein gemaltes Bild).
const CLIFF_X := -28.0             # Kante der Klippe (vorher Felswand bei -100)
const CLIFF_DROP := 64.0           # so tief geht es runter
const TREE_COUNT := 7000
const LOW_STEP := 10.0             # Raster des Waldgelaendes unten (Meter)
const LOW_FOG_Y := -100.0          # Nebelmeer: so hoch steht der Nebel in den Taelern
const TREE_COLOR := Color(0.11, 0.25, 0.27)     # Tannengruen (wird vom blauen Mondlicht getoent)
const TREE_SNOW := Color(0.86, 0.91, 1.0)


func _build_cliff_side() -> void:
	var cliff_z := OUT_GATE_Z - 8.3
	var vlen := VALLEY_END_Z - SNOW_Z0           # 19.12.: Klippe erst ab dem Schneegebiet (davor die Schlucht)
	var vcz := (VALLEY_END_Z + SNOW_Z0) / 2.0
	var floor_y := -CLIFF_DROP
	# Klippenwand: von unten im Tal bis knapp unter die Schneekante, Gesicht nach aussen (-X)
	# Oberkante der Felsstuecke 6 m unter der Schneekante, sonst ragen sie ueber den Schnee und verdecken die Aussicht
	_add_rock_line(Vector3(CLIFF_X - 2.0, floor_y - 6.0, vcz), deg_to_rad(-90.0), vlen + 6.0, CLIFF_DROP / WALL_H)
	# Fels unter der abgerundeten Schneekante (fuellt den Spalt bis zu den Felsstuecken)
	_rock_box(Vector3(CLIFF_X + 4.75, -7.6, vcz), Vector3(7.5, 10.0, vlen + 6.0))   # Oberkante -2,6: bleibt unter dem Schnee, Aussenseite hinter der Schnee-Schuerze
	# Bergwand am Tor und Talende reichen jenseits der Kante bis ganz nach unten
	var hm := (CLIFF_DROP + WALL_H * RANGE_FOOT) / WALL_H        # 20.12.: niedriger (vorher 1,8), dahinter die Bergkette
	if not MATTERHORN:   # 20.12.2026: dort steht jetzt das Matterhorn
		_add_rock_line(Vector3(CLIFF_X - 120.0, floor_y, cliff_z), 0.0, 240.0, hm)
		_add_rock_line(Vector3(CLIFF_X - 330.0, floor_y, cliff_z - 4.0), 0.0, 180.0, hm * 1.2)
	_add_rock_line(Vector3((CLIFF_X + VALLEY_HALF_W) / 2.0, floor_y, VALLEY_END_Z), PI, VALLEY_HALF_W - CLIFF_X + 4.0, hm)
	# unsichtbare Absperrung an der Kante: man kann bis vorne gehen und runterschauen, aber nicht fallen
	var bar := StaticBody3D.new()
	bar.position = Vector3(CLIFF_X + 0.6, 2.0, vcz)
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.4, 8.0, vlen + 10.0)
	var bc := CollisionShape3D.new()
	bc.shape = bs
	bar.add_child(bc)
	add_child(bar)
	# Waldgelaende unten: Haenge fallen von der Klippe ab, Ruecken und Taeler, Nebel in den Taelern
	_build_lowlands()
	_build_trees(floor_y)
	_build_valley_fog()
	_build_far_ridges()
	_build_bridge()
	_build_background_mountains()


var _low_noise: FastNoiseLite = null


func _low_height(x: float, z: float) -> float:
	if _low_noise == null:
		_low_noise = FastNoiseLite.new()
		_low_noise.seed = 9
		_low_noise.frequency = 0.0035
		_low_noise.fractal_octaves = 4
	if x > CLIFF_X:
		# Grund der Schlucht unter der Bruecke: Geroell, leicht uneben
		var g := clampf((x - CLIFF_X) / 15.0, 0.0, 1.0)
		return -CLIFF_DROP - 2.0 + g * (_low_noise.get_noise_2d(x * 4.0, z * 4.0) * 5.0 - 1.0)
	var d := maxf(0.0, CLIFF_X - x)                     # Abstand von der Klippe
	var n := _low_noise.get_noise_2d(x, z)
	var ridge := 1.0 - absf(n) * 2.0                      # Bergruecken (1) und Taeler (0)
	var h := -78.0 - d * 0.06 + (ridge - 0.45) * 70.0
	# direkt unter der Klippe: Geroellhang, schliesst an den Fuss der Felswand an
	var near := clampf(d / 60.0, 0.0, 1.0)
	return lerpf(-CLIFF_DROP - 2.0 - d * 0.5, h, near * near * (3.0 - 2.0 * near))


func _build_lowlands() -> void:
	var x0 := VALLEY_HALF_W + 6.0          # 19.12.: reicht bis unter die Schlucht vor dem Schneegebiet (vorher CLIFF_X + 3)
	var x1 := CLIFF_X - 1300.0
	var z0 := -300.0
	var z1 := 1200.0
	var nx := int((x0 - x1) / LOW_STEP) + 1
	var nz := int((z1 - z0) / LOW_STEP) + 1
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			hs[j * nx + i] = _low_height(x0 - i * LOW_STEP, z0 + j * LOW_STEP)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	for j in nz:
		for i in nx:
			var x := x0 - i * LOW_STEP
			var z := z0 + j * LOW_STEP
			var k := j * nx + i
			verts.append(Vector3(x, hs[k], z))
			var hl := hs[j * nx + maxi(i - 1, 0)]
			var hr := hs[j * nx + mini(i + 1, nx - 1)]
			var hd := hs[maxi(j - 1, 0) * nx + i]
			var hu := hs[mini(j + 1, nz - 1) * nx + i]
			var nrm := Vector3(hr - hl, 2.0 * LOW_STEP, hd - hu).normalized()
			norms.append(nrm)
			uvs.append(Vector2(x, z) / 4.0)
			# steile Haenge etwas dunkler (Fels schaut durch)
			cols.append(Color(1, 1, 1).lerp(Color(0.55, 0.6, 0.72), clampf((1.0 - nrm.y) * 3.0, 0.0, 1.0)))
	var idx := PackedInt32Array()
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			idx.append_array([a, a + nx, a + 1, a + 1, a + nx, a + nx + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var gm := StandardMaterial3D.new()
	gm.albedo_texture = _load_tex(SNOW_TEXTURE)
	gm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	gm.vertex_color_use_as_albedo = true
	gm.roughness = 0.9
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = gm
	add_child(mi)


const VALLEY_FOG_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec4 fog_color : source_color = vec4(0.30, 0.44, 0.78, 1.0);
uniform float strength = 0.75;
uniform float speed = 1.0;
uniform float px = 6.0;            // Pixelgroesse der Nebelflecken (Meter)
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = floor(wp.xz / px) * px;          // harte Pixel
	vec2 q = p * 0.006 + vec2(TIME * 0.004 * speed, TIME * 0.002 * speed);
	float n = vnoise(q) * 0.55 + vnoise(q * 2.3 + 7.0) * 0.3 + vnoise(q * 5.1 + 3.0) * 0.15;
	float a = smoothstep(0.32, 0.7, n) * strength;
	a *= exp(-length(wp - CAMERA_POSITION_WORLD) * 0.0011);   // in der Ferne sanft ausblenden (statt Szenen-Nebel)
	a = floor(a * 5.0) / 5.0;                  // Stufen wie im Pixel-Look
	ALBEDO = fog_color.rgb;
	ALPHA = a;
}
"""


func _build_valley_fog() -> void:
	# Nebelmeer in den Taelern: zwei Schichten Wolkenflecken, langsam ziehend
	for layer in [[LOW_FOG_Y, 0.9, 1.0, Color(0.30, 0.45, 0.80)], [LOW_FOG_Y + 12.0, 0.6, -0.7, Color(0.40, 0.55, 0.90)]]:
		var sh := Shader.new()
		sh.code = VALLEY_FOG_SHADER
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("strength", layer[1])
		m.set_shader_parameter("speed", layer[2])
		m.set_shader_parameter("fog_color", layer[3])
		var q := PlaneMesh.new()
		q.size = Vector2(1400.0, 1600.0)
		var mi := MeshInstance3D.new()
		mi.mesh = q
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(CLIFF_X - 700.0, layer[0], 450.0)
		add_child(mi)


# Eine Tanne: Stamm + drei Kegel, oben auf jedem Kegel Schnee (Eckig, passt zum Pixel-Look)
func _tree_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides := 7
	var trunk := Color(0.22, 0.14, 0.1)
	# Stamm (Prisma)
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := Vector3(cos(a0) * 0.35, 0.0, sin(a0) * 0.35)
		var p1 := Vector3(cos(a1) * 0.35, 0.0, sin(a1) * 0.35)
		for v in [p0, p1, p1 + Vector3(0, 2.0, 0), p0, p1 + Vector3(0, 2.0, 0), p0 + Vector3(0, 2.0, 0)]:
			st.set_color(trunk)
			st.add_vertex(v)
	# Kegel: (Radius, unten, Hoehe)
	for tier in [[3.0, 1.4, 4.2], [2.3, 3.7, 3.8], [1.5, 6.0, 3.6]]:
		var r: float = tier[0]
		var y0: float = tier[1]
		var h: float = tier[2]
		var apex := Vector3(0, y0 + h, 0)
		var snow_t := 0.42                        # oberer Teil jedes Kegels verschneit
		for i in sides:
			var a0 := TAU * i / sides
			var a1 := TAU * (i + 1) / sides
			var b0 := Vector3(cos(a0) * r, y0, sin(a0) * r)
			var b1 := Vector3(cos(a1) * r, y0, sin(a1) * r)
			var m0 := apex.lerp(b0, snow_t)
			var m1 := apex.lerp(b1, snow_t)
			for v in [apex, m1, m0]:
				st.set_color(TREE_SNOW)
				st.add_vertex(v)
			var c := TREE_COLOR if i % 2 == 0 else TREE_COLOR.darkened(0.15)
			for v in [m0, m1, b1, m0, b1, b0]:
				st.set_color(c)
				st.add_vertex(v)
			# Unterseite (dunkel), damit man von unten nicht hineinsieht
			for v in [Vector3(0, y0, 0), b0, b1]:
				st.set_color(TREE_COLOR.darkened(0.5))
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()


func _build_trees(floor_y: float) -> void:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = _tree_mesh()
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = 0.012
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var xf: Array[Transform3D] = []
	var cols: Array[Color] = []
	var tries := 0
	while xf.size() < TREE_COUNT and tries < TREE_COUNT * 6:
		tries += 1
		# dichter nahe der Klippe, nach hinten lichter
		var dx := pow(rng.randf(), 1.4) * 900.0
		var x := CLIFF_X - 14.0 - dx
		var z := rng.randf_range(-250.0, 1150.0)
		if noise.get_noise_2d(x, z) < -0.3:
			continue                          # Lichtungen
		var s := rng.randf_range(0.8, 1.8)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.25), s))
		xf.append(Transform3D(b, Vector3(x, _low_height(x, z) - 0.5, z)))
		var k := rng.randf_range(0.85, 1.1)
		cols.append(Color(k, k, k))
	# 19.12.: ein paar Tannen unten in der Schlucht unter der Bruecke
	var cliff_z := OUT_GATE_Z - 8.3
	for i in 160:
		var x := rng.randf_range(CLIFF_X - 30.0, VALLEY_HALF_W - 4.0)
		var z := rng.randf_range(cliff_z + 4.0, SNOW_Z0 - 4.0)
		var s := rng.randf_range(0.8, 1.6)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.9, 1.25), s))
		xf.append(Transform3D(b, Vector3(x, _low_height(x, z) - 0.5, z)))
		var k := rng.randf_range(0.85, 1.1)
		cols.append(Color(k, k, k))
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)


# Ferne Bergruecken hinter dem Wald: grobes Gelaende, nach hinten hoeher, im Dunst
func _build_far_ridges() -> void:
	var fn := FastNoiseLite.new()
	fn.seed = 23
	fn.frequency = 0.0011
	fn.fractal_octaves = 4
	var step := 40.0
	var x0 := CLIFF_X - 1200.0
	var x1 := CLIFF_X - 4200.0
	var z0 := -2200.0
	var z1 := 3200.0
	var nx := int((x0 - x1) / step) + 1
	var nz := int((z1 - z0) / step) + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hs := PackedFloat32Array()
	hs.resize(nx * nz)
	for j in nz:
		for i in nx:
			var x := x0 - i * step
			var z := z0 + j * step
			var d := CLIFF_X - x
			var n := fn.get_noise_2d(x, z)
			var ridge := 1.0 - absf(n) * 2.0
			var h := -150.0 + (d - 1200.0) * 0.05 + (ridge - 0.4) * 190.0
			# Uebergang zum nahen Waldgelaende
			var w := clampf((d - 1200.0) / 250.0, 0.0, 1.0)
			hs[j * nx + i] = lerpf(_low_height(x, z), h, w)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			st.set_color(Color(0.62, 0.7, 0.85) if (i * 7 + j * 3) % 5 == 0 else Color(0.42, 0.5, 0.66))
			st.set_uv(Vector2(x0 - i * step, z0 + j * step) / 8.0)
			st.add_vertex(Vector3(x0 - i * step, hs[k], z0 + j * step))
	for j in nz - 1:
		for i in nx - 1:
			var a := j * nx + i
			for v in [a, a + nx, a + 1, a + 1, a + nx, a + nx + 1]:
				st.add_index(v)
	st.generate_normals()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- Berge rundherum (20.12.2026) -------------------------------------------------------------------
# Leons Sketchfab-Berge (alle CC BY 4.0 -> in den Credits nennen, siehe CREDITS.md), verkleinert mit
# tools/glb_verkleinern.py (Texturen 2048, ohne Tangenten), in models/berge.
# Statt gerader Waende sieht man rundherum echte Bergformen: hinter der Bergfestung (ueber dem Tor),
# hinter der rechten Talwand, hinter dem Talende und weit hinter dem Tal auf der Klippenseite.
# Die Felswaende sind jetzt nur noch der Fuss dieser Berge. Fuss der Berge tief unten (-300), damit
# keine Kanten sichtbar sind.
# Je Berg: [Dateien, Mitte (x, z), Fuss-Hoehe y, groesste Breite in Metern, Drehung in Grad]
const BG_MOUNTAINS := [
	[["res://models/berge/schneeberg_05.glb"], Vector2(-8200.0, 3400.0), -320.0, 9000.0, 160.0],    # weit hinter dem Tal (unter dem Mond)
	[["res://models/berge/wolkenberg.glb"], Vector2(-4300.0, 1700.0), -260.0, 2600.0, 0.0],         # Wolkenberg vor dem Mond
	[["res://models/berge/schneeberg_02.glb"], Vector2(-9500.0, -2600.0), -320.0, 10000.0, 0.0],    # weit hinten links
	# 20.12.: Berg hinter der rechten Talwand wieder entfernt (Leon: sah nicht gut aus, zu nah und zu gross)
	[["res://models/berge/schneeberg_02.glb"], Vector2(-300.0, 4200.0), -300.0, 13000.0, 90.0],     # hinter dem Talende
	[["res://models/berge/schneeberg_05.glb"], Vector2(600.0, -6400.0), -380.0, 9000.0, 70.0],      # ueber der Bergfestung
]
const BG_HAZE := Color(0.03, 0.09, 0.26)
# 20.12.: Welche Berge? 1 = Pixel-Panorama (Leons PixelLab-Parallax-Ebenen als Ringe rundherum),
# 0 = 3D-Berge (Sketchfab-Modelle), 2 = beides
const BERG_STIL := 1
# Pixel-Panorama: [Bild, Radius (m), Unterkante y, Wiederholungen rundherum, Farbe, Dunst, Drehung (Grad)]
const PIXEL_BERGE := [
	["res://textures/berge_pixel/fern.png", 9000.0, -300.0, 5, Color(0.62, 0.74, 1.0), 0.32, 0.0],
	["res://textures/berge_pixel/mitte.png", 6500.0, -260.0, 6, Color(0.58, 0.70, 1.0), 0.18, 17.0],
	["res://textures/berge_pixel/nah.png", 4800.0, -210.0, 8, Color(0.55, 0.68, 1.0), 0.08, 31.0],
]
const PIXEL_BERG_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 haze_col : source_color = vec4(0.03, 0.09, 0.26, 1.0);
uniform float haze = 0.2;
void fragment() {
	vec4 c = texture(tex, UV);
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb * tint.rgb;
	FOG = vec4(haze_col.rgb, haze);
}
"""          # Dunst-Farbe der fernen Berge (wie der Nebel draussen)

const BG_MOUNTAIN_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_tex = true;
uniform bool has_normal = true;
uniform vec4 base_col : source_color = vec4(0.7, 0.72, 0.76, 1.0);
uniform vec4 haze_col : source_color = vec4(0.03, 0.09, 0.26, 1.0);
uniform float haze_near = 0.25;     // Dunst bei 1,5 km
uniform float haze_far = 0.62;      // Dunst bei 10 km
uniform float alpha_mul = 1.0;
uniform bool transparent = false;
varying float dist;
void vertex() {
	dist = length((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD);
}
void fragment() {
	vec4 a = has_tex ? texture(albedo_tex, UV) : base_col;
	ALBEDO = a.rgb;
	if (has_normal) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
	}
	ROUGHNESS = 0.9;
	if (transparent) {
		ALPHA = a.a * alpha_mul;
	}
	// eigener Dunst statt des normalen Nebels (der wuerde die Berge ganz verschlucken)
	FOG = vec4(haze_col.rgb, mix(haze_near, haze_far, smoothstep(1500.0, 10000.0, dist)));
}
"""

var _bg_shader: Shader = null
var _mountain_nodes: Array[Node3D] = []
var _bg_mats := {}


func _bg_material(src: Material) -> Material:
	if _bg_mats.has(src):
		return _bg_mats[src]
	var std := src as StandardMaterial3D
	if std == null:
		return src
	if _bg_shader == null:
		_bg_shader = Shader.new()
		_bg_shader.code = BG_MOUNTAIN_SHADER
	var sm := ShaderMaterial.new()
	var trans := std.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED
	if trans:
		var sh := Shader.new()
		sh.code = BG_MOUNTAIN_SHADER.replace("render_mode cull_disabled;", "render_mode cull_disabled, depth_draw_never;")
		sm.shader = sh
	else:
		sm.shader = _bg_shader
	sm.set_shader_parameter("transparent", trans)
	sm.set_shader_parameter("has_tex", std.albedo_texture != null)
	if std.albedo_texture != null:
		sm.set_shader_parameter("albedo_tex", std.albedo_texture)
	sm.set_shader_parameter("base_col", std.albedo_color)
	sm.set_shader_parameter("alpha_mul", std.albedo_color.a if trans else 1.0)
	sm.set_shader_parameter("has_normal", std.normal_enabled and std.normal_texture != null)
	if std.normal_texture != null:
		sm.set_shader_parameter("normal_tex", std.normal_texture)
	sm.set_shader_parameter("haze_col", BG_HAZE)
	_bg_mats[src] = sm
	return sm


# Selbst gebaute Bergkette rundherum (ueber der Bergfestung, hinter der rechten Talwand, hinter dem Talende,
# und links/rechts entlang des Tals): Hoehenfeld mit Grat-Rauschen (wie echte Bergkaemme), steile Flanken
# aus Fels, flachere Stellen mit Schnee. Innen (Schneegebiet, Schlucht, Tal) liegt sie tief unter dem Boden.
const RANGE_CENTER := Vector2(36.0, 205.0)
const RANGE_RADIUS := 12000.0
const RANGE_N := 360                  # Gitterpunkte je Richtung (innen dicht, aussen grob)
const RANGE_HEIGHT := 650.0          # hoechste Gipfel (Meter ueber dem Tal)
const RANGE_FOOT := 0.7               # Felswand rechts und am Talende nur noch als Fuss (x 30 m), vorher 1,8

const RANGE_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 rock_col : source_color = vec4(0.26, 0.34, 0.48, 1.0);
uniform vec4 snow_col : source_color = vec4(0.6, 0.8, 1.0, 1.0);
uniform vec4 haze_col : source_color = vec4(0.03, 0.09, 0.26, 1.0);
uniform float glow = 0.035;
varying vec3 wp;
varying vec3 wn;
varying float dist;
float h21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	dist = length(wp - CAMERA_POSITION_WORLD);
}
void fragment() {
	// Fels: Helligkeit aus der Felstextur (seitlich projiziert), Farbe grau-blau
	vec3 b = pow(abs(wn), vec3(4.0));
	b /= (b.x + b.y + b.z);
	float sc = 1.0 / 45.0;
	vec3 t = texture(rock_tex, wp.zy * sc).rgb * b.x + texture(rock_tex, wp.xz * sc).rgb * b.y + texture(rock_tex, wp.xy * sc).rgb * b.z;
	float lum = dot(t, vec3(0.3, 0.5, 0.2));
	vec3 rock = rock_col.rgb * (0.45 + 1.1 * lum);
	// Schnee auf flacheren Stellen (Rinnen, Grate), oben mehr; Rand weich und unregelmaessig
	float nz = (vn(wp.xz / 70.0) - 0.5) * 0.25 + (vn(wp.xz / 13.0) - 0.5) * 0.12;
	float high = smoothstep(40.0, 700.0, wp.y);
	float s = smoothstep(0.42 - 0.12 * high + nz, 0.6 - 0.12 * high + nz, wn.y);
	ALBEDO = mix(rock, snow_col.rgb, s);
	ROUGHNESS = 0.9;
	EMISSION = (snow_col.rgb * s + rock * (1.0 - s) * 0.3) * glow;
	// eigener Dunst (wie bei den fernen Bergen)
	FOG = vec4(haze_col.rgb, mix(0.08, 0.6, smoothstep(300.0, 10000.0, dist)));
}
"""


# Abstand (Meter) vom "Innenbereich": Schneegebiet + Schlucht (zwischen Klippe und rechter Talwand) und das
# offene Tal nach -X (zwischen den beiden Bergketten). Innen: -1
func _range_inner_dist(x: float, z: float) -> float:
	var dx1 := maxf(maxf(CLIFF_X - x, x - VALLEY_HALF_W), 0.0)
	var dz1 := maxf(maxf(OUT_START_Z - z, z - VALLEY_END_Z), 0.0)
	var dx2 := maxf(x - CLIFF_X, 0.0)
	var dz2 := maxf(maxf(-2200.0 - z, z - 3200.0), 0.0)
	if (dx1 == 0.0 and dz1 == 0.0) or (dx2 == 0.0 and dz2 == 0.0):
		return -1.0
	return minf(Vector2(dx1, dz1).length(), Vector2(dx2, dz2).length())


func _range_height(x: float, z: float, ridge: FastNoiseLite, big: FastNoiseLite) -> float:
	# ueber den Hallen der Bergfestung immer ueber der Hallendecke (sonst schneidet der Berg in die Hallen)
	var over_halls := x > -75.0 and x < 75.0 and z > -255.0 and z < OUT_START_Z + 2.0
	var d := _range_inner_dist(x, z)
	if d <= 0.0:
		return 58.0 if over_halls else -400.0
	# Flanke: hinter der Bergfestung steil (der Berg ueber dem Tor), sonst weiter hinten ansteigend,
	# damit man die Gipfel als Kette am Himmel sieht und nicht nur eine Wand direkt vor sich
	var steep := smoothstep(90.0, -120.0, z) * (1.0 if x > CLIFF_X - 60.0 and x < VALLEY_HALF_W + 400.0 else 0.0)
	var r := 1.0 - exp(-d / lerpf(700.0, 380.0, steep))
	var n := 0.5 + 0.5 * ridge.get_noise_2d(x, z)        # Grate (Fractal Ridged)
	var peaks := 0.5 + 0.5 * big.get_noise_2d(x, z)      # wo die grossen Gipfel stehen
	var h := -40.0 + r * (120.0 + RANGE_HEIGHT * n * (0.35 + 0.65 * peaks))
	# ganz aussen wieder runter (kein sichtbarer Rand)
	var far := Vector2(x, z).distance_to(RANGE_CENTER)
	h = lerpf(h, -400.0, smoothstep(RANGE_RADIUS * 0.8, RANGE_RADIUS * 0.98, far))
	# ueber der Bergfestung (Hallen innen) bleibt der Berg immer ueber der Hallendecke
	if over_halls:
		h = maxf(h, 58.0)
	return h


func _build_mountain_range() -> void:
	var ridge := FastNoiseLite.new()
	ridge.seed = 77
	ridge.noise_type = FastNoiseLite.TYPE_PERLIN
	ridge.frequency = 1.0 / 2600.0
	ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridge.fractal_octaves = 6
	ridge.fractal_gain = 0.5
	ridge.fractal_lacunarity = 2.1
	var big := FastNoiseLite.new()
	big.seed = 78
	big.frequency = 1.0 / 7000.0
	var n := RANGE_N
	var coord := PackedFloat32Array()
	coord.resize(n)
	for i in n:
		var t := float(i) / float(n - 1) * 2.0 - 1.0
		coord[i] = signf(t) * pow(absf(t), 1.6) * RANGE_RADIUS
	var verts := PackedVector3Array()
	verts.resize(n * n)
	for j in n:
		for i in n:
			var x := RANGE_CENTER.x + coord[i]
			var z := RANGE_CENTER.y + coord[j]
			verts[j * n + i] = Vector3(x, _range_height(x, z, ridge, big), z)
	var norms := PackedVector3Array()
	norms.resize(n * n)
	for j in n:
		for i in n:
			var l := verts[j * n + maxi(i - 1, 0)]
			var r := verts[j * n + mini(i + 1, n - 1)]
			var d := verts[maxi(j - 1, 0) * n + i]
			var u := verts[mini(j + 1, n - 1) * n + i]
			norms[j * n + i] = (u - d).cross(r - l).normalized()
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			# Zellen ganz unter dem Boden weglassen
			if verts[a].y < -300.0 and verts[a + 1].y < -300.0 and verts[a + n].y < -300.0 and verts[a + n + 1].y < -300.0:
				continue
			idx.append_array([a, a + n, a + 1, a + 1, a + n, a + n + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sh := Shader.new()
	sh.code = RANGE_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("rock_tex", _load_tex(ROCK_TEXTURE))
	mat.set_shader_parameter("haze_col", BG_HAZE)
	var mi := MeshInstance3D.new()
	mi.name = "Bergkette"
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_mountain_nodes.append(mi)


# Ein Ring (Zylinder, innen bemalt) mit einem Pixel-Bergbild, das sich rundherum wiederholt
func _build_pixel_ring(d: Array) -> void:
	var tex := _load_tex(d[0])
	if tex == null:
		return
	var r: float = d[1]
	var y0: float = d[2]
	var reps: int = d[3]
	var tile_w := TAU * r / reps
	var h := tile_w * float(tex.get_height()) / float(tex.get_width())
	var segs := reps * 48
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rot := deg_to_rad(d[6])
	for i in segs:
		var a0 := rot + TAU * i / segs
		var a1 := rot + TAU * (i + 1) / segs
		var u0 := float(i) / segs * reps
		var u1 := float(i + 1) / segs * reps
		var p0 := Vector3(RANGE_CENTER.x + cos(a0) * r, 0.0, RANGE_CENTER.y + sin(a0) * r)
		var p1 := Vector3(RANGE_CENTER.x + cos(a1) * r, 0.0, RANGE_CENTER.y + sin(a1) * r)
		var q := [[p0 + Vector3(0, y0 + h, 0), Vector2(u0, 0)], [p1 + Vector3(0, y0 + h, 0), Vector2(u1, 0)],
				[p1 + Vector3(0, y0, 0), Vector2(u1, 1)], [p0 + Vector3(0, y0, 0), Vector2(u0, 1)]]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_uv(q[k][1])
			st.add_vertex(q[k][0])
	var sh := Shader.new()
	sh.code = PIXEL_BERG_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("tex", tex)
	m.set_shader_parameter("tint", d[4])
	m.set_shader_parameter("haze", d[5])
	m.set_shader_parameter("haze_col", BG_HAZE)
	var mi := MeshInstance3D.new()
	mi.name = "Pixelberge"
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_mountain_nodes.append(mi)


# --- Hauptberg: Matterhorn ueber der Bergfestung (20.12.2026) -------------------------------------------
# 20.12.2026 (2): Die Festung liegt IM Berg: Gipfel x 0 / z -1200 / y ~1506 gerade ueber dem Tor, Blick wie vom
# Gornergrat (Az 100), tiefster Punkt y -540, ueber den Hallen ueberall >= 67 m Fels. Vor z 71,5 ist das Gelaende
# abgeschnitten; dort steht die Felswand (Matterhorn_Wand, ca. 69 m hoch am Tor) mit dem Loch fuer den Torgang.
# Die alte Felswand am Tor (Steinwand) ist weg.
# Geometrie = Leons swisstopo-STL (Matterhorn_DEM_LOD2.stl, 25-m-Raster, 4x4 km), Massstab 1:1, keine
# Ueberhoehung. tools/matterhorn_glb.py baut daraus models/berge/matterhorn.glb: Originalpunkte exakt,
# dazwischen Punkte alle 8,3 m mit wenigen Metern Unebenheit, Hoernligrat zeigt zum Spieler (+Z), Gipfel
# bei x 40 / z -2900, tiefster Punkt auf y 60 (ueber den Hallen). Dazu ein eigener Fuss
# (Matterhorn_Fuss), der die Schnittkante des Ausschnitts verdeckt. Platzierung steckt schon im GLB.
# Quelle: Gelaendemodell Matterhorn: (c) swisstopo (siehe CREDITS.md). Original-STL: models/berge/quelle/
const MATTERHORN := true
const MATTERHORN_GLB := "res://models/berge/matterhorn.glb"
const MH_FELS := "res://textures/berge/matterhorn_fels.png"        # Leons SpriteCook-Wand, bereinigt + kachelbar
const MH_GEROELL := "res://textures/berge/matterhorn_geroell.jpg"  # Leons Geroell mit Schnee (schon nahtlos)
const MH_GEROELL_2 := "res://textures/berge/matterhorn_geroell_2.jpg"


const MH_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // steile Wand
uniform sampler2D rock_tex2 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // flacher: Geroell mit Schnee
uniform sampler2D rock_tex3 : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // Geroell Variante 2
uniform vec4 rock_col : source_color = vec4(0.16, 0.20, 0.30, 1.0);
uniform vec4 snow_col : source_color = vec4(0.60, 0.74, 0.98, 1.0);
uniform vec4 haze_col : source_color = vec4(0.03, 0.09, 0.26, 1.0);
uniform float glow = 0.06;
varying vec3 wp;
varying vec3 wn;
varying float dist;
float h21(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}
float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	dist = length(wp - CAMERA_POSITION_WORLD);
}
void fragment() {
	// nur Schattierung: Normale leicht unruhig machen (Mesh-Punkte bleiben wie in der Vorlage)
	vec3 nb = wn;
	float e1 = vn(vec2(wp.x + wp.z * 0.37, wp.y) / 8.0) - 0.5;
	float e2 = vn(vec2(wp.z - wp.x * 0.41, wp.y) / 8.0 + 31.0) - 0.5;
	float e3 = vn(wp.xz / 23.0 + 7.0) - 0.5;
	vec3 wn2 = normalize(nb + vec3(e1, 0.0, e2) * 0.35 + vec3(e3, 0.0, -e3) * 0.25);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);
	vec3 b = pow(abs(wn), vec3(4.0));
	b /= (b.x + b.y + b.z);
	float sc = 1.0 / 60.0;
	vec3 t = texture(rock_tex, wp.zy * sc).rgb * b.x + texture(rock_tex, wp.xz * sc).rgb * b.y + texture(rock_tex, wp.xy * sc).rgb * b.z;
	float sc2 = 1.0 / 45.0;
	vec3 t2 = texture(rock_tex2, wp.zy * sc2).rgb * b.x + texture(rock_tex2, wp.xz * sc2).rgb * b.y + texture(rock_tex2, wp.xy * sc2).rgb * b.z;
	vec3 t3 = texture(rock_tex3, wp.zy * sc2).rgb * b.x + texture(rock_tex3, wp.xz * sc2).rgb * b.y + texture(rock_tex3, wp.xy * sc2).rgb * b.z;
	t2 = mix(t2, t3, smoothstep(0.4, 0.6, vn(wp.xz / 260.0 + 3.0)));   // zwei Geroell-Bilder abwechselnd -> kein Kachelmuster
	float flat_ = smoothstep(0.5, 0.8, wn.y);
	float lum = mix(dot(t, vec3(0.3, 0.5, 0.2)), dot(t2, vec3(0.3, 0.5, 0.2)) * 0.9, flat_);
	vec3 rock = rock_col.rgb * (0.25 + 1.5 * lum);
	// Schnee: auf flacheren Stellen fest, auf den steilen Flanken in langen Streifen entlang der Falllinie
	float nz = (vn(wp.xz / 60.0) - 0.5) * 0.18;
	// Schnee nur auf flacheren Stellen (Gletscher, Baender); steile Flanken bleiben Fels
	float s = smoothstep(0.74 + nz, 0.86 + nz, wn.y);
	// Rinnen senkrecht (Weltkoordinaten, je nach Wandrichtung gemischt -> keine Wirbel)
	float sx = vn(vec2(wp.x / 16.0, wp.y / 70.0)) * 0.7 + vn(vec2(wp.x / 6.0, wp.y / 25.0)) * 0.3;
	float sz = vn(vec2(wp.z / 16.0 + 17.0, wp.y / 70.0)) * 0.7 + vn(vec2(wp.z / 6.0 + 5.0, wp.y / 25.0)) * 0.3;
	float streak = mix(sx, sz, smoothstep(0.3, 0.7, abs(wn.x) / (abs(wn.x) + abs(wn.z) + 0.0001)));
	// Schneerinnen und kleine Absaetze in der Wand
	s = max(s, smoothstep(0.64, 0.76, streak) * smoothstep(0.38, 0.66, wn.y) * 0.85);
	s = max(s, smoothstep(0.62, 0.70, wn2.y) * smoothstep(0.45, 0.6, vn(wp.xz / 14.0 + wp.y / 20.0)) * 0.8);
	ALBEDO = mix(rock, snow_col.rgb, s);
	ROUGHNESS = 0.9;
	EMISSION = (snow_col.rgb * s + rock * (1.0 - s) * 0.25) * glow;
	FOG = vec4(haze_col.rgb, mix(0.05, 0.5, smoothstep(500.0, 10000.0, dist)));
}
"""


func _build_matterhorn() -> void:
	if not ResourceLoader.exists(MATTERHORN_GLB):
		return
	var scene: PackedScene = load(MATTERHORN_GLB)
	var root := scene.instantiate() as Node3D
	root.name = "Matterhorn"
	var sh := Shader.new()
	sh.code = MH_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter("rock_tex", _load_tex(MH_FELS))
	mat.set_shader_parameter("rock_tex2", _load_tex(MH_GEROELL))
	mat.set_shader_parameter("rock_tex3", _load_tex(MH_GEROELL_2))
	mat.set_shader_parameter("haze_col", BG_HAZE)
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if nd is MeshInstance3D:
			var mi := nd as MeshInstance3D
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack.append_array(nd.get_children())
	add_child(root)
	_mountain_nodes.append(root)
	# Felswand mit dem Tor: immer sichtbar (auch aus dem Gang heraus), nicht mit dem Berg ausblenden
	var wand := root.find_child("Matterhorn_Wand", true, false) as Node3D
	if wand != null:
		var keep: Transform3D = wand.global_transform
		wand.get_parent().remove_child(wand)
		add_child(wand)
		wand.global_transform = keep
	# Kollision an der Wand rund um den Torgang (Loch = Torbogen, x -2,14..2,14, y bis 8,95)
	var cz := OUT_GATE_Z - 8.3
	for b in [[Vector3(-16.07, 30.0, cz - 0.5), Vector3(27.9, 80.0, 1.0)], [Vector3(16.07, 30.0, cz - 0.5), Vector3(27.9, 80.0, 1.0)], [Vector3(0.0, 39.5, cz - 0.5), Vector3(4.3, 61.0, 1.0)]]:
		var sb := StaticBody3D.new()
		sb.position = b[0]
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = b[1]
		cs.shape = bs
		sb.add_child(cs)
		add_child(sb)


func _build_background_mountains() -> void:
	if MATTERHORN:
		_build_matterhorn()
	if BERG_STIL != 1:
		_build_mountain_range()          # selbst gebaute Vorberge nur bei den 3D-Bergen (verdecken deren Raender)
	if BERG_STIL != 0:
		for d in PIXEL_BERGE:
			_build_pixel_ring(d)
	for d in (BG_MOUNTAINS if BERG_STIL != 1 else []):
		var holder := Node3D.new()
		holder.name = "Berg"
		add_child(holder)
		_mountain_nodes.append(holder)
		var box := AABB()
		var first := true
		var parts := []
		for path in d[0]:
			if not ResourceLoader.exists(path):
				push_warning("Berg-Modell fehlt: " + path)
				continue
			var sc: Node3D = (load(path) as PackedScene).instantiate()
			holder.add_child(sc)
			parts.append(sc)
			for mi in sc.find_children("*", "MeshInstance3D", true, false):
				var m := mi as MeshInstance3D
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				m.extra_cull_margin = 50.0
				var bx: AABB = _tanne_xform(holder, m) * m.mesh.get_aabb()
				box = bx if first else box.merge(bx)
				first = false
				for si in m.mesh.get_surface_count():
					m.set_surface_override_material(si, _bg_material(m.mesh.surface_get_material(si)))
		if first:
			holder.queue_free()
			continue
		var size: float = d[3]
		var s := size / maxf(box.size.x, box.size.z)
		var c := box.get_center()
		for p in parts:
			(p as Node3D).position -= Vector3(c.x, box.position.y, c.z)
		holder.scale = Vector3.ONE * s
		holder.rotation_degrees.y = d[4]
		var xz: Vector2 = d[1]
		holder.position = Vector3(xz.x, d[2], xz.y)
	# Kamera muss weit genug sehen (Standard 4 km, die Berge stehen bis 13 km entfernt)
	await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		cam.far = maxf(cam.far, 20000.0)


# --- Nachthimmel mit Mond und ziehenden Wolken (19.12.2026) -----------------------------------------
# Mond steht rechts ueber dem Abhang (vom Tor aus gesehen). Wolken ziehen langsam vorbei und verdecken ihn
# immer wieder; ist er verdeckt, fallen blaue Strahlen durch die Luecken.
# Zwei Wolken-Stile (WOLKEN_STIL): 0 = Kumulus aus Kugeln (wie 3D beleuchtet, Vorbild Anime-GIF),
# 1 = Leons Wolkenbilder (textures/himmel/wolken_atlas.png, gebaut mit tools/wolken_atlas.py).
# Alles im Himmel-Shader gerechnet, in groben Pixeln (passend zum Spiel).
const MOON_DIR := Vector3(-0.80, 0.44, 0.41)      # Richtung zum Mond (ueber dem Abhang, ca. 26 Grad hoch)
const WOLKEN_STIL := 1                             # 0 = Kumulus aus Kugeln, 1 = Leons Wolkenbilder
const WOLKEN_ATLAS := "res://textures/himmel/wolken_atlas.png"

const NIGHT_SKY_SHADER := """
shader_type sky;

uniform vec3 moon_dir = vec3(-0.80, 0.44, 0.41);
uniform float moon_size = 0.05;                   // Radius in Bogenmass
uniform float px = 0.0042;                        // Groesse eines Himmels-Pixels (Bogenmass)
uniform float wind = 0.0022;                      // wie schnell die Wolken seitlich ziehen (Bogenmass pro Sekunde, vordere Schicht)
uniform int wolken_stil = 1;                      // 0 = Kumulus aus Kugeln (wie Anime-GIF), 1 = Leons Wolkenbilder
uniform float cloud_height = 1.0;                 // nur Stil 0: mehr = Wolkenberge ragen hoeher in den Himmel
uniform float cloud_size = 1.0;                   // nur Stil 1: Groesse der Wolken am Himmel
uniform sampler2D clouds_tex : filter_linear_mipmap, repeat_disable;   // Leons Wolkenbilder (Atlas)
uniform float time_offset = 0.0;                  // nur zum Testen (Wolkenzeit vorspulen)
uniform vec4 top_col : source_color = vec4(0.006, 0.014, 0.045, 1.0);
uniform vec4 horizon_col : source_color = vec4(0.04, 0.10, 0.25, 1.0);
uniform vec4 moon_col : source_color = vec4(0.86, 0.92, 1.0, 1.0);
uniform vec4 moon_dark : source_color = vec4(0.62, 0.72, 0.90, 1.0);
uniform vec4 glow_col : source_color = vec4(0.30, 0.48, 0.95, 1.0);
uniform vec4 cloud_shadow : source_color = vec4(0.08, 0.12, 0.29, 1.0);  // Schattenseite / Unterseite
uniform vec4 cloud_mid : source_color = vec4(0.25, 0.35, 0.62, 1.0);     // Mittelton
uniform vec4 cloud_lit : source_color = vec4(0.70, 0.80, 1.0, 1.0);     // vom Mond beschienene Kuppen
uniform vec4 ray_col : source_color = vec4(0.35, 0.55, 1.0, 1.0);


float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
vec2 hash22(vec2 p) {
	return vec2(hash(p), hash(p + vec2(17.31, 5.73)));
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	mat2 r = mat2(vec2(1.6, 1.2), vec2(-1.2, 1.6));
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = r * p;
		a *= 0.5;
	}
	return s;
}

// ---- Wolken aus Kugeln (Kumulus) ------------------------------------------------------------
// Jede Wolkenbank ist ein Rumpf mit grossen Kugeln oben drauf, darauf kleinere Kugeln, darauf noch kleinere
// (Blumenkohl). Weil es echte Kugeln sind, kann jede Ausbeulung wie in 3D vom Mond beleuchtet werden.
// u = Winkel um den Horizont (0 = Richtung Mond), v = Hoehe ueber dem Horizont (Bogenmass).
// P = (Hoehe, Hoehenschwankung, Frequenz, Zufallszahl), n0 = Anzahl grosser Kugeln rund um den Himmel.

float prof(float u, vec4 P, float t) {
	float f = fbm(vec2(cos(u), sin(u)) * P.z + P.w + vec2(t * 0.0006, 0.0));
	float h = P.x + cloud_height * P.y * (smoothstep(0.3, 0.7, f) - 0.5) * 2.0;
	if (P.w < 0.5) {
		// hinterste Bank: 6 hohe Wolkentuerme rundum -> etwa alle 10 Minuten zieht einer vor den Mond
		float c = cos(6.0 * u - 0.95) * 0.5 + 0.5;
		h = max(h, P.x - 0.03 + cloud_height * 0.20 * smoothstep(0.68, 0.97, c));
	}
	return h;
}
// grosse Kugel Nr. j
vec3 sph0(float j, float n0, vec4 P, float t) {
	float w = TAU / n0;
	float jw = mod(j, n0);
	float h = hash(vec2(jw, P.w));
	float r = w * (0.62 + 0.38 * hash(vec2(jw, P.w + 3.0)));
	float x = (j + 0.25 + 0.5 * h) * w;
	return vec3(x, prof(x, P, t) - r * 0.9, r);
}
// Oberkante der grossen Kugeln an der Stelle u
float top0(float u, float n0, vec4 P, float t) {
	float w = TAU / n0;
	float j0 = floor(u / w);
	float m = prof(u, P, t) - w * 1.1;
	for (int k = -2; k <= 2; k++) {
		vec3 s = sph0(j0 + float(k), n0, P, t);
		float dx = u - s.x;
		if (abs(dx) < s.z) {
			m = max(m, s.y + sqrt(s.z * s.z - dx * dx));
		}
	}
	return m;
}
// mittlere Kugel Nr. j (sitzt auf den grossen)
vec3 sph1(float j, float n1, float n0, vec4 P, float t) {
	float w = TAU / n1;
	float jw = mod(j, n1);
	float h = hash(vec2(jw, P.w + 11.0));
	float r = w * (0.55 + 0.4 * hash(vec2(jw, P.w + 13.0)));
	float x = (j + 0.2 + 0.6 * h) * w;
	return vec3(x, top0(x, n0, P, t) - r * (0.55 + 0.35 * hash(vec2(jw, P.w + 17.0))), r);
}
float top1(float u, float n1, float n0, vec4 P, float t) {
	float w = TAU / n1;
	float j0 = floor(u / w);
	float m = top0(u, n0, P, t);
	for (int k = -2; k <= 2; k++) {
		vec3 s = sph1(j0 + float(k), n1, n0, P, t);
		float dx = u - s.x;
		if (abs(dx) < s.z) {
			m = max(m, s.y + sqrt(s.z * s.z - dx * dx));
		}
	}
	return m;
}

// Kugel dazunehmen: Hoehe der Oberflaeche, weich mit den anderen verschmolzen (Kerben bleiben weich)
void try_sph(vec2 p, vec3 s, float zc, inout float Z, inout vec3 nr) {
	vec2 dp = p - s.xy;
	float dd = dot(dp, dp);
	if (dd < s.z * s.z) {
		float z = zc + sqrt(s.z * s.z - dd) * 0.8;
		float k = s.z * 0.35;
		float hh = max(k - abs(z - Z), 0.0) / k;
		Z = max(Z, z) + hh * hh * k * 0.25;
		nr.z = 1.0;
	}
}

// Rueckgabe: xyz = Normale, w = 1 wenn Wolke
vec4 bank(vec2 uv, float t, vec4 P, float spd, float sc) {
	vec2 p = vec2(uv.x + t * wind * spd, uv.y);
	float n0 = floor(TAU / (0.16 * sc));
	float n1 = floor(TAU / (0.065 * sc));
	float n2 = floor(TAU / (0.028 * sc));
	float w0 = TAU / n0;
	float Z = -1.0e9;
	vec3 nr = vec3(0.0);
	// Rumpf (hinter den Kugeln)
	float body = prof(p.x, P, t) - w0 * 1.0;
	if (p.y < body) {
		Z = w0 * 0.1 + (body - p.y) * 0.3;
		nr.z = 1.0;
	}
	if (p.y > prof(p.x, P, t) + w0 * 1.3) {
		return vec4(0.0, 0.0, Z, nr.z);
	}
	// grosse Kugeln (obere Reihe + eine Reihe darunter, etwas versetzt)
	float j0 = floor(p.x / w0);
	for (int k = -2; k <= 2; k++) {
		vec3 s = sph0(j0 + float(k), n0, P, t);
		try_sph(p, s, 0.0, Z, nr);
		float h2 = hash(vec2(mod(j0 + float(k), n0), P.w + 5.0));
		try_sph(p, vec3(s.x + (h2 - 0.5) * w0 * 0.8, s.y - s.z * 1.15, s.z * 1.05), -0.1 * w0, Z, nr);
	}
	// mittlere Kugeln auf den grossen + Beulen in der Wolkenwand
	float w1 = TAU / n1;
	float j1 = floor(p.x / w1);
	for (int k = -2; k <= 2; k++) {
		float jj = j1 + float(k);
		vec3 s = sph1(jj, n1, n0, P, t);
		try_sph(p, s, 0.0, Z, nr);
		float hb = hash(vec2(mod(jj, n1), P.w + 19.0));
		try_sph(p, vec3(s.x, s.y - s.z * (1.6 + 1.6 * hb), s.z * 1.25), 0.1 * w0, Z, nr);
	}
	// kleine Kugeln obendrauf
	float w2 = TAU / n2;
	float j2 = floor(p.x / w2);
	for (int k = -2; k <= 2; k++) {
		float jj = j2 + float(k);
		float jw = mod(jj, n2);
		float h = hash(vec2(jw, P.w + 29.0));
		float r = w2 * (0.5 + 0.4 * hash(vec2(jw, P.w + 31.0)));
		float x = (jj + 0.2 + 0.6 * h) * w2;
		vec3 s = vec3(x, top1(x, n1, n0, P, t) - r * 0.6, r);
		try_sph(p, s, 0.0, Z, nr);
	}
	// feine Wattestruktur auf der Oberflaeche
	Z += 0.0025 * sc * fbm(p * 28.0 / sc + P.w);
	return vec4(0.0, 0.0, Z, nr.z);
}

vec4 shade_bank(vec2 uv, vec2 muv, float t, vec4 P, float spd, float sc, float haze, vec3 skycol) {
	vec4 b = bank(uv, t, P, spd, sc);
	if (b.w < 0.5) {
		return vec4(0.0);
	}
	float e = px;
	float zx = bank(uv + vec2(e, 0.0), t, P, spd, sc).z;
	float zy = bank(uv + vec2(0.0, e), t, P, spd, sc).z;
	vec2 g = vec2(zx - b.z, zy - b.z) / e;
	g = clamp(g, -6.0, 6.0);
	vec3 n = normalize(vec3(-g, 1.0));
	// Licht: vom Mond her (schraeg oben)
	vec2 tm = muv - uv;
	vec2 l2 = normalize(vec2(tm.x * 1.5, max(tm.y, 0.0) + 0.3));
	vec3 L = normalize(vec3(l2, 0.4));
	float dif = dot(n, L);
	float nearm = exp(-length(tm) * 2.5);
	// Anime-artig: weicher Verlauf Schatten -> Mitte, klare helle Kuppen
	vec3 c = mix(cloud_shadow.rgb, cloud_mid.rgb, smoothstep(0.0, 0.5, dif));
	c = mix(c, cloud_lit.rgb, smoothstep(0.62, 0.78, dif) * (0.75 + 0.25 * nearm));
	// weiter unten in der Bank dunkler
	float below = prof(uv.x + t * wind * spd, P, t) - uv.y;
	c *= mix(1.0, 0.5, smoothstep(0.04, 0.28, below));
	// am Mond silbern aufgehellt
	c += cloud_lit.rgb * nearm * 0.25 * smoothstep(0.5, 1.0, dif);
	// hintere Baenke liegen im Dunst
	c = mix(c, skycol, haze);
	return vec4(c, 1.0);
}

// ---- Wolken aus Leons Wolkenbildern ----------------------------------------------------------
// Die Bilder liegen als Atlas vor (textures/himmel/wolken_atlas.png, tools/wolken_atlas.py).
// Am Himmel stehen NUM Wolken: eine obere Reihe auf Mondhoehe (zieht immer wieder vor den Mond) und
// eine untere Reihe ueber dem Horizont. Alle ziehen langsam seitlich, die vorderen etwas schneller.
const int NSPR = 10;
const vec4 RECTS[10] = vec4[](
	vec4(0.00000, 0.00000, 0.43945, 0.18896),
	vec4(0.44336, 0.00000, 0.43945, 0.18457),
	vec4(0.00000, 0.19287, 0.34668, 0.13086),
	vec4(0.35059, 0.19287, 0.40186, 0.13867),
	vec4(0.00000, 0.33545, 0.26221, 0.20508),
	vec4(0.26611, 0.33545, 0.16797, 0.12744),
	vec4(0.43799, 0.33545, 0.15967, 0.13867),
	vec4(0.60156, 0.33545, 0.15674, 0.07471),
	vec4(0.00000, 0.54443, 0.32227, 0.20508),
	vec4(0.32617, 0.54443, 0.41504, 0.20508)
);
const int NUP = 8;      // obere Reihe (Mondhoehe)
const int NUM = 34;     // alle Wolken

// Rueckgabe: x = Helligkeit der Wolke (aus dem Bild), y = Deckkraft, z = Hoehe in der Wolke (0 unten, 1 oben)
vec3 cloud_at(vec2 uv, float t, int i, float mlat) {
	float fi = float(i);
	bool upper = i < NUP;
	int s = int(hash(vec2(fi, 4.7)) * float(NSPR)) % NSPR;
	vec4 r = RECTS[s];
	float asp = r.z * 2048.0 / (r.w * 2048.0);
	float w = cloud_size * (upper ? 0.34 + 0.22 * hash(vec2(fi, 2.1)) : 0.40 + 0.40 * hash(vec2(fi, 2.1)));
	float h = w / asp;
	float v;
	float u0;
	if (upper) {
		v = mlat - 0.03 + 0.09 * (hash(vec2(fi, 3.3)) - 0.5);
		u0 = (fi + 0.4 * hash(vec2(fi, 5.5))) * TAU / float(NUP);
	} else {
		float k = fi - float(NUP);
		v = 0.04 + 0.26 * hash(vec2(fi, 3.3)) + h * 0.25;
		u0 = (k + 0.7 * hash(vec2(fi, 5.5))) * TAU / float(NUM - NUP);
	}
	float spd = upper ? 0.85 : 0.9 + 0.4 * hash(vec2(fi, 6.6));
	float du = uv.x + t * wind * spd - u0;
	du = du - TAU * floor((du + PI) / TAU);
	vec2 l = vec2(du / w + 0.5, (uv.y - v) / h + 0.5);
	if (l.x < 0.0 || l.x > 1.0 || l.y < 0.0 || l.y > 1.0) {
		return vec3(0.0);
	}
	vec2 tuv = r.xy + vec2(l.x, 1.0 - l.y) * r.zw;
	float lod = log2(max(r.z * 2048.0 / w * px, 1.0));
	float c = textureLod(clouds_tex, tuv, lod).r;
	return vec3(c, smoothstep(0.02, 0.45, c), l.y);
}

vec3 cloud_color(vec3 cl, float nearm, vec3 skycol, float haze) {
	// Helligkeit aus dem Bild (dort ist die Wolke schon wie 3D schattiert), unten zusaetzlich dunkler
	float sh = clamp(cl.x, 0.0, 1.0) * mix(0.62, 1.0, smoothstep(0.05, 0.8, cl.z));
	vec3 col = mix(cloud_shadow.rgb, cloud_mid.rgb, smoothstep(0.15, 0.6, sh));
	col = mix(col, cloud_lit.rgb, smoothstep(0.6, 1.0, sh) * (0.5 + 0.5 * nearm));
	col += cloud_lit.rgb * nearm * 0.2 * smoothstep(0.4, 0.9, sh);
	return mix(col, skycol, haze);
}

void sky() {
	if (AT_CUBEMAP_PASS) {        // fuer Spiegelungen reicht der einfache Verlauf
		COLOR = mix(horizon_col.rgb, top_col.rgb, clamp(EYEDIR.y * 2.0, 0.0, 1.0));
	} else {
		// grobe Pixel: Blickrichtung auf ein Raster runden
		vec3 e = normalize(EYEDIR);
		float lat = asin(clamp(e.y, -1.0, 1.0));
		float lon = atan(e.x, e.z);
		lat = (floor(lat / px) + 0.5) * px;
		lon = (floor(lon / px) + 0.5) * px;
		vec3 d = vec3(cos(lat) * sin(lon), sin(lat), cos(lat) * cos(lon));
		vec3 md = normalize(moon_dir);
		float up = clamp(d.y, 0.0, 1.0);
		vec3 col = mix(horizon_col.rgb, top_col.rgb, pow(up, 0.55));
		vec3 skycol = col;
		// Sterne
		vec2 sc = floor(vec2(lon, lat) / px);
		float st = hash(sc + 3.7);
		col += vec3(0.55, 0.65, 0.9) * step(0.9965, st) * (0.4 + 0.6 * hash(sc + 9.1)) * smoothstep(0.05, 0.3, d.y);
		float ang = acos(clamp(dot(d, md), -1.0, 1.0));
		// Lichthof um den Mond
		col += glow_col.rgb * (exp(-ang * 9.0) * 0.45 + exp(-ang * 3.0) * 0.12) * smoothstep(-0.05, 0.2, d.y);
		// Mondscheibe mit Kratern
		if (ang < moon_size) {
			vec3 tx = normalize(cross(md, vec3(0.0, 1.0, 0.0)));
			vec3 ty = cross(tx, md);
			vec2 lp = vec2(dot(d - md, tx), dot(d - md, ty)) / moon_size;
			float cr = fbm(lp * 2.2 + 3.0);
			col = mix(moon_col.rgb, moon_dark.rgb, smoothstep(0.45, 0.7, cr) * 0.8);
			col *= 1.0 - 0.18 * smoothstep(0.6, 1.0, length(lp));
		}
		// Koordinaten: Winkel um den Horizont relativ zum Mond, Hoehe ueber dem Horizont
		float mlon = atan(md.x, md.z);
		float mlat = asin(md.y);
		float du = lon - mlon;
		du = du - TAU * floor((du + PI) / TAU);
		vec2 uv = vec2(du, lat);
		vec2 muv = vec2(0.0, mlat);
		float t = TIME + time_offset;
		float alpha = 0.0;
		float cov = 0.0;
		if (wolken_stil == 0) {
			// drei Wolkenbaenke hintereinander (hinten hoch und dunstig, vorne tief und deutlich)
			vec4 P0 = vec4(0.33, 0.18, 1.5, 0.0);
			vec4 P1 = vec4(0.15, 0.13, 1.8, 31.0);
			vec4 P2 = vec4(0.03, 0.08, 2.5, 57.0);
			vec4 b0 = shade_bank(uv, muv, t, P0, 0.8, 1.25, 0.30, skycol);
			vec4 b1 = shade_bank(uv, muv, t, P1, 0.8, 1.05, 0.12, skycol);
			vec4 b2 = shade_bank(uv, muv, t, P2, 1.0, 0.9, 0.0, skycol);
			// Strahlen: nur wenn der Mond verdeckt ist
			float m0 = bank(muv, t, P0, 0.8, 1.25).w;
			float m1 = bank(muv, t, P1, 0.8, 1.05).w;
			cov = 1.0 - (1.0 - m0) * (1.0 - m1);
			alpha = 1.0 - (1.0 - b0.a) * (1.0 - b1.a) * (1.0 - b2.a);
			col = mix(col, b0.rgb, b0.a);
			col = mix(col, b1.rgb, b1.a);
			col = mix(col, b2.rgb, b2.a);
		} else {
			float nearm = exp(-length(muv - uv) * 2.5);
			for (int i = 0; i < NUM; i++) {
				vec3 cl = cloud_at(uv, t, i, mlat);
				if (cl.y > 0.0) {
					vec3 cc = cloud_color(cl, nearm, skycol, i < NUP ? 0.18 : 0.0);
					// duenne Raender machen Wolken dahinter nicht dunkler (sonst dunkle Umrisslinien)
					cc = mix(max(col, cc), cc, smoothstep(0.3, 0.65, cl.x));
					col = mix(col, cc, cl.y);
					alpha = 1.0 - (1.0 - alpha) * (1.0 - cl.y);
				}
				if (i < NUP) {
					cov = max(cov, cloud_at(muv, t, i, mlat).y);
				}
			}
		}
		vec3 rx = normalize(cross(md, vec3(0.0, 1.0, 0.0)));
		vec3 ry = cross(rx, md);
		vec2 rel = vec2(dot(d - md, rx), dot(d - md, ry)) * 3.0;
		float ra = atan(rel.y, rel.x);
		float beams = pow(vnoise(vec2(ra * 11.0, TIME * 0.06)), 3.0) * 2.2 + pow(vnoise(vec2(ra * 27.0 + 4.0, TIME * 0.04)), 4.0);
		float rays = beams * exp(-length(rel) * 0.9) * cov * (1.0 - alpha * 0.75) * smoothstep(0.0, 0.1, d.y);
		col += ray_col.rgb * rays * 0.3;
		// Dunst am Horizont
		col = mix(col, horizon_col.rgb, (1.0 - smoothstep(-0.03, 0.15, d.y)) * 0.75);
		// Farbstufen wie im Pixel-Look
		vec3 g = pow(max(col, vec3(0.0)), vec3(1.0 / 2.2));
		g = floor(g * 40.0 + 0.5) / 40.0;
		col = pow(g, vec3(2.2));
		COLOR = col;
	}
}
"""


func _night_sky_material() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = NIGHT_SKY_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("moon_dir", MOON_DIR.normalized())
	m.set_shader_parameter("wolken_stil", WOLKEN_STIL)
	# Wolken-Atlas mit Mipmaps (sonst flimmern die verkleinerten Wolkenbilder)
	var img: Image = null
	var tex = load(WOLKEN_ATLAS) if ResourceLoader.exists(WOLKEN_ATLAS) else null
	if tex is Texture2D:
		img = (tex as Texture2D).get_image()
	if img == null or img.is_empty():
		img = Image.load_from_file(ProjectSettings.globalize_path(WOLKEN_ATLAS))
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		img.generate_mipmaps()
		m.set_shader_parameter("clouds_tex", ImageTexture.create_from_image(img))
	else:
		push_error("Wolken-Atlas nicht gefunden: " + WOLKEN_ATLAS)
	return m
