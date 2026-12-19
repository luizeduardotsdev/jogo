class_name Projetil
extends Node2D
## Projéteis e ataques que se movem (feitiços, pedras, ondas de choque).
## Todos os computadores simulam o movimento para desenhar, mas só o host
## decide se acertou alguém.

const TIPOS := {
	"raio": {
		"tamanho": Vector2(16, 8), "velocidade": 640.0, "dano": 9, "tags": ["magia"],
		"estado": "", "alvo": "inimigos", "cor": Color(0.8, 0.55, 1.0), "duracao": 0.9,
	},
	"gelo": {
		"tamanho": Vector2(26, 10), "velocidade": 520.0, "dano": 14, "tags": ["magia"],
		"estado": "congelado", "alvo": "inimigos", "cor": Color(0.6, 0.92, 1.0), "duracao": 1.2,
	},
	"pedra": {
		"tamanho": Vector2(30, 30), "velocidade": 760.0, "dano": 18, "tags": [],
		"estado": "", "alvo": "jogadores", "cor": Color(0.55, 0.5, 0.45), "duracao": 3.0,
		"atraso": 0.8, "quebra_no_chao": true,
	},
	"onda": {
		"tamanho": Vector2(24, 32), "velocidade": 360.0, "dano": 20, "tags": [],
		"estado": "", "alvo": "jogadores", "cor": Color(1.0, 0.6, 0.25), "duracao": 4.0,
	},
}

var jogo: Node
var id := ""
var tipo := "raio"
var dados: Dictionary
var direcao := Vector2.RIGHT
var dono := 0
var tempo := 0.0
var atraso := 0.0
var _corpo: Polygon2D
var _aviso: Polygon2D
var _acertados := {}


func configurar(t: String, pos: Vector2, dir: Vector2, d: int, ident: String) -> void:
	tipo = t
	dados = TIPOS[t]
	global_position = pos
	direcao = dir.normalized()
	dono = d
	id = ident
	name = "P" + ident
	tempo = dados["duracao"]
	atraso = dados.get("atraso", 0.0)
	var tam: Vector2 = dados["tamanho"]
	_corpo = Polygon2D.new()
	_corpo.polygon = Efeitos.retangulo_poligono(tam)
	_corpo.color = dados["cor"]
	_corpo.rotation = direcao.angle() if tipo in ["raio", "gelo"] else 0.0
	add_child(_corpo)
	if atraso > 0.0:
		# Aviso: uma coluna fraca mostrando onde a pedra vai cair.
		_aviso = Polygon2D.new()
		_aviso.polygon = Efeitos.retangulo_poligono(Vector2(tam.x, 600), Vector2(0, 300))
		_aviso.color = Color(1, 0.5, 0.2, 0.18)
		add_child(_aviso)
		_corpo.modulate.a = 0.4


func retangulo() -> Rect2:
	var tam: Vector2 = dados["tamanho"]
	if tipo in ["raio", "gelo"] and absf(direcao.x) < 0.5:
		tam = Vector2(tam.y, tam.x)
	return Rect2(global_position - tam * 0.5, tam)


func _physics_process(delta: float) -> void:
	if atraso > 0.0:
		atraso -= delta
		if atraso <= 0.0:
			if _aviso:
				_aviso.queue_free()
			_corpo.modulate.a = 1.0
		return
	tempo -= delta
	global_position += direcao * float(dados["velocidade"]) * delta
	if tempo <= 0.0:
		queue_free()
		return
	var frente := global_position + direcao * float(dados["tamanho"].x) * 0.5
	if jogo.solido_em(frente):
		if dados.get("quebra_no_chao", false):
			Efeitos.explosao(jogo.camada_efeitos, global_position, dados["cor"], 10, 200.0)
		elif dados["alvo"] == "inimigos":
			Efeitos.explosao(jogo.camada_efeitos, global_position, dados["cor"], 6, 120.0, 3.0)
		queue_free()
		return
	if multiplayer.is_server():
		_verificar_acertos()


## Só no host.
func _verificar_acertos() -> void:
	var r := retangulo()
	if dados["alvo"] == "inimigos":
		for e: InimigoBase in jogo.inimigos_vivos():
			if r.intersects(e.retangulo()):
				e.receber_golpe({
					"dano": dados["dano"], "tags": dados["tags"], "estado": dados["estado"],
					"autor": dono, "empurrao": direcao * 140.0,
				})
				jogo.remover_projetil(id)
				return
	else:
		for j: Jogador in jogo.jogadores_vivos():
			if not _acertados.has(j.peer_id) and r.intersects(j.retangulo()):
				_acertados[j.peer_id] = true
				jogo.causar_dano_jogador(j, dados["dano"], global_position.x)
