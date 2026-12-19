extends Node
## Progressão do mundo. Pertence ao save do host, não ao jogador:
## uma relíquia encontrada por qualquer um vale para todos os personagens,
## cada um na versão da sua classe.

signal mudou

const PASTA_SAVE := "user://mundo"
const ARQUIVO_SAVE := "user://mundo/mundo.json"
const VERSAO_SAVE := 1

## Habilidades de movimento liberadas no mundo.
var habilidades := {"pulo_duplo": false}
## Poder base: igual para todo mundo no mesmo ponto do jogo.
var vida_bonus := 0
var chefe_derrotado := false
## Os testes desligam a gravação pra não mexer no save de quem roda.
var gravar := true


func para_dict() -> Dictionary:
	return {
		"versao": VERSAO_SAVE,
		"habilidades": habilidades.duplicate(),
		"vida_bonus": vida_bonus,
		"chefe_derrotado": chefe_derrotado,
	}


func de_dict(d: Dictionary) -> void:
	var h: Dictionary = d.get("habilidades", {})
	for nome: String in habilidades:
		habilidades[nome] = bool(h.get(nome, false))
	vida_bonus = int(d.get("vida_bonus", 0))
	chefe_derrotado = bool(d.get("chefe_derrotado", false))
	mudou.emit()


func tem(habilidade: String) -> bool:
	return bool(habilidades.get(habilidade, false))


func resetar() -> void:
	habilidades = {"pulo_duplo": false}
	vida_bonus = 0
	chefe_derrotado = false
	mudou.emit()


func carregar() -> void:
	resetar()
	if not FileAccess.file_exists(ARQUIVO_SAVE):
		return
	var texto := FileAccess.get_file_as_string(ARQUIVO_SAVE)
	var dados: Variant = JSON.parse_string(texto)
	if dados is Dictionary:
		de_dict(dados)


## Só o host grava. O mundo inteiro fica numa pasta só (save portátil).
func salvar() -> void:
	if not multiplayer.is_server() or not gravar:
		return
	DirAccess.make_dir_recursive_absolute(PASTA_SAVE)
	var f := FileAccess.open(ARQUIVO_SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(para_dict(), "\t"))


func apagar_save() -> void:
	if FileAccess.file_exists(ARQUIVO_SAVE):
		DirAccess.remove_absolute(ARQUIVO_SAVE)
	resetar()


## Host: libera uma habilidade para o mundo inteiro e avisa os convidados.
func liberar(habilidade: String) -> void:
	if not multiplayer.is_server():
		return
	habilidades[habilidade] = true
	salvar()
	sincronizar()
	mudou.emit()


func sincronizar() -> void:
	if multiplayer.is_server() and multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		_receber.rpc(para_dict())


@rpc("authority", "call_remote", "reliable")
func _receber(d: Dictionary) -> void:
	de_dict(d)
