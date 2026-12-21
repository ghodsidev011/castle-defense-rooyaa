class_name Battlefield
extends Control
## The play field of "دفاع از قلعه".
## Draws the map, towers and creatures with simple vector shapes and
## runs the wave, gold and castle-health logic.

signal slot_selected(index: int)
signal stats_changed
signal wave_started(wave: int)
signal wave_cleared(cleared_wave: int, bonus: int)
signal game_won
signal game_lost
signal sfx_requested(sfx_name: String)

const TOTAL_WAVES := 10
const MAX_CASTLE_HP := 20
const START_GOLD := 120
const LOGICAL_SIZE := Vector2(720.0, 770.0)

const CASTLE_X := 360.0
const CASTLE_GATE := Vector2(360.0, 690.0)

const PATH_POINTS := [
	Vector2(-20, 110), Vector2(160, 110), Vector2(160, 330), Vector2(420, 330),
	Vector2(420, 120), Vector2(600, 120), Vector2(600, 540), Vector2(360, 540),
	Vector2(360, 690),
]

const SLOT_POSITIONS := [
	Vector2(62, 230), Vector2(62, 450), Vector2(290, 225), Vector2(290, 450),
	Vector2(510, 225), Vector2(510, 445), Vector2(672, 310),
]

const TOWER_DEFS := {
	"archer": {
		"name": "کماندار",
		"cost": 50,
		"upgrade_costs": [60, 110],
		"desc": "تیرِ پرسرعت",
		"levels": [
			{"damage": 9.0, "range": 215.0, "cooldown": 0.55, "projectile": "archer"},
			{"damage": 15.0, "range": 235.0, "cooldown": 0.50, "projectile": "archer"},
			{"damage": 24.0, "range": 260.0, "cooldown": 0.42, "projectile": "archer"},
		],
	},
	"frost": {
		"name": "برج یخی",
		"cost": 70,
		"upgrade_costs": [80, 130],
		"desc": "دشمن را کند می‌کند",
		"levels": [
			{"damage": 4.0, "range": 175.0, "cooldown": 1.1, "projectile": "frost", "slow": 0.40, "slow_time": 1.6},
			{"damage": 6.0, "range": 190.0, "cooldown": 1.0, "projectile": "frost", "slow": 0.50, "slow_time": 1.8},
			{"damage": 10.0, "range": 205.0, "cooldown": 0.9, "projectile": "frost", "slow": 0.60, "slow_time": 2.0},
		],
	},
	"stone": {
		"name": "برج سنگی",
		"cost": 90,
		"upgrade_costs": [100, 150],
		"desc": "آسیبِ منطقه‌ای",
		"levels": [
			{"damage": 24.0, "range": 200.0, "cooldown": 1.6, "projectile": "stone", "splash": 75.0},
			{"damage": 38.0, "range": 215.0, "cooldown": 1.5, "projectile": "stone", "splash": 85.0},
			{"damage": 58.0, "range": 230.0, "cooldown": 1.35, "projectile": "stone", "splash": 95.0},
		],
	},
}

const TOWER_ORDER := ["archer", "frost", "stone"]

const ENEMY_DEFS := {
	"basic": {"name": "غولک", "hp": 40.0, "speed": 55.0, "reward": 8, "radius": 21.0, "castle_damage": 1, "color": Color("8E6FD8")},
	"runner": {"name": "تندرو", "hp": 28.0, "speed": 92.0, "reward": 9, "radius": 17.0, "castle_damage": 1, "color": Color("3FB8AF")},
	"tank": {"name": "غول‌پیکر", "hp": 170.0, "speed": 36.0, "reward": 24, "radius": 30.0, "castle_damage": 3, "color": Color("B5804A")},
	"boss": {"name": "پادشاه غولک‌ها", "hp": 850.0, "speed": 30.0, "reward": 80, "radius": 42.0, "castle_damage": 8, "color": Color("C8553D")},
}

const WAVE_TABLE := [
	{"basic": 6},
	{"basic": 8},
	{"basic": 6, "runner": 4},
	{"basic": 8, "runner": 4, "tank": 1},
	{"basic": 10, "runner": 5, "tank": 2},
	{"basic": 8, "runner": 8, "tank": 3},
	{"basic": 12, "runner": 8, "tank": 4},
	{"basic": 10, "runner": 10, "tank": 5},
	{"basic": 14, "runner": 10, "tank": 6},
	{"basic": 12, "runner": 8, "tank": 5, "boss": 1},
]

const SPAWN_INTERVALS := {"basic": 0.9, "runner": 0.55, "tank": 1.6, "boss": 2.0}
const PROJECTILE_SPEED := {"archer": 640.0, "frost": 500.0, "stone": 390.0}

var state: String = "prep"  # prep | wave | won | lost
var wave: int = 1
var gold: int = START_GOLD
var castle_hp: int = MAX_CASTLE_HP
var selected_slot: int = -1
var slots: Array = []
var enemies: Array = []
var projectiles: Array = []
var particles: Array = []
var floaters: Array = []
var time: float = 0.0

var _spawn_queue: Array = []
var _spawn_index: int = 0
var _spawn_done: bool = true
var _spawn_left: float = 0.0
var _castle_flash: float = 0.0
var _next_id: int = 1

var _path_cum: Array = []
var _path_len: float = 1.0
var _pebbles: Array = []
var _tufts: Array = []
var _flowers: Array = []
var _font: Font


