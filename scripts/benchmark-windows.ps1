$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot -Parent)
$env:PYTHONUTF8 = "1"
New-Item -ItemType Directory -Force build | Out-Null
Copy-Item scripts/windows_binary.h build/windows_binary.h
$flags = @("-O3", "-std=c11", "-Wall", "-Wextra", "-ffp-contract=off", "-include", "build/windows_binary.h")
gcc @flags reference/nbody.c -o build/original.exe -lm
if ($LASTEXITCODE) { exit $LASTEXITCODE }
gcc @flags src/sequential.c -o build/sequential.exe -lm
if ($LASTEXITCODE) { exit $LASTEXITCODE }
gcc @flags -fopenmp src/parallel.c -o build/parallel.exe -lm
if ($LASTEXITCODE) { exit $LASTEXITCODE }
$env:OMP_PROC_BIND = "false"
Remove-Item Env:OMP_PLACES -ErrorAction SilentlyContinue
$env:OMP_DYNAMIC = "false"
$env:NBODY_VALIDATION_PATH = "results/local/validation.json"
python scripts/test.py
if ($LASTEXITCODE) { exit $LASTEXITCODE }
python scripts/benchmark.py --threads 1,2,4,6,8 --output results/local
if ($LASTEXITCODE) { exit $LASTEXITCODE }
