extends Node2D
## Cena da partida: monta a área, cria jogadores, inimigos e chefe, e cuida
## da comunicação. Regra geral: o host decide (inimigos, estados, dano, loot)
## e manda o resultado pra todos; cada jogador controla só o próprio boneco.

const MAPA := preload("res://scripts/fases/area1.gd")
const T := ClasseDados.TILE
const COR_BLOCO := Color(0.22, 0.22, 0.28)
const COR_BORDA := Color(0.36, 0.36, 0.44)
const ENVIO_INIMIGOS := 1.0 / 30.0

## Host: um estado foi detonado (usado pelo HUD e pelos testes).
signal combo(resultado: String, em_dupla: bool)

var ativo := false
var grade: Array = []
var largura := 0
var altura := 0
var blocos: Array[Rect2] = []

var camada_mundo: Node2D
var camada_jogadores: Node2D
var camada_inimigos: Node2D
var camada_projeteis: Node2D
var camada_efeitos: Node2D
var hud: CanvasLayer
var camera: Camera2D

var jogadores := {}  # peer_id -> Jogador
var chefe: Chefe
var arena := Rect2()
var ponto_inicio := Vector2.ZERO
var ponto_arena := Vector2.ZERO
var pontos_descanso: Array[Vector2] = []
var reliquia: Node2D
var porta: StaticBody2D
var _porta_tiles: Array[Vector2i] = []
var porta_fechada := false
var luta_ativa := false
var vitoria := false

var _contador_projeteis := 0
var _cooldown_dano := {}
var _tempo_envio := 0.0
var _tremor := 0.0
var _descanso_atual := -1
var _pedindo_reliquia := false
var _estados_remotos := {}
var _snapshots_recebidos := 0
var _teste_ok := false


func _ready() -> void:
	camada_mundo = _camada("Mundo")
	camada_inimigos = _camada("Inimigos")
	camada_jogadores = _camada("Jogadores")
	camada_projeteis = _camada("Projeteis")
	camada_efeitos = _camada("Efeitos")
	_montar_mapa()
	_criar_jogadores()
	hud = preload("res://scripts/ui/hud.gd").new()
	hud.name = "HUD"
	add_child(hud)
	hud.configurar(self)
	Rede.jogador_saiu.connect(_ao_sair_jogador)
	Rede.partida_comecou.connect(_comecar)
	Mundo.mudou.connect(_ao_mudar_mundo)
	Rede.avisar_pronto()
	if Rede.args.has("teste-rede"):
		get_tree().create_timer(float(Rede.args.get("limite", "20"))).timeout.connect(_falhar_teste)


func _camada(nome: String) -> Node2D:
	var n := Node2D.new()
	n.name = nome
	add_child(n)
	return n


func _comecar() -> void:
	ativo = true
	# Atalho de teste: -- --arena começa na porta da arena (precisa do pulo duplo).
	if Rede.args.has("arena") and jogador_local():
		Mundo.habilidades["pulo_duplo"] = true
		jogador_local().global_position = ponto_arena + Vector2(4 * T, 0)
	hud.mostrar_banner("Área 1: Ruínas da Entrada", "Encontre a Pena do Vento e derrote o Colosso.")


# --- Montagem da área ----------------------------------------------------------

func _montar_mapa() -> void:
	grade = MAPA.LINHAS
	altura = grade.size()
	largura = String(grade[0]).length()
	var corpo := StaticBody2D.new()
	corpo.collision_layer = 1
	corpo.collision_mask = 0
	camada_mundo.add_child(corpo)
	var pos_chefe := Vector2i(-1, -1)
	for y in altura:
		var linha: String = grade[y]
		var x := 0
		while x < largura:
			var ch := linha[x]
			if ch == "#":
				var x0 := x
				while x < largura and linha[x] == "#":
					x += 1
				_adicionar_bloco(corpo, Rect2(x0 * T, y * T, (x - x0) * T, T))
				continue
			var base := Vector2((x + 0.5) * T, (y + 1) * T)  # meio do bloco, no chão
			match ch:
				"P":
					ponto_inicio = base - Vector2(0, 24)
				"S":
					pontos_descanso.append(base - Vector2(0, 24))
				"E":
					_criar_inimigo("rastejante", "Rastejante_%d_%d" % [x, y], base - Vector2(0, 12))
				"R":
					if not Mundo.tem("pulo_duplo"):
						_criar_reliquia(base - Vector2(0, 20))
				"C":
					pos_chefe = Vector2i(x, y)
				"|":
					_porta_tiles.append(Vector2i(x, y))
			x += 1
	var desenho := Node2D.new()
	desenho.draw.connect(_desenhar_mundo.bind(desenho))
	camada_mundo.add_child(desenho)
	_criar_pontos_descanso()
	_criar_porta()
	if pos_chefe.x >= 0:
		_montar_arena(pos_chefe)


