class_name Jogador
extends CharacterBody2D
## Personagem jogável (Paladino ou Mago).
## Cada computador controla o próprio personagem (movimento responsivo) e
## manda a posição pros outros. Golpes viram pedidos pro host, que decide
## quem foi atingido, estados e dano.

signal vida_mudou

var jogo: Node
var peer_id := 1
var classe := "paladino"
var p: Dictionary
var vida := 100
var vida_max := 100
var olhando := 1
var morto := false
var ponto_respawn := Vector2.ZERO

## Entrada do frame. Vem do teclado/controle, ou é preenchida à mão nos testes.
var entrada := {"x": 0.0, "baixo": false, "cima": false, "pular": false, "atacar": false, "dash": false, "defender": false}
var entrada_manual := false
var _entrada_anterior := {}

# Movimento
var _coyote := 0.0
var _buffer_pulo := 0.0
var _pulos_extras := 0
var _subindo_de_pulo := false
var _dash_disponivel := true
var _dash_recarga := 0.0
var _dash_tempo := 0.0
var _dash_dir := 1
var _empurrao_tempo := 0.0
var _invulneravel := 0.0
var _respawn := 0.0

# Combate
var _ataque_recarga := 0.0
var defendendo := false
var _tempo_defesa := 0.0
var carregando := false
var _carga := 0.0

# Rede e visual
var _alvo_pos := Vector2.ZERO
var _no_chao_remoto := true
var _estava_no_chao := true
var visual: Node2D
var corpo: Polygon2D
var escudo: Polygon2D
var carga_visual: Polygon2D
var rotulo: Label

const CARGA_GELO := 0.55
const JANELA_APARO := 0.15


func configurar(id: int, nome_classe: String, pos: Vector2) -> void:
	peer_id = id
	name = str(id)
	classe = nome_classe
	p = ClasseDados.parametros(classe)
	set_multiplayer_authority(id)
	global_position = pos
	_alvo_pos = pos
	ponto_respawn = pos
	vida_max = int(p["vida"]) + Mundo.vida_bonus
	vida = vida_max
	collision_layer = 2  # jogadores
	collision_mask = 1   # só o mundo: jogadores e inimigos se atravessam
	floor_snap_length = 6.0
	var forma := CollisionShape2D.new()
	var ret := RectangleShape2D.new()
	ret.size = p["tamanho"]
	forma.shape = ret
	add_child(forma)
	_montar_visual()


func e_local() -> bool:
	return peer_id == Rede.id_local()


func retangulo() -> Rect2:
	var t: Vector2 = p["tamanho"]
	return Rect2(global_position - t * 0.5, t)


func atualizar_vida_maxima() -> void:
	var nova := int(p["vida"]) + Mundo.vida_bonus
	if nova != vida_max:
		vida += nova - vida_max
		vida_max = nova
		vida_mudou.emit()


# --- Laço principal -----------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not e_local():
		global_position = global_position.lerp(_alvo_pos, 1.0 - exp(-25.0 * delta))
		_atualizar_visual(delta)
		return
	if morto:
		_respawn -= delta
		if _respawn <= 0.0:
			_renascer()
		_enviar_estado()
		_atualizar_visual(delta)
		return
	_ler_entrada()
	_invulneravel -= delta
	_dash_recarga -= delta
	_empurrao_tempo -= delta
	if _dash_tempo > 0.0:
		_passo_investida(delta)
	else:
		_mover(delta)
	_combate(delta)
	if is_on_floor() and not _estava_no_chao and jogo:
		_ao_aterrissar()
	_estava_no_chao = is_on_floor()
	_entrada_anterior = entrada.duplicate()
	_enviar_estado()
	_atualizar_visual(delta)


func _ler_entrada() -> void:
	if entrada_manual:
		return
	var travado: bool = jogo != null and jogo.entrada_travada()
	if travado:
		entrada = {"x": 0.0, "baixo": false, "cima": false, "pular": false, "atacar": false, "dash": false, "defender": false}
		return
	entrada = {
		"x": Input.get_axis("esquerda", "direita"),
		"baixo": Input.is_action_pressed("baixo"),
		"cima": Input.is_action_pressed("cima"),
		"pular": Input.is_action_pressed("pular"),
		"atacar": Input.is_action_pressed("atacar"),
		"dash": Input.is_action_pressed("dash"),
		"defender": Input.is_action_pressed("defender"),
	}


func _apertou(acao: String) -> bool:
	return bool(entrada.get(acao, false)) and not bool(_entrada_anterior.get(acao, false))


func _soltou(acao: String) -> bool:
	return not bool(entrada.get(acao, false)) and bool(_entrada_anterior.get(acao, false))