func _ready() -> void:
	_font = load("res://assets/fonts/Vazirmatn-Bold.ttf")
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_path()
	_build_decor()
	reset()


func _build_path() -> void:
	_path_cum = [0.0]
	var total := 0.0
	for i in range(1, PATH_POINTS.size()):
		total += (PATH_POINTS[i] as Vector2).distance_to(PATH_POINTS[i - 1])
		_path_cum.append(total)
	_path_len = maxf(total, 1.0)
	# pebbles along the road
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123
	var d := 40.0
	while d < _path_len - 40.0:
		var p := _pos_at(d)
		var dir := _dir_at(d)
		var side := Vector2(-dir.y, dir.x) * rng.randf_range(-18.0, 18.0)
		_pebbles.append({"pos": p + side, "r": rng.randf_range(2.5, 5.5)})
		d += rng.randf_range(26.0, 52.0)


func _build_decor() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261
	for i in 70:
		var p := Vector2(rng.randf_range(10.0, 710.0), rng.randf_range(20.0, 760.0))
		if _near_path(p, 56.0) or _near_slot(p, 56.0) or _in_castle(p, 24.0):
			continue
		_tufts.append(p)
	for i in 26:
		var p := Vector2(rng.randf_range(14.0, 706.0), rng.randf_range(30.0, 750.0))
		if _near_path(p, 60.0) or _near_slot(p, 60.0) or _in_castle(p, 30.0):
			continue
		_flowers.append({"pos": p, "color": Color("FFF6D8") if i % 2 == 0 else Color("FFD86E")})


func _near_path(p: Vector2, dist: float) -> bool:
	for i in range(1, PATH_POINTS.size()):
		var a: Vector2 = PATH_POINTS[i - 1]
		var b: Vector2 = PATH_POINTS[i]
		var closest := Geometry2D.get_closest_point_to_segment(p, a, b)
		if closest.distance_to(p) < dist:
			return true
	return false


func _near_slot(p: Vector2, dist: float) -> bool:
	for s in SLOT_POSITIONS:
		if (s as Vector2).distance_to(p) < dist:
			return true
	return false


func _in_castle(p: Vector2, margin: float) -> bool:
	return p.x > 250.0 - margin and p.x < 470.0 + margin and p.y > 550.0 - margin


func _pos_at(d: float) -> Vector2:
	var dd := clampf(d, 0.0, _path_len)
	for i in range(1, PATH_POINTS.size()):
		if dd <= _path_cum[i]:
			var seg: float = _path_cum[i] - _path_cum[i - 1]
			var t: float = 0.0 if seg <= 0.0 else (dd - _path_cum[i - 1]) / seg
			return (PATH_POINTS[i - 1] as Vector2).lerp(PATH_POINTS[i], t)
	return PATH_POINTS[PATH_POINTS.size() - 1]


func _dir_at(d: float) -> Vector2:
	var dd := clampf(d, 0.0, _path_len - 0.01)
	for i in range(1, PATH_POINTS.size()):
		if dd <= _path_cum[i]:
			return ((PATH_POINTS[i] as Vector2) - (PATH_POINTS[i - 1] as Vector2)).normalized()
	return Vector2.DOWN


# ---------------------------------------------------------------------------
# Game flow
# ---------------------------------------------------------------------------

func reset() -> void:
	state = "prep"
	wave = 1
	gold = START_GOLD
	castle_hp = MAX_CASTLE_HP
	selected_slot = -1
	slots.clear()
	for i in SLOT_POSITIONS.size():
		slots.append(null)
	enemies.clear()
	projectiles.clear()
	particles.clear()
	floaters.clear()
	_spawn_queue.clear()
	_spawn_index = 0
	_spawn_done = true
	_spawn_left = 0.0
	_castle_flash = 0.0
	_next_id = 1
	stats_changed.emit()
	queue_redraw()


func can_start_wave() -> bool:
	return state == "prep"


func start_wave() -> void:
	if state != "prep":
		return
	state = "wave"
	_spawn_queue = _build_spawn_queue(wave)
	_spawn_index = 0
	_spawn_done = false
	_spawn_left = 0.7
	wave_started.emit(wave)
	stats_changed.emit()
	queue_redraw()


func _build_spawn_queue(w: int) -> Array:
	var def: Dictionary = WAVE_TABLE[clampi(w - 1, 0, WAVE_TABLE.size() - 1)]
	var q: Array = []
	var bosses: int = def.get("boss", 0)
	for i in bosses:
		q.append("boss")
	var tanks: int = def.get("tank", 0)
	for i in tanks:
		q.append("tank")
	var basics: int = def.get("basic", 0)
	var runners: int = def.get("runner", 0)
	for i in maxi(basics, runners):
		if i < basics:
			q.append("basic")
		if i < runners:
			q.append("runner")
	return q


func wave_summary(w: int) -> String:
	var def: Dictionary = WAVE_TABLE[clampi(w - 1, 0, WAVE_TABLE.size() - 1)]
	var parts: Array = []
	for key in ["basic", "runner", "tank", "boss"]:
		var n: int = def.get(key, 0)
		if n > 0:
			parts.append("%s %s" % [Fa.num(n), ENEMY_DEFS[key]["name"]])
	return "، ".join(parts)


