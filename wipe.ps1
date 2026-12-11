<#
.SYNOPSIS
    Wipe do BlueStacks — reset do dispositivo (regenera Android ID / Google Ad ID).

.DESCRIPTION
    O BlueStacks guarda o estado da instância num disco VHDX e mantém uma cópia
    "de fábrica" ao lado:

        C:\ProgramData\BlueStacks_nxt\Engine\Pie64\
          Data.vhdx        (~6 GB)  <- estado ATUAL (apps, contas, Android ID / Ad ID)
          Data_orig.vhdx   (80 MB)  <- estado de FÁBRICA (template pristine)
          Root.vhd         (2 GB)   <- sistema (ROM), NUNCA tocar

    Wipe = fechar BlueStacks -> backup do Data.vhdx -> copiar Data_orig por cima -> religar.
    No boot o Android regenera o Android ID e o Google Ad ID.

    LIÇÃO APRENDIDA: o backup do wipe tem ~6 GB. NUNCA fazer backup numa unidade sem
    espaço de sobra (já encheu o C: uma vez e travou o boot com "Host disk full").
    Por padrão o script escolhe automaticamente onde salvar: prefere outra unidade
    (D:, E:, ...) com espaço livre; só usa o C: se tiver uma margem segura (ver
    $MinFreeGB abaixo). Se nenhuma unidade tiver espaço suficiente, o script avisa
    e não faz backup nenhum (rode com -NoBackup nesse caso, ciente do risco).

.PARAMETER NoBackup
    Pula o backup do Data.vhdx atual (mais rápido, mas sem como desfazer).

.PARAMETER BackupDir
    Força o destino do backup (ex: "E:\backups"). Se omitido, o script escolhe
    automaticamente a melhor unidade disponível.

.EXAMPLE
    .\wipe.ps1
    Clique com o botão direito no arquivo > "Executar com PowerShell".
#>

param(
    [switch]$NoBackup,
    [string]$BackupDir,
    [switch]$Force
)

$ErrorActionPreference = "Stop"

# ---- Configuração (ajuste aqui se os caminhos forem diferentes neste PC) ----
$EngineDir = "C:\ProgramData\BlueStacks_nxt\Engine\Pie64"
$PlayerExe = "C:\Program Files\BlueStacks_nxt\HD-Player.exe"
$MinFreeGB = 15   # margem mínima exigida na unidade de backup (Data.vhdx tem ~6GB)

$Data = Join-Path $EngineDir "Data.vhdx"
$Orig = Join-Path $EngineDir "Data_orig.vhdx"
$Processos = @("HD-Player", "HD-MultiInstanceManager", "HD-VNC", "BstkVMMgr")

