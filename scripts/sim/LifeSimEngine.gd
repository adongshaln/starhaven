class_name LifeSimEngine
extends Node

## One clock drives play, time skips and the forecast copy. Town.pass_time
## processes every event up to the next midnight in chronological order.
signal day_changed(new_day: int)
signal relationship_changed(id_a: String, id_b: String, new_affinity: float, tier_id: String, reason: String)

const SaveArchive = preload("res://scripts/settlement/SaveArchive.gd")
const FourSeasons = preload("res://scripts/settlement/Town.gd")
const Profile = preload("res://scripts/ChibiProfile.gd")
const Catalog = preload("res://scripts/CharacterCatalog.gd")
const Relations = preload("res://scripts/sim/RelationshipGraph.gd")
const Resident = preload("res://scripts/sim/ResidentLifeState.gd")

const PLAYER_ID := Relations.PLAYER_ID
const GAME_MINUTES_PER_SCALED_SEC := 2.0
const MINUTES_PER_DAY := 1440.0

var current_day := 1
var game_minutes := 480.0
var rel_graph := Relations.new()
var residents: Dictionary = {}
var profiles: Dictionary = {}
var township: FourSeasons

func begin_four_seasons(world_seed: int, town_name := "星穗镇") -> void:
	current_day = 1
	game_minutes = 480.0
	rel_graph = Relations.new()
	residents.clear()
	profiles.clear()
	for id: String in Catalog.get_all_character_ids():
		register_resident(id, Catalog.create_profile(id))
	township = FourSeasons.new()
	township.new_game(self, world_seed, town_name)


func register_resident(agent_id: String, profile: Profile) -> Resident:
	if agent_id.is_empty() or agent_id == PLAYER_ID or profile == null:
		return null
	var existing: Resident = get_resident(agent_id)
	if existing != null:
		return existing
	var state: Resident = Resident.new()
	state.init_from_profile(profile)
	state.agent_id = agent_id
	residents[agent_id] = state
	profiles[agent_id] = profile
	if not rel_graph.has_relation(PLAYER_ID, agent_id):
		rel_graph.set_affinity(PLAYER_ID, agent_id, profile.initial_player_affinity, "", current_day)
	for other_id: String in profiles:
		if other_id == agent_id:
			continue
		var other: Profile = profiles[other_id]
		if not rel_graph.has_relation(agent_id, other_id):
			var preset_affinity: float = Catalog.get_preset_pair_affinity(profile.character_id, other.character_id)
			rel_graph.set_affinity(agent_id, other_id, preset_affinity, "", current_day)
	return state

func ensure_student_resident(student_id: String) -> Resident:
	if student_id.is_empty() or student_id == PLAYER_ID:
		return null
	var existing: Resident = get_resident(student_id)
	if existing != null:
		return existing
	var reg_script: GDScript = preload("res://scripts/settlement/StudentRegistry.gd")
	if not reg_script.has_student(student_id):
		return null
	var built_profile: Profile = reg_script.build_profile(student_id)
	return register_resident(student_id, built_profile)

func get_resident(agent_id: String) -> Resident:
	return residents.get(agent_id) as Resident

func _change_player_affinity(agent_id: String, delta: float, reason: String) -> float:
	if delta == 0.0:
		return rel_graph.get_affinity(PLAYER_ID, agent_id)
	var changed: Dictionary = rel_graph.adjust_affinity(PLAYER_ID, agent_id, delta, reason, current_day)
	if float(changed["delta"]) != 0.0:
		relationship_changed.emit(PLAYER_ID, agent_id, changed["new"], changed["new_tier"], reason)
	return changed["new"]

func step(scaled_dt: float) -> void:
	if scaled_dt <= 0.0 or not is_finite(scaled_dt):return
	_advance_to(game_minutes + scaled_dt * GAME_MINUTES_PER_SCALED_SEC)


func jump_to_hour(target_hour: float) -> void:
	if not is_finite(target_hour):return
	var target := fposmod(target_hour, 24.0) * 60.0
	if absf(target - roundf(target)) < 0.00000001:
		target = fposmod(roundf(target), MINUTES_PER_DAY)
	_advance_to(target + MINUTES_PER_DAY if target <= game_minutes else target)


func _advance_to(target: float) -> void:
	while target >= MINUTES_PER_DAY:
		township.pass_time(MINUTES_PER_DAY)
		game_minutes = 0.0
		current_day += 1
		township.new_day(current_day)
		for change: Dictionary in rel_graph.apply_overnight_decay(current_day):
			relationship_changed.emit(change.id_a, change.id_b, change.new, change.new_tier, change.reason)
		for state: Resident in residents.values():
			state.on_day_advanced()
		day_changed.emit(current_day)
		target -= MINUTES_PER_DAY
	township.pass_time(target)
	game_minutes = target


func save_to_file(path: String, snapshot_name := "") -> bool:
	if township == null or path.is_empty():return false
	var resident_data: Dictionary = {}
	var profile_data: Dictionary = {}
	for agent_id: String in residents:
		var state: Resident = residents[agent_id]
		resident_data[agent_id] = state.to_dict()
		profile_data[agent_id] = _profile_to_dict(profiles[agent_id])
	var data := {"version": 3, "current_day": current_day, "game_minutes": game_minutes,
		"residents": resident_data, "profiles": profile_data, "rel_graph": rel_graph.to_dict(),
		"seasons": township.save(), "saved_msec": int(Time.get_unix_time_from_system() * 1000.0)}
	if not snapshot_name.strip_edges().is_empty():
		data.seasons.name = snapshot_name.strip_edges().left(12)
	return SaveArchive.write(path, data)


func load_from_file(path: String) -> bool:
	var data := SaveArchive.read(path)
	if data.is_empty():return false
	var restored_residents := {}
	var restored_profiles := {}
	for id: String in data.residents:
		var profile := _profile_from_dict(data.profiles[id])
		var state := Resident.new()
		state.init_from_profile(profile)
		state.from_dict(data.residents[id])
		state.agent_id = id
		restored_residents[id] = state
		restored_profiles[id] = profile
	current_day = int(data.current_day)
	game_minutes = float(data.game_minutes)
	residents = restored_residents
	profiles = restored_profiles
	rel_graph = Relations.new()
	rel_graph.from_dict(data.rel_graph)
	township = FourSeasons.new()
	township.restore(self, data.seasons)
	return true


static func _profile_to_dict(profile: Profile) -> Dictionary:
	var data: Dictionary = {}
	for property: Dictionary in profile.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var key: String = property["name"]
			var value: Variant = profile.get(key)
			if value is Color:
				value = [value.r, value.g, value.b, value.a]
			elif value is PackedStringArray:
				value = Array(value)
			data[key] = value
	return data


static func _profile_from_dict(data: Dictionary) -> Profile:
	var profile: Profile = Profile.new()
	for property: Dictionary in profile.get_property_list():
		var key: String = property["name"]
		if not int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE or not data.has(key):
			continue
		var value: Variant = data[key]
		var current: Variant = profile.get(key)
		if current is Color and value is Array and value.size() == 4:
			profile.set(key, Color(float(value[0]), float(value[1]), float(value[2]), float(value[3])))
		elif current is PackedStringArray and value is Array:
			var strings: PackedStringArray = []
			for item: Variant in value:
				if item is String:
					strings.append(item)
			profile.set(key, strings)
		elif typeof(current) == typeof(value):
			profile.set(key, value)
	return profile