func enemies_left_total() -> int:
	return enemies.size() + maxi(0, _spawn_queue.size() - _spawn_index)


func _finish_wave() -> void:
	if wave >= TOTAL_WAVES:
		state = "won"
		stats_changed.emit()
		game_won.emit()
	else:
		var cleared := wave
		var bonus := 25 + cleared * 6
		gold += bonus
		wave += 1
		state = "prep"
		wave_cleared.emit(cleared, bonus)
		stats_changed.emit()


func _process(delta: float) -> void:
	time += delta
	if _castle_flash > 0.0:
		_castle_flash = maxf(0.0, _castle_flash - delta)
	if state == "wave":
		_update_spawning(delta)
		_update_enemies(delta)
		_update_towers(delta)
	_update_projectiles(delta)
	_update_fx(delta)
	if state == "wave" and _spawn_done and enemies.is_empty():
		_finish_wave()
	queue_redraw()


func _update_spawning(delta: float) -> void:
	if _spawn_done:
		return
	_spawn_left -= delta
	while not _spawn_done and _spawn_left <= 0.0:
		var t: String = _spawn_queue[_spawn_index]
		_spawn_enemy(t)
		_spawn_index += 1
		if _spawn_index >= _spawn_queue.size():
			_spawn_done = true
		else:
			_spawn_left += SPAWN_INTERVALS[_spawn_queue[_spawn_index]]


func _spawn_enemy(type: String) -> void:
	var d: Dictionary = ENEMY_DEFS[type]
	var mult := 1.0 + 0.12 * float(wave - 1)
	var hp: float = d["hp"] * mult
	var start: Vector2 = _pos_at(0.0)
	enemies.append({
		"id": _next_id,
		"type": type,
		"hp": hp,
		"max_hp": hp,
		"speed": d["speed"],
		"reward": d["reward"],
		"radius": d["radius"],
		"castle_damage": d["castle_damage"],
		"color": d["color"],
		"dist": 0.0,
		"pos": start,
		"dir": Vector2.RIGHT,
		"slow_t": 0.0,
		"slow_amt": 0.0,
		"hit": 0.0,
		"bob": randf() * TAU,
		"alive": true,
	})
	_next_id += 1
	stats_changed.emit()


func _find_enemy(id: int) -> Variant:
	for e in enemies:
		if e["id"] == id:
			return e
	return null


func _update_enemies(delta: float) -> void:
	var end_at := _path_len - 8.0
	var i := enemies.size() - 1
	while i >= 0 and state == "wave":
		var e: Dictionary = enemies[i]
		if e["hit"] > 0.0:
			e["hit"] = maxf(0.0, e["hit"] - delta * 6.0)
		var speed_mult := 1.0
		if e["slow_t"] > 0.0:
			e["slow_t"] = maxf(0.0, e["slow_t"] - delta)
			speed_mult = 1.0 - e["slow_amt"]
			if e["slow_t"] <= 0.0:
				e["slow_amt"] = 0.0
		e["dist"] = e["dist"] + e["speed"] * speed_mult * delta
		e["bob"] = e["bob"] + delta * (8.0 if e["type"] in ["basic", "runner"] else 4.5)
		var p := _pos_at(e["dist"])
		e["pos"] = p
		e["dir"] = _dir_at(e["dist"])
		if e["dist"] >= end_at:
			e["alive"] = false
			_damage_castle(e["castle_damage"], p)
		if not e["alive"]:
			enemies.remove_at(i)
		i -= 1
	if state == "lost":
		# Let the remaining creatures freeze; the run is over.
		pass


func _damage_castle(amount: int, at: Vector2) -> void:
	if state != "wave":
		return
	castle_hp = maxi(0, castle_hp - amount)
	_castle_flash = 0.5
	floaters.append({"text": "-%s" % Fa.num(amount), "pos": at + Vector2(0, -30), "t": 0.0, "life": 0.9, "color": Color("FF8E7A")})
	_burst(Vector2(CASTLE_X, 690.0), Color("FFB3A7"), 8, 130.0)
	sfx_requested.emit("castle_hit")
	if castle_hp <= 0:
		state = "lost"
		stats_changed.emit()
		game_lost.emit()
	else:
		stats_changed.emit()


func _update_towers(delta: float) -> void:
	for i in SLOT_POSITIONS.size():
		var tower = slots[i]
		if tower == null:
			continue
		if tower["flash"] > 0.0:
			tower["flash"] = maxf(0.0, tower["flash"] - delta)
		tower["cd_left"] = tower["cd_left"] - delta
		if tower["cd_left"] > 0.0:
			continue
		var stats := _tower_stats(tower)
		var origin: Vector2 = SLOT_POSITIONS[i]
		var target = _pick_target(origin, stats["range"])
		if target == null:
			tower["cd_left"] = 0.05
			continue
		var aim: Vector2 = (target["pos"] as Vector2) - origin
		tower["angle"] = aim.angle()
		tower["cd_left"] = stats["cooldown"]
		tower["flash"] = 0.14
		var muzzle := origin + Vector2(0, -38)
		projectiles.append({
			"pos": muzzle,
			"dir": (target["pos"] as Vector2).normalized(),
			"target_id": target["id"],
			"speed": PROJECTILE_SPEED[stats["projectile"]],
			"damage": stats["damage"],
			"kind": stats["projectile"],
			"slow": stats.get("slow", 0.0),
			"slow_time": stats.get("slow_time", 0.0),
			"splash": stats.get("splash", 0.0),
			"spin": 0.0,
		})
		sfx_requested.emit("shoot_" + str(stats["projectile"]))


