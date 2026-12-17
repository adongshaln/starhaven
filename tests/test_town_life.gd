extends SceneTree

const Main = preload("res://scripts/Main.gd")
const World = preload("res://scripts/world/WorldCatalog.gd")
const EngineUnderTest = preload("res://scripts/sim/LifeSimEngine.gd")
const Game = preload("res://scripts/sim/TownChallenge.gd")
var errors := 0
var checks := 0
var main: Main
var sim: EngineUnderTest


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr("FAIL ", label)


func _run() -> void:
	_puzzles()
	_persistence()
	main = Main.new()
	main.auto_run_smoke_test = false
	root.add_child(main)
	# This suite changes rooms multiple times per frame. Keep the dummy
	# audio mixer silent here. test_phase55_audio_manager exercises playback.
	main.audio_manager.set_muted(true, false)
	sim = main.sim_engine
	sim.planner.api_key = ""
	main.enable_big_world_mode(true)
	sim.start_morning_rounds()
	for i in 10:
		await physics_frame
		await process_frame
	await _town()
	await _post()
	_lighting()
	main.set_process(false)
	main.audio_manager.stop_all_and_release()
	await create_timer(0.20).timeout
	main.queue_free()
	await process_frame
	await process_frame
	print("Town life: %d/%d PASS" % [checks - errors, checks])
	quit(0 if errors == 0 else 1)


func _town() -> void:
	var models: Array[String] = []
	for district: String in World.get_all_district_ids():
		for building: Dictionary in World.get_enterable_buildings(district):
			check(building.glb_path not in models, "unique architecture " + building.building_id)
			models.append(building.glb_path)
	check(sim.get_commuting_residents().size() == 5 and main._street_walkers.size() == 5, "five opening walks")
	var life := main.district_builder.street_life
	var previous := life.van.position
	var stopped := false
	var moved := false
	for i in 3000:
		life.advance(0.04, 1, 0.5, {})
		var step := life.van.position.distance_to(previous)
		stopped = stopped or step < 0.0001
		moved = moved or step > 0.04
		if step > 0.12 or absf(life.van.position.x) > 42.2:
			check(false, "van stays on route without wrapping jump")
			break
		previous = life.van.position
	check(moved and stopped, "shuttle drives and stops")
	var cat := life.cats[0]
	var screen := main.camera_rig.camera.unproject_position(cat.global_position + Vector3.UP * 0.36)
	check(life.pick(main.camera_rig.camera, screen) == 0, "projected cat hit")
	await _click(screen)
	await _click(screen)
	check(sim.journal.stamps == 1, "one daily stamp via street click")
	var walker: ChibiAgent = main._street_walkers["ako_uniform"]
	var person := main.camera_rig.camera.unproject_position(walker.global_position + Vector3.UP * 0.52)
	check(main._pick_pedestrian(person) == "ako_uniform", "street greeting hit")
	var before := sim.rel_graph.get_affinity(sim.PLAYER_ID, "ako_uniform")
	main._greet_pedestrian("ako_uniform")
	main._greet_pedestrian("ako_uniform")
	check(sim.rel_graph.get_affinity(sim.PLAYER_ID, "ako_uniform") == before + 1, "greeting cooldown")
	var from := cat.position
	life.advance(.01, 2, 0, {})
	check(from.distance_to(cat.position) > 1.0, "daily perch change")


