extends Control
## Menu inicial: escolher classe, jogar sozinho, criar partida ou entrar por IP.

var _classe := "paladino"
var _botoes_classe := {}
var _descricao: Label
var _status: Label
var _ip: LineEdit
var _principal: VBoxContainer
var _lobby: VBoxContainer
var _lista: Label
var _comecar: Button
var _info_ip: Label


func _ready() -> void:
	var fundo := ColorRect.new()
	fundo.color = Color(0.06, 0.06, 0.09)
	fundo.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(fundo)

	var centro := CenterContainer.new()
	centro.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(centro)
	var coluna := VBoxContainer.new()
	coluna.custom_minimum_size = Vector2(520, 0)
	coluna.add_theme_constant_override("separation", 12)
	centro.add_child(coluna)

	var titulo := _rotulo("Metroidvania Coop", 40, Color(1, 0.92, 0.75))
	coluna.add_child(titulo)
	coluna.add_child(_rotulo("Protótipo: 2 classes, 1 área, 1 chefe. Solo ou coop por IP/LAN.", 14, Color(0.7, 0.7, 0.8)))

	coluna.add_child(_rotulo("Escolha a classe (é definitiva no jogo final)", 16, Color.WHITE))
	var linha_classes := HBoxContainer.new()
	linha_classes.add_theme_constant_override("separation", 10)
	coluna.add_child(linha_classes)
	for c: String in ClasseDados.CLASSES:
		var b := Button.new()
		b.text = ClasseDados.DADOS[c]["nome"]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(255, 44)
		b.pressed.connect(_escolher_classe.bind(c))
		linha_classes.add_child(b)
		_botoes_classe[c] = b
	_descricao = _rotulo("", 13, Color(0.8, 0.8, 0.85))
	_descricao.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coluna.add_child(_descricao)

	_principal = VBoxContainer.new()
	_principal.add_theme_constant_override("separation", 8)
	coluna.add_child(_principal)
	_principal.add_child(_botao("Jogar sozinho", _jogar_solo))
	_principal.add_child(_botao("Criar partida (você é o host)", _criar))
	var linha_ip := HBoxContainer.new()
	_ip = LineEdit.new()
	_ip.placeholder_text = "IP do host, ex.: 192.168.0.10"
	_ip.text = "127.0.0.1"
	_ip.custom_minimum_size = Vector2(330, 40)
	_ip.text_submitted.connect(func(_t: String) -> void: _entrar())
	linha_ip.add_child(_ip)
	var entrar := _botao("Entrar na partida", _entrar)
	entrar.custom_minimum_size = Vector2(180, 40)
	linha_ip.add_child(entrar)
	_principal.add_child(linha_ip)
	var apagar := _botao("Apagar mundo salvo", _apagar_mundo)
	apagar.flat = true
	_principal.add_child(apagar)

	_lobby = VBoxContainer.new()
	_lobby.add_theme_constant_override("separation", 8)
	_lobby.visible = false
	coluna.add_child(_lobby)
	_info_ip = _rotulo("", 14, Color(0.8, 0.9, 1.0))
	_info_ip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby.add_child(_info_ip)
	_lista = _rotulo("", 15, Color.WHITE)
	_lobby.add_child(_lista)
	_comecar = _botao("Começar", _comecar_partida)
	_lobby.add_child(_comecar)
	_lobby.add_child(_botao("Sair do lobby", _sair_lobby))

	_status = _rotulo(Rede.mensagem_menu, 14, Color(1, 0.75, 0.5))
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	coluna.add_child(_status)
	Rede.mensagem_menu = ""

	Rede.jogadores_mudaram.connect(_atualizar_lobby)
	Rede.erro.connect(_ao_erro)
	Rede.conectado.connect(func() -> void: _status.text = "Conectado. Esperando o host começar.")

	_escolher_classe(Rede.classe_local)
	_automatizar()


func _rotulo(texto: String, tamanho: int, cor: Color) -> Label:
	var l := Label.new()
	l.text = texto
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_color_override("font_color", cor)
	return l


