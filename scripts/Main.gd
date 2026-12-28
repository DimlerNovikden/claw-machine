extends Node2D
## Главная сцена: раскладывает игрушки, связывает UI и клешню, пополняет кучу.

const TOY_SCENE: PackedScene = preload("res://scenes/Toy.tscn")
const PILE_ROWS: Array[int] = [6, 5, 6, 5, 6]
const PILE_COUNT: int = 28
const PILE_CENTER_X: float = 632.0
const PILE_FLOOR_Y: float = 1712.0
const BOTTOM_GAP: float = 56.0
const ROW_STEP: float = 94.0
const COL_STEP: float = 114.0
const TOY_KINDS: int = 5

@onready var _claw = $Claw
@onready var _toys_root: Node2D = $Toys
@onready var _ui = $UI


func _ready() -> void:
	_fill_initial_pile()
	_ui.drop_pressed.connect(_on_drop_pressed)
	_ui.move_direction_changed.connect(_on_move_direction_changed)
	_ui.play_again_pressed.connect(_on_play_again_pressed)


func _fill_initial_pile() -> void:
	var kinds: Array[int] = [0, 1, 2, 3, 4]
	kinds.shuffle()
	var index: int = 0
	for row: int in PILE_ROWS.size():
		var count: int = PILE_ROWS[row]
		var row_width: float = float(count - 1) * COL_STEP
		var start_x: float = PILE_CENTER_X - row_width * 0.5
		var y: float = PILE_FLOOR_Y - BOTTOM_GAP - float(row) * ROW_STEP
		for col: int in count:
			var pos := Vector2(
				start_x + float(col) * COL_STEP + randf_range(-5.0, 5.0),
				y + randf_range(-3.0, 3.0)
			)
			_spawn_toy(pos, kinds[index % kinds.size()])
			index += 1


func _spawn_toy(pos: Vector2, kind: int) -> void:
	var toy = TOY_SCENE.instantiate()
	toy.setup(kind)
	toy.position = pos
	toy.rotation = deg_to_rad(randf_range(-8.0, 8.0))
	_toys_root.add_child(toy)


func _on_move_direction_changed(direction: float) -> void:
	_claw.set_touch_direction(direction)


func _on_drop_pressed() -> void:
	_claw.request_drop()


func _on_play_again_pressed() -> void:
	# Убираем выигранные игрушки из лотка и пополняем кучу до исходного количества.
	var active_count: int = 0
	for node: Node in get_tree().get_nodes_in_group("toys"):
		if node.claimed:
			node.queue_free()
		else:
			active_count += 1

	var missing: int = maxi(0, PILE_COUNT - active_count)
	for i: int in missing:
		# Новые игрушки сыплются сверху с шагом по вертикали, чтобы не перекрыться.
		var pos := Vector2(randf_range(370.0, 890.0), 1160.0 - float(i) * 105.0)
		_spawn_toy(pos, randi() % TOY_KINDS)

	_claw.prepare_next_round()
