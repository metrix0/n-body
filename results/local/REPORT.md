# Resultados medidos

Commit: `801b0867faa912a47988ab10185fe471b86d03cf`

CPU: Intel Core i5-8400 @ 2.80 GHz. CPUs lógicas: 6; afinidade: 6; quota: None. Memória: 17089183744 bytes.

Compilador: gcc (Rev3, Built by MSYS2 project) 14.1.0. Flags: `-O3 -std=c11 -Wall -Wextra -ffp-contract=off; parallel: -fopenmp; -include build/windows_binary.h (binary stdin/stdout only)`.

Cinco repetições ou mais, uma execução de aquecimento por configuração e tamanho; ordem alternada deterministicamente. Tempo do kernel, incluindo criação da equipe e barreiras; sem E/S e alocação. Todas as saídas conferidas por SHA-256. Desktop Windows local, sem afinidade OpenMP: não representa desempenho garantido em outro computador.

| N | Versão | Threads | Média (s) | Desvio (s) | Speedup | Eficiência |
|---:|---|---:|---:|---:|---:|---:|
| 256 | sequential | 1 | 0.003535 | 0.000011 | 1.000 | 100.0% |
| 256 | openmp | 1 | 0.003580 | 0.000020 | 0.987 | 98.7% |
| 256 | openmp | 2 | 0.002750 | 0.000098 | 1.286 | 64.3% |
| 256 | openmp | 4 | 0.003189 | 0.000173 | 1.109 | 27.7% |
| 256 | openmp | 6 | 0.003593 | 0.000332 | 0.984 | 16.4% |
| 256 | openmp | 8 | 0.003639 | 0.000415 | 0.972 | 12.1% |
| 1024 | sequential | 1 | 0.056615 | 0.000480 | 1.000 | 100.0% |
| 1024 | openmp | 1 | 0.056492 | 0.000784 | 1.002 | 100.2% |
| 1024 | openmp | 2 | 0.029547 | 0.000415 | 1.916 | 95.8% |
| 1024 | openmp | 4 | 0.017847 | 0.000833 | 3.172 | 79.3% |
| 1024 | openmp | 6 | 0.015767 | 0.004013 | 3.591 | 59.8% |
| 1024 | openmp | 8 | 0.018906 | 0.000906 | 2.994 | 37.4% |
| 4096 | sequential | 1 | 0.947218 | 0.021884 | 1.000 | 100.0% |
| 4096 | openmp | 1 | 0.963187 | 0.046095 | 0.983 | 98.3% |
| 4096 | openmp | 2 | 0.501345 | 0.056489 | 1.889 | 94.5% |
| 4096 | openmp | 4 | 0.250267 | 0.013661 | 3.785 | 94.6% |
| 4096 | openmp | 6 | 0.266618 | 0.070238 | 3.553 | 59.2% |
| 4096 | openmp | 8 | 0.253394 | 0.029365 | 3.738 | 46.7% |
| 8192 | sequential | 1 | 3.632093 | 0.040541 | 1.000 | 100.0% |
| 8192 | openmp | 1 | 3.762220 | 0.166335 | 0.965 | 96.5% |
| 8192 | openmp | 2 | 1.858363 | 0.065028 | 1.954 | 97.7% |
| 8192 | openmp | 4 | 0.979871 | 0.079826 | 3.707 | 92.7% |
| 8192 | openmp | 6 | 0.893679 | 0.214664 | 4.064 | 67.7% |
| 8192 | openmp | 8 | 0.827125 | 0.090237 | 4.391 | 54.9% |

![Tempo](mean.svg)

![Speedup](speedup.svg)

![Eficiência](efficiency.svg)

## Discussão

Para cada tamanho, o baseline é a versão sequencial compilada com as mesmas flags. O OpenMP com uma thread mede seu overhead. Casos com mais threads do que CPUs disponíveis estão marcados como oversubscribed no JSON e devem ser interpretados separadamente.

- N=256: melhor média OpenMP com 2 threads, speedup 1.29× e variação relativa 3.6%. Houve ganho de tempo médio.
- N=1024: melhor média OpenMP com 6 threads, speedup 3.59× e variação relativa 25.4%. Houve ganho de tempo médio.
- N=4096: melhor média OpenMP com 4 threads, speedup 3.78× e variação relativa 5.5%. Houve ganho de tempo médio.
- N=8192: melhor média OpenMP com 8 threads, speedup 4.39× e variação relativa 10.9%. Houve ganho de tempo médio.

O trabalho O(N²) das forças domina para N grande. As duas barreiras por passo, a criação da equipe, o trecho serial de E/S e a contenção de recursos limitam o ganho (Lei de Amdahl). A eficiência cai com oversubscription e com entradas pequenas. Uma diferença de médias menor que a dispersão exige mais repetições antes de concluir superioridade.