func _adicionar_bloco(corpo: StaticBody2D, r: Rect2) -> void:
	blocos.append(r)
	var forma := CollisionShape2D.new()
	var ret := RectangleShape2D.new()
	ret.size = r.size
	forma.shape = ret
	forma.position = r.get_center()
	corpo.add_child(forma)


func _desenhar_mundo(no: Node2D) -> void:
	for r in blocos:
		no.draw_rect(r, COR_BLOCO)
		var y := int(r.position.y / T)
		var x0 := int(r.position.x / T)
		var x1 := int(r.end.x / T)
		for x in range(x0, x1):
			if y > 0 and not _solido_tile(x, y - 1):
				no.draw_rect(Rect2(x * T, r.position.y, T, 4), COR_BORDA)


func _criar_pontos_descanso() -> void:
	for pos in pontos_descanso:
		var f := Node2D.new()
		f.position = pos + Vector2(0, 24)
		var base := Polygon2D.new()
		base.polygon = Efeitos.retangulo_poligono(Vector2(30, 8), Vector2(0, -4))
		base.color = Color(0.4, 0.3, 0.25)
		f.add_child(base)
		var chama := Polygon2D.new()
		chama.polygon = PackedVector2Array([Vector2(-9, -8), Vector2(9, -8), Vector2(0, -32)])
		chama.color = Color(1.0, 0.65, 0.25)
		f.add_child(chama)
		var tw := chama.create_tween().set_loops()
		tw.tween_property(chama, "scale", Vector2(1.1, 0.85), 0.3)
		tw.tween_property(chama, "scale", Vector2(0.9, 1.1), 0.3)
		camada_mundo.add_child(f)


