# Claw Machine (Claw Zone) — прототип для Android на Godot 4

2D-симулятор автомата с клешнёй с видом сбоку. Игрок двигает клешню по рельсе, опускает её, пытается вытащить мягкую игрушку и получить приз в лоток. Шанс выигрыша жёстко зашит в код: **1 к 10**, независимо от физики.

| Старт | Победа | Срыв |
|---|---|---|
| ![Старт](docs/start.png) | ![Победа](docs/win.png) | ![Срыв](docs/lose.png) |

Скриншоты сделаны на реальном устройстве (1080×2340, release APK).

## Что реализовано

- Клешня ездит по рельсе: экранные стрелки `TouchScreenButton`, свайп по игровому полю (`InputEventScreenDrag`), стрелки клавиатуры на десктопе. Движение плавное (`move_toward`), у краёв рельсы скорость снижается.
- Кнопка «Опустить» (`TouchScreenButton`) запускает полный цикл захвата.
- Конечный автомат `enum State` + `match` в `_physics_process`: `IDLE`, `MOVING`, `DESCENDING`, `GRABBING`, `ASCENDING`, `RETURNING`, `RELEASING`.
- Шанс 1:10 и фиксация результата в `GameManager` (Autoload).
- 28 мягких игрушек (`RigidBody2D` + круглая `CollisionShape2D`, 5 видов) физически лежат кучей, падают и взаимодействуют.
- Стены, дно и разделитель шахты приза — `StaticBody2D`. Шахта слева — лоток выдачи.
- Победа: игрушка доставляется к клешне, клешня едет к шахте, разжимается, игрушка падает в лоток.
- Поражение: на середине подъёма клешня дёргается (`Tween`-shake), разжимается, игрушка с вращением падает обратно в кучу.
- Счётчик призов, итоговая панель после каждого раунда, кнопка «Играть снова», пополнение кучи до 28 игрушек.
- Звуки `AudioStreamPlayer`: мотор (зацикленный WAV), захват, падение, победа. При потере фокуса приложения плееры ставятся на паузу (`NOTIFICATION_APPLICATION_FOCUS_OUT`).
- Портретная ориентация 1080×1920, `stretch/mode = canvas_items`, `stretch/aspect = keep`, рендер GL Compatibility.

## Структура проекта

```
res://
├── scenes/
│   ├── Main.tscn            # фон, рельса, стены, Claw, Toys, UI
│   ├── Claw.tscn            # клешня, верёвка, Area2D захвата, звуки
│   ├── Toy.tscn             # RigidBody2D игрушки
│   └── UI.tscn              # HUD, TouchScreenButton, итоговая панель
├── scripts/
│   ├── Main.gd              # раскладка кучи, пополнение, связка UI ↔ клешня
│   ├── ClawController.gd    # FSM, движение, захват, доставка, звук
│   ├── GameManager.gd       # Autoload: шанс 1:10, сигналы, счёт
│   ├── Toy.gd               # захват/освобождение, следование за HoldPoint
│   └── UI.gd                # кнопки, счёт, итоговый экран
├── assets/
│   ├── sprites/             # SVG-графика (фон, клешня, игрушки, кнопки)
│   └── sounds/              # WAV: motor_loop, grab, fall, win
├── tests/
│   ├── TestRunner.tscn/.gd       # тесты логики GameManager
│   └── IntegrationTest.tscn/.gd  # прогон победы и поражения в реальной сцене
├── docs/                    # скриншоты с устройства
├── build/                   # APK (не экспортируется и не коммитится)
├── export_presets.cfg       # пресет Android
├── project.godot
└── icon.svg
```

## Шанс 1 к 10 — как это устроено

В `scripts/GameManager.gd`, метод `resolve_attempt(has_toy)`, вызывается **один раз за раунд в момент смыкания клешни**:

```gdscript
var roll: int = randi_range(1, 10)
var is_win: bool = (roll == 1) and has_toy
round_won = is_win
```

- `round_won` хранится до конца раунда; `finish_round()` уже не пересчитывает результат и эмитит `round_finished(is_win)`, `win` или `lose`.
- Если под клешнёй не оказалось игрушки (`has_toy == false`), выигрыш невозможен, даже если выпала единица. Бросок при этом всё равно расходуется.
- Физика влияет только на то, какая игрушка окажется в зоне захвата, но не на успех. Подкрутить физику или найти баг, меняющий шанс, нельзя.
- Не используй физику для определения «успеха» захвата. Шанс 1 к 10 — исключительно математический (`randi_range(1, 10) == 1`). Значение `is_win` фиксируется в момент смыкания клешни и хранится до конца раунда.

### Конечный автомат

