extends Node2D
## Клешня: горизонтальное движение, опускание, захват, подъём и доставка приза.
## Успех раунда определяется ТОЛЬКО в GameManager.resolve_attempt() (шанс 1 к 10),
## физика влияет лишь на то, какая игрушка окажется под клешнёй.

enum State { IDLE, MOVING, DESCENDING, GRABBING, ASCENDING, RETURNING, RELEASING }

const TOP_ROPE: float = 78.0
const MAX_ROPE: float = 1120.0
const LOSS_DROP_ROPE: float = TOP_ROPE + (MAX_ROPE - TOP_ROPE) * 0.42

const MIN_X: float = 318.0
const MAX_X: float = 940.0
const HOME_X: float = 560.0
const CHUTE_X: float = 164.0

const MOVE_SPEED: float = 560.0
const MOVE_ACCEL: float = 2400.0
const MOVE_FRICTION: float = 3000.0
const EDGE_ZONE: float = 90.0
const EDGE_MIN_FACTOR: float = 0.35
const SWIPE_GAIN: float = 0.06
const SWIPE_DECAY: float = 6.0

const DROP_SPEED: float = 620.0
const ASCEND_SPEED: float = 540.0
const RETURN_SPEED: float = 640.0

const FINGER_OPEN_DEG: float = 30.0
const FINGER_CLOSED_DEG: float = 18.0

const GRAB_SETTLE_TIME: float = 0.35

@onready var _rope: Line2D = $Rope
@onready var _rig: Node2D = $ClawRig
@onready var _left_pivot: Node2D = $ClawRig/LeftPivot
@onready var _right_pivot: Node2D = $ClawRig/RightPivot
@onready var _grab_zone: Area2D = $ClawRig/GrabZone
@onready var _hold_point: Marker2D = $ClawRig/HoldPoint
@onready var _motor_sound: AudioStreamPlayer = $MotorSound
@onready var _grab_sound: AudioStreamPlayer = $GrabSound
@onready var _fall_sound: AudioStreamPlayer = $FallSound
@onready var _win_sound: AudioStreamPlayer = $WinSound

var state: int = State.IDLE
var controls_enabled: bool = true

var _rope_length: float = TOP_ROPE
var _horizontal_velocity: float = 0.0
var _touch_direction: float = 0.0
var _swipe_direction: float = 0.0

var _round_active: bool = false
var _round_won: bool = false
var _loss_dropped: bool = false
var _grabbed_toy: RigidBody2D = null
var _finger_tween: Tween = null


func _ready() -> void:
	position = Vector2(HOME_X, position.y)
	_set_rope_length(TOP_ROPE)
	_set_fingers_instant(false)
	_setup_motor_loop()


func _notification(what: int) -> void:
	# При сворачивании приложения ставим звук на паузу, при возврате — снимаем.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_set_players_paused(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_set_players_paused(false)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenDrag and _can_steer():
		var drag: InputEventScreenDrag = event as InputEventScreenDrag
		_swipe_direction = clampf(_swipe_direction + drag.relative.x * SWIPE_GAIN, -1.0, 1.0)


## Направление движения с экранных стрелок (вызывает UI).
func set_touch_direction(direction: float) -> void:
	_touch_direction = clampf(direction, -1.0, 1.0)


## Нажатие большой кнопки «Опустить».
func request_drop() -> void:
	if not controls_enabled or _round_active:
		return
	if state != State.IDLE and state != State.MOVING:
		return
	_round_active = true
	_round_won = false
	_loss_dropped = false
	_grabbed_toy = null
	_horizontal_velocity = 0.0
	_swipe_direction = 0.0
	_touch_direction = 0.0
	GameManager.start_round()
	state = State.DESCENDING


## Вызывается после нажатия «Играть снова».
func prepare_next_round() -> void:
	if state != State.IDLE or _round_active:
		return
	_set_rope_length(TOP_ROPE)
	_rig.position.x = 0.0
	_set_fingers_instant(false)
	position.x = HOME_X
	_horizontal_velocity = 0.0
	_swipe_direction = 0.0
	_touch_direction = 0.0
	_stop_motor()
	controls_enabled = true
	state = State.IDLE


func _physics_process(delta: float) -> void:
	match state:
		State.IDLE, State.MOVING:
			_process_horizontal(delta)
		State.DESCENDING:
			_process_descending(delta)
		State.GRABBING:
			pass  # Анимация смыкания завершится и вызовет _resolve_grab().
		State.ASCENDING:
			_process_ascending(delta)
		State.RETURNING:
			_process_returning(delta)
		State.RELEASING:
			pass  # Ждём, пока приз упадёт в лоток.


