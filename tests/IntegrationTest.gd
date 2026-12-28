extends Node
## Интеграционный прогон настоящей сцены Main: победа и поражение через реальный FSM клешни.
## Запуск: godot --headless --path . res://tests/IntegrationTest.tscn  (~20 секунд)
##
## Чтобы детерминированно проверить обе ветки, перед стартом раунда выставляется seed,
## при котором единственный randi_range(1, 10) в раунде даёт 1 (победа) или не 1 (поражение).

const SETTLE_FRAMES: int = 150
const ROUND_TIMEOUT_FRAMES: int = 1500
const AFTER_RELEASE_FRAMES: int = 110

const STATE_IDLE: int = 0
const STATE_DESCENDING: int = 2
const STATE_GRABBING: int = 3
const STATE_ASCENDING: int = 4
const STATE_RETURNING: int = 5
const STATE_RELEASING: int = 6

var _failures: Array[String] = []
var _checks: int = 0

var _main: Node
var _claw: Node
var _ui: CanvasLayer


func _ready() -> void:
	seed(123456)
	_main = load("res://scenes/Main.tscn").instantiate()
	add_child(_main)
	_claw = _main.get_node("Claw")
	_ui = _main.get_node("UI")

	await _wait_physics(SETTLE_FRAMES)

	var win_seed: int = _find_roll_seed(true)
	var lose_seed: int = _find_roll_seed(false)
	print("[I] win_seed=%d lose_seed=%d, toys=%d" % [win_seed, lose_seed, get_tree().get_nodes_in_group("toys").size()])

	await _run_win_round(win_seed)
	await _press_play_again()
	await _wait_physics(SETTLE_FRAMES)
	await _run_loss_round(lose_seed)
	await _press_play_again()

	# Освобождаем сцену и даём аудиосерверу остановить воспроизведение до выхода из теста.
	_main.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

	print("")
	print("=== INTEGRATION: %d proverok, %d oshibok ===" % [_checks, _failures.size()])
	for failure: String in _failures:
		print("FAIL: " + failure)
	get_tree().quit(1 if _failures.size() > 0 else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)


func _wait_physics(frames: int) -> void:
	for i: int in frames:
		await get_tree().physics_frame


func _find_roll_seed(want_win: bool) -> int:
	for s: int in range(1, 10000):
		seed(s)
		var is_one: bool = randi_range(1, 10) == 1
		if is_one == want_win:
			return s
	return 1


func _start_round(seed_value: int) -> Dictionary:
	# Ставим клешню над центром кучи и запускаем раунд с нужным seed.
	_claw.position.x = 632.0
	seed(seed_value)
	var seen_states: Dictionary = {}
	_claw.request_drop()
	var frames: int = 0
	while GameManager.round_active and frames < ROUND_TIMEOUT_FRAMES:
		seen_states[int(_claw.state)] = true
		await get_tree().physics_frame
		frames += 1
	seen_states[int(_claw.state)] = true
	return {"finished": not GameManager.round_active, "seen": seen_states, "frames": frames}


func _count_toys() -> int:
	return get_tree().get_nodes_in_group("toys").size()


func _count_claimed() -> int:
	var claimed: int = 0
	for node: Node in get_tree().get_nodes_in_group("toys"):
		if node.claimed:
			claimed += 1
	return claimed


func _run_win_round(win_seed: int) -> void:
	print("[I] --- Pobednyy raund ---")
	var result: Dictionary = await _start_round(win_seed)
	var seen: Dictionary = result["seen"]
	print("[I] win: frames=%d states=%s" % [result["frames"], str(seen.keys())])
	_check(result["finished"], "pobednyy raund zavershilsya po taymautu")
	_check(GameManager.attempts == 1, "posle pobedy attempts dolzhno byt 1")
	_check(GameManager.wins == 1 and GameManager.score == 1, "posle pobedy wins=1, score=1")
	_check(GameManager.round_won == true, "round_won dolzhen byt true")
	_check(GameManager.last_grab_had_toy == true, "v pobede pod kleshnoy dolzhna byt igrushka")
	_check(int(_claw.state) == STATE_IDLE, "posle raunda kleshnya dolzhna byt v IDLE")
	_check(_claw.controls_enabled == false, "upravlenie dolzhno byt zablokirovano do Igrat snova")
	_check(seen.has(STATE_DESCENDING) and seen.has(STATE_GRABBING) and seen.has(STATE_ASCENDING), "win: proydeny DESCENDING/GRABBING/ASCENDING")
	_check(seen.has(STATE_RETURNING) and seen.has(STATE_RELEASING), "win: proydeny RETURNING/RELEASING")
	_check(_count_claimed() == 1, "rovno odna igrushka dolzhna byt dostavlena")
	_check(_ui.get_node("Root/ResultPanel").visible, "panel rezultata dolzhna byt vidna")
	_check(_ui.get_node("Root/ResultPanel/Margin/VBox/ResultTitle").text == "ПОБЕДА!", "zagolovok pobedy")
	_check(_ui.get_node("Root/ScoreBadge/ScoreLabel").text == "ПРИЗОВ: 1", "schetchik dolzhen pokazyvat 1")
	_check(_main.get_node("Claw").position.x < 260.0, "kleshnya dolzhna byt nad lotkom")

	# Даём призу упасть в шахту и проверяем, что он остался в лотке.
	print("[I] zhdyom padeniya priza v lotok...")
	await _wait_physics(AFTER_RELEASE_FRAMES)
	var prize: Node = null
	for node: Node in get_tree().get_nodes_in_group("toys"):
		if node.claimed:
			prize = node
	_check(prize != null, "priz dolzhen suschestvovat")
	if prize != null:
		print("[I] priz v lotke: x=%.1f y=%.1f" % [prize.global_position.x, prize.global_position.y])
		_check(prize.global_position.x > 80.0 and prize.global_position.x < 240.0, "priz dolzhen byt v shahte lotka po X")
		_check(prize.global_position.y > 1550.0, "priz dolzhen upast na dno lotka")


