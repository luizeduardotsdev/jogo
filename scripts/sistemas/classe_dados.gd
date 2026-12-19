class_name ClasseDados
extends RefCounted
## Parâmetros das classes.
##
## Regra de ouro: mesmo alcance, sensação diferente.
## O alcance (altura e distância do pulo, altura do pulo duplo e do pogo,
## distância do dash) é definido uma vez só, em ALCANCE. Cada classe muda
## apenas a escala de tempo e os efeitos colaterais. A mesma escala é aplicada
## à subida, à queda, à velocidade no ar e às janelas de tempo, então a
## trajetória no espaço é idêntica: o paladino faz o arco rápido e pesado,
## o mago faz o mesmo arco devagar e flutuante. O teste em
## tests/teste_alcance.tscn confere isso.

const TILE := 32.0
const CLASSES := ["paladino", "mago"]

const ALCANCE := {
	"altura_pulo": 112.0,        # 3,5 blocos
	"altura_pulo_duplo": 80.0,   # 2,5 blocos (total 6 blocos)
	"altura_pogo": 96.0,         # 3 blocos
	"distancia_dash": 128.0,     # 4 blocos
	"velocidade_base": 250.0,    # px/s com escala de tempo 1
	"tempo_subida_base": 0.30,   # s até o topo do pulo
	"tempo_queda_base": 0.36,    # s do topo até o chão
	"queda_maxima_base": 900.0,
	"coyote_base": 0.08,         # tolerância depois de sair da beirada
	"corte_pulo": 0.45,          # velocidade mantida ao soltar o pulo cedo
}

const DADOS := {
	"paladino": {
		"nome": "Paladino",
		"papel": "Tanque. Escudo com defesa e aparo, investida e martelo pra baixo.",
		"cor": Color(0.93, 0.78, 0.33),
		"cor_detalhe": Color(0.75, 0.8, 0.9),
		"escala_tempo": 1.0,       # sobe rápido e cai pesado
		"aceleracao_chao": 1500.0, # arranca e freia devagar: peso
		"vida": 140,
		"tamanho": Vector2(26, 44),
		"nome_pulo_duplo": "Salto de fé",
		"nome_dash": "Investida de escudo",
		"nome_pogo": "Martelo",
		"duracao_dash": 0.16,
	},
	"mago": {
		"nome": "Mago",
		"papel": "Controle. Feitiços com carga, congela inimigos, teleporte curto.",
		"cor": Color(0.45, 0.5, 0.95),
		"cor_detalhe": Color(0.75, 0.9, 1.0),
		"escala_tempo": 1.2,       # mesmo arco, mais flutuante
		"aceleracao_chao": 2800.0,
		"vida": 90,
		"tamanho": Vector2(24, 42),
		"nome_pulo_duplo": "Explosão arcana",
		"nome_dash": "Teleporte (blink)",
		"nome_pogo": "Orbe que quica",
		"duracao_dash": 0.0,       # instantâneo
	},
}


## Junta os dados da classe com os valores físicos calculados a partir do alcance.
static func parametros(classe: String) -> Dictionary:
	var d: Dictionary = DADOS[classe].duplicate()
	var k: float = d["escala_tempo"]
	var a := ALCANCE
	var t_subida: float = a["tempo_subida_base"] * k
	var t_queda: float = a["tempo_queda_base"] * k
	var h: float = a["altura_pulo"]
	d["gravidade_subida"] = 2.0 * h / (t_subida * t_subida)
	d["gravidade_queda"] = 2.0 * h / (t_queda * t_queda)
	d["vel_pulo"] = 2.0 * h / t_subida
	d["vel_pulo_duplo"] = sqrt(2.0 * d["gravidade_subida"] * a["altura_pulo_duplo"])
	d["vel_pogo"] = sqrt(2.0 * d["gravidade_subida"] * a["altura_pogo"])
	d["velocidade"] = a["velocidade_base"] / k
	d["aceleracao_ar"] = 3000.0 / (k * k)
	d["queda_maxima"] = a["queda_maxima_base"] / k
	d["coyote"] = a["coyote_base"] * k
	d["corte_pulo"] = a["corte_pulo"]
	d["distancia_dash"] = a["distancia_dash"]
	return d
