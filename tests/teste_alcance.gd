extends Node2D
## Teste da regra de ouro: mesmo alcance, sensação diferente.
## Mede altura do pulo, distância do pulo correndo, altura do pulo duplo e
## distância do dash de cada classe, usando o próprio Jogador.
## Rodar: godot --headless --path . --fixed-fps 60 res://tests/teste_alcance.tscn

const TOLERANCIA := 0.04  # 4%

var falhas := 0


func _ready() -> void:
	Mundo.gravar = false
	var chao := StaticBody2D.new()
	var forma := CollisionShape2D.new()
	var ret := RectangleShape2D.new()
	ret.size = Vector2(20000, 64)
	forma.shape = ret
	chao.add_child(forma)
	chao.position = Vector2(0, 32)
	add_child(chao)
	Mundo.habilidades["pulo_duplo"] = true
	var resultados := {}
	for classe: String in ClasseDados.CLASSES:
		resultados[classe] = await _medir(classe)
		print("%s: %s" % [classe, resultados[classe]])
	var a: Dictionary = resultados["paladino"]
	var b: Dictionary = resultados["mago"]
	var esperado := ClasseDados.ALCANCE
	_conferir("altura do pulo (paladino)", a["altura"], esperado["altura_pulo"])
	_conferir("altura do pulo (mago)", b["altura"], esperado["altura_pulo"])
	_conferir("altura do pulo duplo (paladino)", a["altura_dupla"], esperado["altura_pulo"] + esperado["altura_pulo_duplo"])
	_conferir("altura do pulo duplo (mago)", b["altura_dupla"], esperado["altura_pulo"] + esperado["altura_pulo_duplo"])
	_conferir("distância do pulo correndo (mago x paladino)", b["distancia"], a["distancia"])
	_conferir("dash (paladino)", a["dash"], esperado["distancia_dash"])
	_conferir("dash (mago)", b["dash"], esperado["distancia_dash"])
	_conferir("tempo de ar diferente (mago mais flutuante)", 1.0 if b["tempo_ar"] > a["tempo_ar"] * 1.1 else 0.0, 1.0)
	print("RESULTADO: %s" % ("OK" if falhas == 0 else "%d falha(s)" % falhas))
	get_tree().quit(1 if falhas > 0 else 0)


func _conferir(nome: String, valor: float, esperado: float) -> void:
	var ok := absf(valor - esperado) <= absf(esperado) * TOLERANCIA
	print("  [%s] %s: %.1f (esperado %.1f)" % ["ok" if ok else "FALHOU", nome, valor, esperado])
	if not ok:
		falhas += 1


func _novo(classe: String) -> Jogador:
	var j := Jogador.new()
	j.entrada_manual = true
	j.configurar(1, classe, Vector2(0, -22))
	add_child(j)
	return j


func _entrada(j: Jogador, x := 0.0, pular := false, dash := false) -> void:
	j.entrada = {"x": x, "baixo": false, "cima": false, "pular": pular, "atacar": false, "dash": dash, "defender": false}


func _quadros(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _medir(classe: String) -> Dictionary:
	var r := {}
	var t: Vector2 = ClasseDados.DADOS[classe]["tamanho"]

	# 1) Pulo parado, segurando o botão.
	var j := _novo(classe)
	await _quadros(10)
	var y0 := j.global_position.y
	var menor := y0
	var quadros_ar := 0
	_entrada(j, 0.0, true)
	await _quadros(1)
	while true:
		await _quadros(1)
		quadros_ar += 1
		menor = minf(menor, j.global_position.y)
		if j.is_on_floor() or quadros_ar > 300:
			break
	r["altura"] = y0 - menor
	r["tempo_ar"] = quadros_ar / 60.0
	j.queue_free()

	# 2) Pulo duplo: segundo pulo no topo do primeiro.
	j = _novo(classe)
	await _quadros(10)
	y0 = j.global_position.y
	menor = y0
	_entrada(j, 0.0, true)
	await _quadros(2)
	while j.velocity.y < 0.0:
		await _quadros(1)
	_entrada(j, 0.0, false)
	await _quadros(1)
	_entrada(j, 0.0, true)
	for i in 200:
		await _quadros(1)
		menor = minf(menor, j.global_position.y)
		if j.is_on_floor():
			break
	r["altura_dupla"] = y0 - menor
	j.queue_free()

	# 3) Pulo correndo: distância horizontal até voltar ao chão.
	j = _novo(classe)
	await _quadros(5)
	_entrada(j, 1.0, false)
	await _quadros(60)
	_entrada(j, 1.0, true)
	await _quadros(1)
	var x0 := j.global_position.x
	for i in 300:
		await _quadros(1)
		if j.is_on_floor():
			break
	r["distancia"] = j.global_position.x - x0
	j.queue_free()

	# 4) Dash no chão, parado.
	j = _novo(classe)
	await _quadros(10)
	x0 = j.global_position.x
	_entrada(j, 0.0, false, true)
	await _quadros(1)
	_entrada(j, 0.0, false, false)
	if classe == "mago":
		# O blink é instantâneo; desconta o pedaço que ele já andou no mesmo quadro.
		r["dash"] = j.global_position.x - x0 - float(j.p["velocidade"]) / 60.0
	else:
		while j._dash_tempo > 0.0:
			await _quadros(1)
		r["dash"] = j.global_position.x - x0
	j.queue_free()
	await _quadros(2)
	return r
