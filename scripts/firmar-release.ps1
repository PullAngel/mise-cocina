# Firma el APK de release de Mise.
#
# La contraseña de la clave se escribe en la terminal cuando la piden keytool y apksigner.
# No se guarda en ningún archivo ni se pasa como argumento.
#
# Antes de correrlo:  gradlew.bat assembleRelease   (dentro de android)
# Uso:                powershell -ExecutionPolicy Bypass -File scripts\firmar-release.ps1

param(
  [string]$Keystore = (Join-Path $env:USERPROFILE ".mise-firma\mise-release.jks"),
  [string]$Alias = "mise"
)

$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent

$javaHome = if ($env:JAVA_HOME) { $env:JAVA_HOME } else { "C:\Program Files\Android\Android Studio\jbr" }
$sdk = if ($env:ANDROID_HOME) { $env:ANDROID_HOME } else { Join-Path $env:LOCALAPPDATA "Android\Sdk" }
$env:JAVA_HOME = $javaHome
$keytool = Join-Path $javaHome "bin\keytool.exe"
$buildTools = Get-ChildItem (Join-Path $sdk "build-tools") -Directory | Sort-Object { [version]$_.Name } | Select-Object -Last 1
$zipalign = Join-Path $buildTools.FullName "zipalign.exe"
$apksigner = Join-Path $buildTools.FullName "apksigner.bat"

$gradle = Get-Content (Join-Path $root "android\app\build.gradle") -Raw
$version = [regex]::Match($gradle, 'versionName\s+"([^"]+)"').Groups[1].Value
$unsigned = Join-Path $root "android\app\build\outputs\apk\release\app-release-unsigned.apk"
if (-not (Test-Path $unsigned)) { throw "No existe $unsigned. Primero compila con gradlew.bat assembleRelease." }

if (-not (Test-Path $Keystore)) {
  Write-Host ""
  Write-Host "No hay clave todavía. Se crea en $Keystore"
  Write-Host "Elegí una contraseña de al menos 6 caracteres (se pide dos veces) y guardala en tu gestor de contraseñas."
  New-Item -ItemType Directory -Force (Split-Path $Keystore -Parent) | Out-Null
  & $keytool -genkeypair -keystore $Keystore -storetype PKCS12 -alias $Alias -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Mise Cocina"
  if ($LASTEXITCODE -ne 0) { throw "keytool no pudo crear la clave." }
}

$artifacts = Join-Path $root "artifacts"
New-Item -ItemType Directory -Force $artifacts | Out-Null
$aligned = Join-Path $artifacts "alineado.tmp.apk"
$signed = Join-Path $artifacts "Mise-Cocina-$version.apk"

& $zipalign -f -p 4 $unsigned $aligned
if ($LASTEXITCODE -ne 0) { throw "zipalign falló." }

Write-Host ""
Write-Host "Escribí la contraseña de la clave para firmar:"
& $apksigner sign --ks $Keystore --ks-key-alias $Alias --out $signed $aligned
$signCode = $LASTEXITCODE
Remove-Item $aligned
if ($signCode -ne 0) { throw "apksigner no pudo firmar." }

Write-Host ""
& $apksigner verify --print-certs $signed
if ($LASTEXITCODE -ne 0) { throw "La firma no verifica." }
Write-Host ""
Write-Host "APK firmado: $signed"
Write-Host ("SHA-256: " + (Get-FileHash $signed -Algorithm SHA256).Hash)
Write-Host ""
Write-Host "IMPORTANTE: copiá $Keystore y su contraseña fuera de esta PC."
Write-Host "Si se pierden, no se pueden publicar actualizaciones que se instalen encima."
