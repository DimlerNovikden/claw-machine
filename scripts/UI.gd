extends CanvasLayer
## Интерфейс: стрелки, кнопка «Опустить», счётчик призов и итоговая панель.

signal move_direction_changed(direction: float)
signal drop_pressed
signal play_again_pressed

const LOCKED_ALPHA: float = 0.35

@onready var _root: Control = $Root
@onready var _controls: Control = $Root/Controls
@onready var _left_button: TouchScreenButton = $Root/Controls/LeftButton
@onready var _right_button: TouchScreenButton = $Root/Controls/RightButton
@onready var _drop_button: TouchScreenButton = $Root/Controls/DropButton
@onready var _drop_label: Label = $Root/Controls/DropLabel
@onready var _score_label: Label = $Root/ScoreBadge/ScoreLabel
@onready var _result_panel: PanelContainer = $Root/ResultPanel
@onready var _result_title: Label = $Root/ResultPanel/Margin/VBox/ResultTitle
@onready var _result_subtitle: Label = $Root/ResultPanel/Margin/VBox/ResultSubtitle
@onready var _play_again_button: Button = $Root/ResultPanel/Margin/VBox/PlayAgainButton

var _controls_locked: bool = false
var _left_down: bool = false
var _right_down: bool = false


func _ready() -> void:
	GameManager.round_started.connect(_on_round_started)
	GameManager.round_finished.connect(_on_round_finished)
	GameManager.score_changed.connect(_on_score_changed)
	_left_button.pressed.connect(_on_left_pressed)
	_left_button.released.connect(_on_left_released)
	_right_button.pressed.connect(_on_right_pressed)
	_right_button.released.connect(_on_right_released)
	_drop_button.pressed.connect(_on_drop_pressed)
	_play_again_button.pressed.connect(_on_play_again_pressed)
	_result_panel.hide()
	_score_label.text = _score_text(GameManager.score)
	_set_controls_locked(false)


func _notification(what: int) -> void:
	# Если приложение свернули с зажатой стрелкой — сбрасываем ввод.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and (_left_down or _right_down):
		_left_down = false
		_right_down = false
		move_direction_changed.emit(0.0)


func _on_left_pressed() -> void:
	if _controls_locked:
		return
	_left_down = true
	_emit_direction()


func _on_left_released() -> void:
	_left_down = false
	_emit_direction()


func _on_right_pressed() -> void:
	if _controls_locked:
		return
	_right_down = true
	_emit_direction()


func _on_right_released() -> void:
	_right_down = false
	_emit_direction()


func _on_drop_pressed() -> void:
	if _controls_locked:
		return
	drop_pressed.emit()


func _on_play_again_pressed() -> void:
	if not _result_panel.visible:
		return
	play_again_pressed.emit()
	_result_panel.hide()
	_set_controls_locked(false)


func _emit_direction() -> void:
	var direction: float = 0.0
	if _right_down:
		direction += 1.0
	if _left_down:
		direction -= 1.0
	move_direction_changed.emit(direction)


func _set_controls_locked(locked: bool) -> void:
	_controls_locked = locked
	_controls.modulate.a = LOCKED_ALPHA if locked else 1.0
	_drop_label.modulate.a = LOCKED_ALPHA if locked else 1.0
	if locked:
		_left_down = false
		_right_down = false
		move_direction_changed.emit(0.0)


func _on_round_started() -> void:
	_set_controls_locked(true)
	_result_panel.hide()


func _on_round_finished(is_win: bool) -> void:
	_set_controls_locked(true)
	_result_title.text = "ПОБЕДА!" if is_win else ("ПОЧТИ!" if GameManager.last_grab_had_toy else "МИМО!")
	if is_win:
		_result_title.add_theme_color_override("font_color", Color("#ffe36e"))
		_result_subtitle.text = "Приз ваш! Призов: %d" % GameManager.score
	elif GameManager.last_grab_had_toy:
		_result_title.add_theme_color_override("font_color", Color("#62f3ff"))
		_result_subtitle.text = "Клешня разжалась на полпути. Попробуй ещё!"
	else:
		_result_title.add_theme_color_override("font_color", Color("#ff8ac8"))
		_result_subtitle.text = "Под клешнёй не оказалось игрушки."
	_result_panel.show()


func _on_score_changed(score: int) -> void:
	_score_label.text = _score_text(score)
	# Короткий «пульс» счётчика при выигрыше.
	var pulse: Tween = create_tween()
	pulse.tween_property(_score_label, "scale", Vector2(1.18, 1.18), 0.12).set_trans(Tween.TRANS_BACK)
	pulse.tween_property(_score_label, "scale", Vector2.ONE, 0.18)


func _score_text(score: int) -> String:
	return "ПРИЗОВ: %d" % score
