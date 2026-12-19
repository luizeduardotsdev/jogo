extends Node2D
## Teste do sistema de estados: Congelado + impacto = Estilhaço.
## Também confere a reação em cadeia (lascas estilhaçam outro congelado),
## o combo em dupla e a resistência do chefe.
## Rodar: godot --headless --path . --fixed-fps 60 res://tests/teste_sinergia.tscn

var falhas := 0
var combos: Array = []


func _ready() -> void:
	Mundo.gravar = false
	Mundo.resetar()
	Rede.jogadores = {1: {"classe": "paladino"}}
	var jogo: Node = load("res://cenas/jogo.tscn").instantiate()
	add_child(jogo)
	jogo.combo.connect(func(r: String, d: bool) -> void: combos.append([r, d]))
	await get_tree().physics_frame
	_conferir("partida começou", jogo.ativo)

	var e1: InimigoBase = jogo.camada_inimigos.get_node("Rastejante_32_18")
	var e2: InimigoBase = jogo._criar_inimigo("rastejante", "Vizinho", e1.global_position + Vector2(60, 0))
	for e: Rastejante in [e1, e2]:
		e.velocidade = 0.0

	# Mago (jogador 2) congela os dois.
	var gelo := {"dano": 14, "tags": ["magia"], "estado": "congelado", "autor": 2}
	jogo._aplicar_golpe(e1.retangulo(), gelo.duplicate())
	jogo._aplicar_golpe(e2.retangulo(), gelo.duplicate())
	_conferir("rastejante congelado", e1.estados.has("congelado") and e1.imobilizado())
	_conferir("vizinho congelado", e2.estados.has("congelado"))
	_conferir("congelado não causa dano de contato", not e1.causa_dano_contato())

	# Paladino (jogador 1) acerta com impacto (investida): estilhaça e as lascas
	# estilhaçam o vizinho em cadeia.
	jogo._aplicar_golpe(e1.retangulo(), {"dano": 8, "tags": ["impacto", "investida"], "autor": 1})
	_conferir("dois estilhaços (um em cadeia)", combos.size() == 2)
	_conferir("primeiro estilhaço foi combo em dupla", not combos.is_empty() and combos[0][1] == true)
	_conferir("rastejante morreu", e1.morto)
	_conferir("vizinho morreu na cadeia", e2.morto)

	# Golpe sem impacto não detona.
	var e3: InimigoBase = jogo.camada_inimigos.get_node("Rastejante_40_18")
	e3.receber_golpe({"dano": 1, "tags": ["magia"], "estado": "congelado", "autor": 1})
	e3.receber_golpe({"dano": 1, "tags": ["corte"], "autor": 1})
	_conferir("corte não estilhaça", e3.estados.has("congelado") and combos.size() == 2)

	# Chefe: estilhaço dá dano alto e depois ele resiste ao gelo por um tempo.
	var chefe: Chefe = jogo.chefe
	chefe.acordar()
	var vida0 := chefe.vida
	chefe.receber_golpe({"dano": 14, "tags": ["magia"], "estado": "congelado", "autor": 1})
	_conferir("chefe congelado", chefe.estados.has("congelado"))
	chefe.receber_golpe({"dano": 18, "tags": ["impacto"], "autor": 1})
	_conferir("chefe levou o dano do estilhaço", vida0 - chefe.vida == 14 + 70 + 18)
	chefe.receber_golpe({"dano": 14, "tags": ["magia"], "estado": "congelado", "autor": 1})
	_conferir("chefe resiste a novo congelamento", not chefe.estados.has("congelado"))

	print("RESULTADO: %s" % ("OK" if falhas == 0 else "%d falha(s)" % falhas))
	get_tree().quit(1 if falhas > 0 else 0)


func _conferir(nome: String, ok: bool) -> void:
	print("  [%s] %s" % ["ok" if ok else "FALHOU", nome])
	if not ok:
		falhas += 1