func _pick_target(origin: Vector2, attack_range: float) -> Variant:
	var best = null
	var best_dist := -1.0
	for e in enemies:
		if not e["alive"]:
			continue
		if origin.distance_to(e["pos"]) <= attack_range + e["radius"] * 0.5:
			if e["dist"] > best_dist:
				best_dist = e["dist"]
				best = e
	return best


func _update_projectiles(delta: float) -> void:
	var i := projectiles.size() - 1
	while i >= 0:
		var p: Dictionary = projectiles[i]
		var target = _find_enemy(p["target_id"])
		if target == null:
			projectiles.remove_at(i)
			i -= 1
			continue
		var to: Vector2 = (target["pos"] as Vector2) + Vector2(0, -6) - (p["pos"] as Vector2)
		var dist := to.length()
		var step: float = p["speed"] * delta
		if dist <= step:
			_hit_projectile(p, target)
			projectiles.remove_at(i)
		else:
			var dir := to / dist
			p["dir"] = dir
			p["pos"] = (p["pos"] as Vector2) + dir * step
			p["spin"] = p["spin"] + delta * 7.0
		i -= 1


func _hit_projectile(p: Dictionary, target: Dictionary) -> void:
	var kind: String = p["kind"]
	if kind == "stone":
		var center: Vector2 = target["pos"]
		var splash: float = p["splash"]
		var victims: Array = []
		for e in enemies:
			if e["alive"] and (e["pos"] as Vector2).distance_to(center) <= splash:
				victims.append(e)
		for e in victims:
			var dmg: float = p["damage"] if e["id"] == target["id"] else p["damage"] * 0.7
			_damage_enemy(e, dmg, 0.0, 0.0)
		_burst(center, Color("D8C7A8"), 12, 170.0)
		sfx_requested.emit("hit")
	else:
		_damage_enemy(target, p["damage"], p["slow"], p["slow_time"])
		if kind == "frost":
			_burst((target["pos"] as Vector2), Color("B9E6FB"), 7, 100.0)
			sfx_requested.emit("hit")


func _damage_enemy(e: Dictionary, damage: float, slow: float, slow_time: float) -> void:
	if not e["alive"]:
		return
	e["hp"] = e["hp"] - damage
	e["hit"] = 1.0
	if slow > 0.0:
		e["slow_amt"] = maxf(e["slow_amt"], slow)
		e["slow_t"] = maxf(e["slow_t"], slow_time)
	if e["hp"] <= 0.0:
		e["alive"] = false
		gold += int(e["reward"])
		var at: Vector2 = e["pos"]
		_burst(at, e["color"], 12, 150.0)
		floaters.append({
			"text": "+%s" % Fa.num(e["reward"]),
			"pos": at + Vector2(0, -(e["radius"] as float) - 10.0),
			"t": 0.0,
			"life": 0.85,
			"color": Color("FFE08A"),
		})
		enemies.erase(e)
		sfx_requested.emit("poof")
		stats_changed.emit()


func _burst(at: Vector2, color: Color, count: int, speed: float) -> void:
	for i in count:
		var a := randf() * TAU
		var sp := randf_range(speed * 0.35, speed)
		particles.append({
			"pos": at,
			"vel": Vector2(cos(a), sin(a)) * sp + Vector2(0, -30),
			"t": 0.0,
			"life": randf_range(0.3, 0.55),
			"color": color.lightened(randf_range(0.0, 0.35)),
			"size": randf_range(3.0, 7.0),
		})


func _update_fx(delta: float) -> void:
	var i := particles.size() - 1
	while i >= 0:
		var pt: Dictionary = particles[i]
		pt["t"] = pt["t"] + delta
		if pt["t"] >= pt["life"]:
			particles.remove_at(i)
		else:
			pt["vel"] = (pt["vel"] as Vector2) * 0.94 + Vector2(0, 60.0) * delta
			pt["pos"] = (pt["pos"] as Vector2) + (pt["vel"] as Vector2) * delta
		i -= 1
	i = floaters.size() - 1
	while i >= 0:
		var f: Dictionary = floaters[i]
		f["t"] = f["t"] + delta
		if f["t"] >= f["life"]:
			floaters.remove_at(i)
		i -= 1


# ---------------------------------------------------------------------------
# Player actions
# ---------------------------------------------------------------------------

func select_slot(index: int) -> void:
	if index < -1 or index >= slots.size():
		return
	if index == selected_slot:
		return
	selected_slot = index
	slot_selected.emit(index)
	queue_redraw()


func _handle_tap(logical: Vector2) -> void:
	var hit := -1
	var best := 52.0
	for i in SLOT_POSITIONS.size():
		var d := logical.distance_to(SLOT_POSITIONS[i])
		if d < best:
			best = d
			hit = i
	select_slot(hit)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_handle_tap(_to_logical(mb.position))
			accept_event()


func _to_logical(p: Vector2) -> Vector2:
	var s := minf(size.x / LOGICAL_SIZE.x, size.y / LOGICAL_SIZE.y)
	if s <= 0.0:
		return Vector2.ZERO
	var off := (size - LOGICAL_SIZE * s) * 0.5
	return (p - off) / s


