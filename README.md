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

As medições oficiais foram feitas no runner do GitHub Actions (`ubuntu-24.04`). O ambiente é registrado automaticamente em [`results/benchmark.json`](results/benchmark.json).

| Item | Valor |
|---|---|
| CPU | Intel Xeon 6975P-C (máquina virtual AWS) |
| CPUs lógicas disponíveis | 4 (afinidade 4, sem cota de CPU) |
| Memória | ~16 GB (16.078.424 kB) |
| Sistema | Linux 7.0 (Ubuntu 24.04), glibc 2.39 |
| Compilador | GCC 13.3.0 |
| Flags | `-O3 -std=c11 -Wall -Wextra -ffp-contract=off` (+ `-fopenmp` no paralelo) |
| Variáveis OpenMP | `OMP_PROC_BIND=close`, `OMP_PLACES=cores`, `OMP_DYNAMIC=false` |

> Observação: as 4 CPUs lógicas dessa VM correspondem, muito provavelmente, a **2 núcleos físicos com Hyper-Threading**. Isso explica o speedup limitado a ~2× (ver seção 6).

## 4. Metodologia

- **Entradas:** sintéticas, com distribuição uniforme em [-1, 1] e seed 42, para **N = 256, 1024, 4096 e 8192**, todas com 10 passos. O SHA-256 de cada entrada está em `results/benchmark.json`.
- **Configurações:** sequencial e OpenMP com **1, 2, 4 e 8 threads**. A execução com 8 threads é *oversubscribed* nessa máquina.
- **Repetições:** **5 execuções válidas** por configuração, mais 1 execução de aquecimento descartada. A ordem das configurações é embaralhada em cada rodada.
- **O que é medido:** apenas o kernel da simulação, com `CLOCK_MONOTONIC`. Entram a criação da equipe de threads e as barreiras. Ficam fora a leitura, a escrita e a alocação.
- **Validação:** o SHA-256 de cada saída é comparado com a saída sequencial antes de o tempo ser aceito.
- **Estatística:** média aritmética e desvio padrão amostral (divisor n−1). **Speedup = T_seq / T_p** e **eficiência = speedup / p**. O baseline é a versão sequencial compilada com as mesmas flags.
- As amostras brutas estão em [`results/runs.csv`](results/runs.csv). Nenhum resultado desfavorável foi descartado.

Para reproduzir:

```sh
make benchmark
# ou com outros parâmetros:
python3 scripts/benchmark.py --sizes 256,1024,4096,8192 --repeats 5
```

## 5. Resultados

Tempo médio do kernel (10 passos), com 5 repetições por linha:

| N | Versão | Threads | Média (s) | Desvio (s) | Speedup | Eficiência |
|---:|---|---:|---:|---:|---:|---:|
| 256 | sequencial | 1 | 0,001976 | 0,000017 | 1,000 | 100,0% |
| 256 | OpenMP | 1 | 0,002005 | 0,000006 | 0,986 | 98,6% |
| 256 | OpenMP | 2 | 0,001256 | 0,000017 | 1,574 | 78,7% |
| 256 | OpenMP | 4 | 0,001162 | 0,000007 | 1,700 | 42,5% |
| 256 | OpenMP | 8 | 0,001693 | 0,000022 | 1,167 | 14,6% |
| 1024 | sequencial | 1 | 0,031274 | 0,000021 | 1,000 | 100,0% |
| 1024 | OpenMP | 1 | 0,031671 | 0,000044 | 0,987 | 98,7% |
| 1024 | OpenMP | 2 | 0,016740 | 0,000225 | 1,868 | 93,4% |
| 1024 | OpenMP | 4 | 0,016027 | 0,000019 | 1,951 | 48,8% |
| 1024 | OpenMP | 8 | 0,016687 | 0,000080 | 1,874 | 23,4% |
| 4096 | sequencial | 1 | 0,499467 | 0,000210 | 1,000 | 100,0% |
| 4096 | OpenMP | 1 | 0,504500 | 0,000474 | 0,990 | 99,0% |
| 4096 | OpenMP | 2 | 0,255514 | 0,000234 | 1,955 | 97,7% |
| 4096 | OpenMP | 4 | 0,247909 | 0,000461 | 2,015 | 50,4% |
| 4096 | OpenMP | 8 | 0,247977 | 0,000212 | 2,014 | 25,2% |
| 8192 | sequencial | 1 | 1,999162 | 0,000431 | 1,000 | 100,0% |
| 8192 | OpenMP | 1 | 2,020224 | 0,002210 | 0,990 | 99,0% |
| 8192 | OpenMP | 2 | 1,024901 | 0,002071 | 1,951 | 97,5% |
| 8192 | OpenMP | 4 | 0,994967 | 0,002415 | 2,009 | 50,2% |
| 8192 | OpenMP | 8 | 0,994579 | 0,001309 | 2,010 | 25,1% |

