# O bootstrap do guardiao no Windows (sub-fases 20.10 e 20.11): prepara o WSL2 com Ubuntu e segue
# o instalador Linux LA DENTRO — dali em diante o WSL e a maquina.
# Esta e a FONTE; o repo publico `TudoParaOrg/guardiao-instalar` e uma copia.
# Nada da casa aqui: o que e da casa so chega depois do clone, dentro do Ubuntu do WSL2.
#
#   irm https://raw.githubusercontent.com/TudoParaOrg/guardiao-instalar/main/instalar.ps1 -OutFile instalar.ps1
#   powershell -ExecutionPolicy Bypass -File instalar.ps1
#
# Rodar de novo retoma: cada etapa confere antes (`Feita`) e so age no que falta. O que pede
# administrador e mostrado e confirmado antes. Tudo mora em `Principal`, chamada na ULTIMA linha.

function Principal {
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $Base = if ($env:GUARDIAO_BOOTSTRAP_URL) { $env:GUARDIAO_BOOTSTRAP_URL } else { 'https://raw.githubusercontent.com/TudoParaOrg/guardiao-instalar/main' }
    $Distro = 'Ubuntu-24.04'
    # Os padroes do .wslconfig; o teste os compara com [wsl] de config/instalar.toml.
    $WslProcessadores = 4
    $WslMemoria = '8GB'

    function Linha([string]$Marca, [string]$Texto) { Write-Host "$Marca $Texto" }
    function Confirmar([string]$Pergunta) { (Read-Host "$Pergunta [s/N]") -match '^[sS]$' }
    function NoUbuntu([string[]]$Comando) {
        & wsl.exe -d $Distro -u root -- @Comando
        $LASTEXITCODE -eq 0
    }
    function UbuntuPresente {
        ((& wsl.exe --list --quiet 2>$null) -replace "`0", '') -contains $Distro
    }

    $Etapas = @(
        [ordered]@{
            Id = 'windows'; Admin = $false; Confirmar = $false
            Mostra = ''
            Frase = 'este Windows nao tem WSL2 (precisa do Windows 10 2004 / build 19041 ou mais novo): atualize o Windows'
            Feita = { [Environment]::OSVersion.Version.Build -ge 19041 }
            Fazer = $null
        },
        [ordered]@{
            Id = 'virtualizacao'; Admin = $false; Confirmar = $false
            Mostra = ''
            Frase = 'a virtualizacao esta desligada: ligue-a na BIOS/UEFI (VT-x ou AMD-V) e rode de novo'
            Feita = {
                (Get-CimInstance Win32_ComputerSystem).HypervisorPresent -or
                @(Get-CimInstance Win32_Processor | Where-Object VirtualizationFirmwareEnabled).Count -gt 0
            }
            Fazer = $null
        },
        [ordered]@{
            Id = 'wsl'; Admin = $true; Confirmar = $true
            Mostra = "wsl.exe --install -d $Distro --no-launch"
            Frase = 'o Windows pediu reinicio: reinicie e cole a mesma linha de novo'
            Feita = { UbuntuPresente }
            Fazer = {
                Start-Process -Verb RunAs -Wait wsl.exe -ArgumentList '--install', '-d', $Distro, '--no-launch'
                UbuntuPresente
            }
        },
        [ordered]@{
            Id = 'usuario'; Admin = $false; Confirmar = $true
            Mostra = 'useradd -m -G sudo -s /bin/bash <voce> e passwd <voce> (no Ubuntu do WSL)'
            Frase = 'sem o usuario Linux nao da para seguir'
            Feita = { NoUbuntu @('sh', '-c', 'getent passwd 1000 >/dev/null && grep -q "^default=" /etc/wsl.conf') }
            Fazer = {
                $Nome = Read-Host 'o seu usuario Linux (minusculas, sem espaco)'
                if ($Nome -notmatch '^[a-z_][a-z0-9_-]{0,31}$') { return $false }
                (NoUbuntu @('useradd', '-m', '-G', 'sudo', '-s', '/bin/bash', $Nome)) -and
                (NoUbuntu @('passwd', $Nome)) -and
                (NoUbuntu @('sh', '-c', "printf '[user]\ndefault=$Nome\n' >> /etc/wsl.conf"))
            }
        },
        [ordered]@{
            Id = 'systemd'; Admin = $false; Confirmar = $true
            Mostra = '[boot] systemd=true no /etc/wsl.conf e wsl.exe --terminate'
            Frase = 'sem o systemd o Docker rootless nao sobe no WSL'
            Feita = { NoUbuntu @('grep', '-q', '^systemd=true', '/etc/wsl.conf') }
            Fazer = {
                $Ok = NoUbuntu @('sh', '-c', "printf '[boot]\nsystemd=true\n' >> /etc/wsl.conf")
                & wsl.exe --terminate $Distro
                $Ok
            }
        },
        [ordered]@{
            Id = 'recursos'; Admin = $false; Confirmar = $true
            Mostra = "[wsl2] processors=$WslProcessadores memory=$WslMemoria em ~\.wslconfig e wsl.exe --shutdown"
            Frase = 'sem o .wslconfig o WSL usa o padrao do Windows'
            Feita = { Test-Path (Join-Path $HOME '.wslconfig') }
            Fazer = {
                Set-Content -Path (Join-Path $HOME '.wslconfig') -Value "[wsl2]`nprocessors=$WslProcessadores`nmemory=$WslMemoria`n"
                & wsl.exe --shutdown
                $true
            }
        },
        [ordered]@{
            Id = 'instalar-sh'; Admin = $false; Confirmar = $false
            Mostra = ''
            Frase = 'o instalador Linux parou: leia a ultima linha acima'
            Feita = { $false }
            Fazer = {
                $Local = Join-Path $env:TEMP 'guardiao-instalar.sh'
                Invoke-WebRequest -UseBasicParsing -Uri "$Base/instalar.sh" -OutFile $Local
                $NoWsl = (& wsl.exe -d $Distro -- wslpath -a ($Local -replace '\\', '/')).Trim()
                & wsl.exe -d $Distro --cd '~' -- bash $NoWsl
                $LASTEXITCODE -eq 0
            }
        }
    )

    foreach ($e in $Etapas) {
        if (& $e.Feita) {
            Linha '✓' $e.Id
            continue
        }
        if ($null -eq $e.Fazer) {
            Linha '✗' "$($e.Id): $($e.Frase)"
            exit 1
        }
        if ($e.Confirmar) {
            Linha '✗' "$($e.Id): falta. Vou rodar$(if ($e.Admin) { ' (pede administrador)' }):"
            Write-Host "    $($e.Mostra)"
            if (-not (Confirmar 'rodar agora?')) {
                Linha '✗' "$($e.Id): nada foi feito; rode de novo quando quiser"
                exit 1
            }
        }
        if (-not (& $e.Fazer)) {
            Linha '✗' "$($e.Id): $($e.Frase)"
            exit 1
        }
        Linha '✓' $e.Id
    }
}

Principal
