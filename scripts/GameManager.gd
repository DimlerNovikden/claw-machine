extends Node
## Autoload-синглтон: хранит счёт, попытки и результат текущего раунда.
##
## ВАЖНО: не используй физику для определения «успеха» захвата.
## Шанс 1 к 10 — исключительно математический (randi_range(1, 10) == 1).
## Это нужно, чтобы игрок не мог «подкрутить» физику или найти баг.
## Значение is_win фиксируется в момент смыкания клешни и хранится до конца раунда.

signal win
signal lose
signal round_started
signal round_finished(is_win: bool)
signal score_changed(score: int)

var round_active: bool = false
var round_won: bool = false
var last_grab_had_toy: bool = false

var score: int = 0
var attempts: int = 0
var wins: int = 0


## Вызывается клешнёй в момент нажатия «Опустить».
func start_round() -> void:
	round_active = true
	round_won = false
	last_grab_had_toy = false
	round_started.emit()


## Вызывается один раз за раунд — в момент смыкания клешни.
## has_toy == false означает, что под клешнёй не было игрушки: выигрыш невозможен.
func resolve_attempt(has_toy: bool = true) -> bool:
	var roll: int = randi_range(1, 10)
	var is_win: bool = (roll == 1) and has_toy
	round_won = is_win
	last_grab_had_toy = has_toy
	attempts += 1
	if is_win:
		wins += 1
		score += 1
		score_changed.emit(score)
	return round_won


## Завершает раунд ровно с тем результатом, который был зафиксирован при захвате.
func finish_round() -> void:
	if not round_active:
		return
	round_active = false
	var won: bool = round_won
	if won:
		win.emit()
	else:
		lose.emit()
	round_finished.emit(won)