func _run_loss_round(lose_seed: int) -> void:
	print("[I] --- Proigryshnyy raund ---")
	var toys_before: int = _count_toys()
	var result: Dictionary = await _start_round(lose_seed)
	var seen: Dictionary = result["seen"]
	print("[I] lose: frames=%d states=%s" % [result["frames"], str(seen.keys())])
	_check(result["finished"], "proigryshnyy raund zavershilsya po taymautu")
	_check(GameManager.attempts == 2, "posle vtorogo raunda attempts dolzhno byt 2")
	_check(GameManager.wins == 1 and GameManager.score == 1, "pri proigryshe schet ne menyaetsya")
	_check(GameManager.round_won == false, "round_won dolzhen byt false")
	_check(GameManager.last_grab_had_toy == true, "v etom raunde pod kleshnoy dolzhna byt igrushka")
	_check(int(_claw.state) == STATE_IDLE, "posle proigrysha kleshnya dolzhna byt v IDLE")
	_check(_claw.controls_enabled == false, "posle proigrysha upravlenie zablokirovano")
	_check(seen.has(STATE_DESCENDING) and seen.has(STATE_GRABBING) and seen.has(STATE_ASCENDING), "lose: proydeny DESCENDING/GRABBING/ASCENDING")
	_check(seen.has(STATE_RETURNING), "lose: proyden RETURNING")
	_check(not seen.has(STATE_RELEASING), "lose: RELEASING ne dolzhen byt (igrushka sryvaetsya na polputi)")
	_check(_count_claimed() == 0, "pri proigryshe ne dolzhno byt dostavlennyh igrushek")
	_check(_ui.get_node("Root/ResultPanel/Margin/VBox/ResultTitle").text == "ПОЧТИ!", "zagolovok pri sryve dolzhen byt POCHTI!")
	_check(_main.get_node("Claw").position.x > 500.0, "posle proigrysha kleshnya vozvraschaetsya k tsentru")

	await _wait_physics(AFTER_RELEASE_FRAMES)
	_check(_count_toys() == toys_before, "kolichestvo igrushek ne dolzhno izmenitsya pri proigryshe")
	for node: Node in get_tree().get_nodes_in_group("toys"):
		if node.global_position.x <= 270.0 or node.global_position.x >= 990.0 or node.global_position.y < 1200.0:
			_check(false, "igrushka vyshla za predely kuchi: %s" % str(node.global_position))
			break
	print("[I] igrushka upala obratno v kuchu, kolichestvo igrushek = %d" % _count_toys())


func _press_play_again() -> void:
	var button: Button = _ui.get_node("Root/ResultPanel/Margin/VBox/PlayAgainButton")
	button.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().physics_frame
	_check(not _ui.get_node("Root/ResultPanel").visible, "panel rezultata dolzhna skrytsya posle Igrat snova")
	_check(_claw.controls_enabled == true, "upravlenie dolzhno vernutsya posle Igrat snova")
	_check(int(_claw.state) == STATE_IDLE, "posle Igrat snova kleshnya v IDLE")
	_check(is_equal_approx(_claw.position.x, 560.0), "posle Igrat snova kleshnya v HOME_X")
	_check(_count_claimed() == 0, "vyigrannye igrushki udalyayutsya iz lotka pered novym raundom")
	_check(_count_toys() == 28, "kucha popolnyaetsya do 28 igrushek, seychas %d" % _count_toys())
