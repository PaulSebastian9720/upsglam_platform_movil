# Punto 2: pruebas del servicio de GPU (kernels, API, validaciones y cola).
# Necesita Docker Compose levantado. Uso: .\pruebas-rendimiento\probar_gpu.ps1
$repo = Split-Path $PSScriptRoot -Parent
$carpeta = Join-Path $PSScriptRoot ("resultados\gpu_" + (Get-Date -Format "yyyy-MM-dd_HHmm"))
New-Item -ItemType Directory -Force $carpeta | Out-Null
$compose = Join-Path $repo "infra\docker-compose.yml"

docker compose -f $compose run --rm --no-deps --user root -T `
  -v "$repo\upsglam_gpu_service\pruebas:/app/pruebas:ro" -v "${carpeta}:/salida" `
  -e URL_SERVICIO=http://gpu:8000 -e PYTHONPATH=/app gpu `
  sh -c "pip install -q --root-user-action=ignore pytest==9.2.0 && cd /app && python -m pytest pruebas/validacion.py pruebas/test_ups_mezcla.py pruebas/prueba_api.py -v -rA -p no:cacheprovider --junitxml=/salida/pruebas_gpu.xml" |
  Tee-Object -FilePath (Join-Path $carpeta "salida.txt")
$codigo = $LASTEXITCODE
docker compose -f $compose logs --no-log-prefix --since 3m gpu | Out-File -Encoding utf8 (Join-Path $carpeta "servicio_gpu.log")
Write-Host "Evidencia en $carpeta"
exit $codigo