```
IDLE ⇄ MOVING                  — игрок двигает клешню по рельсе
        │ «Опустить»
        ▼
   DESCENDING ──► GRABBING ──► ASCENDING ──► RETURNING ──► RELEASING ──► IDLE   (победа)
                      │             │
                      │             └─ на 42% подъёма: shake, разжим, игрушка падает
                      └─ если игрушки нет: подъём пустой, RETURNING к центру ──► IDLE (мимо)
```

- Смыкание и разжимание пальцев — `Tween` (`TRANS_BACK`).
- Захват игрушки: `Toy.attach_to(HoldPoint)` — `gravity_scale = 0`, `freeze = true`, коллизии отключаются, игрушка следует за `HoldPoint` в `_physics_process`.
- Освобождение: `Toy.release_from_hold(velocity, spin)` возвращает гравитацию и коллизии, задаёт скорость и вращение.
- Во время раунда нижние кнопки затемняются и не реагируют; после итога раунда открывается панель с кнопкой «Играть снова».

## Запуск в редакторе

1. Открыть `project.godot` в Godot 4.4 (проект создан и проверен на **4.4.stable**; требование «4.2 или новее» выполнено).
2. F5. На десктопе работают стрелки клавиатуры, свайп мышью (включён `emulate_touch_from_mouse`) и экранные кнопки.
3. На Android управление сенсорное.

## Тесты

Обе команды выполняются из папки проекта (подставьте свой путь к Godot, если он не в `PATH`).

```bash
# 1. Логика шанса, сигналы, счёт, защита от повторного finish_round
godot --headless --path . res://tests/TestRunner.tscn

# 2. Реальная сцена Main: детерминированная победа и детерминированное поражение
#    (~20 секунд реального времени)
godot --headless --path . res://tests/IntegrationTest.tscn
```

Фактические результаты на этой машине (Godot 4.4.stable):

```
[1] randi_range(1, 10) x 1000: edinic = 106 (ozhidaem ~100)
[2] 10000 raundov c igrushkoy: pobed = 1075 (10.75%), porazheniy = 8925
[3] 500 popytok bez igrushki: pobed = 0 (dolzhno 0)
[4] fiksatsiya rezultata i zashchita ot povtornogo finish_round: ok
=== ITOG: 2114 proverok, 0 oshibok ===
```

Интеграционный тест:

```
[I] win_seed=2 lose_seed=1, toys=28
[I] --- Pobednyy raund ---
[I] win: frames=357 states=[2, 3, 4, 5, 6, 0]
[I] priz v lotke: x=152.0 y=1669.1
[I] --- Proigryshnyy raund ---
[I] lose: frames=266 states=[2, 3, 4, 5, 0]
[I] igrushka upala obratno v kuchu, kolichestvo igrushek = 28
=== INTEGRATION: 43 proverki, 0 oshibok ===
```

Как тест делает победу/поражение детерминированными: перед стартом раунда выставляется `seed`, при котором единственный за раунд `randi_range(1, 10)` в `resolve_attempt` даёт `1` (победа) или не `1` (поражение). В игровом коде никаких «тестовых» переключателей нет.

## Сборка Android

### Что настроено в проекте

- `project.godot`:
  - `display/window/size/viewport_width=1080`, `viewport_height=1920`;
  - `stretch/mode="canvas_items"`, `stretch/aspect="keep"`;
  - `window/handheld/orientation=1` — портрет (в Godot 4 ориентация Android задаётся здесь, а не отдельным полем экспорта);
  - `renderer/rendering_method="gl_compatibility"` и `.mobile="gl_compatibility"`;
  - `icon="res://icon.svg"`.
- `export_presets.cfg`:
  - пресет `Android`, пакет `com.clawzone.machine`, имя `Claw Machine`;
  - архитектура `arm64-v8a`, `gradle_build/use_gradle_build=false` (сборка из готового шаблона экспорта);
  - `screen/immersive_mode=true`, `package/signed=true`;
  - `exclude_filter="tests/*,build/*,docs/*"` — тесты, скриншоты и артефакты в APK не попадают;
  - иконка берётся из `res://icon.svg` (резолвится в mipmap-ресурсы всех плотностей);
  - поля `keystore/*` намеренно пустые: debug-сборка использует debug-keystore из Editor Settings, для release нужно указать свой ключ.

### Требования к окружению

- Godot 4.4 + установленные Export Templates для Android (`.tpz`).
- Android SDK: `platform-tools`, `build-tools` (использованы 34.0.0), `platforms/android-3x`.
- JDK 17 или новее (в проверке работал JDK 21).
- `Editor Settings → Export → Android`: пути к `adb`, `android_sdk_path`, `java_sdk_path`, `debug_keystore` (или те же пути в переменных окружения).

### Команды

