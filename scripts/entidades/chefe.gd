class_name Chefe
extends InimigoBase
## Colosso de Pedra: o chefe do protótipo.
## Desenhado pra ser vencido sozinho. No coop a vida aumenta e entra um
## padrão extra: enquanto ele investe contra um jogador, cai uma chuva de
## pedras no outro lado da arena (dois ataques ao mesmo tempo).

enum Fase { DORMINDO, OCIOSO, PREP_INVESTIDA, INVESTIDA, RECUPERANDO, PREP_SALTO, SALTO, PREP_CHUVA }

const VIDA_SOLO := 700
const MULTIPLICADOR_COOP := 1.6
const VEL_INVESTIDA := 620.0
const VEL_PULO := 900.0

var fase := Fase.DORMINDO
var tempo := 0.0
var direcao := -1
var alvo: Jogador
var arena := Rect2()
var posicao_inicial := Vector2.ZERO
var segunda_fase := false
var acelerador := 1.0
var _ultimo_ataque := ""
var _olhos: Array[Polygon2D] = []


func _init() -> void:
	e_chefe = true
	vida = VIDA_SOLO
	vida_max = VIDA_SOLO
	tamanho = Vector2(88, 96)
	cor = Color(0.52, 0.5, 0.47)
	dano_contato = 15
	gravidade = 1500.0


func _montar_visual() -> void:
	var cabeca := Polygon2D.new()
	cabeca.polygon = Efeitos.retangulo_poligono(Vector2(56, 30), Vector2(0, -44))
	cabeca.color = Color(0.4, 0.38, 0.36)
	add_child(cabeca)
	for lado in [-1, 1]:
		var olho := Polygon2D.new()
		olho.polygon = Efeitos.retangulo_poligono(Vector2(10, 8), Vector2(lado * 13, -46))
		olho.color = Color(1.0, 0.55, 0.2)
		add_child(olho)
		_olhos.append(olho)
	for lado in [-1, 1]:
		var braco := Polygon2D.new()
		braco.polygon = Efeitos.retangulo_poligono(Vector2(20, 56), Vector2(lado * 52, 6))
		braco.color = Color(0.45, 0.43, 0.4)
		add_child(braco)


## Host: ajusta a vida pelo número de jogadores.
func preparar(quantidade_jogadores: int) -> void:
	var mult := MULTIPLICADOR_COOP if quantidade_jogadores > 1 else 1.0
	vida_max = int(VIDA_SOLO * mult)
	vida = vida_max


func acordar() -> void:
	fase = Fase.OCIOSO
	tempo = 1.2


func resetar() -> void:
	fase = Fase.DORMINDO
	vida = vida_max
	estados.clear()
	resistencias.clear()
	global_position = posicao_inicial
	velocity = Vector2.ZERO
	segunda_fase = false
	acelerador = 1.0


func dano_de_contato() -> int:
	return 25 if fase == Fase.INVESTIDA else dano_contato


func causa_dano_contato() -> bool:
	return super() and fase != Fase.DORMINDO


