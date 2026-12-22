class_name SettingsMenu
extends PosterPanel
## Tela de configurações: aba de controles (trocar teclas) e aba de vídeo (qualidade, tela, FPS).

signal closed

var _waiting_action: StringName = &""
var _waiting_slot := -1
var _binding_buttons := {}  # "ação:slot" -> Button
var _hint: Label
var _mode_option: OptionButton
var _size_option: OptionButton
## Aviso de ação essencial sem tecla (só avisa; nunca troca as teclas do jogador).
var _missing: Label
## Ações sem as quais não dá para jogar.
const ESSENTIAL_ACTIONS: Array[StringName] = [&"jump", &"shoot", &"dash"]


func _ready() -> void:
	super()
	theme = UiTheme.build()
	custom_minimum_size = Vector2(1540, 940)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 10)
	add_child(layout)

	layout.add_child(UiTheme.page_header("Configurações", "Ajuste os controles, a imagem e a conexão."))

	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(tabs)
	tabs.add_child(_build_touch_tab() if Device.is_touch() else _build_controls_tab())
	tabs.add_child(_build_video_tab())
	tabs.add_child(_build_sound_tab())
	tabs.add_child(_build_network_tab())

	var back := Button.new()
	back.text = "Voltar"
	back.custom_minimum_size = Vector2(320, 0)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(close)
	layout.add_child(back)

	Settings.changed.connect(_refresh_bindings)
	Settings.changed.connect(_refresh_video)
	Settings.changed.connect(func() -> void:
		if is_inside_tree():
			UiTheme.apply_live(get_tree().root))


func open() -> void:
	show()
	_refresh_bindings()
	if not _binding_buttons.is_empty():
		(_binding_buttons.values()[0] as Button).grab_focus()


func close() -> void:
	_stop_waiting()
	hide()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _waiting_slot >= 0:
		_capture(event)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# --- Aba Controles ---------------------------------------------------------

func _build_touch_tab() -> Control:
	var tab := VBoxContainer.new()
	tab.name = "Controles"
	tab.add_theme_constant_override("separation", 22)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 14)
	tab.add_child(grid)
	_add_option(grid, "Analógico", ["Fixo", "Flutuante (nasce onde o dedo encosta)"], int(Settings.touch_floating_stick), &"touch_floating_stick")
	_add_option(grid, "Tamanho dos controles", Settings.TOUCH_SIZE_NAMES, Settings.touch_size_index, &"touch_size_index")
	_add_option(grid, "Transparência", Settings.TOUCH_OPACITY_NAMES, Settings.touch_opacity_index, &"touch_opacity_index")
	_add_toggle(grid, "Tiro automático nas lutas", Settings.touch_auto_shoot, &"touch_auto_shoot")
	_add_toggle(grid, "Vibrar ao levar dano", Settings.touch_vibration, &"touch_vibration")
	var move := Button.new()
	move.text = "Mudar posição dos controles"
	move.custom_minimum_size = Vector2(620, 0)
	move.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	move.pressed.connect(func() -> void:
		hide()
		var editor := TouchLayoutEditor.open(self)
		editor.closed.connect(func() -> void:
			show()
			move.grab_focus()))
	tab.add_child(move)
	var note := Label.new()
	note.text = "Analógico à esquerda: andar e mirar. À direita: PULAR, DASH, EX e MIRA (e TIRO, com o tiro automático\n" \
		+ "desligado). Segure EX para o especial. No mapa: ENTRAR e TROCAR. Dá para usar controle Bluetooth.\n" \
		+ "No iPhone pelo navegador o Safari não deixa vibrar."
	note.add_theme_font_size_override("font_size", UiTheme.body_size(24))
	note.add_theme_color_override("font_color", UiTheme.PAPER_INK_SOFT)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tab.add_child(note)
	return tab