func _tower_stats(tower: Dictionary) -> Dictionary:
	var levels: Array = TOWER_DEFS[tower["type"]]["levels"]
	return levels[clampi(int(tower["level"]) - 1, 0, levels.size() - 1)]


func tower_at(index: int) -> Variant:
	if index < 0 or index >= slots.size():
		return null
	return slots[index]


func tower_def(index: int) -> Dictionary:
	var tower = tower_at(index)
	if tower == null:
		return {}
	return TOWER_DEFS[tower["type"]]


func build_tower(index: int, type: String) -> bool:
	if state == "won" or state == "lost":
		return false
	if not TOWER_DEFS.has(type):
		return false
	if index < 0 or index >= slots.size() or slots[index] != null:
		return false
	var def: Dictionary = TOWER_DEFS[type]
	var cost: int = def["cost"]
	if gold < cost:
		return false
	gold -= cost
	slots[index] = {
		"type": type,
		"level": 1,
		"cd_left": 0.4,
		"invested": cost,
		"flash": 0.0,
		"angle": -PI / 2.0,
		"age": 0.0,
	}
	_burst(SLOT_POSITIONS[index], Color("FFE08A"), 10, 120.0)
	sfx_requested.emit("build")
	stats_changed.emit()
	queue_redraw()
	return true


func upgrade_cost(index: int) -> int:
	var tower = tower_at(index)
	if tower == null:
		return -1
	var costs: Array = TOWER_DEFS[tower["type"]]["upgrade_costs"]
	var lvl: int = int(tower["level"])
	if lvl > int(costs.size()):
		return -1
	return int(costs[lvl - 1])


func upgrade_tower(index: int) -> bool:
	if state == "won" or state == "lost":
		return false
	var cost := upgrade_cost(index)
	if cost < 0 or gold < cost:
		return false
	gold -= cost
	var tower: Dictionary = slots[index]
	tower["level"] = int(tower["level"]) + 1
	tower["invested"] = int(tower["invested"]) + cost
	_burst(SLOT_POSITIONS[index], Color("B9F5C4"), 12, 140.0)
	sfx_requested.emit("upgrade")
	stats_changed.emit()
	queue_redraw()
	return true


func sell_value(index: int) -> int:
	var tower = tower_at(index)
	if tower == null:
		return 0
	return int(round(float(tower["invested"]) * 0.6))


func sell_tower(index: int) -> bool:
	if state == "won" or state == "lost":
		return false
	var tower = tower_at(index)
	if tower == null:
		return false
	var refund := sell_value(index)
	gold += refund
	slots[index] = null
	_burst(SLOT_POSITIONS[index], Color("FFD08A"), 10, 120.0)
	floaters.append({
		"text": "+%s" % Fa.num(refund),
		"pos": (SLOT_POSITIONS[index] as Vector2) + Vector2(0, -40),
		"t": 0.0,
		"life": 0.85,
		"color": Color("FFE08A"),
	})
	sfx_requested.emit("sell")
	if selected_slot == index:
		selected_slot = index  # keep selected so the build panel opens
		slot_selected.emit(index)
	stats_changed.emit()
	queue_redraw()
	return true


# ---------------------------------------------------------------------------
# Drawing
# ---------------------------------------------------------------------------

func _draw() -> void:
	var sz := size
	draw_rect(Rect2(Vector2.ZERO, sz), Color("6FA867"))
	if sz.x <= 0.0 or sz.y <= 0.0:
		return
	var s := minf(sz.x / LOGICAL_SIZE.x, sz.y / LOGICAL_SIZE.y)
	var off := (sz - LOGICAL_SIZE * s) * 0.5
	draw_set_transform(off, 0.0, Vector2(s, s))
	_draw_ground()
	_draw_path()
	_draw_castle()
	_draw_slots()
	_draw_enemies()
	_draw_projectiles()
	_draw_fx()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_ground() -> void:
	var top := Color("A6D98E")
	var bottom := Color("72B568")
	var bands := 20
	for i in bands:
		var y0 := LOGICAL_SIZE.y * float(i) / float(bands)
		var h := LOGICAL_SIZE.y / float(bands) + 1.0
		draw_rect(Rect2(0.0, y0, LOGICAL_SIZE.x, h), top.lerp(bottom, float(i) / float(bands - 1)))
	# soft round bushes near the corners for a bit of depth
	draw_circle(Vector2(700, 40), 70.0, Color("B7E39F"))
	draw_circle(Vector2(640, 24), 48.0, Color("C4EBAE"))
	draw_circle(Vector2(20, 560), 64.0, Color("B7E39F"))
	draw_circle(Vector2(708, 700), 72.0, Color("A9DB92"))
	for p in _tufts:
		var q: Vector2 = p
		draw_line(q, q + Vector2(-5, -10), Color(0.2, 0.45, 0.25, 0.35), 3.0, true)
		draw_line(q, q + Vector2(0, -12), Color(0.2, 0.45, 0.25, 0.35), 3.0, true)
		draw_line(q, q + Vector2(5, -10), Color(0.2, 0.45, 0.25, 0.35), 3.0, true)
	for f in _flowers:
		var fp: Vector2 = f["pos"]
		draw_circle(fp, 4.0, f["color"])
		draw_circle(fp, 1.6, Color("F2A03D"))


