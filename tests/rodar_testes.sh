#!/usr/bin/env bash
# Roda os testes automáticos sem abrir janela.
# Uso: GODOT=/caminho/do/godot tests/rodar_testes.sh
set -u
GODOT="${GODOT:-godot}"
cd "$(dirname "$0")/.."
falhou=0

"$GODOT" --headless --path . --import >/dev/null 2>&1

for t in alcance sinergia chefe; do
	echo "== teste_$t"
	"$GODOT" --headless --path . --fixed-fps 60 "res://tests/teste_$t.tscn" > "/tmp/teste_$t.log" 2>&1 || falhou=1
	grep -E "^\s+\[|RESULTADO|SCRIPT ERROR" "/tmp/teste_$t.log"
done

echo "== teste de rede (host + convidado na mesma máquina)"
"$GODOT" --headless --path . -- --host --classe=paladino --auto --teste-rede > /tmp/teste_host.log 2>&1 &
host=$!
sleep 2
"$GODOT" --headless --path . -- --entrar=127.0.0.1 --classe=mago --teste-rede > /tmp/teste_convidado.log 2>&1 || falhou=1
wait $host || falhou=1
grep -h "TESTE_REDE" /tmp/teste_host.log /tmp/teste_convidado.log

if [ $falhou -eq 0 ]; then echo "TUDO OK"; else echo "ALGUM TESTE FALHOU"; exit 1; fi