# --- Movimento ----------------------------------------------------------------

func _mover(delta: float) -> void:
	var no_chao := is_on_floor()
	if no_chao:
		_coyote = p["coyote"]
		_pulos_extras = 1 if Mundo.tem("pulo_duplo") else 0
		if _dash_recarga <= 0.0:
			_dash_disponivel = true
	else:
		_coyote -= delta

	var x: float = entrada["x"]
	if absf(x) < 0.3:
		x = 0.0
	var vel_alvo: float = signf(x) * p["velocidade"]
	if defendendo:
		vel_alvo *= 0.35
	elif carregando:
		vel_alvo *= 0.6
	if x != 0.0 and not defendendo:
		olhando = int(signf(x))
	var acel: float = p["aceleracao_chao"] if no_chao else p["aceleracao_ar"]
	if _empurrao_tempo > 0.0:
		acel *= 0.15
	velocity.x = move_toward(velocity.x, vel_alvo, acel * delta)

	# Pulo (com tolerância de beirada e memória do botão)
	if _apertou("pular"):
		_buffer_pulo = 0.1
	else:
		_buffer_pulo -= delta
	if _buffer_pulo > 0.0 and _coyote > 0.0:
		velocity.y = -p["vel_pulo"]
		_coyote = 0.0
		_buffer_pulo = 0.0
		_subindo_de_pulo = true
		Sons.tocar("pulo", 0.8 if classe == "paladino" else 1.2)
	elif _apertou("pular") and _pulos_extras > 0 and not no_chao:
		_pulos_extras -= 1
		_buffer_pulo = 0.0
		velocity.y = -p["vel_pulo_duplo"]
		_subindo_de_pulo = true
		_efeito.rpc("pulo_duplo", global_position, Vector2.ZERO)
	if _soltou("pular") and _subindo_de_pulo and velocity.y < 0.0:
		velocity.y *= p["corte_pulo"]
		_subindo_de_pulo = false
	if velocity.y >= 0.0:
		_subindo_de_pulo = false

	if _apertou("dash") and _dash_disponivel and _dash_recarga <= 0.0 and not defendendo:
		_fazer_dash()
		if _dash_tempo > 0.0:
			return

	# Gravidade: subida e queda separadas (peso de cada classe). Metade antes e
	# metade depois do movimento, pra altura do pulo bater com ALCANCE.
	var g: float = p["gravidade_subida"] if velocity.y < 0.0 else p["gravidade_queda"]
	velocity.y = minf(velocity.y + g * delta * 0.5, p["queda_maxima"])
	move_and_slide()
	velocity.y = minf(velocity.y + g * delta * 0.5, p["queda_maxima"])


func _fazer_dash() -> void:
	_dash_disponivel = false
	_dash_recarga = 0.45
	var dir := olhando
	if absf(entrada["x"]) > 0.3:
		dir = int(signf(entrada["x"]))
		olhando = dir
	var dist: float = p["distancia_dash"]
	if classe == "paladino":
		# Investida de escudo: curta e pesada, empurra e detona Congelado.
		_dash_tempo = p["duracao_dash"]
		_dash_dir = dir
		var ini := global_position + Vector2(dir * dist * 0.5, 0)
		var t: Vector2 = p["tamanho"]
		pedir_golpe(Rect2(ini - Vector2(dist * 0.5 + t.x * 0.5, t.y * 0.5), Vector2(dist + t.x, t.y)), {
			"dano": 8, "tags": ["impacto", "investida"], "empurrao": Vector2(dir * 420.0, -120.0),
		})
		_efeito.rpc("investida", global_position, Vector2(dir, 0))
	else:
		# Teleporte curto: instantâneo, para na parede e não dá invencibilidade.
		var colisao := move_and_collide(Vector2(dir * dist, 0), true)
		var desloc := colisao.get_travel() if colisao else Vector2(dir * dist, 0)
		var de := global_position
		global_position += desloc
		velocity = Vector2(dir * float(p["velocidade"]), 0.0)
		_efeito.rpc("blink", de, global_position)


func _passo_investida(delta: float) -> void:
	_dash_tempo -= delta
	var vel: float = float(p["distancia_dash"]) / float(p["duracao_dash"])
	velocity = Vector2(_dash_dir * vel, 0.0)
	if _dash_tempo <= 0.0:
		# Compensa o pedaço do último frame pra percorrer exatamente a distância.
		velocity.x = _dash_dir * vel * (1.0 + _dash_tempo / delta)
		move_and_slide()
		velocity = Vector2(_dash_dir * float(p["velocidade"]), 0.0)
		return
	move_and_slide()


