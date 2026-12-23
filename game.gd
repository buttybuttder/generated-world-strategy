extends Control

const GRID_WIDTH := 36
const GRID_HEIGHT := 20
const SIDEBAR_WIDTH := 300.0
const OCEAN_COLOR := Color("#172c40")
const LAND_COLOR := Color("#66745d")
const MOUNTAIN_COLOR := Color("#a49b7b")
const DESERT_COLOR := Color("#a38a59")

const COUNTRY_NAMES := [
	"Ardelia", "Borealis", "Caldria", "Demeria", "Esteren",
	"Faron", "Galdor", "Helvia", "Istria", "Jorvik"
]

var world_seed := 0
var world_tiles: Array[Dictionary] = []
var countries: Array[Dictionary] = []
var selected_tile := Vector2i(-1, -1)
var month := 1
var year := 1836

var seed_input: LineEdit
var date_label: Label
var country_count_label: Label
var selection_label: Label
var status_label: Label


func _ready() -> void:
	_build_sidebar()
	generate_world(randi())


func _draw() -> void:
	var map_rect := Rect2(SIDEBAR_WIDTH, 0.0, size.x - SIDEBAR_WIDTH, size.y)
	draw_rect(map_rect, OCEAN_COLOR)
	if world_tiles.is_empty():
		return

	var tile_size := Vector2(map_rect.size.x / GRID_WIDTH, map_rect.size.y / GRID_HEIGHT)
	for y in range(GRID_HEIGHT):
		for x in range(GRID_WIDTH):
			var tile: Dictionary = world_tiles[y * GRID_WIDTH + x]
			var rect := Rect2(
				map_rect.position + Vector2(x, y) * tile_size,
				tile_size + Vector2.ONE
			)
			var color: Color = _tile_color(tile)
			draw_rect(rect, color)
			draw_rect(rect, color.darkened(0.18), false, 1.0)
			if selected_tile == Vector2i(x, y):
				draw_rect(rect, Color("#fff1a8"), false, 3.0)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var map_width := size.x - SIDEBAR_WIDTH
		if event.position.x < SIDEBAR_WIDTH or map_width <= 0.0:
			return
		var x := int((event.position.x - SIDEBAR_WIDTH) / map_width * GRID_WIDTH)
		var y := int(event.position.y / size.y * GRID_HEIGHT)
		if x >= 0 and x < GRID_WIDTH and y >= 0 and y < GRID_HEIGHT:
			selected_tile = Vector2i(x, y)
			_update_selection_label()
			queue_redraw()


