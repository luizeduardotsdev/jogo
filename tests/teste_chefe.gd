extends Node2D
## Teste de fumaça da luta: um "robô" joga de mago contra o chefe por 40 s
## (carrega gelo, solta, pula e faz pogo). Confere que a luta começa, que o
## chefe ataca e leva dano, e que nada quebra.
## Rodar: godot --headless --path . --fixed-fps 60 res://tests/teste_chefe.tscn

var falhas := 0
var combos := 0


func _ready() -> void:
	Mundo.gravar = false
	seed(7)  # o chefe sorteia ataques: semente fixa deixa o teste repetível
	Mundo.resetar()
	Rede.jogadores = {1: {"classe": "mago"}}
	var jogo: Node = load("res://cenas/jogo.tscn").instantiate()
	add_child(jogo)
	await get_tree().physics_frame
	var j: Jogador = jogo.jogador_local()
	j.entrada_manual = true
	# Robô resistente, pra luta durar o teste inteiro.
	j.vida_max = 2000
	j.vida = 2000
	j.global_position = jogo.ponto_arena + Vector2(4 * 32, 0)
	var chefe: Chefe = jogo.chefe
	var vida0 := chefe.vida
	var fases_vistas := {}
	var luta_comecou := false
	var porta_fechou := false
	jogo.combo.connect(func(_r: String, _d: bool) -> void: combos += 1)
	var menor_vida_chefe := vida0
	var menor_vida_jogador := j.vida
	for q in 60 * 40:
		var ciclo := q % 90
		var x := signf(chefe.global_position.x - j.global_position.x)
		j.entrada = {
			"x": x * 0.0 if ciclo < 50 else x,
			"baixo": ciclo >= 70,
			"cima": false,
			"pular": ciclo >= 60 and ciclo < 75,
			"atacar": ciclo < 40 or (ciclo >= 72 and ciclo < 74),
			"dash": false,
			"defender": false,
		}
		await get_tree().physics_frame
		fases_vistas[chefe.fase] = true
		menor_vida_chefe = mini(menor_vida_chefe, chefe.vida)
		menor_vida_jogador = mini(menor_vida_jogador, j.vida)
		luta_comecou = luta_comecou or jogo.luta_ativa
		if q % 240 == 0 and Rede.args.has("debug"):
			print("q=%d j=%s c=%s fase=%d vida=%d/%d luta=%s alvo=%s" % [q, j.global_position, chefe.global_position, chefe.fase, j.vida, chefe.vida, jogo.luta_ativa, chefe.alvo])
		porta_fechou = porta_fechou or jogo.porta_fechada
		if chefe.morto:
			break
	_conferir("luta começou", luta_comecou)
	_conferir("porta fechou", porta_fechou)
	_conferir("chefe usou 3 ataques", fases_vistas.has(Chefe.Fase.INVESTIDA) and fases_vistas.has(Chefe.Fase.SALTO) and fases_vistas.has(Chefe.Fase.PREP_CHUVA))
	_conferir("chefe levou dano", menor_vida_chefe < vida0)
	_conferir("jogador levou dano em algum momento", menor_vida_jogador < j.vida_max)
	print("  menor vida do chefe: %d/%d, menor vida do jogador: %d, combos: %d" % [menor_vida_chefe, chefe.vida_max, menor_vida_jogador, combos])
	print("RESULTADO: %s" % ("OK" if falhas == 0 else "%d falha(s)" % falhas))
	get_tree().quit(1 if falhas > 0 else 0)


func _conferir(nome: String, ok: bool) -> void:
	print("  [%s] %s" % ["ok" if ok else "FALHOU", nome])
	if not ok:
		falhas += 1
