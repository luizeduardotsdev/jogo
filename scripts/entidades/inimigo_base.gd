class_name InimigoBase
extends CharacterBody2D
## Base de inimigos e do chefe: vida, estados e sincronização.
## Só o host simula (IA, dano, estados). Os convidados recebem posição,
## vida e estados do host e só desenham.

var jogo: Node
var vida := 30
var vida_max := 30
var tamanho := Vector2(32, 24)
var cor := Color(0.8, 0.3, 0.3)
var e_chefe := false
var dano_contato := 12
var gravidade := 1500.0
var morto := false

## Host: nome do estado -> {"tempo": s, "autor": peer_id}
var estados := {}
## Host: nome do estado -> tempo de imunidade restante
var resistencias := {}
## Estados que estão sendo desenhados (host e convidados).
var estados_visuais: Array[String] = []

var corpo: Polygon2D
var _alvo_pos := Vector2.ZERO
var _flash := 0.0


func montar(pos: Vector2) -> void:
	global_position = pos
	_alvo_pos = pos
	collision_layer = 4  # inimigos
	collision_mask = 1   # mundo
	var forma := CollisionShape2D.new()
	var ret := RectangleShape2D.new()
	ret.size = tamanho
	forma.shape = ret
	add_child(forma)
	corpo = Polygon2D.new()
	corpo.polygon = Efeitos.retangulo_poligono(tamanho)
	corpo.color = cor
	add_child(corpo)
	_montar_visual()


func _montar_visual() -> void:
	pass


func retangulo() -> Rect2:
	return Rect2(global_position - tamanho * 0.5, tamanho)


func _physics_process(delta: float) -> void:
	if morto:
		return
	if not multiplayer.is_server():
		global_position = global_position.lerp(_alvo_pos, 1.0 - exp(-20.0 * delta))
		_atualizar_visual(delta)
		return
	if not jogo or not jogo.ativo:
		return
	_tick_estados(delta)
	estados_visuais.assign(estados.keys())
	if imobilizado():
		velocity.x = move_toward(velocity.x, 0.0, 3000.0 * delta)
		velocity.y += gravidade * delta
		move_and_slide()
	else:
		_ia(delta)
	_atualizar_visual(delta)


## Comportamento de cada inimigo (só no host).
func _ia(_delta: float) -> void:
	pass


func imobilizado() -> bool:
	for nome: String in estados:
		if Estados.DEFINICOES[nome].get("imobiliza", false):
			return true
	return false


func causa_dano_contato() -> bool:
	return not morto and not imobilizado()


func dano_de_contato() -> int:
	return dano_contato


## Host: recebe um golpe. Primeiro detona estados, depois aplica dano e estado novo.
func receber_golpe(g: Dictionary) -> void:
	if morto:
		return
	var tags: Array = g.get("tags", [])
	for nome: String in estados.keys():
		if Estados.detona(nome, tags):
			var info: Dictionary = estados[nome]
			estados.erase(nome)
			_ao_sair_estado(nome)
			jogo.detonar(nome, self, info, g)
			if morto:
				return
	_tomar_dano(int(g.get("dano", 0)), g)
	if morto:
		return
	var novo: String = g.get("estado", "")
	if novo != "":
		aplicar_estado(novo, int(g.get("autor", 0)))
	if not e_chefe:
		velocity += g.get("empurrao", Vector2.ZERO)


func aplicar_estado(nome: String, autor: int) -> void:
	if resistencias.get(nome, 0.0) > 0.0:
		jogo.anunciar_texto(global_position + Vector2(0, -tamanho.y * 0.5 - 20), "Resistiu", Color(0.7, 0.7, 0.7))
		return
	var def: Dictionary = Estados.DEFINICOES[nome]
	var duracao: float = def["duracao_chefe"] if e_chefe else def["duracao"]
	estados[nome] = {"tempo": duracao, "autor": autor}
	jogo.anunciar_estado(self, nome)


func _tick_estados(delta: float) -> void:
	for nome: String in estados.keys():
		estados[nome]["tempo"] -= delta
		if estados[nome]["tempo"] <= 0.0:
			estados.erase(nome)
			_ao_sair_estado(nome)
	for nome: String in resistencias.keys():
		resistencias[nome] -= delta
		if resistencias[nome] <= 0.0:
			resistencias.erase(nome)


func _ao_sair_estado(nome: String) -> void:
	var def: Dictionary = Estados.DEFINICOES[nome]
	if e_chefe and def.has("resistencia_chefe"):
		resistencias[nome] = def["resistencia_chefe"]


func _tomar_dano(dano: int, _g: Dictionary) -> void:
	if dano <= 0:
		return
	vida = maxi(vida - dano, 0)
	jogo.anunciar_dano(self, dano)
	if vida <= 0:
		morto = true
		jogo.inimigo_morreu(self)


func piscar() -> void:
	_flash = 0.12


func _atualizar_visual(delta: float) -> void:
	_flash = maxf(_flash - delta, 0.0)
	var c := cor
	for nome in estados_visuais:
		c = c.lerp(Estados.cor(nome), 0.75)
	if _flash > 0.0:
		c = Color.WHITE
	corpo.color = c


# --- Rede ---------------------------------------------------------------------

func estado_rede() -> Array:
	return [global_position, vida, Estados.para_bits(estados), _extra_rede()]


func aplicar_rede(dados: Array) -> void:
	_alvo_pos = dados[0]
	vida = dados[1]
	estados_visuais = Estados.de_bits(dados[2])
	_aplicar_extra_rede(dados[3])


func _extra_rede() -> int:
	return 0


func _aplicar_extra_rede(_extra: int) -> void:
	pass
