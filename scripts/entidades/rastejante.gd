class_name Rastejante
extends InimigoBase
## Inimigo simples: anda de um lado pro outro e vira na parede ou na beirada.

var direcao := -1
var velocidade := 60.0


func _init() -> void:
	vida = 30
	vida_max = 30
	tamanho = Vector2(34, 24)
	cor = Color(0.75, 0.35, 0.3)
	dano_contato = 12


func _montar_visual() -> void:
	for lado in [-1, 1]:
		var olho := Polygon2D.new()
		olho.polygon = Efeitos.retangulo_poligono(Vector2(4, 4), Vector2(lado * 6, -4))
		olho.color = Color(1, 0.9, 0.5)
		add_child(olho)


func _ia(delta: float) -> void:
	velocity.y += gravidade * delta
	velocity.x = move_toward(velocity.x, direcao * velocidade, 900.0 * delta)
	move_and_slide()
	if is_on_wall():
		direcao *= -1
	elif is_on_floor():
		var frente := global_transform.translated(Vector2(direcao * tamanho.x * 0.6, 0))
		if not test_move(frente, Vector2(0, 10)):
			direcao *= -1
