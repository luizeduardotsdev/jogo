extends Node
## Conexão direta por IP/LAN com o multiplayer embutido do Godot (ENet).
## O host (peer 1) é a autoridade: decide inimigos, estados, dano e loot.
## No modo solo usamos o OfflineMultiplayerPeer: o mesmo código roda com um
## jogador só, e ele é o próprio host.
## Mais tarde: trocar o ENet por um relay (Steam ou Epic) sem mexer no jogo.

signal jogadores_mudaram
signal erro(mensagem: String)
signal conectado
signal jogador_saiu(id: int)
signal partida_comecou

const PORTA := 7777
const MAX_JOGADORES := 2
const CENA_JOGO := "res://cenas/jogo.tscn"
const CENA_MENU := "res://cenas/menu.tscn"

## peer_id -> {"classe": "paladino"}
var jogadores := {}
var classe_local := "paladino"
var solo := false
var em_partida := false
## Mensagem mostrada no menu quando voltamos pra ele (ex.: "o host saiu").
var mensagem_menu := ""
## Argumentos de linha de comando depois de "--" (usados nos testes).
var args := {}

var _prontos := {}


func _ready() -> void:
	multiplayer.peer_connected.connect(_ao_conectar_peer)
	multiplayer.peer_disconnected.connect(_ao_desconectar_peer)
	multiplayer.connected_to_server.connect(_ao_conectar_servidor)
	multiplayer.connection_failed.connect(_ao_falhar_conexao)
	multiplayer.server_disconnected.connect(_ao_cair_servidor)
	for a in OS.get_cmdline_user_args():
		var partes := a.trim_prefix("--").split("=", true, 1)
		args[partes[0]] = partes[1] if partes.size() > 1 else "true"


func e_host() -> bool:
	return multiplayer.is_server()


func id_local() -> int:
	return multiplayer.get_unique_id()


func em_coop() -> bool:
	return jogadores.size() > 1


# --- Iniciar -----------------------------------------------------------------

func jogar_solo(classe: String) -> void:
	encerrar()
	solo = true
	classe_local = classe
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	jogadores = {1: {"classe": classe}}
	Mundo.carregar()
	iniciar_partida()


func criar_partida(classe: String) -> Error:
	encerrar()
	var peer := ENetMultiplayerPeer.new()
	var e := peer.create_server(PORTA, MAX_JOGADORES - 1)
	if e != OK:
		return e
	multiplayer.multiplayer_peer = peer
	classe_local = classe
	jogadores = {1: {"classe": classe}}
	Mundo.carregar()
	jogadores_mudaram.emit()
	return OK


func entrar(ip: String, classe: String) -> Error:
	encerrar()
	var peer := ENetMultiplayerPeer.new()
	var e := peer.create_client(ip.strip_edges(), PORTA)
	if e != OK:
		return e
	multiplayer.multiplayer_peer = peer
	classe_local = classe
	return OK


## Host: carrega a área em todos os computadores.
func iniciar_partida() -> void:
	if not e_host():
		return
	_prontos.clear()
	_carregar_jogo.rpc(jogadores, Mundo.para_dict())


func encerrar() -> void:
	if multiplayer.multiplayer_peer and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	jogadores = {}
	_prontos.clear()
	em_partida = false
	solo = false


func voltar_ao_menu(mensagem := "") -> void:
	encerrar()
	mensagem_menu = mensagem
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file(CENA_MENU)


# --- Lobby -------------------------------------------------------------------

func _ao_conectar_servidor() -> void:
	_registrar.rpc_id(1, classe_local)
	conectado.emit()


@rpc("any_peer", "call_remote", "reliable")
func _registrar(classe: String) -> void:
	if not e_host():
		return
	var id := multiplayer.get_remote_sender_id()
	if em_partida:
		_recusar.rpc_id(id, "A partida já começou. Peça pro host abrir uma nova.")
		return
	if not ClasseDados.CLASSES.has(classe):
		_recusar.rpc_id(id, "Classe desconhecida.")
		return
	for j: Dictionary in jogadores.values():
		if j["classe"] == classe:
			_recusar.rpc_id(id, "Essa classe já está em uso nesse mundo. Escolha a outra.")
			return
	jogadores[id] = {"classe": classe}
	_atualizar_lista.rpc(jogadores)
	jogadores_mudaram.emit()


@rpc("authority", "call_remote", "reliable")
func _atualizar_lista(lista: Dictionary) -> void:
	jogadores = lista
	jogadores_mudaram.emit()


@rpc("authority", "call_remote", "reliable")
func _recusar(mensagem: String) -> void:
	encerrar()
	erro.emit(mensagem)


func _ao_conectar_peer(_id: int) -> void:
	pass


func _ao_desconectar_peer(id: int) -> void:
	if not jogadores.has(id):
		return
	jogadores.erase(id)
	_prontos.erase(id)
	if e_host():
		_atualizar_lista.rpc(jogadores)
	jogadores_mudaram.emit()
	jogador_saiu.emit(id)


func _ao_falhar_conexao() -> void:
	encerrar()
	erro.emit("Não deu pra conectar. Confira o IP e se o host está com a partida aberta.")


func _ao_cair_servidor() -> void:
	voltar_ao_menu("O host saiu da partida. Você voltou ao menu.")


# --- Partida -----------------------------------------------------------------

@rpc("authority", "call_local", "reliable")
func _carregar_jogo(lista: Dictionary, mundo: Dictionary) -> void:
	jogadores = lista
	Mundo.de_dict(mundo)
	em_partida = true
	get_tree().change_scene_to_file(CENA_JOGO)


## Chamado pela cena do jogo quando ela termina de montar a área.
func avisar_pronto() -> void:
	if e_host():
		_marcar_pronto(1)
	else:
		_pronto.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _pronto() -> void:
	_marcar_pronto(multiplayer.get_remote_sender_id())


func _marcar_pronto(id: int) -> void:
	_prontos[id] = true
	for j: int in jogadores:
		if not _prontos.has(j):
			return
	_comecar.rpc()


@rpc("authority", "call_local", "reliable")
func _comecar() -> void:
	partida_comecou.emit()