func _build_sidebar() -> void:
	var panel := PanelContainer.new()
	panel.anchor_right = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_right = SIDEBAR_WIDTH
	add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)

	var title := Label.new()
	title.text = "NEW WORLD"
	title.add_theme_font_size_override("font_size", 22)
	layout.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "A procedural grand strategy sandbox"
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(subtitle)

	var seed_label := Label.new()
	seed_label.text = "World seed"
	layout.add_child(seed_label)

	seed_input = LineEdit.new()
	seed_input.placeholder_text = "Enter a number"
	seed_input.text_submitted.connect(_on_seed_submitted)
	layout.add_child(seed_input)

	var generate_button := Button.new()
	generate_button.text = "Generate world"
	generate_button.pressed.connect(_on_generate_pressed)
	layout.add_child(generate_button)

	var separator := HSeparator.new()
	layout.add_child(separator)

	date_label = Label.new()
	date_label.add_theme_font_size_override("font_size", 18)
	layout.add_child(date_label)

	var advance_button := Button.new()
	advance_button.text = "Advance one month"
	advance_button.pressed.connect(_on_advance_pressed)
	layout.add_child(advance_button)

	country_count_label = Label.new()
	layout.add_child(country_count_label)

	var selection_title := Label.new()
	selection_title.text = "SELECTED PROVINCE"
	selection_title.add_theme_font_size_override("font_size", 16)
	layout.add_child(selection_title)

	selection_label = Label.new()
	selection_label.text = "Click a land tile to inspect it."
	selection_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(selection_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(spacer)

	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(status_label)


func generate_world(seed_value: int) -> void:
	world_seed = seed_value
	var rng := RandomNumberGenerator.new()
	rng.seed = world_seed

	var elevation_noise := FastNoiseLite.new()
	elevation_noise.seed = world_seed
	elevation_noise.frequency = 0.075
	elevation_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX

	var detail_noise := FastNoiseLite.new()
	detail_noise.seed = world_seed ^ 0x5f3759df
	detail_noise.frequency = 0.19
	detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX

	world_tiles.clear()
	countries.clear()
	var land_positions: Array[Vector2i] = []
	for y in range(GRID_HEIGHT):
		for x in range(GRID_WIDTH):
			var latitude := absf((float(y) / (GRID_HEIGHT - 1)) * 2.0 - 1.0)
			var elevation := elevation_noise.get_noise_2d(x, y) * 0.8
			elevation += detail_noise.get_noise_2d(x, y) * 0.2
			elevation -= maxf(0.0, latitude - 0.72) * 0.5
			var is_land := elevation > -0.04
			var terrain := "ocean"
			if is_land:
				land_positions.append(Vector2i(x, y))
				if elevation > 0.48:
					terrain = "mountains"
				elif elevation < 0.04 and latitude < 0.72:
					terrain = "desert"
				else:
					terrain = "plains"
			world_tiles.append({
				"terrain": terrain,
				"country": -1,
				"elevation": elevation
			})

	if land_positions.is_empty():
		_make_fallback_continent(land_positions)

	var country_total := mini(8, maxi(3, int(land_positions.size() / 28)))
	var capital_positions: Array[Vector2i] = []
	for index in range(country_total):
		var capital: Vector2i = land_positions[rng.randi_range(0, land_positions.size() - 1)]
		capital_positions.append(capital)
		countries.append({
			"name": COUNTRY_NAMES[index],
			"color": Color.from_hsv(float(index) / country_total, 0.58, 0.82),
			"population": rng.randi_range(700000, 4200000),
			"treasury": rng.randi_range(40, 180)
		})

	for position in land_positions:
		var nearest_country := 0
		var nearest_distance := INF
		for index in range(capital_positions.size()):
			var distance := position.distance_squared_to(capital_positions[index])
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_country = index
		var tile_index := position.y * GRID_WIDTH + position.x
		world_tiles[tile_index]["country"] = nearest_country

	month = 1
	year = 1836
	selected_tile = Vector2i(-1, -1)
	seed_input.text = str(world_seed)
	status_label.text = "World generated. Choose a province and begin your first month."
	_update_world_labels()
	_update_selection_label()
	queue_redraw()


func _make_fallback_continent(land_positions: Array[Vector2i]) -> void:
	for y in range(5, GRID_HEIGHT - 5):
		for x in range(5, GRID_WIDTH - 5):
			var dx := (float(x) - GRID_WIDTH / 2.0) / 11.0
			var dy := (float(y) - GRID_HEIGHT / 2.0) / 6.0
			if dx * dx + dy * dy < 1.0:
				var position := Vector2i(x, y)
				land_positions.append(position)
				world_tiles[y * GRID_WIDTH + x]["terrain"] = "plains"


func _tile_color(tile: Dictionary) -> Color:
	match tile["terrain"]:
		"ocean":
			return OCEAN_COLOR
		"mountains":
			return MOUNTAIN_COLOR
		"desert":
			return DESERT_COLOR
		_:
			var owner: int = tile["country"]
			if owner >= 0 and owner < countries.size():
				return countries[owner]["color"]
			return LAND_COLOR


func _on_generate_pressed() -> void:
	var parsed_seed := seed_input.text.strip_edges().to_int()
	if seed_input.text.strip_edges().is_empty():
		parsed_seed = randi()
	generate_world(parsed_seed)


func _on_seed_submitted(_value: String) -> void:
	_on_generate_pressed()


func _on_advance_pressed() -> void:
	month += 1
	if month > 12:
		month = 1
		year += 1
	for country in countries:
		country["population"] += int(country["population"] * 0.002)
		country["treasury"] += 4
	_update_world_labels()
	status_label.text = "A month passes. Populations and treasuries grow slightly."


func _update_world_labels() -> void:
	date_label.text = "%s %d" % [_month_name(month), year]
	country_count_label.text = "%d countries | seed %d" % [countries.size(), world_seed]


func _update_selection_label() -> void:
	if selected_tile.x < 0:
		selection_label.text = "Click a land tile to inspect it."
		return
	var tile: Dictionary = world_tiles[selected_tile.y * GRID_WIDTH + selected_tile.x]
	if tile["terrain"] == "ocean":
		selection_label.text = "Open ocean\nGrid: %d, %d" % [selected_tile.x + 1, selected_tile.y + 1]
		return
	var country: Dictionary = countries[tile["country"]]
	selection_label.text = "%s\n%s\nProvince %d, %d\nCountry population: %s\nTreasury: £%d" % [
		country["name"],
		String(tile["terrain"]).capitalize(),
		selected_tile.x + 1,
		selected_tile.y + 1,
		_format_population(country["population"]),
		country["treasury"]
	]


func _month_name(month_number: int) -> String:
	var names := [
		"January", "February", "March", "April", "May", "June",
		"July", "August", "September", "October", "November", "December"
	]
	return names[month_number - 1]


func _format_population(population: int) -> String:
	if population >= 1000000:
		return "%.1fM" % (float(population) / 1000000.0)
	return "%dK" % int(population / 1000)