func _ao_aterrissar() -> void:
	if classe == "paladino" and _entrada_anterior.get("x", 0.0) == 0.0:
		visual.scale = Vector2(1.25, 0.8)
	else:
		visual.scale = Vector2(1.1, 0.9)


# --- Combate ------------------------------------------------------------------

func _combate(delta: float) -> void:
	_ataque_recarga -= delta
	if classe == "paladino":
		var segurando: bool = entrada["defender"] and _dash_tempo <= 0.0
		if segurando and not defendendo:
			_tempo_defesa = 0.0
		defendendo = segurando
		if defendendo:
			_tempo_defesa += delta
			return
		if _apertou("atacar") and _ataque_recarga <= 0.0:
			if not is_on_floor() and entrada["baixo"]:
				_pogo()
			else:
				_golpe_espada()
	else:
		if _apertou("atacar"):
			if not is_on_floor() and entrada["baixo"]:
				if _ataque_recarga <= 0.0:
					_pogo()
			else:
				carregando = true
				_carga = 0.0
		if carregando:
			_carga += delta
			if not entrada["atacar"]:
				carregando = false
				if _carga >= CARGA_GELO:
					_lancar("gelo")
				elif _ataque_recarga <= 0.0:
					_lancar("raio")


func _golpe_espada() -> void:
	_ataque_recarga = 0.32
	var t: Vector2 = p["tamanho"]
	var centro := global_position + Vector2(olhando * (t.x * 0.5 + 24.0), -4.0)
	var tam := Vector2(52, 44)
	if entrada["cima"]:
		centro = global_position + Vector2(0, -t.y * 0.5 - 22.0)
		tam = Vector2(48, 48)
	var r := Rect2(centro - tam * 0.5, tam)
	pedir_golpe(r, {"dano": 14, "tags": ["corte"], "empurrao": Vector2(olhando * 260.0, -60.0)})
	_efeito.rpc("golpe", r.position, r.size)


## Ataque pra baixo no ar. Acertando um inimigo, quica (mesma altura nas duas classes).
func _pogo() -> void:
	_ataque_recarga = 0.3
	var t: Vector2 = p["tamanho"]
	var largura := 84.0 if classe == "paladino" else 48.0
	var tam := Vector2(largura, 44)
	var centro := global_position + Vector2(0, t.y * 0.5 + 18.0)
	var r := Rect2(centro - tam * 0.5, tam)
	var dano := 18 if classe == "paladino" else 12
	pedir_golpe(r, {"dano": dano, "tags": ["impacto"], "empurrao": Vector2(0, 200)})
	_efeito.rpc("pogo", r.position, r.size)
	if jogo and not jogo.alvos_em(r).is_empty():
		velocity.y = -p["vel_pogo"]
		_subindo_de_pulo = false
		_dash_disponivel = true
		_pulos_extras = 1 if Mundo.tem("pulo_duplo") else 0


func _lancar(tipo: String) -> void:
	_ataque_recarga = 0.4 if tipo == "gelo" else 0.22
	var origem := global_position + Vector2(olhando * 18.0, -6.0)
	var dir := Vector2(olhando, 0)
	if entrada["cima"]:
		dir = Vector2.UP
		origem = global_position + Vector2(0, -28)
	jogo.criar_projetil(tipo, origem, dir, peer_id)
	Sons.tocar("gelo" if tipo == "gelo" else "raio")


func pedir_golpe(r: Rect2, golpe: Dictionary) -> void:
	golpe["autor"] = peer_id
	if jogo:
		jogo.pedir_golpe(r, golpe)


## Chamado pelo host quando ele decide que este jogador foi atingido.
@rpc("any_peer", "call_remote", "reliable")
func receber_dano(dano: int, origem_x: float) -> void:
	var remetente := multiplayer.get_remote_sender_id()
	if remetente != 0 and remetente != 1:
		return
	if not e_local() or morto or _invulneravel > 0.0:
		return
	var lado_origem := 1 if origem_x >= global_position.x else -1
	if defendendo and lado_origem == olhando:
		if _tempo_defesa <= JANELA_APARO:
			_invulneravel = 0.35
			_efeito.rpc("aparo", global_position, Vector2.ZERO)
			return
		dano = int(ceil(dano * 0.25))
		Sons.tocar("defesa")
	else:
		Sons.tocar("dano")
	vida = maxi(vida - dano, 0)
	_invulneravel = 0.9
	_empurrao_tempo = 0.2
	velocity = Vector2(-lado_origem * 260.0, -300.0)
	_dash_tempo = 0.0
	carregando = false
	Efeitos.pausa_impacto(get_tree(), 0.05)
	if jogo:
		jogo.tremer(4.0)
	if vida <= 0:
		_morrer()
	_sincronizar_vida.rpc(vida, vida_max, morto)