func _draw_path() -> void:
	var pts := PackedVector2Array(PATH_POINTS)
	var rim := Color("B08C58")
	var sand := Color("E8D5A8")
	for p in PATH_POINTS:
		draw_circle(p, 38.0, rim)
	draw_polyline(pts, rim, 76.0, true)
	for p in PATH_POINTS:
		draw_circle(p, 32.0, sand)
	draw_polyline(pts, sand, 64.0, true)
	for pb in _pebbles:
		draw_circle(pb["pos"], pb["r"], Color("D2BA8C"))


func _draw_castle() -> void:
	var body := Color("E6DFCF")
	var shade := Color("CBC3B0")
	var roof := Color("D9614A")
	var roof_light := Color("E9806B")
	var pole := Color("7A5A3E")
	var flag := Color("F4B942")
	# left tower
	draw_rect(Rect2(258, 612, 56, 158), body)
	draw_rect(Rect2(298, 612, 16, 158), shade)
	draw_rect(Rect2(270, 656, 10, 22), Color("5C7382"))
	draw_rect(Rect2(290, 690, 10, 22), Color("5C7382"))
	draw_colored_polygon(PackedVector2Array([Vector2(250, 616), Vector2(286, 552), Vector2(322, 616)]), roof)
	draw_colored_polygon(PackedVector2Array([Vector2(258, 604), Vector2(286, 558), Vector2(286, 604)]), roof_light)
	draw_rect(Rect2(283, 512, 5, 44), pole)
	draw_colored_polygon(PackedVector2Array([Vector2(288, 514), Vector2(326, 524), Vector2(288, 536)]), flag)
	# right tower
	draw_rect(Rect2(406, 612, 56, 158), body)
	draw_rect(Rect2(446, 612, 16, 158), shade)
	draw_rect(Rect2(420, 656, 10, 22), Color("5C7382"))
	draw_rect(Rect2(440, 690, 10, 22), Color("5C7382"))
	draw_colored_polygon(PackedVector2Array([Vector2(398, 616), Vector2(434, 552), Vector2(470, 616)]), roof)
	draw_colored_polygon(PackedVector2Array([Vector2(406, 604), Vector2(434, 558), Vector2(434, 604)]), roof_light)
	draw_rect(Rect2(431, 512, 5, 44), pole)
	draw_colored_polygon(PackedVector2Array([Vector2(436, 514), Vector2(474, 524), Vector2(436, 536)]), flag)
	# center wall
	draw_rect(Rect2(306, 654, 108, 116), body)
	draw_rect(Rect2(306, 654, 108, 12), shade)
	for i in 4:
		draw_rect(Rect2(306 + i * 28, 636, 18, 22), body)
	# stone lines
	for i in 4:
		draw_line(Vector2(306, 676 + i * 24), Vector2(414, 676 + i * 24), Color(0.72, 0.68, 0.6, 0.55), 2.0)
	# emblem
	draw_circle(Vector2(360, 655), 13.0, Color("F4B942"))
	draw_colored_polygon(PackedVector2Array([
		Vector2(353, 661), Vector2(353, 652), Vector2(356.5, 648), Vector2(360, 653),
		Vector2(363.5, 648), Vector2(367, 652), Vector2(367, 661),
	]), Color("7A5A3E"))
	# gate
	draw_circle(Vector2(360, 712), 29.0, Color("5E4530"))
	draw_rect(Rect2(331, 712, 58, 60), Color("5E4530"))
	draw_circle(Vector2(360, 714), 21.0, Color("8A6444"))
	draw_rect(Rect2(339, 714, 42, 58), Color("8A6444"))
	# flag on the wall
	draw_rect(Rect2(357, 600, 5, 30), pole)
	draw_colored_polygon(PackedVector2Array([Vector2(362, 602), Vector2(392, 610), Vector2(362, 620)]), flag)
	# hit flash
	if _castle_flash > 0.0:
		var a: float = 0.4 * (_castle_flash / 0.5)
		draw_rect(Rect2(246, 506, 220, 264), Color(1.0, 0.35, 0.3, a))


func _draw_slots() -> void:
	for i in SLOT_POSITIONS.size():
		var pos: Vector2 = SLOT_POSITIONS[i]
		var tower = slots[i]
		if tower == null:
			var pulse := 0.5 + 0.5 * sin(time * 3.0 + float(i) * 0.9)
			draw_circle(pos, 34.0, Color(1, 1, 1, 0.14))
			draw_arc(pos, 34.0, 0.0, TAU, 36, Color(1, 1, 1, 0.5 + 0.3 * pulse), 4.0, true)
			draw_rect(Rect2(pos.x - 4.0, pos.y - 15.0, 8.0, 30.0), Color(1, 1, 1, 0.85))
			draw_rect(Rect2(pos.x - 15.0, pos.y - 4.0, 30.0, 8.0), Color(1, 1, 1, 0.85))
		else:
			_draw_tower(pos, tower)
		if i == selected_slot:
			draw_arc(pos, 46.0, 0.0, TAU, 44, Color("FFE08A"), 5.0, true)
			if tower != null:
				var rng: float = _tower_stats(tower)["range"]
				draw_circle(pos, rng, Color(1.0, 1.0, 0.85, 0.1))
				draw_arc(pos, rng, 0.0, TAU, 64, Color(1.0, 0.95, 0.7, 0.6), 3.0, true)