Fonte: [`results/REPORT.md`](results/REPORT.md), gerado a partir das amostras em `results/runs.csv`.

**Tempo médio**

![Tempo médio por número de threads](results/mean.svg)

**Speedup**

![Speedup por número de threads](results/speedup.svg)

**Eficiência**

![Eficiência por número de threads](results/efficiency.svg)

### Benchmark complementar: desktop local (07/12/2026)

Intel Core i5-8400 (6 núcleos físicos e 6 CPUs lógicas), Windows, GCC 14.1.0 (MSYS2 UCRT64). Mesmo kernel C/OpenMP, flags de otimização, entradas, 10 passos e 5 repetições por configuração. O adaptador Windows apenas configura E/S binária; o runtime libgomp não suporta afinidade nesse ambiente. Todas as saídas conferidas por SHA-256, e 75 testes de correção passaram.

**Melhor speedup local medido: 4,39×**, com 8192 corpos e 8 threads (oversubscription), reduzindo o tempo médio em 75,7%. A dispersão da configuração de 8 threads foi de 10,9%; não se pode concluir que seja sempre superior a 6 threads.

| Versão | Threads | Média (s) | Speedup | Eficiência |
|---|---:|---:|---:|---:|
| sequential | 1 | 3.632093 | 1.000 | 100.0% |
| openmp | 1 | 3.762220 | 0.965 | 96.5% |
| openmp | 2 | 1.858363 | 1.954 | 97.7% |
| openmp | 4 | 0.979871 | 3.707 | 92.7% |
| openmp | 6 | 0.893679 | 4.064 | 67.7% |
| openmp | 8 | 0.827125 | 4.391 | 54.9% |

- [Relatório local completo](results/local/REPORT.md), [amostras brutas](results/local/runs.csv), [JSON](results/local/benchmark.json).
- Os resultados de CI permanecem separados em [results/REPORT.md](results/REPORT.md). A demonstração web exibe o conjunto local quando disponível.
- Reprodução no Windows (GCC MinGW/MSYS2 e Python no PATH): `powershell -ExecutionPolicy Bypass -File scripts/benchmark-windows.ps1`.

## 6. Discussão e limitações

- **De 1 para 2 threads o ganho é quase linear** quando N é grande: 1,95× com eficiência de ~97,5% para N = 4096 e 8192. Isso confirma que o laço O(N²) domina e paraleliza bem.
- **De 2 para 4 threads o ganho praticamente some** (~2,01×). As 4 CPUs lógicas da VM são, muito provavelmente, 2 núcleos físicos com Hyper-Threading. Como o kernel é limitado por cálculo de ponto flutuante (`sqrt` e divisão), duas threads no mesmo núcleo disputam as mesmas unidades de execução. Ou seja, o limite veio do hardware de teste, não do algoritmo. Numa máquina com mais núcleos físicos, esperamos que o speedup continue crescendo.
- **Com 8 threads há oversubscription** (mais threads que CPUs). O tempo não melhora e, para N = 256, piora (1,17×) por causa de trocas de contexto e barreiras mais caras.
- **Entradas pequenas escalam mal.** Com N = 256, cada passo dura microssegundos, e as duas barreiras por passo e a criação da equipe pesam muito em relação ao trabalho útil.
- **OpenMP com 1 thread** fica ~1% mais lento que o sequencial. É o custo do runtime OpenMP e das barreiras.
- **Lei de Amdahl:** a parte serial (leitura e escrita do arquivo, alocação) não foi paralelizada e foi excluída da medição. O speedup apresentado é **do kernel**, não do programa inteiro. Com o `reference/input` (65.536 corpos), o kernel domina tanto que a fração serial é pequena, mas ela existe e limita o ganho máximo.
- **Outros gargalos:** duas barreiras por passo, possível *false sharing* nas fronteiras dos blocos e banda de memória (todas as threads leem o vetor inteiro de posições a cada iteração `i`).
- **Ambiente compartilhado:** o runner de CI é uma VM compartilhada. Os desvios observados são baixos (<1% em quase todos os casos), mas os números podem variar em outro computador.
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
