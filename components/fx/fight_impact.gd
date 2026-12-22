class_name FightImpact
extends Node
## Peso dos golpes: tremor de tela e a "congelada" de uma fração de segundo. Basta pôr este nó na cena da luta;
## sem ele, os pedidos não fazem nada.
## Só mexe no que este PC mostra. A congelada para o corpo de quem levou o golpe, nunca o relógio do jogo:
## os ataques continuam andando igual nos dois PCs e a música não sai do compasso.

## Tremores juntos não passam disto (pixels).
const MAX_SHAKE := 16.0

static var _current: FightImpact

var _strength := 0.0
var _duration := 1.0
var _left := 0.0
var _clock := 0.0


## Tremor de `strength` pixels que some em `seconds`. O mais forte vence; não soma.
static func shake(strength: float, seconds: float) -> void:
	if _current != null and Settings.screen_shake:
		_current._start(strength, seconds)


## Para o corpo de um jogador por um instante, no golpe ou no parry.
static func freeze(player: Player, seconds: float) -> void:
	if _current != null:
		player.freeze(seconds)


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null
	_apply(Vector2.ZERO, 0.0)


func current_strength() -> float:
	return _strength * pow(clampf(_left / _duration, 0.0, 1.0), 1.5)


func _start(strength: float, seconds: float) -> void:
	if strength < current_strength():
		return
	_strength = minf(strength, MAX_SHAKE)
	_duration = maxf(seconds, 0.01)
	_left = _duration


func _process(delta: float) -> void:
	if _left <= 0.0:
		return
	_left = maxf(_left - delta, 0.0)
	_clock += delta
	var amount := current_strength()
	# Duas ondas de ritmos diferentes por eixo: parece solto, sem saltos entre um quadro e outro.
	var offset := Vector2(sin(_clock * 71.0) * 0.6 + sin(_clock * 113.0) * 0.4,
		sin(_clock * 83.0 + 1.3) * 0.6 + sin(_clock * 127.0) * 0.4) * amount
	_apply(offset, amount)


func _apply(offset: Vector2, amount: float) -> void:
	var viewport := get_viewport()
	if viewport == null:
		return
	var camera := viewport.get_camera_2d()
	if camera != null:
		camera.offset = offset
		return
	# Arena sem câmera: mexe na tela inteira, com um zoom mínimo para a borda do cenário não aparecer.
	var center := viewport.get_visible_rect().size * 0.5
	var zoom := 1.0 + amount / center.y
	viewport.canvas_transform = Transform2D(0.0, Vector2.ONE * zoom, 0.0, center - center * zoom + offset)
