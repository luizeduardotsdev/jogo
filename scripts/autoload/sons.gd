extends Node
## Sons gerados por código (placeholders). Nenhum arquivo de áudio é necessário.

const TAXA := 22050

var _sons := {}
var _tocadores: Array[AudioStreamPlayer] = []


func _ready() -> void:
	#                        freq. inicial, duração, ruído, freq. final, volume
	_sons["pulo"] = _gerar(380.0, 0.10, 0.0, 760.0, 0.25)
	_sons["pulo_duplo"] = _gerar(520.0, 0.14, 0.1, 1100.0, 0.25)
	_sons["golpe"] = _gerar(220.0, 0.08, 0.6, 90.0, 0.35)
	_sons["acerto"] = _gerar(160.0, 0.10, 0.7, 60.0, 0.45)
	_sons["martelo"] = _gerar(120.0, 0.18, 0.8, 40.0, 0.55)
	_sons["investida"] = _gerar(140.0, 0.16, 0.5, 70.0, 0.4)
	_sons["blink"] = _gerar(900.0, 0.12, 0.0, 1800.0, 0.25)
	_sons["raio"] = _gerar(700.0, 0.09, 0.1, 400.0, 0.25)
	_sons["gelo"] = _gerar(1300.0, 0.20, 0.3, 600.0, 0.3)
	_sons["congelou"] = _gerar(1800.0, 0.25, 0.4, 1500.0, 0.25)
	_sons["estilhaco"] = _gerar(2200.0, 0.45, 0.9, 120.0, 0.7)
	_sons["dano"] = _gerar(300.0, 0.18, 0.5, 80.0, 0.5)
	_sons["defesa"] = _gerar(500.0, 0.08, 0.4, 300.0, 0.35)
	_sons["aparo"] = _gerar(1500.0, 0.22, 0.1, 2200.0, 0.4)
	_sons["reliquia"] = _gerar(440.0, 0.6, 0.0, 1320.0, 0.3)
	_sons["descanso"] = _gerar(330.0, 0.5, 0.0, 660.0, 0.25)
	_sons["chefe"] = _gerar(70.0, 0.7, 0.6, 40.0, 0.6)
	_sons["impacto_chefe"] = _gerar(90.0, 0.35, 0.8, 30.0, 0.6)
	_sons["morte"] = _gerar(400.0, 0.5, 0.3, 60.0, 0.4)
	for i in 10:
		var t := AudioStreamPlayer.new()
		add_child(t)
		_tocadores.append(t)


func tocar(nome: String, tom := 1.0) -> void:
	if not _sons.has(nome):
		return
	for t in _tocadores:
		if not t.playing:
			t.stream = _sons[nome]
			t.pitch_scale = tom * randf_range(0.95, 1.05)
			t.play()
			return


func _gerar(freq_ini: float, duracao: float, ruido: float, freq_fim: float, volume: float) -> AudioStreamWAV:
	var n := int(TAXA * duracao)
	var dados := PackedByteArray()
	dados.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(freq_ini * 31.0 + duracao * 1000.0)
	var fase := 0.0
	for i in n:
		var t := float(i) / n
		fase += TAU * lerpf(freq_ini, freq_fim, t) / TAXA
		var onda := signf(sin(fase)) * 0.4 + sin(fase) * 0.6
		var amostra := lerpf(onda, rng.randf_range(-1.0, 1.0), ruido)
		amostra *= pow(1.0 - t, 2.0) * volume
		dados.encode_s16(i * 2, int(clampf(amostra, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = TAXA
	wav.stereo = false
	wav.data = dados
	return wav