# --- Горизонтальное движение -------------------------------------------------

func _process_horizontal(delta: float) -> void:
	_swipe_direction = move_toward(_swipe_direction, 0.0, SWIPE_DECAY * delta)
	var input_dir: float = _read_move_input() if _can_steer() else 0.0

	var target_speed: float = 0.0
	if input_dir != 0.0:
		target_speed = input_dir * MOVE_SPEED * _edge_speed_factor(input_dir)

	var rate: float = MOVE_ACCEL if input_dir != 0.0 else MOVE_FRICTION
	_horizontal_velocity = move_toward(_horizontal_velocity, target_speed, rate * delta)

	var next_x: float = clampf(position.x + _horizontal_velocity * delta, MIN_X, MAX_X)
	if is_equal_approx(next_x, MIN_X) or is_equal_approx(next_x, MAX_X):
		_horizontal_velocity = 0.0
	position.x = next_x

	if _can_steer():
		if input_dir != 0.0 or absf(_horizontal_velocity) > 1.0:
			state = State.MOVING
		else:
			_horizontal_velocity = 0.0
			state = State.IDLE

	_set_motor(absf(_horizontal_velocity) > 25.0 and _can_steer())


func _can_steer() -> bool:
	return controls_enabled and not _round_active and (state == State.IDLE or state == State.MOVING)


func _read_move_input() -> float:
	# Стрелки клавиатуры / геймпада (встроенные ui_left, ui_right) + экранные кнопки + свайп.
	var keyboard: float = Input.get_axis(&"ui_left", &"ui_right")
	return clampf(keyboard + _touch_direction + _swipe_direction, -1.0, 1.0)


func _edge_speed_factor(direction: float) -> float:
	# Плавное замедление у краёв рельсы.
	if direction < 0.0:
		return lerpf(EDGE_MIN_FACTOR, 1.0, clampf((position.x - MIN_X) / EDGE_ZONE, 0.0, 1.0))
	return lerpf(EDGE_MIN_FACTOR, 1.0, clampf((MAX_X - position.x) / EDGE_ZONE, 0.0, 1.0))


# --- Вертикальные состояния --------------------------------------------------

func _process_descending(delta: float) -> void:
	_set_motor(true)
	_set_rope_length(minf(_rope_length + DROP_SPEED * delta, MAX_ROPE))
	if _rope_length >= MAX_ROPE:
		_begin_grab()


func _begin_grab() -> void:
	state = State.GRABBING
	_stop_motor()
	_play_one_shot(_grab_sound)
	_tween_fingers(true, 0.26, _resolve_grab)


func _resolve_grab() -> void:
	if state != State.GRABBING:
		return
	var target: Variant = _find_toy_to_grab()
	var has_toy: bool = target != null
	# Рандом и фиксация результата происходят ровно здесь — в момент смыкания.
	_round_won = GameManager.resolve_attempt(has_toy)
	if has_toy:
		_grabbed_toy = target as RigidBody2D
		_grabbed_toy.attach_to(_hold_point)
	state = State.ASCENDING


func _find_toy_to_grab() -> Variant:
	var best: Variant = null
	var best_distance: float = INF
	var origin: Vector2 = _grab_zone.global_position
	for body: Node2D in _grab_zone.get_overlapping_bodies():
		var toy: Variant = body
		if not (toy is RigidBody2D) or not toy.is_in_group("toys"):
			continue
		if toy.claimed or toy.is_held():
			continue
		var distance: float = origin.distance_squared_to(toy.global_position)
		if distance < best_distance:
			best_distance = distance
			best = toy
	return best


func _process_ascending(delta: float) -> void:
	_set_motor(true)
	var speed: float = ASCEND_SPEED * (0.72 if _grabbed_toy != null else 1.0)
	_set_rope_length(maxf(TOP_ROPE, _rope_length - speed * delta))

	if not _round_won and not _loss_dropped and _rope_length <= LOSS_DROP_ROPE:
		_loss_dropped = true
		_on_slip()

	if _rope_length <= TOP_ROPE:
		_set_rope_length(TOP_ROPE)
		state = State.RETURNING