func _build_controls_tab() -> Control:
	var tab := VBoxContainer.new()
	tab.name = "Controles"
	tab.add_theme_constant_override("separation", 12)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tab.add_child(scroll)

	var grid := GridContainer.new()
	grid.columns = 1 + Settings.SLOT_COUNT
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)

	for header in ["Ação", "Teclado 1", "Teclado 2", "Controle 1", "Controle 2"]:
		var label := Label.new()
		label.text = header
		label.add_theme_font_override("font", UiTheme.TITLE_FONT)
		label.add_theme_font_size_override("font_size", UiTheme.body_size(24))
		label.add_theme_color_override("font_color", UiTheme.PAPER_RED)
		grid.add_child(label)

	for action in Settings.REBINDABLE_ACTIONS:
		var name_label := Label.new()
		name_label.text = Settings.ACTION_NAMES[action]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", UiTheme.body_size(22))
		grid.add_child(name_label)
		for slot in Settings.SLOT_COUNT:
			var button := Button.new()
			button.custom_minimum_size = Vector2(230, 0)
			button.add_theme_font_size_override("font_size", UiTheme.body_size(20))
			button.clip_text = true
			button.pressed.connect(_start_waiting.bind(action, slot))
			button.gui_input.connect(_on_binding_gui_input.bind(action, slot))
			grid.add_child(button)
			_binding_buttons["%s:%d" % [action, slot]] = button

	var up_jumps := CheckButton.new()
	up_jumps.text = "Tecla \"Cima\" também pula (segure Travar mira para mirar para cima)"
	up_jumps.add_theme_font_size_override("font_size", UiTheme.body_size(23))
	up_jumps.button_pressed = Settings.up_jumps
	up_jumps.toggled.connect(func(on: bool) -> void:
		Settings.set_option(&"up_jumps", on)
		_refresh_bindings())
	tab.add_child(up_jumps)

	_missing = Label.new()
	_missing.add_theme_font_size_override("font_size", UiTheme.body_size(24))
	_missing.add_theme_color_override("font_color", UiTheme.PAPER_RED)
	_missing.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tab.add_child(_missing)

	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", UiTheme.body_size(24))
	tab.add_child(_hint)

	var reset := Button.new()
	reset.text = "Restaurar padrão"
	reset.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reset.pressed.connect(Settings.reset_bindings)
	tab.add_child(reset)
	return tab


func _refresh_bindings() -> void:
	if _binding_buttons.is_empty():
		return
	for action in Settings.REBINDABLE_ACTIONS:
		for slot in Settings.SLOT_COUNT:
			var button: Button = _binding_buttons["%s:%d" % [action, slot]]
			if action == _waiting_action and slot == _waiting_slot:
				button.text = "Aperte..."
			else:
				button.text = InputSerializer.display_name(Settings.get_binding(action, slot))
	if _waiting_slot >= 0:
		var device := "uma tecla" if Settings.is_keyboard_slot(_waiting_slot) else "um botão do controle"
		_hint.text = "Aperte %s para \"%s\". Esc cancela." % [device, Settings.ACTION_NAMES[_waiting_action]]
	else:
		_hint.text = "Clique num espaço e aperte a nova tecla. Botão direito do mouse apaga o espaço."
	_missing.text = _missing_text()
	_missing.visible = not _missing.text.is_empty()


func _start_waiting(action: StringName, slot: int) -> void:
	_waiting_action = action
	_waiting_slot = slot
	_refresh_bindings()


func _stop_waiting() -> void:
	_waiting_action = &""
	_waiting_slot = -1
	_refresh_bindings()


func _capture(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_ESCAPE:
			_stop_waiting()
		elif Settings.is_keyboard_slot(_waiting_slot):
			_finish_capture(event)
	elif event is InputEventJoypadButton and event.pressed:
		if not Settings.is_keyboard_slot(_waiting_slot):
			_finish_capture(event)
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		if not Settings.is_keyboard_slot(_waiting_slot):
			_finish_capture(event)


func _finish_capture(event: InputEvent) -> void:
	var action := _waiting_action
	var slot := _waiting_slot
	_waiting_action = &""
	_waiting_slot = -1
	Settings.set_binding(action, slot, InputSerializer.normalized(event))


func _on_binding_gui_input(event: InputEvent, action: StringName, slot: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		_stop_waiting()
		Settings.set_binding(action, slot, null)


# --- Aba Vídeo -------------------------------------------------------------

func _build_video_tab() -> Control:
	var grid := GridContainer.new()
	grid.name = "Vídeo"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 18)

	_add_option(grid, "Qualidade gráfica", Settings.QUALITY_NAMES, Settings.quality, &"quality")
	_add_option(grid, "Tamanho da interface", Settings.UI_SCALE_NAMES, Settings.ui_scale_index, &"ui_scale_index")
	if Device.has_window():
		_mode_option = _add_option(grid, "Modo de tela", Settings.WINDOW_MODE_NAMES, Settings.window_mode, &"window_mode")
		var sizes: Array = Settings.WINDOW_SIZES.map(func(s: Vector2i) -> String: return "%d × %d" % [s.x, s.y])
		_size_option = _add_option(grid, "Tamanho da janela", sizes, Settings.window_size_index, &"window_size_index")
		_refresh_video()
	var limits: Array = Settings.FPS_LIMITS.map(func(f: int) -> String: return "Sem limite" if f == 0 else str(f))
	_add_option(grid, "Limite de FPS", limits, Settings.fps_limit_index, &"fps_limit_index")
	_add_toggle(grid, "VSync (evita imagem rasgada)", Settings.vsync, &"vsync")
	_add_toggle(grid, "Mostrar FPS", Settings.show_fps, &"show_fps")
	_add_toggle(grid, "Tremor da tela nos golpes", Settings.screen_shake, &"screen_shake")

	var note := Label.new()
	note.text = "Qualidade: Baixa desliga o filtro de filme e partículas;\nMédia usa filtro leve; Alta liga tudo."
	note.add_theme_font_size_override("font_size", UiTheme.body_size(24))
	note.add_theme_color_override("font_color", UiTheme.PAPER_INK_SOFT)
	grid.add_child(note)
	return grid


## O crédito da música fica aqui porque a licença dela (CC BY) pede o nome do autor dentro do jogo.
func _build_sound_tab() -> Control:
	var grid := GridContainer.new()
	grid.name = "Som"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 18)

	_add_option(grid, "Música", Settings.VOLUME_NAMES, Settings.music_volume_index, &"music_volume_index")
	_add_option(grid, "Efeitos", Settings.VOLUME_NAMES, Settings.effects_volume_index, &"effects_volume_index")

	var note := Label.new()
	note.text = "Músicas: Kevin MacLeod (incompetech.com),\nlicença Creative Commons BY 4.0, adaptadas.\nEfeitos: autores do Freesound (CC0)."
	note.add_theme_font_size_override("font_size", UiTheme.body_size(24))
	note.add_theme_color_override("font_color", UiTheme.PAPER_INK_SOFT)
	grid.add_child(note)
	return grid


