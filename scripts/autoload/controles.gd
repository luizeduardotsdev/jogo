extends Node
## Registra os controles de teclado e de controle (gamepad) ao abrir o jogo.
## Ficam no código para que o protótipo funcione sem configurar nada no editor.

const TECLAS := {
	"esquerda": [KEY_A, KEY_LEFT],
	"direita": [KEY_D, KEY_RIGHT],
	"cima": [KEY_W, KEY_UP],
	"baixo": [KEY_S, KEY_DOWN],
	"pular": [KEY_SPACE, KEY_Z],
	"atacar": [KEY_J, KEY_X],
	"dash": [KEY_K, KEY_C, KEY_SHIFT],
	"defender": [KEY_L, KEY_V],
	"ajuda": [KEY_F1],
	"sair": [KEY_ESCAPE],
}

const BOTOES := {
	"esquerda": [JOY_BUTTON_DPAD_LEFT],
	"direita": [JOY_BUTTON_DPAD_RIGHT],
	"cima": [JOY_BUTTON_DPAD_UP],
	"baixo": [JOY_BUTTON_DPAD_DOWN],
	"pular": [JOY_BUTTON_A],
	"atacar": [JOY_BUTTON_X],
	"dash": [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_B],
	"defender": [JOY_BUTTON_LEFT_SHOULDER],
	"ajuda": [JOY_BUTTON_BACK],
	"sair": [JOY_BUTTON_START],
}

const EIXOS := {
	"esquerda": [JOY_AXIS_LEFT_X, -1.0],
	"direita": [JOY_AXIS_LEFT_X, 1.0],
	"cima": [JOY_AXIS_LEFT_Y, -1.0],
	"baixo": [JOY_AXIS_LEFT_Y, 1.0],
}


func _ready() -> void:
	for acao: String in TECLAS:
		if not InputMap.has_action(acao):
			InputMap.add_action(acao, 0.4)
		for tecla: Key in TECLAS[acao]:
			var ev := InputEventKey.new()
			ev.physical_keycode = tecla
			InputMap.action_add_event(acao, ev)
		for botao: JoyButton in BOTOES.get(acao, []):
			var evb := InputEventJoypadButton.new()
			evb.button_index = botao
			InputMap.action_add_event(acao, evb)
		if EIXOS.has(acao):
			var eva := InputEventJoypadMotion.new()
			eva.axis = EIXOS[acao][0]
			eva.axis_value = EIXOS[acao][1]
			InputMap.action_add_event(acao, eva)