func _on_slip() -> void:
	# Проигрыш: на середине подъёма клешня дёргается, разжимается, игрушка падает обратно.
	_tween_fingers(false, 0.18)
	if _grabbed_toy == null:
		return
	_shake_claw()
	_play_one_shot(_fall_sound)
	_release_toy(Vector2(randf_range(-95.0, 95.0), 90.0), randf_range(-3.5, 3.5))


func _shake_claw() -> void:
	var shake: Tween = create_tween()
	shake.tween_property(_rig, "position:x", 14.0, 0.035)
	shake.tween_property(_rig, "position:x", -11.0, 0.045)
	shake.tween_property(_rig, "position:x", 8.0, 0.045)
	shake.tween_property(_rig, "position:x", -5.0, 0.045)
	shake.tween_property(_rig, "position:x", 0.0, 0.045)


func _process_returning(delta: float) -> void:
	_set_motor(true)
	var target_x: float = CHUTE_X if _round_won else HOME_X
	position.x = move_toward(position.x, target_x, RETURN_SPEED * delta)
	if is_equal_approx(position.x, target_x):
		if _round_won:
			_begin_release()
		else:
			_finish_round(false)


func _begin_release() -> void:
	state = State.RELEASING
	_stop_motor()
	_tween_fingers(false, 0.22, _deliver_prize)


func _deliver_prize() -> void:
	if _grabbed_toy != null:
		_grabbed_toy.claimed = true
		_play_one_shot(_fall_sound)
		_play_one_shot(_win_sound)
		_release_toy(Vector2(randf_range(-15.0, 15.0), 60.0), randf_range(-1.2, 1.2))
	# Небольшая пауза, чтобы игрок увидел падение приза в лоток, и только потом итог раунда.
	var settle: Tween = create_tween()
	settle.tween_interval(GRAB_SETTLE_TIME)
	settle.tween_callback(_finish_round.bind(true))


func _release_toy(initial_velocity: Vector2, spin: float) -> void:
	if _grabbed_toy == null:
		return
	var toy: RigidBody2D = _grabbed_toy
	_grabbed_toy = null
	toy.release_from_hold(initial_velocity, spin)


func _finish_round(won: bool) -> void:
	state = State.IDLE
	_round_active = false
	controls_enabled = false
	_set_rope_length(TOP_ROPE)
	_rig.position.x = 0.0
	_stop_motor()
	if not won:
		_round_won = false
	GameManager.finish_round()


# --- Визуал и звук -----------------------------------------------------------

func _set_rope_length(value: float) -> void:
	_rope_length = clampf(value, TOP_ROPE, MAX_ROPE)
	_rope.set_point_position(0, Vector2(0.0, 18.0))
	_rope.set_point_position(1, Vector2(0.0, _rope_length))
	_rig.position.y = _rope_length


func _finger_angle(is_left: bool, closed: bool) -> float:
	var open_angle: float = FINGER_OPEN_DEG if is_left else -FINGER_OPEN_DEG
	var closed_angle: float = -FINGER_CLOSED_DEG if is_left else FINGER_CLOSED_DEG
	return closed_angle if closed else open_angle


func _set_fingers_instant(closed: bool) -> void:
	_left_pivot.rotation_degrees = _finger_angle(true, closed)
	_right_pivot.rotation_degrees = _finger_angle(false, closed)


func _tween_fingers(closed: bool, duration: float, on_done: Callable = Callable()) -> void:
	if _finger_tween != null and _finger_tween.is_valid():
		_finger_tween.kill()
	_finger_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_finger_tween.tween_property(_left_pivot, "rotation_degrees", _finger_angle(true, closed), duration)
	_finger_tween.tween_property(_right_pivot, "rotation_degrees", _finger_angle(false, closed), duration)
	if on_done.is_valid():
		_finger_tween.chain().tween_callback(on_done)


func _setup_motor_loop() -> void:
	if _motor_sound.stream is AudioStreamWAV:
		var wav: AudioStreamWAV = _motor_sound.stream as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(round(wav.get_length() * wav.mix_rate))


func _set_motor(active: bool) -> void:
	if active:
		if not _motor_sound.playing:
			_motor_sound.play()
	elif _motor_sound.playing:
		_motor_sound.stop()


func _stop_motor() -> void:
	if _motor_sound.playing:
		_motor_sound.stop()


func _play_one_shot(player: AudioStreamPlayer) -> void:
	player.stop()
	player.play()


func _set_players_paused(paused: bool) -> void:
	for player: AudioStreamPlayer in [_motor_sound, _grab_sound, _fall_sound, _win_sound]:
		if player != null:
			player.stream_paused = paused
