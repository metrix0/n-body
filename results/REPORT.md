# Resultados medidos

Commit: `ad19be06a643501cb208162a888248e74520c03c`

CPU: AMD EPYC 7763 64-Core Processor. CPUs lógicas: 4; afinidade: 4; quota: None. Memória: 16367500 kB.

Compilador: gcc (Ubuntu 13.3.0-6ubuntu2~24.04.1) 13.3.0. Flags: `-O3 -std=c11 -Wall -Wextra -ffp-contract=off; parallel: -fopenmp`.

Cinco repetições ou mais, uma execução de aquecimento por configuração e tamanho; ordem alternada deterministicamente. Tempo do kernel, incluindo criação da equipe e barreiras; sem E/S e alocação. Todas as saídas conferidas por SHA-256. Ambiente de CI compartilhado: não representa desempenho garantido em outro computador.

| N | Versão | Threads | Média (s) | Desvio (s) | Speedup | Eficiência |
|---:|---|---:|---:|---:|---:|---:|
| 256 | sequential | 1 | 0.003288 | 0.000068 | 1.000 | 100.0% |
| 256 | openmp | 1 | 0.003399 | 0.000231 | 0.967 | 96.7% |
| 256 | openmp | 2 | 0.001799 | 0.000011 | 1.828 | 91.4% |
| 256 | openmp | 4 | 0.001783 | 0.000016 | 1.844 | 46.1% |
| 256 | openmp | 8 | 0.002806 | 0.000466 | 1.172 | 14.6% |
| 1024 | sequential | 1 | 0.051564 | 0.000225 | 1.000 | 100.0% |
| 1024 | openmp | 1 | 0.052125 | 0.000830 | 0.989 | 98.9% |
| 1024 | openmp | 2 | 0.026555 | 0.000376 | 1.942 | 97.1% |
| 1024 | openmp | 4 | 0.030954 | 0.007104 | 1.666 | 41.6% |
| 1024 | openmp | 8 | 0.030723 | 0.005816 | 1.678 | 21.0% |
| 4096 | sequential | 1 | 0.827729 | 0.000879 | 1.000 | 100.0% |
| 4096 | openmp | 1 | 0.827883 | 0.001495 | 1.000 | 100.0% |
| 4096 | openmp | 2 | 0.416530 | 0.001343 | 1.987 | 99.4% |
| 4096 | openmp | 4 | 0.410459 | 0.006866 | 2.017 | 50.4% |
| 4096 | openmp | 8 | 0.406138 | 0.001028 | 2.038 | 25.5% |
| 8192 | sequential | 1 | 3.309987 | 0.004784 | 1.000 | 100.0% |
| 8192 | openmp | 1 | 3.307995 | 0.003813 | 1.001 | 100.1% |
| 8192 | openmp | 2 | 1.661378 | 0.001976 | 1.992 | 99.6% |
| 8192 | openmp | 4 | 1.623059 | 0.006518 | 2.039 | 51.0% |
| 8192 | openmp | 8 | 1.624151 | 0.006644 | 2.038 | 25.5% |

![Tempo](mean.svg)

![Speedup](speedup.svg)

![Eficiência](efficiency.svg)

## Discussão

Para cada tamanho, o baseline é a versão sequencial compilada com as mesmas flags. O OpenMP com uma thread mede seu overhead. Casos com mais threads do que CPUs disponíveis estão marcados como oversubscribed no JSON e devem ser interpretados separadamente.

- N=256: melhor média OpenMP com 4 threads, speedup 1.84× e variação relativa 0.9%. Houve ganho de tempo médio.
- N=1024: melhor média OpenMP com 2 threads, speedup 1.94× e variação relativa 1.4%. Houve ganho de tempo médio.
- N=4096: melhor média OpenMP com 8 threads, speedup 2.04× e variação relativa 0.3%. Houve ganho de tempo médio.
- N=8192: melhor média OpenMP com 4 threads, speedup 2.04× e variação relativa 0.4%. Houve ganho de tempo médio.

O trabalho O(N²) das forças domina para N grande. As duas barreiras por passo, a criação da equipe, o trecho serial de E/S e a contenção de recursos limitam o ganho (Lei de Amdahl). A eficiência cai com oversubscription e com entradas pequenas. Uma diferença de médias menor que a dispersão exige mais repetições antes de concluir superioridade.

