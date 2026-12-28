extends RigidBody2D
## Мягкая игрушка. Пока захвачена — следует за HoldPoint клешни без гравитации.

const TOY_TEXTURES := [
	preload("res://assets/sprites/toy_bear.svg"),
	preload("res://assets/sprites/toy_bunny.svg"),
	preload("res://assets/sprites/toy_frog.svg"),
	preload("res://assets/sprites/toy_duck.svg"),
	preload("res://assets/sprites/toy_penguin.svg"),
]

const LAYER_TOYS: int = 2
const MASK_WORLD_AND_TOYS: int = 3

var toy_kind: int = 0
var claimed: bool = false

var _hold_target: Node2D = null
var _hold_tilt: float = 0.0


func _ready() -> void:
	add_to_group("toys")


## Вызывается до add_child(), чтобы сразу подставить нужный спрайт.
func setup(kind: int) -> void:
	toy_kind = posmod(kind, TOY_TEXTURES.size())
	var sprite: Sprite2D = get_node("Sprite") as Sprite2D
	sprite.texture = TOY_TEXTURES[toy_kind]


## Захват: выключаем гравитацию и физику тела, привязываемся к точке на клешне.
func attach_to(target: Node2D) -> void:
	_hold_target = target
	gravity_scale = 0.0
	freeze = true
	sleeping = false
	collision_layer = 0
	collision_mask = 0
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	_hold_tilt = randf_range(-0.12, 0.12)
	global_position = target.global_position
	rotation = target.global_rotation + _hold_tilt


## Освобождение: возвращаем гравитацию, коллизии и задаём начальную скорость падения.
func release_from_hold(initial_velocity: Vector2, spin: float) -> void:
	_hold_target = null
	gravity_scale = 1.0
	freeze = false
	collision_layer = LAYER_TOYS
	collision_mask = MASK_WORLD_AND_TOYS
	sleeping = false
	linear_velocity = initial_velocity
	angular_velocity = spin


func is_held() -> bool:
	return _hold_target != null


func _physics_process(_delta: float) -> void:
	if _hold_target != null and is_instance_valid(_hold_target):
		global_position = _hold_target.global_position
		rotation = _hold_target.global_rotation + _hold_tilt
