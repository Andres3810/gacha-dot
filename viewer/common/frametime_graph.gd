extends Control

const CAPACITY := 120
const FAST := Color("8ac7b0")
const WARM := Color("dbb779")
const SLOW := Color("de9390")
const GRID := Color("4d5660")
const TRACE := Color("8cbdd5")
const AXIS_WIDTH := 49
const CEILING_MS := 33.4
const BUDGETS := [8.3, 16.7]
var samples := PackedFloat64Array()
var points := PackedVector2Array()
var count := 0
var cursor := 0
var mean := 0.0
var shortest := 0.0
var longest := 0.0
var low_fps := 0.0


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	samples.resize(CAPACITY)
	points.resize(CAPACITY)


func reset() -> void:
	cursor = 0
	count = 0
	summarize()


func record(ms: float) -> void:
	if ms <= 0: return
	samples[cursor] = ms
	cursor = (cursor + 1) % CAPACITY
	count = mini(count + 1, CAPACITY)


func summarize() -> void:
	mean = 0.0
	shortest = samples[0] if count else 0.0
	longest = 0.0
	var second := 0.0
	for i in count:
		var ms := samples[i]
		mean += ms
		shortest = minf(shortest, ms)
		if ms >= longest:
			second = longest
			longest = ms
		else: second = maxf(ms, second)
	if count: mean /= count
	# ceil(N / 100) slowest frames: at most two in this 120-frame window.
	low_fps = (2000.0 / (longest + second) if count > 100 else 1000.0 / longest) if count else 0.0


func ordinate(ms: float) -> float:
	return lerpf(size.y - 2, 3, clampf(ms / CEILING_MS, 0, 1))


func axis_label(ms: float) -> String:
	return "%.1f+ ms" % ms if ms == CEILING_MS else "%.1f ms" % ms


func _draw() -> void:
	var width := size.x - AXIS_WIDTH
	draw_rect(Rect2(Vector2.ZERO, Vector2(width, size.y)), Color("131820"))
	draw_string(ThemeDB.fallback_font, Vector2(width + 1, 9), axis_label(CEILING_MS), HORIZONTAL_ALIGNMENT_RIGHT, AXIS_WIDTH - 1, 10, Color.LIGHT_GRAY)
	for budget: float in BUDGETS:
		var y := roundf(ordinate(budget)) + 0.5
		draw_line(Vector2(0, y), Vector2(width, y), GRID)
		draw_string(ThemeDB.fallback_font, Vector2(width + 1, y + 3), axis_label(budget), HORIZONTAL_ALIGNMENT_RIGHT, AXIS_WIDTH - 1, 10, Color.LIGHT_GRAY)
	if count < 2: return
	var first := (cursor - count + CAPACITY) % CAPACITY
	for i in CAPACITY:
		# Collapse the unused prefix to one point while the window fills.
		var slot := maxi(CAPACITY - count, i)
		var ms := samples[(first + slot - (CAPACITY - count)) % CAPACITY]
		points[i] = Vector2(1 + slot * (width - 2) / (CAPACITY - 1), ordinate(ms))
	draw_polyline(points, TRACE, 1.25, true)
