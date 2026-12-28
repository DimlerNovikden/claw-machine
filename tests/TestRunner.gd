extends Node
## Headless-тесты чистой логики GameManager.
## Запуск: godot --headless --path . res://tests/TestRunner.tscn

const ROLLS_COUNT: int = 1000
const STATS_ROUNDS: int = 10000
const NO_TOY_ROUNDS: int = 500
const FIXED_ROUNDS: int = 200

var _failures: Array[String] = []
var _checks: int = 0

var _finished_results: Array[bool] = []
var _win_signals: int = 0
var _lose_signals: int = 0
var _score_signals: Array[int] = []


func _ready() -> void:
	GameManager.round_finished.connect(_on_round_finished)
	GameManager.win.connect(_on_win)
	GameManager.lose.connect(_on_lose)
	GameManager.score_changed.connect(_on_score_changed)

	_test_rolls_1000()
	_test_statistics_10000()
	_test_no_toy_cannot_win()
	_test_result_is_fixed_until_finish()

	print("")
	print("=== ITOG: %d proverok, %d oshibok ===" % [_checks, _failures.size()])
	for failure: String in _failures:
		print("FAIL: " + failure)
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _reset_manager() -> void:
	GameManager.round_active = false
	GameManager.round_won = false
	GameManager.last_grab_had_toy = false
	GameManager.score = 0
	GameManager.attempts = 0
	GameManager.wins = 0
	_finished_results.clear()
	_win_signals = 0
	_lose_signals = 0
	_score_signals.clear()


func _on_round_finished(is_win: bool) -> void:
	_finished_results.append(is_win)


func _on_win() -> void:
	_win_signals += 1


func _on_lose() -> void:
	_lose_signals += 1


func _on_score_changed(score: int) -> void:
	_score_signals.append(score)


func _test_rolls_1000() -> void:
	# Прямой прогон randi_range(1, 10) 1000 раз, как просили в задании.
	seed(20261226)
	var ones: int = 0
	for i: int in ROLLS_COUNT:
		if randi_range(1, 10) == 1:
			ones += 1
	print("[1] randi_range(1, 10) x %d: edinic = %d (ozhidaem ~%d)" % [ROLLS_COUNT, ones, ROLLS_COUNT / 10])
	_check(ones >= 70 and ones <= 130, "1000 rollov: edinic %d, ozhidaem ~100" % ones)


func _test_statistics_10000() -> void:
	_reset_manager()
	seed(424242)
	for i: int in STATS_ROUNDS:
		GameManager.start_round()
		GameManager.resolve_attempt(true)
		GameManager.finish_round()

	var rate: float = float(GameManager.wins) / float(STATS_ROUNDS)
	print("[2] %d raundov c igrushkoy: pobed = %d (%.2f%%), porazheniy = %d" % [
		STATS_ROUNDS, GameManager.wins, rate * 100.0, _lose_signals
	])
	_check(GameManager.attempts == STATS_ROUNDS, "attempts dolzhno byt %d" % STATS_ROUNDS)
	_check(GameManager.wins == GameManager.score, "score dolzhen sovpadat s wins")
	_check(_score_signals.size() == GameManager.wins, "score_changed dolzhen sbrosit' rovno na kazhduyu pobedu")
	_check(_win_signals == GameManager.wins, "signal win dolzhen byt rovno na kazhduyu pobedu")
	_check(_lose_signals == STATS_ROUNDS - GameManager.wins, "signal lose dolzhen byt na kazhdoe porazhenie")
	_check(_finished_results.size() == STATS_ROUNDS, "round_finished dolzhen byt na kazhdyy raund")
	_check(rate >= 0.085 and rate <= 0.115, "dolya pobed %.4f vne diapazona 0.085..0.115" % rate)
	_check(GameManager.round_active == false, "raund dolzhen byt zavershen")


func _test_no_toy_cannot_win() -> void:
	_reset_manager()
	seed(777)
	for i: int in NO_TOY_ROUNDS:
		GameManager.start_round()
		var result: bool = GameManager.resolve_attempt(false)
		_check(result == false, "pustaya kleshnya ne mozhet vyigrat")
		GameManager.finish_round()
	print("[3] %d popytok bez igrushki: pobed = %d (dolzhno 0)" % [NO_TOY_ROUNDS, GameManager.wins])
	_check(GameManager.wins == 0, "bez igrushki wins dolzhno byt 0")
	_check(GameManager.score == 0, "bez igrushki score dolzhno byt 0")
	_check(_win_signals == 0, "bez igrushki signal win ne dolzhen byt")
	_check(_lose_signals == NO_TOY_ROUNDS, "bez igrushki lose dolzhen byt na kazhdyy raund")


func _test_result_is_fixed_until_finish() -> void:
	_reset_manager()
	seed(13579)
	for i: int in FIXED_ROUNDS:
		GameManager.start_round()
		var result: bool = GameManager.resolve_attempt(true)
		_check(GameManager.round_won == result, "round_won dolzhen sovpadat s resultatom zahvata")
		var finished_before: int = _finished_results.size()
		var wins_before: int = _win_signals
		var loses_before: int = _lose_signals
		# Результат, зафиксированный при захвате, не должен меняться до конца раунда.
		GameManager.finish_round()
		_check(GameManager.round_active == false, "posle finish_round round_active == false")
		_check(GameManager.round_won == result, "round_won ne dolzhen menyatsya do kontsa raunda")
		_check(_finished_results.size() == finished_before + 1, "finish_round dolzhen emitit round_finished odin raz")
		_check(_finished_results[_finished_results.size() - 1] == result, "round_finished dolzhen poluchit zafiksirovannyy resultat")
		_check(_win_signals - wins_before == (1 if result else 0), "signal win dolzhen sootvetstvovat rezultatu")
		_check(_lose_signals - loses_before == (0 if result else 1), "signal lose dolzhen sootvetstvovat rezultatu")
		# Повторный finish_round не эмитит сигналы.
		GameManager.finish_round()
		_check(_finished_results.size() == finished_before + 1, "povtornyy finish_round ne dolzhen emitit signal")

	# Новый start_round сбрасывает результат нового раунда.
	GameManager.start_round()
	_check(GameManager.round_won == false, "novyy start_round dolzhen sbrasyvat round_won")
	GameManager.finish_round()
	print("[4] fiksatsiya rezultata i zashchita ot povtornogo finish_round: ok")
