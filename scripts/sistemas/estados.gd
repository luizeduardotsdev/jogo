class_name Estados
extends RefCounted
## Sistema de estados com aplicação e detonação.
##
## Um golpe pode APLICAR um estado (ex.: a lança de gelo aplica Congelado) e
## pode DETONAR estados que o alvo já tem, se tiver uma das etiquetas
## (tags) de detonação (ex.: "impacto"). Não existe código de combo por
## combo: para adicionar um estado novo basta uma entrada em DEFINICOES e
## outra em RESULTADOS. Quem decide tudo isso é o host.
##
## Etiquetas de golpe usadas no protótipo:
##   "impacto"  -> investida do paladino, martelo, orbe do mago, lascas
##   "corte"    -> espada do paladino
##   "magia"    -> raio arcano e lança de gelo

const DEFINICOES := {
	"congelado": {
		"nome": "Congelado",
		"duracao": 4.0,
		"duracao_chefe": 1.8,
		## Depois de descongelar, o chefe fica imune por um tempo.
		"resistencia_chefe": 5.0,
		"detonadores": ["impacto"],
		"resultado": "estilhaco",
		"cor": Color(0.55, 0.88, 1.0),
		"imobiliza": true,
	},
	# Próximos estados do documento de design (ainda não usados):
	# "queimando", "marcado", "amaldicoado", "preso", "atordoado".
}

const RESULTADOS := {
	"estilhaco": {
		"nome": "Estilhaço!",
		"dano": 45,
		"dano_chefe": 70,
		"raio": 160.0,
		"dano_lascas": 20,
		## As lascas também são "impacto": estilhaçam outros congelados em cadeia.
		"tags_lascas": ["impacto"],
		"cor": Color(0.6, 0.92, 1.0),
		"som": "estilhaco",
		"pausa": 0.12,
	},
}


static func detona(estado: String, tags: Array) -> bool:
	var def: Dictionary = DEFINICOES.get(estado, {})
	for t: String in def.get("detonadores", []):
		if tags.has(t):
			return true
	return false


static func cor(estado: String) -> Color:
	var def: Dictionary = DEFINICOES.get(estado, {})
	return def.get("cor", Color.WHITE)


## Converte os estados ativos num número (bits) para mandar pela rede.
static func para_bits(estados: Dictionary) -> int:
	var bits := 0
	var i := 0
	for nome: String in DEFINICOES:
		if estados.has(nome):
			bits |= 1 << i
		i += 1
	return bits


static func de_bits(bits: int) -> Array[String]:
	var lista: Array[String] = []
	var i := 0
	for nome: String in DEFINICOES:
		if bits & (1 << i):
			lista.append(nome)
		i += 1
	return lista
