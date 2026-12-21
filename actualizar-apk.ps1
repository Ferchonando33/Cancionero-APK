# actualizar-apk.ps1
# Uso: abrir la carpeta del proyecto en VS Code, abrir la terminal y ejecutar:  .\actualizar-apk.ps1
# Hace: toma el ultimo cancionero-v3*.zip de Descargas -> reemplaza archivos -> git push -> espera el build -> baja el APK

$ErrorActionPreference = 'Stop'
$repo = 'Ferchonando33/Cancionero-APK'
$descargas = Join-Path $env:USERPROFILE 'Downloads'

# 1) Buscar el zip mas reciente
$zip = Get-ChildItem "$descargas\cancionero-v3*.zip" | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $zip) { throw "No encontre cancionero-v3*.zip en $descargas" }
Write-Host "Usando: $($zip.Name)"

# 2) Descomprimir y reemplazar archivos del proyecto
$tmp = Join-Path $env:TEMP 'cancionero-update'
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
Expand-Archive $zip.FullName -DestinationPath $tmp
$src = Join-Path $tmp 'cancionero-v3'
if (-not (Test-Path $src)) { $src = $tmp }
robocopy $src . /E /NFL /NDL /NJH /NJS | Out-Null
if ($LASTEXITCODE -ge 8) { throw 'Fallo la copia de archivos' }

# 3) Subir al repositorio
git add -A
git diff --cached --quiet
if ($LASTEXITCODE -eq 0) { Write-Host 'No hay cambios para subir.'; exit 0 }
git commit -m ("Actualizacion " + (Get-Date -Format 'yyyy-MM-dd HH:mm'))
git push
if ($LASTEXITCODE -ne 0) { throw 'Fallo git push' }

# 4) Esperar el build y bajar el APK
$sha = (git rev-parse HEAD).Trim()
$id = $null
for ($i = 0; $i -lt 12 -and -not $id; $i++) {
    Start-Sleep 5
    $id = gh run list --repo $repo --commit $sha --limit 1 --json databaseId --jq '.[0].databaseId'
}
if (-not $id) {
    Write-Host 'No arranco solo, lo lanzo a mano...'
    gh workflow run build-apk.yml --repo $repo
    Start-Sleep 10
    $id = gh run list --repo $repo --workflow build-apk.yml --limit 1 --json databaseId --jq '.[0].databaseId'
}
Write-Host "Compilando (run $id), tarda unos 5 minutos..."
gh run watch $id --repo $repo --exit-status
if ($LASTEXITCODE -ne 0) { throw 'El build fallo. Revisa la pestana Actions en GitHub.' }

$destino = Join-Path $descargas 'Cancionero-APK'
if (Test-Path $destino) { Remove-Item $destino -Recurse -Force }
gh run download $id --repo $repo -n Cancionero-APK -D $destino
Write-Host "LISTO. APK en: $destino\app-debug.apk"
Invoke-Item $destino