func _draw_tower(pos: Vector2, tower: Dictionary) -> void:
	var type: String = tower["type"]
	var level: int = tower["level"]
	# stone platform
	draw_circle(pos + Vector2(0, 5), 36.0, Color(0, 0, 0, 0.18))
	draw_circle(pos, 35.0, Color("86704F"))
	draw_circle(pos, 30.0, Color("C2A878"))
	draw_arc(pos, 30.0, 0.0, TAU, 36, Color("E6D3A9"), 3.0, true)
	match type:
		"archer":
			draw_rect(Rect2(pos.x - 18, pos.y - 36, 36, 36), Color("A9713F"))
			draw_rect(Rect2(pos.x + 6, pos.y - 36, 12, 36), Color("8E5C31"))
			for k in 3:
				draw_line(Vector2(pos.x - 18, pos.y - 28 + k * 10), Vector2(pos.x + 18, pos.y - 28 + k * 10), Color(0.45, 0.28, 0.14, 0.6), 2.0)
			# guard
			var head := Vector2(pos.x, pos.y - 48)
			draw_circle(Vector2(pos.x, pos.y - 40), 15.0, Color("4E8F58"))
			draw_circle(head, 12.0, Color("F5CDA6"))
			draw_colored_polygon(PackedVector2Array([
				Vector2(head.x - 17, head.y - 7), Vector2(head.x, head.y - 27), Vector2(head.x + 17, head.y - 7),
			]), Color("4E9A5B"))
			draw_circle(head + Vector2(-4, 1), 1.8, Color("3A2B22"))
			draw_circle(head + Vector2(4, 1), 1.8, Color("3A2B22"))
			# bow arm aims at the target
			var aim: float = tower["angle"]
			var dir := Vector2(cos(aim), sin(aim))
			var hand := Vector2(pos.x, pos.y - 46) + dir * 20.0
			draw_line(Vector2(pos.x, pos.y - 46), hand, Color("7A4E2A"), 5.0, true)
			draw_arc(hand, 11.0, aim - PI * 0.5, aim + PI * 0.5, 10, Color("6E4726"), 3.0, true)
			if tower["flash"] > 0.0:
				draw_circle(hand + dir * 6.0, 9.0 * (tower["flash"] / 0.14), Color(1.0, 0.92, 0.55, 0.9))
		"frost":
			draw_circle(Vector2(pos.x, pos.y - 26), 28.0, Color(0.62, 0.86, 1.0, 0.22))
			draw_rect(Rect2(pos.x - 22, pos.y - 26, 44, 26), Color("9FB6C8"))
			draw_rect(Rect2(pos.x + 8, pos.y - 26, 14, 26), Color("7F97AA"))
			var top_c := Vector2(pos.x, pos.y - 42)
			draw_colored_polygon(PackedVector2Array([
				top_c + Vector2(0, -32), top_c + Vector2(15, -10), top_c + Vector2(0, 14), top_c + Vector2(-15, -10),
			]), Color("5FBDEB"))
			draw_colored_polygon(PackedVector2Array([
				top_c + Vector2(0, -32), top_c + Vector2(15, -10), top_c + Vector2(0, 14),
			]), Color("8FD6F7"))
			draw_line(top_c + Vector2(-7, -12), top_c + Vector2(1, -25), Color(1, 1, 1, 0.8), 3.0, true)
			if tower["flash"] > 0.0:
				draw_circle(top_c, 16.0 * (tower["flash"] / 0.14), Color(0.8, 0.95, 1.0, 0.8))
		"stone":
			draw_rect(Rect2(pos.x - 22, pos.y - 32, 44, 32), Color("8B929C"))
			draw_rect(Rect2(pos.x + 8, pos.y - 32, 14, 32), Color("727983"))
			for k in 3:
				draw_rect(Rect2(pos.x - 22 + k * 16, pos.y - 40, 11, 10), Color("A2A9B3"))
			draw_circle(Vector2(pos.x, pos.y - 48), 12.0, Color("555B64"))
			draw_circle(Vector2(pos.x - 3, pos.y - 51), 7.5, Color("9AA0A8"))
			if tower["flash"] > 0.0:
				draw_circle(Vector2(pos.x, pos.y - 48), 18.0 * (tower["flash"] / 0.14), Color(1.0, 0.85, 0.6, 0.7))
	# level pips
	for k in level:
		var cx := pos.x + (float(k) - float(level - 1) * 0.5) * 17.0
		var cy := pos.y - 82.0
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx, cy - 8), Vector2(cx + 7, cy), Vector2(cx, cy + 8), Vector2(cx - 7, cy),
		]), Color("FFD45C"))
		draw_colored_polygon(PackedVector2Array([
			Vector2(cx, cy - 4), Vector2(cx + 3.5, cy), Vector2(cx, cy + 4), Vector2(cx - 3.5, cy),
		]), Color("FFF2B8"))


