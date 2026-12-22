extends Node
## Configurações do jogador (controles e vídeo), salvas em user://settings.cfg.
## Fica carregado o jogo todo (autoload "Settings").

signal changed

enum Quality { LOW, MEDIUM, HIGH }
enum WindowMode { WINDOWED, BORDERLESS, FULLSCREEN }

const PATH := "user://settings.cfg"

## Ações que o jogador pode trocar de tecla, na ordem em que aparecem no menu.
const REBINDABLE_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_up", &"move_down",
	&"jump", &"shoot", &"dash", &"lock_aim", &"special",
]
const ACTION_NAMES := {
	&"move_left": "Esquerda",
	&"move_right": "Direita",
	&"move_up": "Cima / mirar para cima",
	&"move_down": "Baixo / mirar para baixo",
	&"jump": "Pular",
	&"shoot": "Atirar",
	&"dash": "Dash",
	&"lock_aim": "Travar mira",
	&"special": "Especial (Tiro EX / Grande Número)",
}
## Cada ação tem 2 espaços para teclado e 2 para controle.
const KEYBOARD_SLOTS: Array[int] = [0, 1]
const JOYPAD_SLOTS: Array[int] = [2, 3]
const SLOT_COUNT := 4

const QUALITY_NAMES := ["Baixa", "Média", "Alta"]
const WINDOW_MODE_NAMES := ["Janela", "Tela cheia (sem borda)", "Tela cheia (exclusiva)"]
const WINDOW_SIZES: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080)]
const FPS_LIMITS: Array[int] = [30, 60, 120, 144, 0]
## Celular: tamanho dos controles de toque (multiplica o raio) e quanto eles aparecem (multiplica o alfa).
const TOUCH_SIZE_NAMES := ["Pequeno", "Normal", "Grande", "Enorme"]
const TOUCH_SIZES: Array[float] = [0.8, 1.0, 1.2, 1.4]
## Tamanho da interface (menus e textos), ver UiTheme.ui_scale.
const UI_SCALE_NAMES := ["Normal", "Grande", "Enorme"]
const UI_SCALES: Array[float] = [1.0, 1.2, 1.4]
## Volume da música e dos efeitos (o primeiro desliga), ver Sound.
const VOLUME_NAMES := ["Desligado", "20%", "40%", "60%", "80%", "100%"]
const TOUCH_OPACITY_NAMES := ["Leve", "Normal", "Forte"]
const TOUCH_OPACITIES: Array[float] = [0.55, 1.0, 1.4]

var quality := Quality.HIGH
var window_mode := WindowMode.WINDOWED
var window_size_index := 0
var vsync := false
var fps_limit_index := 4
var show_fps := false
var music_volume_index := 4
var effects_volume_index := 5
## Tremor da tela nos golpes (dá para desligar: incomoda algumas pessoas).
var screen_shake := true
## Teclado: a tecla de "cima" também pula (travando a mira, ela mira para cima).
var up_jumps := true
## Mostrar o ping até o parceiro durante a partida online.
var show_ping := true
## Celular (pedidos do usuário em 19/10/2026): analógico flutuante (nasce onde o dedo encosta na metade esquerda)
## em vez de fixo, tamanho, transparência, tiro automático, vibração ao levar dano e posição de cada controle.
var ui_scale_index := 0
var touch_floating_stick := false
var touch_size_index := 1
var touch_opacity_index := 1
var touch_auto_shoot := true
var touch_vibration := true
## Controle -> posição escolhida no editor, em fração da tela (0 a 1). Vazio: posições padrão.
var touch_layout := {}
## Já mostrou o aviso de "Adicionar à Tela de Início" no Safari do iPhone (só na primeira vez, pedido de 19/10/2026).
var home_screen_tip_seen := false
## Último IP digitado em "Entrar na partida".
var last_join_address := "127.0.0.1"

