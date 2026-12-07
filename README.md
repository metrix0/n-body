# N-body: simulação gravitacional paralelizada com OpenMP

Trabalho final de Programação Paralela. Paralelizamos com **OpenMP** a aplicação **N-body**, o **Problema C da Maratona de Programação Paralela 2022**, retirado do repositório indicado pelo docente.

- Enunciado original (Problema C): <https://github.com/hpc-fci-mackenzie/mpp/blob/master/22/problemset.pdf>
- Código sequencial fornecido: <https://github.com/hpc-fci-mackenzie/mpp/blob/master/22/nbody.zip>
- Demonstração web: <https://n-body-one.vercel.app/>

### Grupo

| Integrante | Papel principal |
|---|---|
| João Vitor Redondano de Almeida | Tema, escopo, versionamento e implementação paralela |
| Rafael Medeiros Santos | Implementação paralela |
| Brendo Mota Botelho Custodio | Implementação paralela, revisão e validação final |
| Leonardo Milanez da Cunha Prado | Implementação paralela |

A seção [Contribuições](#contribuições) detalha o trabalho de cada um.

---

## Mapa do repositório

O trabalho exigido pela disciplina está nos três primeiros itens da tabela. O restante é material de apoio (medição, testes e site).

| O quê | Onde | Observação |
|---|---|---|
| **Código sequencial original** | [`reference/nbody.c`](reference/nbody.c) | Cópia intacta do pacote do professor, com `Makefile`, `input` e script `C`. Origem e SHA-256 em [`reference/provenance.json`](reference/provenance.json). |
| Sequencial instrumentado (baseline) | [`src/sequential.c`](src/sequential.c) | Inclui `reference/nbody.c` e reaproveita a mesma `body_force()`. Só acrescenta a medição de tempo e a opção `--steps`. |
| **Código paralelo (OpenMP)** | [`src/parallel.c`](src/parallel.c) | Toda a paralelização está aqui. Usa [`src/body.h`](src/body.h), com a mesma struct e constantes do original. |
| Utilitários de E/S e tempo | [`src/runtime.h`](src/runtime.h) | Leitura e escrita validadas e cronômetro `CLOCK_MONOTONIC`. Usado pelas duas versões. |
| **Compilação** | [`Makefile`](Makefile) | `make` gera `build/original`, `build/sequential` e `build/parallel`. |
| Testes de correção | [`scripts/test.py`](scripts/test.py) | Compara as saídas byte a byte. *Gerado com LLM.* |
| Benchmark (média, desvio, speedup, eficiência, gráficos) | [`scripts/benchmark.py`](scripts/benchmark.py) | *Gerado com LLM.* |
| Resultados medidos | [`results/REPORT.md`](results/REPORT.md), [`results/runs.csv`](results/runs.csv), [`results/benchmark.json`](results/benchmark.json), `results/*.svg` | Gerados automaticamente pelo benchmark. |
| Site de demonstração | [`web/`](web/), [`scripts/build.mjs`](scripts/build.mjs), [`vercel.json`](vercel.json) | Visualização 3D com Web Workers. *Gerado com LLM.* |
| Testes do site | [`tests/`](tests/), [`playwright.config.mjs`](playwright.config.mjs) | *Gerado com LLM.* |
| CI (GitHub Actions) | [`.github/workflows/`](.github/workflows/) | Compila, testa, mede e grava `results/`. *Gerado com LLM.* |
| Registro de uso de LLM | [`docs/uso-de-llm.md`](docs/uso-de-llm.md) | Ferramenta, finalidades e prompts. |

---

## Compilação e execução

Requisitos: Linux x86-64, GCC com suporte a OpenMP, Make e Python 3. Node.js 20+ só é necessário para o site.

```sh
make                       # compila original, sequencial e paralelo em build/

# Sequencial original (sem alterações)
./build/original < reference/input > original.bin

# Sequencial instrumentado (imprime o tempo do kernel em JSON no stderr)
./build/sequential < reference/input > sequential.bin

# Paralelo com 4 threads
OMP_PROC_BIND=close OMP_PLACES=cores ./build/parallel --threads 4 < reference/input > parallel.bin

# As três saídas devem ser idênticas
cmp original.bin sequential.bin && cmp sequential.bin parallel.bin
```

Opções:

- `build/sequential [--steps N]`
- `build/parallel [--steps N] [--threads T]`. Sem `--threads`, usa `OMP_NUM_THREADS` ou o número de CPUs.

Formato de entrada (igual ao original): um inteiro de 32 bits `N` seguido de `N` registros de seis `float32` (`x, y, z, vx, vy, vz`). A saída tem apenas os `N` registros finais. O padrão é **10 passos**, `DT = 0,01` e `SOFTENING = 1e-9`.

A entrada `reference/input` tem **65.536 corpos** e é pesada. Para gerar uma entrada menor:

```sh
python3 -c 'import sys; sys.path.insert(0,"scripts"); from test import dataset; sys.stdout.buffer.write(dataset(4096))' > input.bin
./build/parallel --threads 4 < input.bin > output.bin
```

Outros alvos do Makefile:

```sh
make test        # correção: original × sequencial × OpenMP (1, 2, 4 e 8 threads), byte a byte
make benchmark   # medições: 5 repetições por configuração, gera results/
make clean
```

---

## 1. Descrição do problema e análise do código sequencial

O programa simula **N corpos** que se atraem gravitacionalmente. Todos têm massa unitária implícita. Cada passo de tempo tem duas fases (`reference/nbody.c`):

1. **`body_force()`**: para cada corpo `i`, soma a contribuição dos `N` corpos `j` (distância, `1/sqrt`, cubo do inverso) e atualiza a velocidade `v[i]`.
2. **Integração**: atualiza a posição de cada corpo com a velocidade nova (Euler semi-implícito).

O programa repete as duas fases por `N_ITER = 10` passos e grava o estado final.

**Onde está o custo computacional:**

| Trecho | Complexidade por passo | Peso |
|---|---|---|
| Laço duplo `i, j` em `body_force()` (inclui `sqrt` e divisão) | **O(N²)** | Praticamente todo o tempo |
| Integração das posições | O(N) | Desprezível para N grande |
| Leitura e escrita do arquivo | O(N), uma vez | Fora do laço de simulação |

Com N = 8192, cada passo faz cerca de 67 milhões de interações. O laço externo `i` é o alvo natural da paralelização. Cada iteração `i` **lê** todas as posições e **escreve** somente em `v[i]`, então as iterações são independentes entre si dentro da fase de forças.

## 2. Estratégia de paralelização

Todo o código paralelo está em [`src/parallel.c`](src/parallel.c).

**Decomposição (de dados):** o laço externo de forças é dividido entre as threads com `#pragma omp for schedule(static)`. Cada thread recebe um bloco contíguo de corpos `i` e calcula a força deles contra todos os `N` corpos. A integração das posições também é dividida com um segundo `omp for`.

**Equipe persistente:** a região `#pragma omp parallel` envolve **todos os passos** de tempo. As threads são criadas uma única vez, e não a cada passo, o que reduz o overhead de fork/join.

**Sincronização:**

- A barreira implícita no fim do primeiro `omp for` garante que nenhuma posição mude enquanto outra thread ainda calcula forças com as posições antigas. Sem ela haveria condição de corrida e o resultado mudaria.
- A barreira implícita do segundo `omp for` garante que todas as posições estejam atualizadas antes do próximo passo.
- Não há locks, `atomic` nem `reduction`. Os acumuladores `fx, fy, fz` são privados (declarados dentro do laço), e cada thread escreve somente nos seus próprios corpos.

**Balanceamento de carga:** todo corpo faz exatamente `N` interações, então o trabalho por iteração é uniforme. Por isso usamos `schedule(static)`, que tem custo de escalonamento zero e dá blocos contíguos, bons para a cache. `dynamic` ou `guided` só acrescentariam overhead.

**Correção numérica:** o laço `j` mantém a mesma ordem de soma do original. Compilamos com `-ffp-contract=off` (sem FMA) e sem `-ffast-math`. Assim, a saída paralela é **idêntica byte a byte** à sequencial para qualquer número de threads.

**Outros detalhes:** `omp_set_dynamic(0)` impede o runtime de reduzir o número de threads. `OMP_PROC_BIND=close` e `OMP_PLACES=cores` fixam as threads em núcleos. Pode haver *false sharing* só nas fronteiras entre blocos, que são poucas com a divisão contígua.

## 3. Ambiente de testes

As medições finais foram feitas num desktop local com 6 núcleos físicos. O ambiente é registrado automaticamente em [`results/local/benchmark.json`](results/local/benchmark.json).

| Item | Valor |
|---|---|
| CPU | Intel Core i5-8400 @ 2,80 GHz |
| Núcleos | 6 físicos, 6 CPUs lógicas (sem Hyper-Threading) |
| Memória | ~16 GB (17.089.183.744 bytes) |
| Sistema | Windows 10 (build 19041) |
| Compilador | GCC 14.1.0 (MSYS2) |
| Flags | `-O3 -std=c11 -Wall -Wextra -ffp-contract=off` (+ `-fopenmp` no paralelo) e `-include build/windows_binary.h` |
| Variáveis OpenMP | `OMP_PROC_BIND=false`, `OMP_DYNAMIC=false`, `OMP_PLACES` não definido |

> O `scripts/windows_binary.h` só coloca a entrada e a saída padrão em modo binário, necessário no Windows; ele não altera o kernel. O libgomp do MinGW não suporta afinidade de threads, por isso as threads não ficam fixas em núcleos nessa máquina.

Como comparação, o benchmark também roda automaticamente no GitHub Actions (`ubuntu-24.04`, GCC 13.3.0, `OMP_PROC_BIND=close`, `OMP_PLACES=cores`). A última execução usou uma máquina virtual AMD EPYC 9V74 com 4 CPUs lógicas; o ambiente fica em [`results/benchmark.json`](results/benchmark.json).

## 4. Metodologia

- **Entradas:** sintéticas, com distribuição uniforme em [-1, 1] e seed 42, para **N = 256, 1024, 4096 e 8192**, todas com 10 passos. O SHA-256 de cada entrada está em `results/local/benchmark.json`.
- **Configurações:** sequencial e OpenMP com **1, 2, 4, 6 e 8 threads** no desktop (6 = uma thread por núcleo; 8 = *oversubscribed*). No CI, com 4 CPUs, são usadas 1, 2, 4 e 8 threads.
- **Repetições:** **5 execuções válidas** por configuração, mais 1 execução de aquecimento descartada. A ordem das configurações é embaralhada em cada rodada.
- **O que é medido:** apenas o kernel da simulação, com `CLOCK_MONOTONIC`. Entram a criação da equipe de threads e as barreiras. Ficam fora a leitura, a escrita e a alocação.
- **Validação:** antes das medições, os 75 testes de correção comparam as saídas byte a byte. Durante o benchmark, o SHA-256 de cada saída é comparado com a saída sequencial antes de o tempo ser aceito.
- **Estatística:** média aritmética e desvio padrão amostral (divisor n−1). **Speedup = T_seq / T_p** e **eficiência = speedup / p**. O baseline é a versão sequencial compilada com as mesmas flags.
- As amostras brutas estão em [`results/local/runs.csv`](results/local/runs.csv). Nenhum resultado desfavorável foi descartado.

Para reproduzir no Windows (GCC MinGW/MSYS2 e Python no PATH), que compila, roda os testes e grava em `results/local/`:

```powershell
powershell -ExecutionPolicy Bypass -File scripts/benchmark-windows.ps1
```

No Linux, que grava em `results/`:

```sh
make benchmark
# ou com outros parâmetros:
python3 scripts/benchmark.py --sizes 256,1024,4096,8192 --threads 1,2,4,6,8 --repeats 5
```

## 5. Resultados

Resultados finais medidos em 07/12/2026 num desktop com **Intel Core i5-8400 (6 núcleos físicos, 6 CPUs lógicas)**, Windows, GCC 14.1.0 (MSYS2). Mesmo kernel C/OpenMP, mesmas flags de otimização, mesmas entradas, 10 passos e 5 repetições por configuração. O adaptador Windows (`scripts/windows_binary.h`) apenas configura E/S binária; o runtime libgomp não suporta afinidade nesse ambiente. Todas as saídas foram conferidas por SHA-256, e os 75 testes de correção passaram.

**Melhor speedup medido: 4,39×**, com 8192 corpos e 8 threads, reduzindo o tempo médio de 3,63 s para 0,83 s (−75,7%). Com 4 threads, o speedup foi de 3,71× com eficiência de 92,7%.

Tempo médio do kernel (10 passos), com 5 repetições por linha. `*` = mais threads que CPUs disponíveis (oversubscription):

| N | Versão | Threads | Média (s) | Desvio (s) | Speedup | Eficiência |
|---:|---|---:|---:|---:|---:|---:|
| 256 | sequencial | 1 | 0,003535 | 0,000011 | 1,000 | 100,0% |
| 256 | OpenMP | 1 | 0,003580 | 0,000020 | 0,987 | 98,7% |
| 256 | OpenMP | 2 | 0,002750 | 0,000098 | 1,286 | 64,3% |
| 256 | OpenMP | 4 | 0,003189 | 0,000173 | 1,109 | 27,7% |
| 256 | OpenMP | 6 | 0,003593 | 0,000332 | 0,984 | 16,4% |
| 256 | OpenMP | 8 * | 0,003639 | 0,000415 | 0,972 | 12,1% |
| 1024 | sequencial | 1 | 0,056615 | 0,000480 | 1,000 | 100,0% |
| 1024 | OpenMP | 1 | 0,056492 | 0,000784 | 1,002 | 100,2% |
| 1024 | OpenMP | 2 | 0,029547 | 0,000415 | 1,916 | 95,8% |
| 1024 | OpenMP | 4 | 0,017847 | 0,000833 | 3,172 | 79,3% |
| 1024 | OpenMP | 6 | 0,015767 | 0,004013 | 3,591 | 59,8% |
| 1024 | OpenMP | 8 * | 0,018906 | 0,000906 | 2,994 | 37,4% |
| 4096 | sequencial | 1 | 0,947218 | 0,021884 | 1,000 | 100,0% |
| 4096 | OpenMP | 1 | 0,963187 | 0,046095 | 0,983 | 98,3% |
| 4096 | OpenMP | 2 | 0,501345 | 0,056489 | 1,889 | 94,5% |
| 4096 | OpenMP | 4 | 0,250267 | 0,013661 | 3,785 | 94,6% |
| 4096 | OpenMP | 6 | 0,266618 | 0,070238 | 3,553 | 59,2% |
| 4096 | OpenMP | 8 * | 0,253394 | 0,029365 | 3,738 | 46,7% |
| 8192 | sequencial | 1 | 3,632093 | 0,040541 | 1,000 | 100,0% |
| 8192 | OpenMP | 1 | 3,762220 | 0,166335 | 0,965 | 96,5% |
| 8192 | OpenMP | 2 | 1,858363 | 0,065028 | 1,954 | 97,7% |
| 8192 | OpenMP | 4 | 0,979871 | 0,079826 | 3,707 | 92,7% |
| 8192 | OpenMP | 6 | 0,893679 | 0,214664 | 4,064 | 67,7% |
| 8192 | OpenMP | 8 * | 0,827125 | 0,090237 | 4,391 | 54,9% |

Fonte: [`results/local/REPORT.md`](results/local/REPORT.md), gerado a partir das amostras em [`results/local/runs.csv`](results/local/runs.csv) e [`results/local/benchmark.json`](results/local/benchmark.json). Os desvios com 6 e 8 threads chegam a 11–24% da média; a diferença entre 6 e 8 threads está dentro da dispersão.

**Tempo médio**

![Tempo médio por número de threads](results/local/mean.svg)

**Speedup**

![Speedup por número de threads](results/local/speedup.svg)

**Eficiência**

![Eficiência por número de threads](results/local/efficiency.svg)

Reprodução no Windows (GCC MinGW/MSYS2 e Python no PATH): `powershell -ExecutionPolicy Bypass -File scripts/benchmark-windows.ps1`.

### Medição complementar: GitHub Actions (4 CPUs lógicas)

O CI repete o benchmark a cada alteração do código numa máquina virtual compartilhada. A última execução (07/12/2026) rodou num AMD EPYC 9V74 com 4 CPUs lógicas, com 1, 2, 4 e 8 threads. Nela o speedup para em cerca de 2×, o que indica que o limite é o número de núcleos disponíveis na VM, não o código. Resultado para N = 8192:

| N | Versão | Threads | Média (s) | Desvio (s) | Speedup | Eficiência |
|---:|---|---:|---:|---:|---:|---:|
| 8192 | sequencial | 1 | 3,421658 | 0,012311 | 1,000 | 100,0% |
| 8192 | OpenMP | 1 | 3,409470 | 0,000655 | 1,004 | 100,4% |
| 8192 | OpenMP | 2 | 1,712064 | 0,004698 | 1,999 | 99,9% |
| 8192 | OpenMP | 4 | 1,691565 | 0,001838 | 2,023 | 50,6% |
| 8192 | OpenMP | 8 * | 1,696396 | 0,003114 | 2,017 | 25,2% |

Tabela completa e gráficos do CI: [`results/REPORT.md`](results/REPORT.md). Esses arquivos são regravados automaticamente a cada execução do CI.

## 6. Discussão e limitações

- **Até 4 threads o ganho é quase linear** nas entradas grandes: com N = 8192, 1,95× com 2 threads (97,7% de eficiência) e 3,71× com 4 threads (92,7%); com N = 4096, 3,79× com 4 threads (94,6%). Isso confirma que o laço O(N²) domina e paraleliza bem.
- **Com 6 threads, uma por núcleo, o speedup sobe para 4,06×, mas a eficiência cai para 67,7%.** O kernel quase não tem parte serial: se a perda viesse de código serial (Amdahl), a fração estimada seria a mesma em qualquer p. Ela sai em ~2,6% com 4 threads e ~9,5% com 6, então a perda vem do ambiente e da sincronização:
  - o desktop Windows roda outros processos, que disputam os núcleos com as threads;
  - o libgomp no Windows não fixa as threads em núcleos, e o sistema pode migrá-las;
  - com mais núcleos ativos, o processador reduz a frequência do turbo;
  - com `schedule(static)` e duas barreiras por passo, todas as threads esperam pela mais lenta: basta uma ser interrompida para atrasar o passo inteiro.
- **A dispersão cresce com o número de threads.** Com 6 e 8 threads o desvio chega a 11–24% da média (por exemplo, 0,89 ± 0,21 s com 6 threads e N = 8192). O melhor tempo médio foi com 8 threads (4,39×), mas a diferença para 6 threads está dentro da dispersão, então não dá para afirmar que 8 seja sempre melhor. Com N = 4096, 6 threads foram até um pouco mais lentas que 4.
- **Com 8 threads há oversubscription** (mais threads que núcleos). O ganho não vem de mais capacidade de cálculo; threads extras apenas preenchem o tempo em que outras ficam paradas.
- **Entradas pequenas escalam mal.** Com N = 256, cada passo dura microssegundos: o melhor é 1,29× com 2 threads, e com 6 ou 8 threads o paralelo fica mais lento que o sequencial (0,98× e 0,97×). As barreiras e a criação da equipe pesam mais que o trabalho útil. Com N = 1024 o melhor fica em 3,59×.
- **OpenMP com 1 thread** fica entre 0% e 3,5% mais lento que o sequencial, diferença dentro da dispersão. É o custo do runtime OpenMP e das barreiras.
- **Comparação com o CI:** na máquina virtual do GitHub Actions, com 4 CPUs lógicas, o speedup para em ~2,0× a partir de 2 threads (provavelmente 2 núcleos físicos com Hyper-Threading, já que o kernel é limitado por ponto flutuante). No desktop com 6 núcleos físicos o mesmo código chega a 4,4×. O limite no CI era do hardware, não do algoritmo.
- **Lei de Amdahl:** a parte serial (leitura e escrita do arquivo, alocação) não foi paralelizada e foi excluída da medição. O speedup apresentado é **do kernel**, não do programa inteiro. Com o `reference/input` (65.536 corpos), o kernel domina tanto que a fração serial é pequena, mas ela existe e limita o ganho máximo.
- **Outros gargalos:** possível *false sharing* nas fronteiras dos blocos e banda de memória (todas as threads leem o vetor inteiro de posições a cada iteração `i`; com N = 8192 ele tem ~192 KB e cabe no cache L3).
- **Ambiente de medição:** o desktop não é dedicado e o CI é uma VM compartilhada. Os números podem variar em outro computador ou em outra execução.
- **Possíveis melhorias que não fizemos:** layout SoA (*structure of arrays*) para vetorização SIMD, *tiling* do laço `j` para cache e uso da simetria das forças (lei de ação e reação). Este último mudaria a ordem das somas e deixaria de dar saída idêntica byte a byte.

## 7. Validação de correção

`make test` ([`scripts/test.py`](scripts/test.py)) compara **byte a byte** a saída do original, do sequencial instrumentado e do OpenMP com 1, 2, 4 e 8 threads. Os casos têm N = 1, 2, 3, 17, 63 e 128 (incluindo divisões não uniformes entre threads), corpos coincidentes, número de passos variado e entradas inválidas. O resultado da última execução no CI está em [`results/native-status.json`](results/native-status.json).

## 8. Demonstração web

Site: <https://n-body-one.vercel.app/>

O site mostra a simulação sequencial e a paralela lado a lado em 3D, com os gráficos das medições acima e um benchmark executado no próprio navegador. **O navegador não roda OpenMP.** A versão paralela do site usa **Web Workers** em JavaScript, com a mesma decomposição por blocos de corpos. O site é um complemento visual e foi feito com auxílio de LLM (ver [`docs/uso-de-llm.md`](docs/uso-de-llm.md)). Os números nativos são medidos com o código C; o site prioriza o benchmark local e preserva o conjunto CI no repositório.

Para rodar localmente:

```sh
npm install --ignore-scripts
npm run build
python3 -m http.server 4173 --directory dist
```

---

## Contribuições

**Sobre o histórico de commits:** o grupo trabalhou **junto e presencialmente**, programando em conjunto numa mesma máquina. Por isso quase todos os commits estão no nome de **João Vitor**, que cuidou do versionamento principal. Os demais commits são do `github-actions[bot]`, que grava automaticamente os resultados de teste e benchmark.

Todos participaram das discussões e da implementação do código paralelo. A divisão abaixo indica o foco principal de cada um:

| Integrante | Contribuições |
|---|---|
| **João Vitor Redondano de Almeida** | Escolheu o tema (Problema C, MPP 2022) e definiu o escopo do trabalho. Importou e preservou o código de referência (`reference/`). Fez a análise inicial do código sequencial e a identificação do laço O(N²). Na implementação paralela, montou a estrutura da região paralela persistente em `src/parallel.c`. Responsável pelo versionamento do repositório. |
| **Rafael Medeiros Santos** | Implementação paralela: decomposição do laço de forças com `omp for schedule(static)`, análise das dependências entre a fase de forças e a de integração e escolha do escalonamento estático pelo balanceamento uniforme. |
| **Leonardo Milanez da Cunha Prado** | Implementação paralela: paralelização da fase de integração, controle do número de threads e privatização das variáveis do laço. |
| **Brendo Mota Botelho Custodio** | Implementação paralela: garantia da equivalência numérica. Revisão e validação final do projeto: conferiu a igualdade byte a byte das saídas, os resultados de benchmark, o site e este relatório. |

## Uso de LLM

Usamos LLM principalmente para o site de demonstração, o deploy, os scripts de teste e benchmark (média, desvio padrão, speedup, eficiência e gráficos), a automação no GitHub Actions e a redação da documentação. A ferramenta, as finalidades, os arquivos envolvidos e os prompts estão em **[`docs/uso-de-llm.md`](docs/uso-de-llm.md)**.

## Origem do código de referência

O diretório `reference/` preserva integralmente o pacote `nbody.zip` do repositório [hpc-fci-mackenzie/mpp](https://github.com/hpc-fci-mackenzie/mpp). A URL e os hashes estão em [`reference/provenance.json`](reference/provenance.json).