func _click(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		# push_input dispatches to this viewport only, without updating the OS
		# button state. Keep press/release in the same frame for a local tap.
		root.push_input(click, true)
	await process_frame


func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	root.push_input(key, true)
	await process_frame


func _post() -> void:
	var post := main.post
	await _click(post.office_button.get_global_rect().get_center())
	check(post.shade.visible and paused, "post office opens on click and pauses")
	if not paused:
		return
	var frozen := sim.game_minutes
	await process_frame
	check(frozen == sim.game_minutes, "reading pauses game clock")
	for btn: Button in post.page.find_children("*", "Button", true, false):
		if btn.text.begins_with("去烤松饼"):
			await _click(btn.get_global_rect().get_center())
			break
	check(post.game != null and paused and main.active_space_id == "shop_angel24", "button visits and opens griddle")
	if post.game == null:
		post.close()
		return
	for i in 3:
		post.game.cursor = post.game.sweet_spot
		await _key(KEY_SPACE)
	check(post.game == null and sim.journal.parcels.has("griddle"), "space key completes griddle")
	var before := sim.journal.stamps
	post._deliver("griddle")
	check(not paused and main.active_space_id == "room_abydos" and sim.journal.stamps == before + 3, "delivery changes address and awards stamps")
	check(sim.get_resident("hoshino").long_term_memories.size() > 0, "recipient remembers")
	post._project("flowers")
	check(main.district_builder._projects.flowers.visible and sim.journal.stamps == before + 1, "purchase changes town")
	await _key(KEY_J)
	check(paused and post.shade.visible, "J opens post")
	await _key(KEY_ESCAPE)
	check(not paused and not post.shade.visible, "Escape restores clock")
	await main._visit_workshop("pairs")
	for symbol in Game.SYMBOLS.size():
		var a := post.game.cards.find(symbol)
		var b := post.game.cards.rfind(symbol)
		post._turn(a)
		post._turn(b)
	check(sim.journal.parcels.has("pairs"), "matching seals second parcel")
	post._deliver("pairs")
	check(not paused and sim.journal.lifetime == 2, "delivery to second resident")
	await main._visit_workshop("signal")
	if post.game != null:
		var solution := _route(post.game.tiles, 0, Game.LEFT)
		for pair in solution:
			for i in pair[1]:
				post._rotate(pair[0])
	check(sim.journal.parcels.has("signal"), "wiring completes in the workshop")
	post._deliver("signal")
	check(sim.journal.delivered.size() == 3, "whole batch delivered")
	sim.journal.next_batch()
	check(sim.journal.delivered.is_empty() and sim.journal.letter("griddle")[0] == "mika", "new batch changes recipients")
	post.close()
	# Moving recipients are reachable without teleporting them out of their route.
	main.enter_district_view(World.RESIDENTIAL)
	var moving := sim.get_resident("mika")
	if not moving.is_commuting:
		sim.start_resident_commute("mika", "shop_angel24", "test")
	for frame in 8:
		await physics_frame
		await process_frame
	check(sim.journal.seal("griddle", 1, false), "next parcel for Mika")
	await main._deliver_request("griddle")
	check(moving.is_commuting and sim.journal.lifetime == 4 and main.view_mode == main.ViewMode.VIEW_DISTRICT, "hand over on a real street route")


func _lighting() -> void:
	var street := main.district_builder
	main.enter_district_view(World.RESIDENTIAL)
	street.update_time_of_day(12)
	var env := main.camera_rig.camera.environment
	check(env == street.view_environment and env != main.room_builder.world_env.environment, "independent street lighting")
	var noon := env.ambient_light_energy
	street.update_time_of_day(22)
	check(env.ambient_light_energy < noon and street._spill.get_shader_parameter("strength") > 0.8, "night light pools")
	street.set_building_window_lit("bldg_villa_hina", true)
	check(street._glass.bldg_villa_hina.emission_energy_multiplier > 1.0, "occupied real windows shine")
	street.set_building_window_lit("bldg_villa_hina", false)
	check(street._glass.bldg_villa_hina.emission_energy_multiplier < 0.06, "unoccupied glass dims")
	street.update_time_of_day(23.9999)
	var midnight := street.district_sun_light.rotation_degrees
	street.update_time_of_day(0)
	check(street.district_sun_light.rotation_degrees.distance_to(midnight) < 0.01, "continuous midnight")
	main.enter_building_lobby("bldg_apt_redbrick")
	var lobby := main.lobby_builder
	check(main.camera_rig.camera.environment == lobby.view_environment, "independent hallway lighting")
	lobby.update_time_of_day(19.4999)
	var fill := lobby._fill_light.light_energy
	lobby.update_time_of_day(19.5001)
	check(absf(lobby._fill_light.light_energy - fill) < 0.001, "no fixed dusk threshold")
	main.enter_interior_space("apt_red_201")
	var room := main.room_builder
	room.update_time_of_day(22)
	check(main.camera_rig.camera.environment == null, "restores window exposure")
	var shade := room.get_furniture("Bed_01").model_root.find_child("BedLampShade", true, false) as MeshInstance3D
	var fixture := shade.to_global(shade.get_aabb().get_center())
	check(room.bedside_lamp_light.global_position.distance_to(fixture) < 0.002, "lamp follows transformed bedside")
	check(is_zero_approx(room.desk_lamp_light.light_energy), "no orphan light at removed desk lamp")
	main.enter_interior_space("shop_cafe")
	check(room._pendant_glass.size() == 2 and room.bedside_lamp_light.position.y > 2.4, "cafe reuses lights at actual pendants")
	main.enter_interior_space("shop_angel24")
	check(room._pendant_glass.size() == 2 and room.desk_lamp_light.light_color.b > room.desk_lamp_light.light_color.r, "cool light from store strips")


func _persistence() -> void:
	var engine := EngineUnderTest.new()
	root.add_child(engine)
	engine.planner.api_key = ""
	engine.enable_world_simulation(true)
	var book := engine.journal
	check(not book.build("flowers"), "no overdraft")
	check(book.seal("griddle", 0, false) and not book.seal("griddle", 0, true), "cannot replace a sealed item")
	check(engine.deliver_parcel("griddle", "mika").is_empty(), "recipient check")
	check(engine.deliver_parcel("griddle", "hoshino").reward == 2 and engine.deliver_parcel("griddle", "hoshino").is_empty(), "cannot claim twice")
	check(book.build("flowers") and not book.build("flowers"), "unique upgrades")
	book.pet(1)
	var target := engine.get_resident("mika")
	target.stress = 76.0
	var previous := engine.rel_graph.get_affinity(engine.PLAYER_ID, "mika")
	check(engine.send_postcard("mika", "rest") and book.stamps == 0 and target.stress == 61, "postcard affects needs")
	check(engine.rel_graph.get_affinity(engine.PLAYER_ID, "mika") == previous + 4, "thoughtful match bonus")
	book.pet(2)
	check(not engine.send_postcard("mika", "joy") and book.stamps == 1, "daily limit per recipient")
	book.seal("pairs", 0, true)
	var path := "user://test_neighborhood_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	check(engine.save_to_file(path), "save town")
	var loaded := EngineUnderTest.new()
	root.add_child(loaded)
	check(loaded.load_from_file(path) and loaded.journal.to_dict() == book.to_dict(), "journal roundtrip")
	check("mika" in loaded.journal.mail, "postcard survives reload")
	check(not loaded.journal.pet(1), "reload retains cat stamp")
	loaded.jump_to_hour(6.0)
	check(loaded.journal.mail.is_empty(), "mail resets next day")
	check(loaded.journal.pet(1) and "flowers" in loaded.journal.built and loaded.journal.delivered.is_empty(), "new day resets visits only")
	check(loaded.deliver_parcel("pairs","noa_pajama").reward == 3, "parcel survives midnight for original recipient")
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	data.erase("town_journal")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data))
	file.close()
	check(loaded.load_from_file(path) and loaded.journal.lifetime == 0 and loaded.residents.size() == 16, "legacy save")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	loaded.free()
	engine.free()