## Aplicando o modo de tela agora (as mudanças de tamanho da janela vêm daqui, não de fora).
var _applying := false
## action -> Array de SLOT_COUNT eventos (ou null).
var _bindings := {}
var _default_bindings := {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_default_bindings = _read_bindings_from_input_map()
	_bindings = _duplicate_bindings(_default_bindings)
	if Device.is_touch():
		quality = Quality.MEDIUM
		fps_limit_index = 1
		vsync = true
	_load()
	_apply_bindings()
	apply_video()
	if Device.has_window():
		get_window().size_changed.connect(_sync_from_window)


# --- Controles -------------------------------------------------------------

func get_binding(action: StringName, slot: int) -> InputEvent:
	return _bindings[action][slot]


## Troca a tecla de um espaço. Se a tecla já era usada em outra ação, ela sai de lá.
func set_binding(action: StringName, slot: int, event: InputEvent) -> void:
	if event != null:
		for other_action in REBINDABLE_ACTIONS:
			for other_slot in SLOT_COUNT:
				var existing: InputEvent = _bindings[other_action][other_slot]
				if existing != null and _same_input(existing, event):
					_bindings[other_action][other_slot] = null
	_bindings[action][slot] = event
	_apply_bindings()
	_save()
	changed.emit()


func reset_bindings() -> void:
	_bindings = _duplicate_bindings(_default_bindings)
	_apply_bindings()
	_save()
	changed.emit()


static func is_keyboard_slot(slot: int) -> bool:
	return slot in KEYBOARD_SLOTS


func _read_bindings_from_input_map() -> Dictionary:
	var result := {}
	for action in REBINDABLE_ACTIONS:
		var slots: Array = []
		slots.resize(SLOT_COUNT)
		var keyboard_index := 0
		var joypad_index := 0
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and keyboard_index < KEYBOARD_SLOTS.size():
				slots[KEYBOARD_SLOTS[keyboard_index]] = event
				keyboard_index += 1
			elif (event is InputEventJoypadButton or event is InputEventJoypadMotion) \
					and joypad_index < JOYPAD_SLOTS.size():
				slots[JOYPAD_SLOTS[joypad_index]] = event
				joypad_index += 1
		result[action] = slots
	return result


func _apply_bindings() -> void:
	for action in REBINDABLE_ACTIONS:
		InputMap.action_erase_events(action)
		for event in _bindings[action]:
			if event != null:
				InputMap.action_add_event(action, event)


static func _duplicate_bindings(source: Dictionary) -> Dictionary:
	var copy := {}
	for action in source:
		copy[action] = source[action].duplicate()
	return copy


static func _same_input(a: InputEvent, b: InputEvent) -> bool:
	if a is InputEventKey and b is InputEventKey:
		return a.physical_keycode == b.physical_keycode
	if a is InputEventJoypadButton and b is InputEventJoypadButton:
		return a.button_index == b.button_index
	if a is InputEventJoypadMotion and b is InputEventJoypadMotion:
		return a.axis == b.axis and signf(a.axis_value) == signf(b.axis_value)
	return false


# --- Vídeo -----------------------------------------------------------------

func set_option(property: StringName, value: Variant) -> void:
	# Lista de duas escolhas para uma opção liga/desliga (ex.: analógico Fixo/Flutuante) chega como 0 ou 1.
	if get(property) is bool:
		value = bool(value)
	set(property, value)
	apply_video()
	_save()
	changed.emit()


func apply_video() -> void:
	if not Device.has_window():
		Engine.max_fps = FPS_LIMITS[fps_limit_index]
		return
	var window := get_window()
	DisplayServer.window_set_vsync_mode(
			DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_LIMITS[fps_limit_index]
	_applying = true
	match window_mode:
		WindowMode.WINDOWED:
			var was_fullscreen := window.mode != Window.MODE_WINDOWED
			window.mode = Window.MODE_WINDOWED
			# Saindo da tela cheia, o Windows leva um ou dois quadros para trocar de modo e ignora o tamanho
			# pedido antes disso: a janela ficava do tamanho da tela com o menu dizendo "Janela".
			if was_fullscreen and is_inside_tree():
				await get_tree().process_frame
				await get_tree().process_frame
			window.size = WINDOW_SIZES[window_size_index]
			window.move_to_center()
		WindowMode.BORDERLESS:
			window.mode = Window.MODE_FULLSCREEN
		WindowMode.FULLSCREEN:
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
	_applying = false


## A janela mudou por fora (Windows, atalho do sistema): o menu passa a mostrar o modo de verdade e salva.
func _sync_from_window() -> void:
	if _applying:
		return
	var actual := window_mode
	match get_window().mode:
		Window.MODE_FULLSCREEN:
			actual = WindowMode.BORDERLESS
		Window.MODE_EXCLUSIVE_FULLSCREEN:
			actual = WindowMode.FULLSCREEN
		Window.MODE_WINDOWED, Window.MODE_MAXIMIZED:
			actual = WindowMode.WINDOWED
	if actual != window_mode:
		window_mode = actual
		_save()
		changed.emit()


## Posições escolhidas no editor de controles (vazio volta ao padrão).
func set_touch_layout(layout: Dictionary) -> void:
	touch_layout = layout.duplicate()
	_save()
	changed.emit()


## O aviso de "Adicionar à Tela de Início" foi visto: não aparece de novo.
func mark_home_screen_tip_seen() -> void:
	home_screen_tip_seen = true
	_save()


# --- Arquivo ---------------------------------------------------------------

func _save() -> void:
	var file := ConfigFile.new()
	file.set_value("video", "quality", quality)
	file.set_value("video", "window_mode", window_mode)
	file.set_value("video", "window_size_index", window_size_index)
	file.set_value("video", "vsync", vsync)
	file.set_value("video", "fps_limit_index", fps_limit_index)
	file.set_value("video", "show_fps", show_fps)
	file.set_value("video", "screen_shake", screen_shake)
	file.set_value("sound", "music_volume_index", music_volume_index)
	file.set_value("sound", "effects_volume_index", effects_volume_index)
	file.set_value("controls", "up_jumps", up_jumps)
	file.set_value("network", "last_join_address", last_join_address)
	file.set_value("network", "show_ping", show_ping)
	file.set_value("web", "home_screen_tip_seen", home_screen_tip_seen)
	file.set_value("video", "ui_scale_index", ui_scale_index)
	file.set_value("touch", "floating_stick", touch_floating_stick)
	file.set_value("touch", "size_index", touch_size_index)
	file.set_value("touch", "opacity_index", touch_opacity_index)
	file.set_value("touch", "auto_shoot", touch_auto_shoot)
	file.set_value("touch", "vibration", touch_vibration)
	file.set_value("touch", "layout", touch_layout)
	for action in REBINDABLE_ACTIONS:
		var saved: Array = []
		for event in _bindings[action]:
			saved.append(InputSerializer.to_dict(event))
		file.set_value("controls", action, saved)
	file.save(PATH)


func _load() -> void:
	var file := ConfigFile.new()
	if file.load(PATH) != OK:
		return
	quality = clampi(file.get_value("video", "quality", quality), 0, QUALITY_NAMES.size() - 1)
	window_mode = clampi(file.get_value("video", "window_mode", window_mode), 0, WINDOW_MODE_NAMES.size() - 1)
	window_size_index = clampi(file.get_value("video", "window_size_index", window_size_index), 0, WINDOW_SIZES.size() - 1)
	vsync = file.get_value("video", "vsync", vsync)
	fps_limit_index = clampi(file.get_value("video", "fps_limit_index", fps_limit_index), 0, FPS_LIMITS.size() - 1)
	show_fps = file.get_value("video", "show_fps", show_fps)
	screen_shake = file.get_value("video", "screen_shake", screen_shake)
	music_volume_index = clampi(file.get_value("sound", "music_volume_index", music_volume_index), 0, VOLUME_NAMES.size() - 1)
	effects_volume_index = clampi(file.get_value("sound", "effects_volume_index", effects_volume_index), 0, VOLUME_NAMES.size() - 1)
	up_jumps = file.get_value("controls", "up_jumps", up_jumps)
	last_join_address = file.get_value("network", "last_join_address", last_join_address)
	show_ping = file.get_value("network", "show_ping", show_ping)
	home_screen_tip_seen = file.get_value("web", "home_screen_tip_seen", home_screen_tip_seen)
	ui_scale_index = clampi(file.get_value("video", "ui_scale_index", ui_scale_index), 0, UI_SCALES.size() - 1)
	touch_floating_stick = file.get_value("touch", "floating_stick", touch_floating_stick)
	touch_size_index = clampi(file.get_value("touch", "size_index", touch_size_index), 0, TOUCH_SIZES.size() - 1)
	touch_opacity_index = clampi(file.get_value("touch", "opacity_index", touch_opacity_index), 0, TOUCH_OPACITIES.size() - 1)
	touch_auto_shoot = file.get_value("touch", "auto_shoot", touch_auto_shoot)
	touch_vibration = file.get_value("touch", "vibration", touch_vibration)
	var layout = file.get_value("touch", "layout", {})
	touch_layout = layout if layout is Dictionary else {}
	for action in REBINDABLE_ACTIONS:
		var saved: Array = file.get_value("controls", action, [])
		if saved.size() != SLOT_COUNT:
			continue
		for slot in SLOT_COUNT:
			_bindings[action][slot] = InputSerializer.from_dict(saved[slot])

