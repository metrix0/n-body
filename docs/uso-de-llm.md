# Registro de uso de LLM

## Ferramentas

| Ferramenta | Quando | Finalidade geral |
|---|---|---|
| ChatGPT / Codex (família GPT-6) | 16/11/2026 | Infraestrutura de testes e benchmark, site de demonstração, deploy no Vercel, automação no GitHub Actions e primeira versão da documentação |
| Claude Code (Claude Opus 5.5) | 05/12/2026 | Revisão da organização do repositório e reescrita do `README.md` e deste arquivo |

## Onde a LLM foi usada (por arquivo)

### Gerado com LLM

| Arquivo(s) | O que é |
|---|---|
| `scripts/test.py` | Testes de correção: gera entradas, compara original × sequencial × OpenMP byte a byte e testa entradas inválidas |
| `scripts/benchmark.py` | Benchmark: aquecimento, 5 repetições, ordem embaralhada, cálculo de **média, desvio padrão, speedup e eficiência**, coleta do ambiente (CPU, memória, compilador) e geração dos gráficos SVG, do CSV, do JSON e do `results/REPORT.md` |
| `results/*` | Gerados automaticamente pelos scripts acima no GitHub Actions. **Os números são medidos pelos executáveis, não inventados pela LLM.** |
| `web/*` (`app.js`, `index.html`, `kernel.js`, `pool.js`, `visual.js`, `worker.js`, `style.css`) | Site de demonstração: visualização 3D, versão JavaScript do kernel e pool de Web Workers |
| `scripts/build.mjs`, `vercel.json`, `package.json` | Build e deploy do site no Vercel |
| `tests/kernel.test.mjs`, `tests/browser/app.spec.mjs`, `playwright.config.mjs` | Testes do site |
| `.github/workflows/native.yml`, `.github/workflows/web.yml` | CI: compila, testa, mede e grava os resultados no repositório |
| `src/runtime.h` | Funções auxiliares de leitura e escrita validadas, cronômetro e parsing de argumentos |
| `Makefile` (raiz) | Alvos `all`, `test`, `benchmark`, `site` e `clean` |
| `README.md` e este arquivo | Redação e organização do relatório. O conteúdo técnico e as contribuições foram revisados e confirmados pelo grupo. |

### Núcleo do trabalho: código sequencial e paralelo

| Arquivo | Situação |
|---|---|
| `reference/` | Código sequencial original. Não foi alterado. |
| `src/sequential.c` | Wrapper que inclui `reference/nbody.c` sem alterar o algoritmo, apenas para medir o tempo. |

## Sessões

### Sessão de 16/11/2026 (ChatGPT / Codex)

Escolha do problema:

A LLM sugeriu o N-body (Problema C de 2022, com OpenMP) a partir do repositório indicado pelo docente. O grupo aceitou a sugestão e definiu o escopo.

Site e deploy:

```text
Ok, do the implementation perfectly, having in mind the initial message I sent

- No AI weird comments
- Commit to /n-body repo, it's deploying in Vercel
- Deploy to Vercel a live simulation of before vs after, with analytics, etc. And maybe the 3d thing if it makes sense.
- The data must be clear that the new version is better
```

O primeiro item se referia ao estilo do código (sem comentários artificiais). Ele não têm o objetivo de esconder o uso da ferramenta, que está declarado aqui. Os resultados aparecem como foram medidos, inclusive os desfavoráveis (por exemplo, 8 threads com N = 256).

### Sessão de 05/12/2026 (Claude Code)

Prompt (resumo fiel do pedido): analisar o repositório e indicar arquivos. Redigir este arquivo indicando onde a IA foi usada (interface, site, deploy, scripts de média, desvio padrão, speedup e benchmarks). Ajustar o `README.md` ao que o professor pediu, incluindo os integrantes do grupo:

## Responsabilidade do grupo

Todos os integrantes revisaram, executaram e devem saber explicar o código sequencial, o código paralelo, a metodologia e os resultados apresentados na arguição.