function Write-Step($msg) { Write-Host "[WIPE] $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "[OK]   $msg" -ForegroundColor Green }
function Write-Err($msg)  { Write-Host "[ERRO] $msg" -ForegroundColor Red }

function Get-SizeMB($path) {
    if (Test-Path $path) { return [math]::Round((Get-Item $path).Length / 1MB) }
    return $null
}

function Stop-BlueStacks {
    Write-Step "Encerrando BlueStacks..."
    foreach ($p in $Processos) {
        Stop-Process -Name $p -Force -ErrorAction SilentlyContinue
    }
    Stop-Service -Name "BstkSVC" -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 3

    # garante que o Data.vhdx não está mais travado por outro processo
    $tentativas = 10
    for ($i = 0; $i -lt $tentativas; $i++) {
        try {
            $fs = [System.IO.File]::Open($Data, 'Open', 'ReadWrite', 'None')
            $fs.Close()
            return
        } catch {
            Start-Sleep -Seconds 1
        }
    }
    throw "Data.vhdx continua travado após encerrar o BlueStacks. Feche o BlueStacks manualmente e tente novamente."
}

function Start-BlueStacks {
    if (-not (Test-Path $PlayerExe)) {
        Write-Host "[WIPE] HD-Player.exe não encontrado em $PlayerExe — inicie manualmente." -ForegroundColor Yellow
        return
    }
    Start-Process -FilePath $PlayerExe
}

function Find-BackupDrive {
    # Unidades fixas com espaço livre suficiente, ordenadas pra preferir
    # qualquer disco que não seja o C: (deixa o C: como última opção).
    # Filtra só letras de unidade reais (A-Z) — descarta PSDrives virtuais
    # como "Temp:" que o PowerShell também lista como FileSystem.
    $drives = Get-PSDrive -PSProvider FileSystem | Where-Object { $_.Free -gt 0 -and $_.Name -match '^[A-Za-z]$' }
    $candidatas = $drives | Sort-Object -Property @{Expression = { $_.Name -eq "C" }}, @{Expression = "Free"; Descending = $true}

    foreach ($d in $candidatas) {
        $livreGB = $d.Free / 1GB
        if ($livreGB -ge $MinFreeGB) {
            return [PSCustomObject]@{ Letra = $d.Name; LivreGB = [math]::Round($livreGB, 1) }
        }
    }
    return $null
}

# ---- Checagens iniciais ----
if (-not (Test-Path $Data) -or -not (Test-Path $Orig)) {
    Write-Err "Arquivos de disco não encontrados em $EngineDir."
    Write-Err "Verifique se o BlueStacks está instalado e se já rodou ao menos uma vez."
    exit 1
}

Write-Host ""
Write-Host "Estado atual:"
Write-Host "  Data.vhdx (atual):  $(Get-SizeMB $Data) MB"
Write-Host "  Data_orig.vhdx:     $(Get-SizeMB $Orig) MB"
Write-Host ""

if (-not $NoBackup) {
    if (-not $BackupDir) {
        $escolha = Find-BackupDrive
        if (-not $escolha) {
            Write-Err "Nenhuma unidade com pelo menos $MinFreeGB GB livres encontrada."
            Write-Err "Rode com -NoBackup pra pular o backup, ou libere espaço / conecte um disco externo."
            exit 1
        }
        $BackupDir = "$($escolha.Letra):\bluestacks-backup"
        Write-Host "Backup vai pra $BackupDir ($($escolha.LivreGB) GB livres nessa unidade)"
    } else {
        $letra = $BackupDir.Substring(0, 1)
        $drive = Get-PSDrive -Name $letra -ErrorAction SilentlyContinue
        if (-not $drive) {
            Write-Err "Unidade $letra`: não encontrada."
            exit 1
        }
        $livreGB = $drive.Free / 1GB
        Write-Host "Espaço livre em $letra`: $([math]::Round($livreGB,1)) GB"
        if ($livreGB -lt $MinFreeGB) {
            Write-Err "Menos de $MinFreeGB GB livres em $letra`: — risco de travar o boot (disco cheio)."
            Write-Err "Escolha outra unidade com -BackupDir, ou rode com -NoBackup."
            exit 1
        }
    }
}

if (-not $Force) {
    $resp = Read-Host "Resetar o dispositivo? Isso reinicia o BlueStacks e apaga o estado atual. [s/N]"
    if ($resp.Trim().ToLower() -ne "s") {
        Write-Host "Cancelado."
        exit 0
    }
}

$inicio = Get-Date
$backupPath = $null

try {
    Stop-BlueStacks

    if (-not $NoBackup) {
        New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
        $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
        $backupPath = Join-Path $BackupDir "Data.vhdx.bak-$stamp"
        Write-Step "Backup: Data.vhdx -> $backupPath"
        Copy-Item -Path $Data -Destination $backupPath -Force
        Remove-Item -Path $Data -Force
    } else {
        Remove-Item -Path $Data -Force -ErrorAction SilentlyContinue
    }

    Write-Step "Copiando Data_orig.vhdx -> Data.vhdx..."
    Copy-Item -Path $Orig -Destination $Data -Force

    Start-BlueStacks

    $elapsed = (Get-Date) - $inicio
    Write-Host ""
    Write-Ok "Wipe concluído em $([math]::Round($elapsed.TotalSeconds,1))s."
    if ($backupPath) { Write-Ok "Backup salvo em: $backupPath" }
    Write-Host ""
    Write-Host "Próximo passo (bootstrap manual, ~2 min):" -ForegroundColor Yellow
    Write-Host "  1. Dispensar onboarding do Android (primeira vez)."
    Write-Host "  2. Dispensar onboarding da Play Store (Começar -> Pular -> Entendi)."
    Write-Host "  3. Reinstalar o Gmail app (é o único app que some, foi instalado depois)."
}
catch {
    Write-Err $_.Exception.Message
    exit 1
}