func _criar_reliquia(pos: Vector2) -> void:
	reliquia = Node2D.new()
	reliquia.name = "Reliquia"
	reliquia.position = pos
	var pena := Polygon2D.new()
	pena.polygon = PackedVector2Array([Vector2(0, -16), Vector2(8, 0), Vector2(0, 16), Vector2(-8, 0)])
	pena.color = Color(0.85, 1.0, 0.9)
	reliquia.add_child(pena)
	var tw := pena.create_tween().set_loops()
	tw.tween_property(pena, "position:y", -6.0, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(pena, "position:y", 0.0, 0.6).set_trans(Tween.TRANS_SINE)
	camada_mundo.add_child(reliquia)


func _criar_porta() -> void:
	if _porta_tiles.is_empty():
		return
	var ymin := 9999
	var ymax := -1
	var px := _porta_tiles[0].x
	for t in _porta_tiles:
		ymin = mini(ymin, t.y)
		ymax = maxi(ymax, t.y)
	var r := Rect2(px * T, ymin * T, T, (ymax - ymin + 1) * T)
	porta = StaticBody2D.new()
	porta.name = "Porta"
	porta.collision_layer = 1
	var forma := CollisionShape2D.new()
	var ret := RectangleShape2D.new()
	ret.size = r.size
	forma.shape = ret
	forma.position = r.get_center()
	porta.add_child(forma)
	var vis := Polygon2D.new()
	vis.polygon = Efeitos.retangulo_poligono(r.size - Vector2(6, 0), r.get_center())
	vis.color = Color(0.5, 0.3, 0.2)
	porta.add_child(vis)
	camada_mundo.add_child(porta)
	_aplicar_porta(false)


func _montar_arena(pos_chefe: Vector2i) -> void:
	var chao := pos_chefe.y + 1
	var x0 := (_porta_tiles[0].x + 1) if not _porta_tiles.is_empty() else 0
	# Mede a altura da arena logo depois da porta (lá não tem plataforma).
	var topo := pos_chefe.y
	while topo > 0 and not _solido_tile(x0, topo - 1):
		topo -= 1
	var x1 := pos_chefe.x
	while x1 < largura - 1 and not _solido_tile(x1 + 1, pos_chefe.y):
		x1 += 1
	arena = Rect2(x0 * T, topo * T, (x1 - x0 + 1) * T, (chao - topo) * T)
	ponto_arena = Vector2(arena.position.x + 3 * T, arena.end.y - 24)
	if Mundo.chefe_derrotado:
		vitoria = true
		return
	chefe = Chefe.new()
	chefe.name = "Chefe"
	chefe.jogo = self
	chefe.arena = arena
	camada_inimigos.add_child(chefe)
	chefe.montar(Vector2((pos_chefe.x + 0.5) * T, chao * T - chefe.tamanho.y * 0.5))
	chefe.posicao_inicial = chefe.global_position
	chefe.preparar(Rede.jogadores.size())


func _criar_inimigo(tipo: String, nome: String, pos: Vector2) -> InimigoBase:
	var e: InimigoBase = Rastejante.new()
	if tipo == "lasca":
		e.vida = 20
		e.vida_max = 20
		e.cor = Color(0.6, 0.55, 0.5)
		(e as Rastejante).velocidade = 90.0
	e.name = nome
	e.jogo = self
	camada_inimigos.add_child(e)
	e.montar(pos)
	return e


func _criar_jogadores() -> void:
	var i := 0
	var ids: Array = Rede.jogadores.keys()
	ids.sort()
	for id: int in ids:
		var j := Jogador.new()
		j.jogo = self
		var classe: String = Rede.jogadores[id]["classe"]
		j.configurar(id, classe, ponto_inicio + Vector2(i * 40, 0))
		camada_jogadores.add_child(j)
		jogadores[id] = j
		if j.e_local():
			camera = Camera2D.new()
			camera.position_smoothing_enabled = true
			camera.position_smoothing_speed = 8.0
			camera.limit_left = 0
			camera.limit_top = 0
			camera.limit_right = int(largura * T)
			camera.limit_bottom = int(altura * T)
			j.add_child(camera)
			camera.make_current()
		i += 1


# --- Consultas -------------------------------------------------------------------

func _solido_tile(x: int, y: int) -> bool:
	if y < 0 or y >= altura or x < 0 or x >= largura:
		return true
	var ch := String(grade[y])[x]
	if ch == "#":
		return true
	return ch == "|" and porta_fechada


func solido_em(pos: Vector2) -> bool:
	return _solido_tile(floori(pos.x / T), floori(pos.y / T))


func jogador_local() -> Jogador:
	return jogadores.get(Rede.id_local())


func jogadores_vivos() -> Array:
	var lista := []
	for j: Jogador in jogadores.values():
		if not j.morto:
			lista.append(j)
	return lista


func jogador_mais_proximo(pos: Vector2) -> Jogador:
	var melhor: Jogador = null
	var dist := INF
	for j: Jogador in jogadores_vivos():
		if arena.has_area() and luta_ativa and not arena.has_point(j.global_position):
			continue
		var d := j.global_position.distance_squared_to(pos)
		if d < dist:
			dist = d
			melhor = j
	return melhor


func inimigos_vivos() -> Array:
	var lista := []
	for e in camada_inimigos.get_children():
		if e is InimigoBase and not e.morto:
			lista.append(e)
	return lista


func alvos_em(r: Rect2) -> Array:
	var lista := []
	for e: InimigoBase in inimigos_vivos():
		if e.e_chefe and chefe.fase == Chefe.Fase.DORMINDO:
			continue
		if r.intersects(e.retangulo()):
			lista.append(e)
	return lista


func entrada_travada() -> bool:
	return not ativo or hud.menu_aberto()


func ponto_de_renascer(j: Jogador) -> Vector2:
	if luta_ativa:
		return ponto_arena
	return j.ponto_respawn


# --- Laço ----------------------------------------------------------------------

func _process(delta: float) -> void:
	if camera:
		_tremor = maxf(_tremor - 30.0 * delta, 0.0)
		camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _tremor
	if Input.is_action_just_pressed("sair"):
		Rede.voltar_ao_menu()


func _physics_process(delta: float) -> void:
	if not ativo:
		return
	_verificar_interacoes()
	if not Rede.e_host():
		return
	_verificar_dano_jogadores(delta)
	_verificar_luta()
	_tempo_envio += delta
	if _tempo_envio >= ENVIO_INIMIGOS and not multiplayer.get_peers().is_empty():
		_tempo_envio = 0.0
		var dados := []
		for e: InimigoBase in inimigos_vivos():
			dados.append([e.name, e.estado_rede()])
		_snapshot_inimigos.rpc(dados)


func tremer(intensidade: float) -> void:
	_tremor = maxf(_tremor, intensidade)


# --- Golpes e estados (host decide) ----------------------------------------------

func pedir_golpe(r: Rect2, golpe: Dictionary) -> void:
	if Rede.e_host():
		_aplicar_golpe(r, golpe)
	else:
		_rpc_golpe.rpc_id(1, r, golpe)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_golpe(r: Rect2, golpe: Dictionary) -> void:
	if not Rede.e_host():
		return
	golpe["autor"] = multiplayer.get_remote_sender_id()
	_aplicar_golpe(r, golpe)


func _aplicar_golpe(r: Rect2, golpe: Dictionary) -> int:
	var alvos := alvos_em(r)
	for e: InimigoBase in alvos:
		e.receber_golpe(golpe)
	return alvos.size()


## Host: um golpe detonou um estado. Ex.: Congelado + impacto = Estilhaço.
func detonar(estado: String, alvo: InimigoBase, info: Dictionary, golpe: Dictionary) -> void:
	var def: Dictionary = Estados.DEFINICOES[estado]
	var res: Dictionary = Estados.RESULTADOS[def["resultado"]]
	var pos := alvo.global_position
	var autor_estado := int(info.get("autor", 0))
	var autor_golpe := int(golpe.get("autor", 0))
	var em_dupla := autor_estado != 0 and autor_golpe != 0 and autor_estado != autor_golpe
	_fx_combo.rpc(def["resultado"], pos, em_dupla)
	combo.emit(def["resultado"], em_dupla)
	alvo._tomar_dano(int(res["dano_chefe"] if alvo.e_chefe else res["dano"]), golpe)
	# Lascas: atingem quem está em volta (e podem estilhaçar outros congelados).
	for e: InimigoBase in inimigos_vivos():
		if e != alvo and e.global_position.distance_to(pos) <= float(res["raio"]):
			e.receber_golpe({"dano": res["dano_lascas"], "tags": res["tags_lascas"], "autor": autor_golpe})


func causar_dano_jogador(j: Jogador, dano: int, origem_x: float) -> void:
	if not Rede.e_host() or j.morto:
		return
	if _cooldown_dano.get(j.peer_id, 0.0) > 0.0:
		return
	_cooldown_dano[j.peer_id] = 0.5
	if j.e_local():
		j.receber_dano(dano, origem_x)
	else:
		j.receber_dano.rpc_id(j.peer_id, dano, origem_x)


func _verificar_dano_jogadores(delta: float) -> void:
	for id: int in _cooldown_dano.keys():
		_cooldown_dano[id] -= delta
	for j: Jogador in jogadores_vivos():
		var r := j.retangulo()
		for e: InimigoBase in inimigos_vivos():
			if e.causa_dano_contato() and r.intersects(e.retangulo()):
				causar_dano_jogador(j, e.dano_de_contato(), e.global_position.x)
				break


func anunciar_dano(e: InimigoBase, dano: int) -> void:
	_fx_dano.rpc(e.name, dano)


func anunciar_estado(e: InimigoBase, estado: String) -> void:
	_fx_estado.rpc(e.name, estado)


func anunciar_texto(pos: Vector2, msg: String, cor := Color.WHITE, tamanho := 16) -> void:
	_fx_texto.rpc(pos, msg, cor, tamanho)


func anunciar_impacto(pos: Vector2, forca: float) -> void:
	_fx_impacto.rpc(pos, forca)


func inimigo_morreu(e: InimigoBase) -> void:
	if e == chefe:
		_vencer_chefe()
	_fx_morte_inimigo.rpc(e.name)


func gerar_lasca(pos: Vector2) -> void:
	_contador_projeteis += 1
	_rpc_gerar_inimigo.rpc("lasca", "Lasca_%d" % _contador_projeteis, pos)


@rpc("authority", "call_local", "reliable")
func _rpc_gerar_inimigo(tipo: String, nome: String, pos: Vector2) -> void:
	_criar_inimigo(tipo, nome, pos)
	Efeitos.explosao(camada_efeitos, pos, Color(0.6, 0.55, 0.5), 12, 200.0)


@rpc("authority", "call_remote", "unreliable_ordered")
func _snapshot_inimigos(dados: Array) -> void:
	_snapshots_recebidos += 1
	for item: Array in dados:
		var e := camada_inimigos.get_node_or_null(NodePath(String(item[0])))
		if e is InimigoBase:
			e.aplicar_rede(item[1])
	_checar_teste()


@rpc("authority", "call_local", "reliable")
func _fx_dano(nome: String, dano: int) -> void:
	var e := camada_inimigos.get_node_or_null(nome) as InimigoBase
	if not e:
		return
	e.piscar()
	Efeitos.texto(camada_efeitos, e.global_position + Vector2(0, -e.tamanho.y * 0.5 - 10), str(dano), Color(1, 0.95, 0.8), 14, 0.6)
	Sons.tocar("acerto")
	Efeitos.pausa_impacto(get_tree(), 0.03)


@rpc("authority", "call_local", "reliable")
func _fx_estado(nome: String, estado: String) -> void:
	var e := camada_inimigos.get_node_or_null(nome) as InimigoBase
	if not e:
		return
	var cor := Estados.cor(estado)
	Efeitos.texto(camada_efeitos, e.global_position + Vector2(0, -e.tamanho.y * 0.5 - 30), Estados.DEFINICOES[estado]["nome"], cor, 14)
	Efeitos.explosao(camada_efeitos, e.global_position, cor, 10, 120.0, 4.0)
	Sons.tocar("congelou")


@rpc("authority", "call_local", "reliable")
func _fx_texto(pos: Vector2, msg: String, cor: Color, tamanho: int) -> void:
	Efeitos.texto(camada_efeitos, pos, msg, cor, tamanho, 1.2)


@rpc("authority", "call_local", "reliable")
func _fx_impacto(pos: Vector2, forca: float) -> void:
	Efeitos.explosao(camada_efeitos, pos, Color(0.6, 0.55, 0.5), int(20 * forca) + 6, 300.0 * forca + 100.0)
	tremer(14.0 * forca)
	Sons.tocar("impacto_chefe")


## Feedback forte de combo: nome na tela, som, partículas, tremor e pausa de impacto.
@rpc("authority", "call_local", "reliable")
func _fx_combo(resultado: String, pos: Vector2, em_dupla: bool) -> void:
	var res: Dictionary = Estados.RESULTADOS[resultado]
	var cor: Color = res["cor"]
	Efeitos.texto(camada_efeitos, pos + Vector2(0, -70), res["nome"], cor, 30, 1.2)
	if em_dupla:
		Efeitos.texto(camada_efeitos, pos + Vector2(0, -40), "Combo em dupla!", Color(1, 0.9, 0.5), 16, 1.2)
	Efeitos.explosao(camada_efeitos, pos, cor, 40, 420.0, 6.0)
	Efeitos.anel(camada_efeitos, pos, float(res["raio"]), cor, 0.35)
	Sons.tocar(res["som"])
	tremer(10.0)
	Efeitos.pausa_impacto(get_tree(), float(res["pausa"]))
	hud.registrar_combo(res["nome"], em_dupla)


@rpc("authority", "call_local", "reliable")
func _fx_morte_inimigo(nome: String) -> void:
	var e := camada_inimigos.get_node_or_null(nome) as InimigoBase
	if not e:
		return
	e.morto = true
	Efeitos.explosao(camada_efeitos, e.global_position, e.cor, 24, 260.0)
	Sons.tocar("morte", 0.7)
	if e != chefe:
		e.queue_free()
	else:
		e.visible = false
		e.process_mode = Node.PROCESS_MODE_DISABLED


# --- Projéteis ---------------------------------------------------------------------

func criar_projetil(tipo: String, pos: Vector2, dir: Vector2, dono: int) -> void:
	_contador_projeteis += 1
	var ident := "%d_%d" % [Rede.id_local(), _contador_projeteis]
	_rpc_criar_projetil.rpc(tipo, pos, dir, dono, ident)


@rpc("any_peer", "call_local", "reliable")
func _rpc_criar_projetil(tipo: String, pos: Vector2, dir: Vector2, dono: int, ident: String) -> void:
	var remetente := multiplayer.get_remote_sender_id()
	# Convidados só podem criar os próprios feitiços; o resto é do host.
	if remetente > 1 and (dono != remetente or Projetil.TIPOS[tipo]["alvo"] != "inimigos"):
		return
	var proj := Projetil.new()
	proj.jogo = self
	camada_projeteis.add_child(proj)
	proj.configurar(tipo, pos, dir, dono, ident)


func remover_projetil(ident: String) -> void:
	_rpc_remover_projetil.rpc(ident)


@rpc("authority", "call_local", "reliable")
func _rpc_remover_projetil(ident: String) -> void:
	var proj := camada_projeteis.get_node_or_null("P" + ident) as Projetil
	if proj:
		Efeitos.explosao(camada_efeitos, proj.global_position, proj.dados["cor"], 8, 150.0, 3.0)
		proj.queue_free()


func chuva_de_pedras(xs: Array) -> void:
	for x: float in xs:
		criar_projetil("pedra", Vector2(x, arena.position.y + 18.0), Vector2.DOWN, 0)


# --- Mundo: relíquia, descanso, porta e chefe --------------------------------------

func _verificar_interacoes() -> void:
	var j := jogador_local()
	if not j or j.morto:
		return
	var r := j.retangulo()
	if reliquia and not _pedindo_reliquia and r.grow(8).has_point(reliquia.position):
		_pedindo_reliquia = true
		if Rede.e_host():
			_pegar_reliquia(j.peer_id)
		else:
			_rpc_pedir_reliquia.rpc_id(1)
	var dentro := -1
	for i in pontos_descanso.size():
		if r.grow(10).has_point(pontos_descanso[i]):
			dentro = i
	if dentro != _descanso_atual and dentro >= 0:
		j.descansar(pontos_descanso[dentro])
		hud.mostrar_aviso("Você descansou. Vida cheia e mundo salvo.")
		Sons.tocar("descanso")
		if Rede.e_host():
			Mundo.salvar()
		else:
			_rpc_salvar.rpc_id(1)
	_descanso_atual = dentro


@rpc("any_peer", "call_remote", "reliable")
func _rpc_salvar() -> void:
	if Rede.e_host():
		Mundo.salvar()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pedir_reliquia() -> void:
	if Rede.e_host():
		_pegar_reliquia(multiplayer.get_remote_sender_id())


func _pegar_reliquia(quem: int) -> void:
	if Mundo.tem("pulo_duplo"):
		return
	Mundo.liberar("pulo_duplo")
	var nome := "Alguém"
	if jogadores.has(quem):
		nome = jogadores[quem].p["nome"]
	_rpc_reliquia_pega.rpc(nome)


@rpc("authority", "call_local", "reliable")
func _rpc_reliquia_pega(quem: String) -> void:
	if reliquia:
		Efeitos.explosao(camada_efeitos, reliquia.position, Color(0.85, 1.0, 0.9), 30, 260.0)
		reliquia.queue_free()
		reliquia = null
	Sons.tocar("reliquia")
	var local := jogador_local()
	var versao := ""
	if local:
		versao = "Sua versão: %s." % local.p["nome_pulo_duplo"]
	hud.mostrar_banner("Pena do Vento", "%s encontrou a relíquia. Pulo duplo liberado para todos. %s" % [quem, versao])


func _ao_mudar_mundo() -> void:
	for j: Jogador in jogadores.values():
		j.atualizar_vida_maxima()
	if Mundo.tem("pulo_duplo") and reliquia:
		reliquia.queue_free()
		reliquia = null
	hud.atualizar_habilidades()


func _aplicar_porta(fechada: bool) -> void:
	porta_fechada = fechada
	if porta:
		porta.visible = fechada
		for c in porta.get_children():
			if c is CollisionShape2D:
				c.set_deferred("disabled", not fechada)


@rpc("authority", "call_local", "reliable")
func _rpc_porta(fechada: bool) -> void:
	_aplicar_porta(fechada)
	if fechada:
		Sons.tocar("impacto_chefe")


## Host: começa, reinicia ou termina a luta contra o chefe.
func _verificar_luta() -> void:
	if not chefe or vitoria:
		return
	if not luta_ativa:
		for j: Jogador in jogadores_vivos():
			if j.global_position.x > arena.position.x + 3 * T:
				_iniciar_luta()
				return
	elif jogadores_vivos().is_empty():
		_reiniciar_luta()


func _iniciar_luta() -> void:
	luta_ativa = true
	chefe.preparar(jogadores.size())
	chefe.acordar()
	_rpc_porta.rpc(true)
	# Quem ficou do lado de fora entra junto.
	for j: Jogador in jogadores.values():
		if j.global_position.x < arena.position.x:
			if j.e_local():
				j.teleportar(ponto_arena)
			else:
				j.teleportar.rpc_id(j.peer_id, ponto_arena)
	_rpc_luta.rpc(true, chefe.vida_max)


func _reiniciar_luta() -> void:
	luta_ativa = false
	chefe.resetar()
	for e: InimigoBase in inimigos_vivos():
		if String(e.name).begins_with("Lasca"):
			e.morto = true
			_fx_morte_inimigo.rpc(e.name)
	_rpc_porta.rpc(false)
	_rpc_luta.rpc(false, chefe.vida_max)


@rpc("authority", "call_local", "reliable")
func _rpc_luta(ativa: bool, vida_max_chefe: int) -> void:
	luta_ativa = ativa
	if chefe:
		chefe.vida_max = vida_max_chefe
		if not Rede.e_host():
			chefe.vida = vida_max_chefe
	if ativa:
		Sons.tocar("chefe")
		var extra := " Coop: mais vida e ataques duplos." if Rede.em_coop() else ""
		hud.mostrar_banner("Colosso de Pedra", "Congele e estilhace!" + extra)
	else:
		hud.mostrar_banner("Vocês caíram", "O Colosso volta a dormir. Tente de novo.")


func _vencer_chefe() -> void:
	vitoria = true
	luta_ativa = false
	Mundo.chefe_derrotado = true
	Mundo.vida_bonus += 20
	Mundo.salvar()
	Mundo.sincronizar()
	Mundo.mudou.emit()
	_rpc_porta.rpc(false)
	_rpc_vitoria.rpc()


@rpc("authority", "call_local", "reliable")
func _rpc_vitoria() -> void:
	vitoria = true
	luta_ativa = false
	Sons.tocar("reliquia", 0.7)
	hud.mostrar_banner("Colosso derrotado!", "Coração de Pedra: +20 de vida máxima para todos. Fim do protótipo.", 6.0)


# --- Entrada e saída de jogadores ------------------------------------------------

func _ao_sair_jogador(id: int) -> void:
	if jogadores.has(id):
		var j: Jogador = jogadores[id]
		jogadores.erase(id)
		j.queue_free()
		hud.mostrar_aviso("Um jogador saiu da partida.")


func registrar_estado_remoto(id: int) -> void:
	_estados_remotos[id] = int(_estados_remotos.get(id, 0)) + 1
	_checar_teste()


# --- Teste de rede automático (linha de comando: -- --teste-rede) --------------------

func _checar_teste() -> void:
	if _teste_ok or not Rede.args.has("teste-rede") or not ativo:
		return
	for id: int in jogadores:
		if id != Rede.id_local() and int(_estados_remotos.get(id, 0)) < 10:
			return
	if not Rede.e_host() and _snapshots_recebidos < 10:
		return
	if jogadores.size() < 2:
		return
	_teste_ok = true
	print("TESTE_REDE_OK id=%d jogadores=%d classe=%s inimigos=%d" % [Rede.id_local(), jogadores.size(), Rede.classe_local, inimigos_vivos().size()])
	get_tree().create_timer(1.0).timeout.connect(get_tree().quit.bind(0))


func _falhar_teste() -> void:
	if not _teste_ok:
		print("TESTE_REDE_FALHOU id=%d ativo=%s jogadores=%d remotos=%s snapshots=%d" % [Rede.id_local(), ativo, jogadores.size(), _estados_remotos, _snapshots_recebidos])
		get_tree().quit(1)