func _morrer() -> void:
	morto = true
	_respawn = 3.0
	velocity = Vector2.ZERO
	defendendo = false
	Sons.tocar("morte")
	_efeito.rpc("morte", global_position, Vector2.ZERO)


func _renascer() -> void:
	morto = false
	vida = vida_max
	_invulneravel = 1.5
	velocity = Vector2.ZERO
	global_position = jogo.ponto_de_renascer(self) if jogo else ponto_respawn
	_sincronizar_vida.rpc(vida, vida_max, morto)


func descansar(pos: Vector2) -> void:
	ponto_respawn = pos
	vida = vida_max
	_sincronizar_vida.rpc(vida, vida_max, morto)


## Host manda um jogador pra dentro da arena quando a luta começa.
@rpc("any_peer", "call_remote", "reliable")
func teleportar(pos: Vector2) -> void:
	var remetente := multiplayer.get_remote_sender_id()
	if remetente != 0 and remetente != 1:
		return
	global_position = pos
	velocity = Vector2.ZERO


# --- Rede ---------------------------------------------------------------------

func _enviar_estado() -> void:
	if not jogo or not jogo.ativo or multiplayer.get_peers().is_empty():
		return
	var flags := 0
	if defendendo: flags |= 1
	if carregando: flags |= 2
	if morto: flags |= 4
	if _dash_tempo > 0.0: flags |= 8
	if is_on_floor(): flags |= 16
	_estado.rpc(global_position, olhando, flags, _carga)


@rpc("authority", "call_remote", "unreliable_ordered")
func _estado(pos: Vector2, olhar: int, flags: int, carga: float) -> void:
	_alvo_pos = pos
	olhando = olhar
	defendendo = flags & 1 != 0
	carregando = flags & 2 != 0
	morto = flags & 4 != 0
	_no_chao_remoto = flags & 16 != 0
	_carga = carga
	if jogo:
		jogo.registrar_estado_remoto(peer_id)


@rpc("authority", "call_local", "reliable")
func _sincronizar_vida(v: int, vmax: int, esta_morto: bool) -> void:
	vida = v
	vida_max = vmax
	morto = esta_morto
	vida_mudou.emit()


## Efeitos visuais e sonoros, mostrados em todos os computadores.
@rpc("authority", "call_local", "reliable")
func _efeito(tipo: String, a: Vector2, b: Vector2) -> void:
	if not jogo:
		return
	var fx: Node = jogo.camada_efeitos
	var c: Color = p["cor"]
	match tipo:
		"pulo_duplo":
			if classe == "paladino":
				# Salto de fé: asas de luz
				Efeitos.explosao(fx, a + Vector2(0, 10), Color(1, 0.95, 0.6), 14, 180.0)
				Efeitos.anel(fx, a, 30.0, Color(1, 0.95, 0.6, 0.8), 0.25)
			else:
				# Explosão arcana debaixo dos pés
				Efeitos.explosao(fx, a + Vector2(0, 20), Color(0.7, 0.5, 1.0), 18, 240.0)
				Efeitos.anel(fx, a + Vector2(0, 20), 40.0, Color(0.7, 0.5, 1.0), 0.3)
			Sons.tocar("pulo_duplo", 0.8 if classe == "paladino" else 1.2)
		"investida":
			Efeitos.explosao(fx, a, c, 10, 160.0)
			Sons.tocar("investida")
		"blink":
			Efeitos.explosao(fx, a, Color(0.7, 0.6, 1.0), 12, 120.0, 4.0)
			Efeitos.explosao(fx, b, Color(0.7, 0.6, 1.0), 12, 120.0, 4.0)
			Sons.tocar("blink")
		"golpe":
			Efeitos.flash_retangulo(fx, Rect2(a, b), Color(1, 1, 0.85, 0.55))
			Sons.tocar("golpe")
		"pogo":
			var centro := a + b * 0.5
			if classe == "paladino":
				Efeitos.flash_retangulo(fx, Rect2(a, b), Color(1, 0.85, 0.4, 0.5), 0.15)
				Efeitos.anel(fx, centro, 50.0, Color(1, 0.85, 0.4), 0.2)
				Sons.tocar("martelo")
			else:
				Efeitos.anel(fx, centro, 22.0, Color(0.7, 0.55, 1.0), 0.25)
				Efeitos.explosao(fx, centro, Color(0.7, 0.55, 1.0), 8, 120.0, 4.0)
				Sons.tocar("raio", 0.7)
		"aparo":
			Efeitos.anel(fx, a, 50.0, Color(1, 1, 0.6), 0.25)
			Efeitos.texto(fx, a + Vector2(0, -50), "Aparo!", Color(1, 1, 0.6), 20)
			Sons.tocar("aparo")
		"morte":
			Efeitos.explosao(fx, a, c, 24, 260.0)