func _puzzles() -> void:
	var griddle := Game.new("griddle", 7)
	check(not griddle.flip() and not griddle.perfect, "bad timing costs bonus only")
	for i in 3:
		griddle.advance(griddle.sweet_spot / griddle.speed)
		griddle.flip()
	check(griddle.won and not griddle.perfect and not griddle.flip(), "can recover from misses")
	var pairs := Game.new("pairs", 17)
	pairs.turn_card(0)
	pairs.turn_card(0)
	check(pairs.progress == 0 and pairs.revealed.size() == 1, "same card cannot pair")
	for i in 128:
		var circuit := Game.new("signal", i)
		var route := _route(circuit.tiles, 0, Game.LEFT)
		var valid := not route.is_empty() and not circuit.won
		for turn in route:
			for count in turn[1]:
				circuit.rotate_tile(turn[0])
		check(valid and circuit.won, "solvable circuit %d" % i)


# Independently search monotone paths and rotate the actual puzzle into a solution.
func _route(tiles: Array[int], i: int, incoming: int) -> Array:
	for exit_dir: int in [Game.RIGHT, Game.DOWN]:
		var end := i == tiles.size()-1
		if end and exit_dir != Game.RIGHT:
			continue
		if not end and ((exit_dir == Game.RIGHT and i % Game.SIZE == Game.SIZE-1) or (exit_dir == Game.DOWN and i + Game.SIZE >= tiles.size())):
			continue
		var tile := tiles[i]
		for spin in 4:
			if tile == (incoming | exit_dir):
				if end:
					return [[i, spin]]
				var right := exit_dir == Game.RIGHT
				var rest := _route(tiles, i + (1 if right else Game.SIZE), Game.LEFT if right else Game.UP)
				if not rest.is_empty():
					return [[i, spin]] + rest
				break
			tile = Game.rotated(tile)
	return []
