class_name Efeitos
extends RefCounted
## Efeitos visuais simples (formas e partículas), sem arquivos de arte.

static var _pausando := false


## Texto que sobe e some (dano, "Estilhaço!", "Aparo!").
static func texto(pai: Node, pos: Vector2, msg: String, cor := Color.WHITE, tamanho := 16, duracao := 0.8) -> void:
	var l := Label.new()
	l.text = msg
	l.add_theme_font_size_override("font_size", tamanho)
	l.add_theme_color_override("font_color", cor)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.z_index = 50
	pai.add_child(l)
	l.size = Vector2(320, tamanho * 1.6)
	l.position = pos - Vector2(160, tamanho)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 40.0, duracao)
	tw.tween_property(l, "modulate:a", 0.0, duracao).set_delay(duracao * 0.5)
	tw.chain().tween_callback(l.queue_free)


## Explosão de partículas quadradas.
static func explosao(pai: Node, pos: Vector2, cor: Color, quantidade := 16, velocidade := 260.0, tamanho := 5.0) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = quantidade
	p.lifetime = 0.5
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = velocidade * 0.4
	p.initial_velocity_max = velocidade
	p.gravity = Vector2(0, 600)
	p.scale_amount_min = tamanho * 0.6
	p.scale_amount_max = tamanho
	p.color = cor
	p.z_index = 40
	pai.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## Anel que cresce e some (área de efeito).
static func anel(pai: Node, pos: Vector2, raio: float, cor: Color, duracao := 0.3) -> void:
	var a := Line2D.new()
	var pontos := PackedVector2Array()
	for i in 33:
		pontos.append(Vector2.RIGHT.rotated(TAU * i / 32.0))
	a.points = pontos
	a.width = 0.08
	a.default_color = cor
	a.position = pos
	a.scale = Vector2.ONE * raio * 0.3
	a.z_index = 40
	pai.add_child(a)
	var tw := a.create_tween()
	tw.set_parallel(true)
	tw.tween_property(a, "scale", Vector2.ONE * raio, duracao)
	tw.tween_property(a, "modulate:a", 0.0, duracao)
	tw.chain().tween_callback(a.queue_free)


## Retângulo que aparece e some (golpe de espada, martelo, aviso).
static func flash_retangulo(pai: Node, ret: Rect2, cor: Color, duracao := 0.12) -> void:
	var r := Polygon2D.new()
	r.polygon = PackedVector2Array([ret.position, Vector2(ret.end.x, ret.position.y), ret.end, Vector2(ret.position.x, ret.end.y)])
	r.color = cor
	r.z_index = 30
	pai.add_child(r)
	var tw := r.create_tween()
	tw.tween_property(r, "modulate:a", 0.0, duracao)
	tw.tween_callback(r.queue_free)


## Pausa de impacto (hit-stop): o tempo quase para por um instante.
static func pausa_impacto(arvore: SceneTree, duracao: float) -> void:
	if _pausando or duracao <= 0.0:
		return
	_pausando = true
	Engine.time_scale = 0.05
	await arvore.create_timer(duracao, true, false, true).timeout
	Engine.time_scale = 1.0
	_pausando = false


static func retangulo_poligono(tamanho: Vector2, centro := Vector2.ZERO) -> PackedVector2Array:
	var m := tamanho * 0.5
	return PackedVector2Array([centro + Vector2(-m.x, -m.y), centro + Vector2(m.x, -m.y), centro + Vector2(m.x, m.y), centro + Vector2(-m.x, m.y)])
