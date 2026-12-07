# Resultados medidos

Commit: `49c1e9bfdb7f7f57b124de29bb76fefbd4efe65f`

CPU: AMD EPYC 9V74 80-Core Processor. CPUs lógicas: 4; afinidade: 4; quota: None. Memória: 16367500 kB.

Compilador: gcc (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0. Flags: `-O3 -std=c11 -Wall -Wextra -ffp-contract=off; parallel: -fopenmp`.

Cinco repetições ou mais, uma execução de aquecimento por configuração e tamanho; ordem alternada deterministicamente. Tempo do kernel, incluindo criação da equipe e barreiras; sem E/S e alocação. Todas as saídas conferidas por SHA-256. Ambiente de CI compartilhado: não representa desempenho garantido em outro computador.

| N | Versão | Threads | Média (s) | Desvio (s) | Speedup | Eficiência |
|---:|---|---:|---:|---:|---:|---:|
| 256 | sequential | 1 | 0.003405 | 0.000087 | 1.000 | 100.0% |
| 256 | openmp | 1 | 0.004273 | 0.001012 | 0.797 | 79.7% |
| 256 | openmp | 2 | 0.002254 | 0.000375 | 1.511 | 75.5% |
| 256 | openmp | 4 | 0.015740 | 0.029732 | 0.216 | 5.4% |
| 256 | openmp | 8 | 0.003257 | 0.000607 | 1.045 | 13.1% |
| 1024 | sequential | 1 | 0.053443 | 0.000191 | 1.000 | 100.0% |
| 1024 | openmp | 1 | 0.053593 | 0.000260 | 0.997 | 99.7% |
| 1024 | openmp | 2 | 0.027205 | 0.000065 | 1.964 | 98.2% |
| 1024 | openmp | 4 | 0.027128 | 0.000546 | 1.970 | 49.3% |
| 1024 | openmp | 8 | 0.027780 | 0.000213 | 1.924 | 24.0% |
| 4096 | sequential | 1 | 0.858137 | 0.005017 | 1.000 | 100.0% |
| 4096 | openmp | 1 | 0.853438 | 0.000715 | 1.006 | 100.6% |
| 4096 | openmp | 2 | 0.428196 | 0.000386 | 2.004 | 100.2% |
| 4096 | openmp | 4 | 0.425764 | 0.003472 | 2.016 | 50.4% |
| 4096 | openmp | 8 | 0.424999 | 0.001676 | 2.019 | 25.2% |
| 8192 | sequential | 1 | 3.421658 | 0.012311 | 1.000 | 100.0% |
| 8192 | openmp | 1 | 3.409470 | 0.000655 | 1.004 | 100.4% |
| 8192 | openmp | 2 | 1.712064 | 0.004698 | 1.999 | 99.9% |
| 8192 | openmp | 4 | 1.691565 | 0.001838 | 2.023 | 50.6% |
| 8192 | openmp | 8 | 1.696396 | 0.003114 | 2.017 | 25.2% |

![Tempo](mean.svg)

![Speedup](speedup.svg)

![Eficiência](efficiency.svg)

## Discussão

Para cada tamanho, o baseline é a versão sequencial compilada com as mesmas flags. O OpenMP com uma thread mede seu overhead. Casos com mais threads do que CPUs disponíveis estão marcados como oversubscribed no JSON e devem ser interpretados separadamente.

- N=256: melhor média OpenMP com 2 threads, speedup 1.51× e variação relativa 16.6%. Houve ganho de tempo médio.
- N=1024: melhor média OpenMP com 4 threads, speedup 1.97× e variação relativa 2.0%. Houve ganho de tempo médio.
- N=4096: melhor média OpenMP com 8 threads, speedup 2.02× e variação relativa 0.4%. Houve ganho de tempo médio.
- N=8192: melhor média OpenMP com 4 threads, speedup 2.02× e variação relativa 0.1%. Houve ganho de tempo médio.

O trabalho O(N²) das forças domina para N grande. As duas barreiras por passo, a criação da equipe, o trecho serial de E/S e a contenção de recursos limitam o ganho (Lei de Amdahl). A eficiência cai com oversubscription e com entradas pequenas. Uma diferença de médias menor que a dispersão exige mais repetições antes de concluir superioridade.