func _build_network_tab() -> Control:
	var grid := GridContainer.new()
	grid.name = "Rede"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 40)
	grid.add_theme_constant_override("v_separation", 18)

	_add_toggle(grid, "Mostrar ping na partida", Settings.show_ping, &"show_ping")

	var label := Label.new()
	label.text = "Simular internet ruim (teste)"
	grid.add_child(label)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(520, 0)
	for simulation in Network.SIMULATIONS:
		option.add_item(simulation[0])
	option.select(Network.simulation_index)
	option.item_selected.connect(func(index: int) -> void: Network.simulation_index = index)
	grid.add_child(option)

	var note := Label.new()
	note.text = "O simulador atrasa o que chega NESTE jogo, para ver no seu PC\ncomo fica jogando pela internet. Volta para \"Desligado\" ao fechar o jogo."
	note.add_theme_font_size_override("font_size", UiTheme.body_size(24))
	note.add_theme_color_override("font_color", UiTheme.PAPER_INK_SOFT)
	grid.add_child(note)
	return grid


## Modo de tela e tamanho sempre iguais ao que está valendo; o tamanho só vale (e só dá para mudar) em Janela.
func _refresh_video() -> void:
	if _mode_option == null:
		return
	_mode_option.select(Settings.window_mode)
	_size_option.select(Settings.window_size_index)
	var windowed := Settings.window_mode == Settings.WindowMode.WINDOWED
	_size_option.disabled = not windowed
	_size_option.tooltip_text = "" if windowed else "Só no modo Janela"


func _add_option(grid: GridContainer, text: String, items: Array, selected: int, property: StringName) -> OptionButton:
	var label := Label.new()
	label.text = text
	grid.add_child(label)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(420, 0)
	for item in items:
		option.add_item(item)
	option.select(selected)
	option.item_selected.connect(func(index: int) -> void: Settings.set_option(property, index))
	grid.add_child(option)
	return option


func _add_toggle(grid: GridContainer, text: String, value: bool, property: StringName) -> void:
	var label := Label.new()
	label.text = text
	grid.add_child(label)
	var toggle := CheckButton.new()
	toggle.button_pressed = value
	toggle.toggled.connect(func(on: bool) -> void: Settings.set_option(property, on))
	grid.add_child(toggle)


## "Atenção: ..." quando pular, atirar ou dash não têm tecla no teclado nem botão no controle
## (pular conta "Cima" quando a opção "Cima também pula" está ligada). Vazio se está tudo certo.
func _missing_text() -> String:
	var keyboard: Array[String] = []
	var joypad: Array[String] = []
	for action in ESSENTIAL_ACTIONS:
		var has_key := false
		var has_button := false
		for slot in Settings.SLOT_COUNT:
			if Settings.get_binding(action, slot) == null:
				continue
			if Settings.is_keyboard_slot(slot):
				has_key = true
			else:
				has_button = true
		if action == &"jump" and Settings.up_jumps:
			for slot in Settings.KEYBOARD_SLOTS:
				has_key = has_key or Settings.get_binding(&"move_up", slot) != null
		if not has_key:
			keyboard.append(Settings.ACTION_NAMES[action])
		if not has_button:
			joypad.append(Settings.ACTION_NAMES[action])
	var parts: Array[String] = []
	if not keyboard.is_empty():
		parts.append("sem tecla no teclado para %s" % ", ".join(keyboard))
	if not joypad.is_empty():
		parts.append("sem botão no controle para %s" % ", ".join(joypad))
	if parts.is_empty():
		return ""
	return "Atenção: %s (\"Restaurar padrão\" devolve as teclas)." % "; ".join(parts)