func _draw_enemies() -> void:
	for e in enemies:
		var c: Vector2 = e["pos"]
		var r: float = e["radius"]
		var col: Color = e["color"]
		var bob := sin(e["bob"]) * 2.2
		var body := Vector2(c.x, c.y + bob - r * 0.12)
		# shadow
		draw_circle(Vector2(c.x, c.y + r * 0.85), r * 0.82, Color(0, 0, 0, 0.16))
		# feet
		var step := sin(e["bob"]) * r * 0.16
		draw_circle(Vector2(c.x - r * 0.42, c.y + r * 0.72 + step), r * 0.3, col.darkened(0.35))
		draw_circle(Vector2(c.x + r * 0.42, c.y + r * 0.72 - step), r * 0.3, col.darkened(0.35))
		# body
		draw_circle(body, r, col.darkened(0.38))
		draw_circle(body, r - 3.5, col)
		draw_circle(body + Vector2(-r * 0.28, -r * 0.32), r * 0.4, col.lightened(0.22))
		# boss crown
		if e["type"] == "boss":
			var cy := body.y - r - 2.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(c.x - r * 0.55, cy), Vector2(c.x - r * 0.62, cy - r * 0.5), Vector2(c.x - r * 0.25, cy - r * 0.24),
				Vector2(c.x, cy - r * 0.62), Vector2(c.x + r * 0.25, cy - r * 0.24), Vector2(c.x + r * 0.62, cy - r * 0.5),
				Vector2(c.x + r * 0.55, cy),
			]), Color("FFD45C"))
			draw_circle(Vector2(c.x, cy - r * 0.58), 4.0, Color("E9806B"))
		# eyes
		var look: Vector2 = ((Vector2(CASTLE_X, CASTLE_GATE.y) - c).normalized()) * r * 0.07
		var eye_y := body.y - r * 0.1
		for side in [-1.0, 1.0]:
			var eye_c := Vector2(body.x + side * r * 0.34, eye_y)
			draw_circle(eye_c, r * 0.28, Color("FFFFFF"))
			draw_circle(eye_c + look, r * 0.14, Color("2B2233"))
		# little mouth
		draw_arc(Vector2(body.x, body.y + r * 0.28), r * 0.2, 0.25, PI - 0.25, 8, col.darkened(0.45), 2.5, true)
		# frozen tint
		if e["slow_t"] > 0.0:
			draw_circle(body, r - 3.5, Color(0.6, 0.88, 1.0, 0.32))
			draw_circle(body + Vector2(-r * 0.5, -r * 0.5), 3.0, Color("E8F8FF"))
			draw_circle(body + Vector2(r * 0.55, -r * 0.2), 2.4, Color("E8F8FF"))
		# hit flash
		if e["hit"] > 0.0:
			draw_circle(body, r - 2.0, Color(1, 1, 1, 0.45 * e["hit"]))
		# health bar
		if e["hp"] < e["max_hp"]:
			var w := maxf(38.0, r * 2.0)
			var bx := body.x - w * 0.5
			var by := body.y - r - 16.0
			if e["type"] == "boss":
				by -= 16.0
			draw_rect(Rect2(bx - 2.0, by - 2.0, w + 4.0, 10.0), Color(0.1, 0.12, 0.15, 0.75))
			var frac: float = clampf(e["hp"] / e["max_hp"], 0.0, 1.0)
			var bar_col := Color("6ED47A").lerp(Color("F2C14E"), 1.0 - frac).lerp(Color("E96A5A"), maxf(0.0, 0.5 - frac) * 2.0)
			draw_rect(Rect2(bx, by, w * frac, 6.0), bar_col)


func _draw_projectiles() -> void:
	for p in projectiles:
		var pos: Vector2 = p["pos"]
		var dir: Vector2 = p["dir"]
		match p["kind"]:
			"archer":
				var n := Vector2(-dir.y, dir.x)
				draw_line(pos - dir * 20.0, pos + dir * 4.0, Color("FFF1C9"), 4.0, true)
				draw_colored_polygon(PackedVector2Array([
					pos + dir * 13.0, pos + dir * 3.0 + n * 6.0, pos + dir * 3.0 - n * 6.0,
				]), Color("F4B942"))
			"frost":
				draw_circle(pos, 12.0, Color(0.7, 0.9, 1.0, 0.4))
				draw_circle(pos, 7.0, Color("FFFFFF"))
				draw_arc(pos, 10.0, p["spin"], p["spin"] + PI, 10, Color("9EDBF7"), 3.0, true)
			"stone":
				draw_circle(pos - dir * 12.0, 6.0, Color(0.3, 0.3, 0.3, 0.22))
				draw_circle(pos, 10.0, Color("4F555E"))
				draw_circle(pos, 7.0, Color("9AA0A8"))


func _draw_fx() -> void:
	for pt in particles:
		var k: float = 1.0 - (pt["t"] as float) / (pt["life"] as float)
		var col: Color = pt["color"]
		col.a = clampf(k, 0.0, 1.0)
		draw_circle(pt["pos"], (pt["size"] as float) * (0.5 + 0.5 * k), col)
	if _font != null:
		for f in floaters:
			var k2: float = 1.0 - (f["t"] as float) / (f["life"] as float)
			var fc: Color = f["color"]
			fc.a = clampf(k2 * 1.6, 0.0, 1.0)
			var fp: Vector2 = f["pos"] + Vector2(0, -28.0 * (1.0 - k2))
			draw_string_outline(_font, fp - Vector2(70, 0), f["text"], HORIZONTAL_ALIGNMENT_CENTER, 140.0, 28, 6, Color(0.1, 0.12, 0.15, fc.a * 0.8))
			draw_string(_font, fp - Vector2(70, 0), f["text"], HORIZONTAL_ALIGNMENT_CENTER, 140.0, 28, fc)