```bash
# Debug APK (подписывается debug-ключом из Editor Settings)
godot --headless --path . --export-debug "Android" build/claw-machine-debug.apk

# Release APK: сначала заполнить keystore/release, keystore/release_user,
# keystore/release_password в export_presets.cfg (или в Export → Android)
godot --headless --path . --export-release "Android" build/claw-machine-release.apk
```

Готовые файлы уже лежат в `build/`:

- `build/claw-machine-debug.apk` — 27,9 МБ;
- `build/claw-machine-release.apk` — 26,4 МБ.

Release APK из `build/` подписан локальным тестовым ключом. Ключ и пароль в репозитории не хранятся; **для публикации создайте собственный keystore** и пересоберите APK.

### Установка на устройство

```bash
adb devices
adb install --no-incremental -r build/claw-machine-debug.apk
adb logcat -s godot
```

На Xiaomi/Redmi с MIUI при `adb install` всплывает окно «Установка через USB» с кнопками «Установить» и «Запретить (10)»: нужно успеть нажать «Установить» (в Developer options должны быть включены «Отладка по USB» и «Установка через USB»). Без нажатия установка завершается ошибкой `INSTALL_FAILED_USER_RESTRICTED`.

## Проверка на реальном устройстве

Устройство: `M2010J19CG` (Redmi 9T), Android 12 / MIUI 14, экран 1080×2340, Adreno 610, Android SDK build-tools 34.0.0, JDK 21.

Что проверено на release APK:

- **Установка и запуск**: APK устанавливается и стартует, в logcat нет `FATAL EXCEPTION`, `SCRIPT ERROR` и `ANR`.
- **Ориентация и масштаб**: портрет, контент 1080×1920 отмасштабирован без растяжения и отцентрирован; на экране 20:9 сверху и снизу остаются поля по 210 px (следствие `Aspect = keep`, как требуется в задании).
- **Касания**:
  - удержание экранной стрелки `→` сдвигает клешню к правому краю рельсы;
  - свайп по игровому полю влево сдвигает клешню влево;
  - кнопка «Опустить» запускает раунд, кнопка «Играть снова» возвращает управление и клешню в центр.
- **25 раундов подряд на release APK** (автоматические тапы по кнопкам, победа определялась по жёлтому заголовку «ПОБЕДА!» на скриншоте):
  - победы: **4** (16%);
  - срывы с игрушкой: **21** (84%);
  - промахи без игрушки: **0**;
  - вылетов и ошибок в logcat: **0**.
  - Для 25 попыток при вероятности 0,1 ожидание — 2,5 победы; 4 победы укладываются в обычный разброс. Более точная оценка — в тесте на 10 000 раундов: 1075 побед (10,75%).
- **Стабильность кучи**: после 25 раундов игрушки не «взрываются», не застревают в стенах; выигранные удаляются из лотка, куча пополняется до 28.
- **Память**: после 25 раундов процесс жив, PSS ~210 МБ (включая ~87 МБ графики), утечек в логах не зафиксировано.

### Важное замечание про FPS на тестовом телефоне

На этом экземпляре Redmi 9T / MIUI 14 **любая сцена Godot** идёт ровно 30 FPS: замер на пустой сцене дал 29,9–30,1 FPS и для GL Compatibility, и для Vulkan Mobile; `Engine.max_fps = 60` и `Engine.max_fps = 0` картину не меняют, `max_fps`/`refresh` в окружении — 60 Гц / 0. Полная игровая сцена и раунд с анимациями показывают те же **30,0 FPS** (среднее 33,3 мс), то есть сама игра не добавляет просадок относительно пустой сцены. Похоже на ограничение прошивки/драйвера (MIUI Game Turbo / power saving), а не на узкое место игры. **Достижение 60 FPS на этом конкретном телефоне не подтверждено**; проверьте на другом устройстве или через Remote Debug → Profiler/Monitors.

### Что не проверялось

- Звук на слух (в окружении нет возможности прослушать динамик телефона): WAV-файлы сгенерированы, плееры подключены, ошибок аудио в logcat нет; пауза по `NOTIFICATION_APPLICATION_FOCUS_OUT` реализована в коде.
- Пауза звука при сворачивании приложения инструментально (по логам) не снималась.
- Экспорт AAB / Gradle-сборка и iOS/Web не настраивались — только APK под Android.

## Ограничения прототипа

- Счёт не сохраняется между запусками приложения.
- Нет мини-игры «сила захвата» и дополнительных режимов — только чистый шанс 1:10.
- Графика и звуки — процедурные заглушки (SVG и синтезированные WAV), лицензионно чистые; при желании заменяются файлами в `assets/` без изменения кода.
- `Aspect = keep` даёт поля на экранах выше 16:9; если нужно заполнять весь экран 20:9, поменяйте на `expand` и пересчитайте координаты UI.
- Release-ключ в репозиторий не входит; APK в `build/` подписан тестовым ключом.