func _ia(delta: float) -> void:
	velocity.y += gravidade * delta
	tempo -= delta * acelerador
	match fase:
		Fase.DORMINDO:
			velocity.x = 0.0
		Fase.OCIOSO:
			alvo = jogo.jogador_mais_proximo(global_position)
			if alvo:
				direcao = 1 if alvo.global_position.x > global_position.x else -1
				velocity.x = direcao * 70.0 * acelerador
			if tempo <= 0.0 and alvo:
				_escolher_ataque()
		Fase.PREP_INVESTIDA:
			velocity.x = 0.0
			if tempo <= 0.0:
				fase = Fase.INVESTIDA
				tempo = 1.6
				Sons.tocar("investida", 0.6)
				_ataque_extra_coop()
		Fase.INVESTIDA:
			velocity.x = direcao * VEL_INVESTIDA * acelerador
			if is_on_wall() or tempo <= 0.0:
				jogo.anunciar_impacto(global_position + Vector2(direcao * tamanho.x * 0.5, 0), 0.4)
				fase = Fase.RECUPERANDO
				tempo = 0.8
		Fase.PREP_SALTO:
			velocity.x = 0.0
			if tempo <= 0.0:
				var alvo_x := alvo.global_position.x if is_instance_valid(alvo) else global_position.x
				var tempo_ar := 2.0 * VEL_PULO / gravidade
				velocity.y = -VEL_PULO
				velocity.x = clampf((alvo_x - global_position.x) / tempo_ar, -520.0, 520.0)
				fase = Fase.SALTO
				tempo = 0.3
		Fase.SALTO:
			if tempo <= 0.0 and is_on_floor():
				velocity.x = 0.0
				var chao := global_position.y + tamanho.y * 0.5
				jogo.anunciar_impacto(Vector2(global_position.x, chao), 0.5)
				for lado in [-1, 1]:
					jogo.criar_projetil("onda", Vector2(global_position.x + lado * 50.0, chao - 16.0), Vector2(lado, 0), 0)
				fase = Fase.RECUPERANDO
				tempo = 0.7
		Fase.PREP_CHUVA:
			velocity.x = 0.0
			if tempo <= 0.0:
				var quantidade := 8 if segunda_fase else 6
				jogo.chuva_de_pedras(_posicoes_chuva(quantidade, arena.position.x + 40.0, arena.end.x - 40.0))
				fase = Fase.RECUPERANDO
				tempo = 1.2
		Fase.RECUPERANDO:
			velocity.x = move_toward(velocity.x, 0.0, 2500.0 * delta)
			if tempo <= 0.0:
				fase = Fase.OCIOSO
				tempo = randf_range(0.5, 1.0)
	move_and_slide()
	if not segunda_fase and vida <= vida_max / 2:
		_entrar_segunda_fase()


func _escolher_ataque() -> void:
	var opcoes := ["investida", "salto", "chuva"]
	opcoes.erase(_ultimo_ataque)
	var ataque: String = opcoes.pick_random()
	_ultimo_ataque = ataque
	match ataque:
		"investida":
			fase = Fase.PREP_INVESTIDA
			tempo = 0.7
		"salto":
			fase = Fase.PREP_SALTO
			tempo = 0.5
		"chuva":
			fase = Fase.PREP_CHUVA
			tempo = 0.6
			jogo.anunciar_texto(global_position + Vector2(0, -90), "Ruge!", Color(1, 0.6, 0.3))
			Sons.tocar("chefe")


## Padrão extra do coop: pedras no jogador que não está sendo atacado.
func _ataque_extra_coop() -> void:
	if not Rede.em_coop():
		return
	for j: Jogador in jogo.jogadores_vivos():
		if j != alvo:
			var x := j.global_position.x
			jogo.chuva_de_pedras([x - 70.0, x, x + 70.0])


func _posicoes_chuva(quantidade: int, x0: float, x1: float) -> Array:
	var xs := []
	var passo := (x1 - x0) / quantidade
	for i in quantidade:
		xs.append(x0 + passo * (i + randf_range(0.2, 0.8)))
	return xs


func _entrar_segunda_fase() -> void:
	segunda_fase = true
	acelerador = 1.25
	jogo.anunciar_texto(global_position + Vector2(0, -100), "O Colosso se enfurece!", Color(1, 0.4, 0.2), 22)
	for lado in [-1, 1]:
		jogo.gerar_lasca(global_position + Vector2(lado * 120.0, 40.0))


func _atualizar_visual(delta: float) -> void:
	super(delta)
	var aviso := fase in [Fase.PREP_INVESTIDA, Fase.PREP_SALTO, Fase.PREP_CHUVA]
	if aviso and _flash <= 0.0 and estados_visuais.is_empty():
		var pulso := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.03)
		corpo.color = cor.lerp(Color(1.0, 0.55, 0.2), pulso * 0.7)
	elif fase == Fase.INVESTIDA and _flash <= 0.0 and estados_visuais.is_empty():
		corpo.color = cor.lerp(Color(1, 0.25, 0.2), 0.5)
	for o in _olhos:
		o.visible = fase != Fase.DORMINDO
	scale.x = 1.0


func _extra_rede() -> int:
	return fase


func _aplicar_extra_rede(extra: int) -> void:
	fase = extra as Fase