# --- Visual -------------------------------------------------------------------

func _montar_visual() -> void:
	var t: Vector2 = p["tamanho"]
	visual = Node2D.new()
	add_child(visual)
	corpo = Polygon2D.new()
	visual.add_child(corpo)
	if classe == "paladino":
		corpo.polygon = Efeitos.retangulo_poligono(t)
		corpo.color = p["cor"]
		var elmo := Polygon2D.new()
		elmo.polygon = Efeitos.retangulo_poligono(Vector2(t.x, 14), Vector2(0, -t.y * 0.5 + 7))
		elmo.color = p["cor_detalhe"]
		visual.add_child(elmo)
		var viseira := Polygon2D.new()
		viseira.polygon = Efeitos.retangulo_poligono(Vector2(10, 3), Vector2(6, -t.y * 0.5 + 8))
		viseira.color = Color(0.1, 0.1, 0.15)
		visual.add_child(viseira)
		escudo = Polygon2D.new()
		escudo.polygon = Efeitos.retangulo_poligono(Vector2(8, 30), Vector2(t.x * 0.5 + 4, 2))
		escudo.color = p["cor_detalhe"]
		visual.add_child(escudo)
	else:
		var m := t * 0.5
		corpo.polygon = PackedVector2Array([Vector2(-m.x * 0.6, -m.y), Vector2(m.x * 0.6, -m.y), Vector2(m.x, m.y), Vector2(-m.x, m.y)])
		corpo.color = p["cor"]
		var chapeu := Polygon2D.new()
		chapeu.polygon = PackedVector2Array([Vector2(-16, -m.y + 2), Vector2(16, -m.y + 2), Vector2(-4, -m.y - 22)])
		chapeu.color = Color(0.3, 0.3, 0.7)
		visual.add_child(chapeu)
		var olho := Polygon2D.new()
		olho.polygon = Efeitos.retangulo_poligono(Vector2(4, 4), Vector2(5, -m.y + 10))
		olho.color = Color(1, 1, 1)
		visual.add_child(olho)
		var cajado := Polygon2D.new()
		cajado.polygon = Efeitos.retangulo_poligono(Vector2(3, 46), Vector2(m.x + 3, -2))
		cajado.color = Color(0.55, 0.4, 0.25)
		visual.add_child(cajado)
		carga_visual = Polygon2D.new()
		var pontos := PackedVector2Array()
		for i in 12:
			pontos.append(Vector2.RIGHT.rotated(TAU * i / 12.0) * 8.0)
		carga_visual.polygon = pontos
		carga_visual.position = Vector2(m.x + 3, -26)
		visual.add_child(carga_visual)
	rotulo = Label.new()
	rotulo.text = p["nome"] + (" (você)" if e_local() else "")
	rotulo.add_theme_font_size_override("font_size", 11)
	rotulo.add_theme_color_override("font_outline_color", Color.BLACK)
	rotulo.add_theme_constant_override("outline_size", 4)
	rotulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotulo.size = Vector2(120, 16)
	rotulo.position = Vector2(-60, -t.y * 0.5 - 30)
	add_child(rotulo)


func _atualizar_visual(delta: float) -> void:
	var esc := Vector2(absf(visual.scale.x), visual.scale.y).lerp(Vector2.ONE, 1.0 - exp(-12.0 * delta))
	visual.scale = Vector2(esc.x * olhando, esc.y)
	visible = true
	modulate.a = 0.25 if morto else 1.0
	if e_local() and _invulneravel > 0.0 and not morto:
		modulate.a = 0.5 + 0.5 * signf(sin(Time.get_ticks_msec() * 0.05))
	if escudo:
		if defendendo:
			escudo.scale = Vector2(1.6, 1.3)
			escudo.color = Color(0.7, 0.9, 1.0)
		else:
			escudo.scale = Vector2.ONE
			escudo.color = p["cor_detalhe"]
	if carga_visual:
		carga_visual.visible = carregando
		var pronto := _carga >= CARGA_GELO
		carga_visual.scale = Vector2.ONE * (0.4 + minf(_carga / CARGA_GELO, 1.0) * 0.8)
		carga_visual.color = Color(0.6, 0.92, 1.0) if pronto else Color(0.85, 0.75, 1.0, 0.8)
