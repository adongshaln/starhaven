extends RefCounted

## One local puzzle per visit. No clock, AI or save side effects.
const UP := 1
const RIGHT := 2
const DOWN := 4
const LEFT := 8
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SYMBOLS := ["✿", "★", "◆", "☂", "♫", "☀"]
const SIZE := 4
var job: String
var won := false
var perfect := true
var moves := 0
var progress := 0
var cursor := 0.0
var speed := 0.64
var sweet_spot := 0.5
var tolerance := 0.145
var cards: Array[int] = []
var revealed: Array[int] = []
var matched: Array[int] = []
var tiles: Array[int] = []
var connected: Array[int] = []
var rng := RandomNumberGenerator.new()
var par := 0


func _init(kind: String, puzzle_seed: int) -> void:
	job = kind
	rng.seed = puzzle_seed
	match job:
		"griddle":
			_next_pancake()
		"pairs":
			for k in SYMBOLS.size():
				cards.append_array([k, k])
			for i in range(cards.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var card := cards[j]
				cards[j] = cards[i]
				cards[i] = card
		"signal":
			_make_circuit()


func advance(delta: float) -> void:
	if job == "griddle" and not won:
		cursor = clampf(cursor + delta * speed, 0.0, 1.0)
		if cursor == 0.0 or cursor == 1.0:
			speed = -speed


func _next_pancake() -> void:
	sweet_spot = rng.randf_range(0.25, 0.76)
	tolerance = 0.15 - progress * 0.022
	speed = 0.67 + 0.13 * progress
	cursor = 0.0


func flip() -> bool:
	if won or job != "griddle":
		return false
	moves += 1
	if absf(cursor - sweet_spot) > tolerance:
		perfect = false
		tolerance = minf(0.24, tolerance + 0.022)
		speed = signf(speed) * maxf(absf(speed) * 0.88, 0.37)
		return false
	progress += 1
	won = progress == 3
	if not won:
		_next_pancake()
	return true


func turn_card(i: int) -> void:
	if won or job != "pairs" or i < 0 or i >= cards.size() or i in matched or i in revealed or revealed.size() == 2:
		return
	revealed.append(i)
	if revealed.size() == 2:
		moves += 1
		perfect = moves <= 10
		if cards[i] == cards[revealed[0]]:
			matched.append_array(revealed)
			revealed.clear()
			progress += 1
			won = matched.size() == cards.size()


static func rotated(mask: int) -> int:
	return (mask << 1 & 15) | (mask >> 3)


func _make_circuit() -> void:
	# Carve a guaranteed route from the top left to the bottom right.
	# Other tiles are decoys. Any continuous connection counts.
	tiles.resize(SIZE * SIZE)
	var pos := Vector2i.ZERO
	var incoming := LEFT
	while true:
		var index := pos.y * SIZE + pos.x
		if index == tiles.size() - 1:
			tiles[index] = incoming | RIGHT
			break
		var go_right := pos.y == SIZE - 1 or (pos.x < SIZE - 1 and rng.randi_range(0, 1) == 0)
		tiles[index] = incoming | (RIGHT if go_right else DOWN)
		incoming = LEFT if go_right else UP
		pos += Vector2i.RIGHT if go_right else Vector2i.DOWN
	for i in tiles.size():
		if not tiles[i]:
			tiles[i] = 3 if rng.randf() < 0.7 else 5
			for step in rng.randi_range(0, 3):
				tiles[i] = rotated(tiles[i])
			continue
		var rotations := 2 if tiles[i] in [5,10] else 4
		var scramble := rng.randi_range(1, rotations - 1)
		par += rotations - scramble
		for step in scramble:
			tiles[i] = rotated(tiles[i])
	_trace()


func rotate_tile(i: int) -> void:
	if won or job != "signal" or i < 0 or i >= tiles.size():
		return
	moves += 1
	tiles[i] = rotated(tiles[i])
	perfect = moves <= par + 5
	_trace()


func _trace() -> void:
	connected.clear()
	if tiles[0] & LEFT:
		connected.append(0)
	var cursor_index := 0
	while cursor_index < connected.size():
		var here := connected[cursor_index]
		cursor_index += 1
		for k in 4:
			if (tiles[here] & (1 << k)) == 0:
				continue
			var next: Vector2i = Vector2i(here % SIZE, floori(float(here) / SIZE)) + STEPS[k]
			if not Rect2i(0, 0, SIZE, SIZE).has_point(next):
				continue
			var index := next.y * SIZE + next.x
			if index not in connected and (tiles[index] & (1 << ((k + 2) % 4))) != 0:
				connected.append(index)
	won = tiles.size() - 1 in connected and (tiles.back() & RIGHT) != 0
