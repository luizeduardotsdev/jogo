extends CanvasLayer
## Interface da partida: vida, habilidades do mundo, barra do chefe, avisos.

var jogo: Node
var _vidas: VBoxContainer
var _habilidades: Label
var _chefe_caixa: VBoxContainer
var _chefe_barra: ProgressBar
var _banner: VBoxContainer
var _banner_titulo: Label
var _banner_texto: Label
var _aviso: Label
var _ajuda: Label
var _espera: Label
var _combo: Label
var _tempo_banner := 0.0
var _tempo_aviso := 0.0
var _tempo_combo := 0.0
var _barras := {}  # peer_id -> ProgressBar


func configurar(j: Node) -> void:
	jogo = j
	layer = 10
	var raiz := Control.new()
	raiz.set_anchors_preset(Control.PRESET_FULL_RECT)
	raiz.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(raiz)

	_vidas = VBoxContainer.new()
	_vidas.position = Vector2(16, 12)
	raiz.add_child(_vidas)
	for id: int in jogo.jogadores:
		_criar_barra_jogador(jogo.jogadores[id])

	_habilidades = _rotulo(13, Color(0.85, 0.9, 1.0))
	_habilidades.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_habilidades.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_posicionar(_habilidades, -436, 12, 420, 60)
	raiz.add_child(_habilidades)
	atualizar_habilidades()

	_chefe_caixa = VBoxContainer.new()
	_chefe_caixa.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_posicionar(_chefe_caixa, -300, -64, 600, 40)
	_chefe_caixa.visible = false
	raiz.add_child(_chefe_caixa)
	var nome_chefe := _rotulo(16, Color(1, 0.8, 0.6))
	nome_chefe.text = "Colosso de Pedra"
	nome_chefe.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_chefe_caixa.add_child(nome_chefe)
	_chefe_barra = _barra(Color(0.85, 0.3, 0.25), Vector2(600, 14))
	_chefe_caixa.add_child(_chefe_barra)

	_banner = VBoxContainer.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_posicionar(_banner, -400, 110, 800, 80)
	raiz.add_child(_banner)
	_banner_titulo = _rotulo(34, Color(1, 0.95, 0.8))
	_banner_titulo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_child(_banner_titulo)
	_banner_texto = _rotulo(16, Color(0.9, 0.9, 0.95))
	_banner_texto.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_texto.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_banner_texto.custom_minimum_size = Vector2(800, 0)
	_banner.add_child(_banner_texto)
	_banner.modulate.a = 0.0

	_combo = _rotulo(22, Color(0.6, 0.92, 1.0))
	_combo.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_posicionar(_combo, -320, -20, 300, 40)
	_combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	raiz.add_child(_combo)

	_aviso = _rotulo(15, Color(1, 0.9, 0.6))
	_aviso.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_posicionar(_aviso, -400, -120, 800, 24)
	_aviso.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	raiz.add_child(_aviso)

	_ajuda = _rotulo(12, Color(0.75, 0.75, 0.8))
	_ajuda.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_posicionar(_ajuda, 16, -150, 520, 140)
	_ajuda.text = _texto_ajuda()
	raiz.add_child(_ajuda)

	_espera = _rotulo(20, Color.WHITE)
	_espera.set_anchors_preset(Control.PRESET_CENTER)
	_posicionar(_espera, -300, -20, 600, 40)
	_espera.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_espera.text = "Esperando os jogadores carregarem a área..."
	raiz.add_child(_espera)


func _texto_ajuda() -> String:
	var local: Jogador = jogo.jogador_local()
	var t := "Mover: A/D ou setas    Pular: Espaço ou Z    Atacar: J ou X    Dash: K, C ou Shift\n"
	t += "Ataque pra baixo (pogo): no ar, segure baixo e ataque\n"
	if local and local.classe == "paladino":
		t += "Defender: L ou V (solte e aperte na hora certa pra aparar)\n"
		t += "Sua investida e seu martelo estilhaçam inimigos congelados\n"
	else:
		t += "Segure o ataque pra carregar a Lança de Gelo (congela)\n"
		t += "Seu orbe pra baixo estilhaça congelados; com o paladino é mais rápido\n"
	t += "F1: esconder ajuda    Esc: voltar ao menu"
	return t


func _criar_barra_jogador(j: Jogador) -> void:
	var linha := HBoxContainer.new()
	var nome := _rotulo(14 if j.e_local() else 12, j.p["cor"])
	nome.text = j.p["nome"] + (" (você)" if j.e_local() else "")
	nome.custom_minimum_size = Vector2(130, 0)
	linha.add_child(nome)
	var tamanho := Vector2(220, 14) if j.e_local() else Vector2(160, 10)
	var barra := _barra(Color(0.35, 0.85, 0.45), tamanho)
	linha.add_child(barra)
	_vidas.add_child(linha)
	_barras[j.peer_id] = barra
	j.tree_exiting.connect(linha.queue_free)


## Posição relativa à âncora (funciona em qualquer resolução).
func _posicionar(c: Control, x: float, y: float, w: float, h: float) -> void:
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


func _rotulo(tamanho: int, cor: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _barra(cor: Color, tamanho: Vector2) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = tamanho
	b.show_percentage = false
	var fundo := StyleBoxFlat.new()
	fundo.bg_color = Color(0.1, 0.1, 0.12, 0.85)
	var cheio := StyleBoxFlat.new()
	cheio.bg_color = cor
	b.add_theme_stylebox_override("background", fundo)
	b.add_theme_stylebox_override("fill", cheio)
	return b


func atualizar_habilidades() -> void:
	if not _habilidades:
		return
	var local: Jogador = jogo.jogador_local()
	var t := "Habilidades do mundo\n"
	if Mundo.tem("pulo_duplo"):
		var versao: String = local.p["nome_pulo_duplo"] if local else ""
		t += "Pulo duplo: liberado (%s)\n" % versao
	else:
		t += "Pulo duplo: falta a Pena do Vento\n"
	if Mundo.vida_bonus > 0:
		t += "Vida bônus do mundo: +%d" % Mundo.vida_bonus
	_habilidades.text = t


func mostrar_banner(titulo: String, texto: String, duracao := 3.5) -> void:
	_banner_titulo.text = titulo
	_banner_texto.text = texto
	_tempo_banner = duracao


func mostrar_aviso(texto: String) -> void:
	_aviso.text = texto
	_tempo_aviso = 2.5


func registrar_combo(nome: String, em_dupla: bool) -> void:
	_combo.text = nome + ("  em dupla" if em_dupla else "")
	_tempo_combo = 1.5


func menu_aberto() -> bool:
	return false


func _process(delta: float) -> void:
	_espera.visible = not jogo.ativo
	for id: int in _barras:
		if jogo.jogadores.has(id):
			var j: Jogador = jogo.jogadores[id]
			var b: ProgressBar = _barras[id]
			b.max_value = j.vida_max
			b.value = j.vida
	var chefe: Chefe = jogo.chefe
	_chefe_caixa.visible = chefe != null and jogo.luta_ativa
	if _chefe_caixa.visible:
		_chefe_barra.max_value = chefe.vida_max
		_chefe_barra.value = chefe.vida
	_tempo_banner -= delta
	_banner.modulate.a = clampf(_tempo_banner, 0.0, 1.0)
	_tempo_aviso -= delta
	_aviso.modulate.a = clampf(_tempo_aviso, 0.0, 1.0)
	_tempo_combo -= delta
	_combo.modulate.a = clampf(_tempo_combo, 0.0, 1.0)
	if Input.is_action_just_pressed("ajuda"):
		_ajuda.visible = not _ajuda.visible