func _botao(texto: String, acao: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(0, 40)
	b.pressed.connect(acao)
	return b


func _escolher_classe(c: String) -> void:
	_classe = c
	for nome: String in _botoes_classe:
		_botoes_classe[nome].button_pressed = nome == c
	var d: Dictionary = ClasseDados.DADOS[c]
	_descricao.text = "%s: %s\nPulo duplo: %s. Dash: %s. Pogo: %s." % [d["nome"], d["papel"], d["nome_pulo_duplo"], d["nome_dash"], d["nome_pogo"]]


func _jogar_solo() -> void:
	Rede.jogar_solo(_classe)


func _criar() -> void:
	var e := Rede.criar_partida(_classe)
	if e != OK:
		_status.text = "Não deu pra abrir a partida na porta %d (erro %d). Outra partida já está aberta?" % [Rede.PORTA, e]
		return
	_mostrar_lobby(true)
	var ips := []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254"):
			ips.append(ip)
	var lista_ips := ", ".join(ips) if not ips.is_empty() else "veja o IP do seu computador na rede"
	_info_ip.text = "Partida aberta na porta %d. Passe seu IP pro outro jogador: %s" % [Rede.PORTA, lista_ips]
	_atualizar_lobby()


func _entrar() -> void:
	if _ip.text.strip_edges().is_empty():
		_status.text = "Digite o IP do host."
		return
	var e := Rede.entrar(_ip.text, _classe)
	if e != OK:
		_status.text = "Não deu pra iniciar a conexão (erro %d)." % e
		return
	_status.text = "Conectando em %s..." % _ip.text
	_mostrar_lobby(false)
	_info_ip.text = "Você está entrando no mundo do host."


func _mostrar_lobby(host: bool) -> void:
	_principal.visible = false
	_lobby.visible = true
	_comecar.visible = host
	for b: Button in _botoes_classe.values():
		b.disabled = true


func _sair_lobby() -> void:
	Rede.encerrar()
	_principal.visible = true
	_lobby.visible = false
	for b: Button in _botoes_classe.values():
		b.disabled = false
	_status.text = ""


func _atualizar_lobby() -> void:
	var t := "Jogadores (%d/%d):\n" % [Rede.jogadores.size(), Rede.MAX_JOGADORES]
	var ids: Array = Rede.jogadores.keys()
	ids.sort()
	for id: int in ids:
		var c: String = Rede.jogadores[id]["classe"]
		t += "  %s%s\n" % [ClasseDados.DADOS[c]["nome"], " (host)" if id == 1 else ""]
	_lista.text = t
	if Rede.e_host() and Rede.jogadores.size() < Rede.MAX_JOGADORES:
		_comecar.text = "Começar (dá pra começar sozinho)"
	else:
		_comecar.text = "Começar"
	if Rede.args.has("auto") and Rede.e_host() and Rede.jogadores.size() >= Rede.MAX_JOGADORES:
		_comecar_partida()


func _comecar_partida() -> void:
	Rede.iniciar_partida()


func _ao_erro(mensagem: String) -> void:
	_sair_lobby()
	_status.text = mensagem


func _apagar_mundo() -> void:
	Mundo.apagar_save()
	_status.text = "Mundo apagado. A próxima partida começa do zero."


## Atalhos de linha de comando (usados nos testes):
##   godot -- --solo --classe=mago
##   godot -- --host --classe=paladino --auto
##   godot -- --entrar=127.0.0.1 --classe=mago
func _automatizar() -> void:
	var a := Rede.args
	if a.has("classe") and ClasseDados.CLASSES.has(a["classe"]):
		_escolher_classe(a["classe"])
	if a.has("novo-mundo"):
		Mundo.apagar_save()
	if a.has("solo"):
		_jogar_solo.call_deferred()
	elif a.has("host"):
		_criar.call_deferred()
	elif a.has("entrar"):
		_ip.text = a["entrar"]
		_entrar.call_deferred()
