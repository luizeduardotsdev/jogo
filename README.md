# Jogo Metroidvania

Metroidvania 2D de fantasia com combate preciso, jogável sozinho ou em coop online.
Este repositório tem o **protótipo mínimo**: 2 classes (Paladino e Mago), 1 área e 1 chefe,
jogável sozinho ou em dupla pela rede local/IP. A ideia é testar se o jogo é divertido antes de expandir.

![Área inicial](docs/captura-inicio.png)
![Luta contra o Colosso de Pedra](docs/captura-arena.png)

## Como abrir

1. Instale o [Godot 4.8](https://godotengine.org/download) (versão padrão, sem .NET).
2. No Godot, clique em **Importar** e escolha o arquivo `project.godot` desta pasta.
3. Aperte **F5** para jogar.

Não há arte nem som em arquivo: tudo são formas simples e sons gerados por código.

## Como jogar

No menu, escolha a classe e depois:

- **Jogar sozinho**: o mundo é seu, sem rede.
- **Criar partida**: você vira o host. O menu mostra o seu IP; passe pro outro jogador.
  Quando ele entrar, aperte **Começar**.
- **Entrar na partida**: digite o IP do host e clique em **Entrar**.

Regras do coop neste protótipo:

- Até 2 jogadores, com classes diferentes (se a classe já estiver em uso, o menu avisa).
- A conexão é direta pela porta **7777 (UDP)**. Na mesma rede (LAN) costuma funcionar sem
  configurar nada. Pela internet, o host precisa liberar essa porta no roteador; o relay da
  Steam (sem abrir porta) fica para depois.
- Se o host sair, o convidado volta ao menu com uma mensagem.
- Ainda não dá pra entrar com a partida já começada.

### Controles

| Ação | Teclado | Controle |
|---|---|---|
| Mover | A/D ou setas | Analógico ou direcional |
| Pular (segure para ir mais alto) | Espaço ou Z | A |
| Atacar | J ou X | X |
| Ataque pra baixo (pogo) | No ar: segure baixo + atacar | Igual |
| Dash | K, C ou Shift | RB ou B |
| Defender (só Paladino) | L ou V | LB |
| Ajuda na tela | F1 | Back |
| Voltar ao menu | Esc | Start |

## O que tem no protótipo

**Classes**, cada uma com a sua versão de cada movimento e **o mesmo alcance**:

| | Paladino | Mago |
|---|---|---|
| Papel | Tanque | Controle de área |
| Ataque | Espada (pra frente ou pra cima) | Toque: raio arcano. Segure: Lança de Gelo (aplica Congelado) |
| Pulo | Sobe rápido e cai pesado | Mesmo arco, mais lento e flutuante |
| Pulo duplo | Salto de fé (asas de luz) | Explosão arcana debaixo dos pés |
| Dash | Investida de escudo: empurra e estilhaça congelados | Teleporte instantâneo, sem invencibilidade |
| Pogo | Martelo, área larga | Orbe que quica, área menor |
| Extra | Escudo: defesa (75% menos dano) e aparo (solte e aperte na hora certa) | |

**Regra de ouro (mesmo alcance)**: as alturas e distâncias ficam num lugar só
(`ALCANCE` em `scripts/sistemas/classe_dados.gd`). Cada classe só muda a escala de tempo, então a
trajetória no espaço é a mesma e o mapa só precisa ser desenhado uma vez. O teste
`tests/teste_alcance.tscn` confere isso.

**Progressão do mundo**: a relíquia **Pena do Vento** fica no topo da torre à esquerda do início.
Quando alguém pega, o pulo duplo fica liberado para todos (cada um na sua versão) e é gravado no save
do host. O muro do meio tem 5 blocos e só passa com o pulo duplo. Os pontos de descanso (fogueiras)
curam e salvam o mundo. O save fica numa pasta só (`user://mundo/`), e o menu tem "Apagar mundo salvo".

**Sinergia Congelado → Estilhaço**: a Lança de Gelo do mago congela; qualquer golpe de **impacto**
(investida ou martelo do paladino, orbe do mago) estilhaça: dano alto, lascas nos inimigos em volta,
nome na tela, som, tremor e pausa de impacto. As lascas também são impacto, então estilhaçam outros
congelados em cadeia. O mago sozinho consegue (congela e faz o pogo com o orbe), só que mais devagar.
Feito por paladino e mago juntos aparece "Combo em dupla!".

**Chefe, Colosso de Pedra**: investida, salto com ondas de choque e chuva de pedras. Na metade da vida
ele se enfurece, fica mais rápido e solta 2 lascas. No coop tem 60% a mais de vida e, enquanto investe
contra um jogador, faz chover pedras em cima do outro. Congelado, ele para por 1,8 s e depois fica
imune ao gelo por 5 s. Se todos caírem, a luta reinicia. Vencendo, todos ganham +20 de vida máxima.

## Como o código está organizado

```
cenas/            menu.tscn e jogo.tscn (as cenas montam o resto por código)
scripts/
  autoload/       controles, sons, Mundo (save do host) e Rede (conexão e lobby)
  sistemas/       classe_dados (alcance e classes), estados (sinergias), efeitos
  entidades/      jogador, inimigo_base, rastejante, chefe, projetil
  fases/area1.gd  o mapa da área, desenhado em texto
  ui/             menu e HUD
  jogo.gd         a partida: monta a área e cuida da comunicação
tests/            testes automáticos
```

- **O host é a autoridade**: inimigos, chefe, estados, dano e relíquias são decididos só no host e
  enviados para o convidado. Cada jogador controla o próprio personagem (para o movimento responder
  na hora) e manda a posição; golpes viram pedidos para o host.
- **Novo estado** (ex.: Queimando): uma entrada em `DEFINICOES` e outra em `RESULTADOS` em
  `scripts/sistemas/estados.gd`, mais um golpe que aplique e outro com a etiqueta que detona.
- **Mapa**: edite o texto em `scripts/fases/area1.gd` (`#` parede, `S` descanso, `E` inimigo, etc.).

## Testes

```
GODOT=/caminho/do/godot tests/rodar_testes.sh
```

Roda sem janela: alcance das classes, sinergia (incluindo a cadeia e a resistência do chefe), uma luta
de 40 s com um "robô" jogando de mago, e uma partida em rede com host e convidado na mesma máquina.

Atalhos de linha de comando para testar (depois de `--`): `--solo`, `--host`, `--entrar=IP`,
`--classe=mago`, `--auto` (o host começa quando o segundo entra) e `--arena` (começa na porta do chefe).

## Próximos passos sugeridos

- Jogar e ajustar a sensação (tempos de pulo, dano, ritmo do chefe).
- Relay da Steam para jogar pela internet sem abrir porta, e entrar com a partida em andamento.
- Personagens dos convidados guardados no save do host.
- Escalar paredes e planar (as outras habilidades do mundo), mais estados e as outras classes.
- Decidir: personagens fixos ou criados pelo jogador.
