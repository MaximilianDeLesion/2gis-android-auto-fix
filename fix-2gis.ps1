param(
    [string]$PackageName = "ru.dublgis.dgismobile",
    [string]$Serial = ""
)

$ErrorActionPreference = "Stop"
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

function Invoke-Adb {
    param([string[]]$ArgsList)
    if ($Serial) {
        & adb -s $Serial @ArgsList
    } else {
        & adb @ArgsList
    }
}

Write-Host "=== 2GIS Android Auto Fix ===" -ForegroundColor Cyan

# 1. Check adb
$adbCmd = Get-Command adb -ErrorAction SilentlyContinue
if (-not $adbCmd) {
    $localAdb = Join-Path $PSScriptRoot "adb.exe"
    if (Test-Path $localAdb) {
        $env:PATH = "$PSScriptRoot;$env:PATH"
    } else {
        Write-Host "[!] adb не найден. Скачайте Android SDK Platform-Tools:" -ForegroundColor Red
        Write-Host "    https://developer.android.com/tools/releases/platform-tools"
        Write-Host "    и добавьте папку в PATH или скопируйте adb.exe рядом со скриптом."
        exit 1
    }
}

# 2. Check connected devices
$devicesOut = & adb devices
$deviceLines = $devicesOut | Select-Object -Skip 1 | Where-Object { $_.Trim() -ne "" }

$readyDevices = @()
$unauthDevices = @()
foreach ($line in $deviceLines) {
    $parts = $line -split "\s+"
    if ($parts.Count -ge 2) {
        if ($parts[1] -eq "device") { $readyDevices += $parts[0] }
        elseif ($parts[1] -eq "unauthorized") { $unauthDevices += $parts[0] }
    }
}

if (-not $Serial) {
    if ($readyDevices.Count -eq 0) {
        if ($unauthDevices.Count -gt 0) {
            Write-Host "[!] Телефон найден, но не авторизован (unauthorized)." -ForegroundColor Yellow
            Write-Host "    Разблокируйте экран телефона и нажмите 'Разрешить отладку по USB'."
        } else {
            Write-Host "[!] Телефон не найден. Подключите его по USB и включите отладку по USB." -ForegroundColor Red
        }
        exit 1
    }
    if ($readyDevices.Count -gt 1) {
        Write-Host "[!] Найдено несколько устройств: $($readyDevices -join ', ')" -ForegroundColor Yellow
        Write-Host "    Запустите с параметром -Serial <ID>"
        exit 1
    }
    $Serial = $readyDevices[0]
}

Write-Host "[+] Устройство: $Serial" -ForegroundColor Green

# 3. Check package & current installer
$pmPathsRaw = Invoke-Adb @("shell", "pm", "path", $PackageName)
if ($LASTEXITCODE -ne 0 -or -not $pmPathsRaw) {
    Write-Host "[!] Пакет '$PackageName' не найден на телефоне." -ForegroundColor Red
    exit 1
}

$apkPaths = @()
foreach ($line in $pmPathsRaw) {
    if ($line -match "^package:(.+)$") {
        $apkPaths += $Matches[1].Trim()
    }
}

$dumpInfo = Invoke-Adb @("shell", "dumpsys", "package", $PackageName)
$versionLine = ($dumpInfo | Select-String "versionName=" | Select-Object -First 1).Line
$installerLine = ($dumpInfo | Select-String "installerPackageName=" | Select-Object -First 1).Line
if ($versionLine) { Write-Host "    $($versionLine.Trim())" }
if ($installerLine) { Write-Host "    Сейчас: $($installerLine.Trim())" }

if ($installerLine -match "installerPackageName=com\.android\.vending\s*$") {
    Write-Host "[✓] Установщик уже Google Play (com.android.vending). Переустановка не требуется." -ForegroundColor Green
    Write-Host "    Если 2ГИС не виден в настройках без машины — проверьте именно в машине или через DHU."
    exit 0
}

# 4. Pull APKs into temp directory
$tempDir = Join-Path $env:TEMP ("2gis-aa-fix-" + [System.Guid]::NewGuid().ToString("N").Substring(0, 8))
New-Item -ItemType Directory -Force -Path $tempDir | Out-Null

try {
    $localApks = @()
    $index = 0
    Write-Host "[*] Копирую APK с телефона ($($apkPaths.Count) шт.)..." -ForegroundColor Cyan
    foreach ($remotePath in $apkPaths) {
        $index++
        $fileName = [System.IO.Path]::GetFileName($remotePath)
        if (-not $fileName) { $fileName = "split_$index.apk" }
        $localPath = Join-Path $tempDir $fileName
        Invoke-Adb @("pull", $remotePath, $localPath)
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $localPath)) {
            throw "Не удалось скопировать $remotePath"
        }
        $localApks += $localPath
    }

    # 5. Reinstall with com.android.vending preserving data
    Write-Host "[*] Переустанавливаю поверх с сохранением данных и installer=com.android.vending..." -ForegroundColor Cyan
    if ($localApks.Count -eq 1) {
        Invoke-Adb @("install", "-r", "-i", "com.android.vending", $localApks[0])
    } else {
        $argsList = @("install-multiple", "-r", "-i", "com.android.vending") + $localApks
        Invoke-Adb $argsList
    }
    if ($LASTEXITCODE -ne 0) {
        throw "Ошибка при переустановке через adb install"
    }

    # 6. Verify
    $afterInfo = Invoke-Adb @("shell", "dumpsys", "package", $PackageName)
    $afterInstaller = ($afterInfo | Select-String "installerPackageName=" | Select-Object -First 1).Line
    if ($afterInstaller) { Write-Host "    Стало:  $($afterInstaller.Trim())" -ForegroundColor Green }

    Write-Host ""
    Write-Host "[✓] Готово! Данные и карты сохранены." -ForegroundColor Green
    Write-Host "    Важно: отключите автообновление 2ГИС в Galaxy Store / RuStore,"
    Write-Host "    иначе при обновлении метка Google Play снова перезапишется."
    Write-Host "    Проверьте 2ГИС в Android Auto именно в машине (или через DHU)."
}
finally {
    Remove-Item -Recurse -Force $tempDir -ErrorAction SilentlyContinue
}
