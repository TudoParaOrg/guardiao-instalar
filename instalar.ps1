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
    # O padrao do .wslconfig; o teste o compara com [wsl] de config/instalar.toml. Sem `processors`:
    # o WSL2 ve todos os nucleos, e o sandbox exige `cpus = 6` (config/guardiao.toml) — o
    # `processors=4` o derrubou na prova de mao do Matheus (15/12/2026).
    $WslMemoria = '8GB'
    $WslConfig = Join-Path $HOME '.wslconfig'

    function Linha([string]$Marca, [string]$Texto) { Write-Host "$Marca $Texto" }
    function Confirmar([string]$Pergunta) { (Read-Host "$Pergunta [s/N]") -match '^[sS]$' }
    # Em PowerShell tudo que um bloco imprime vira o RETORNO dele: a saida dos comandos vai para a
    # tela (`Out-Host`) e o que decide e so o codigo de saida.
    function NoUbuntu([string[]]$Comando) {
        & wsl.exe -d $Distro -u root -- @Comando | Out-Host
        return ($LASTEXITCODE -eq 0)
    }
    # O que conversa com a pessoa (passwd, o instalador) precisa do console: processo proprio.
    function Interativo([string[]]$Argumentos) {
        $Processo = Start-Process wsl.exe -ArgumentList $Argumentos -NoNewWindow -Wait -PassThru
        return ($Processo.ExitCode -eq 0)
    }
    function UbuntuPresente {
        # Sem WSL, o `wsl.exe` escreve no stderr; com `ErrorActionPreference = Stop` o PowerShell 5.1
        # transforma o `2>$null` em erro que PARA o script (medido no dockur/windows, 14/12/2026).
        $Anterior = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        try {
            $Lista = (& wsl.exe --list --quiet 2>$null) -replace "`0", ''
            $Codigo = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $Anterior
        }
        return [bool]($Codigo -eq 0 -and $Lista -contains $Distro)
    }
    function Reiniciar { & wsl.exe --terminate $Distro | Out-Host }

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
                [bool]((Get-CimInstance Win32_ComputerSystem).HypervisorPresent -or
                    @(Get-CimInstance Win32_Processor | Where-Object VirtualizationFirmwareEnabled).Count -gt 0)
            }
            Fazer = $null
        },
        [ordered]@{
            Id = 'wsl'; Admin = $true; Confirmar = $true
            Mostra = "wsl.exe --install -d $Distro"
            Frase = 'o WSL ainda nao terminou: reinicie e cole a mesma linha de novo. Se ja reiniciou e voltou aqui, rode "wsl.exe --install -d Ubuntu-24.04" para ver o erro (virtualizacao desligada na BIOS ou, numa VM, sem virtualizacao aninhada) e avise um dono'
            Feita = { UbuntuPresente }
            Fazer = {
                try {
                    $null = Start-Process -Verb RunAs -Wait -PassThru wsl.exe -ArgumentList '--install', '-d', $Distro
                } catch {
                    return $false
                }
                return (UbuntuPresente)
            }
        },
        [ordered]@{
            Id = 'systemd'; Admin = $false; Confirmar = $true
            Mostra = '[boot] systemd=true no /etc/wsl.conf e wsl.exe --terminate'
            Frase = 'sem o systemd o Docker rootless nao sobe no WSL'
            Feita = { NoUbuntu @('grep', '-q', '^systemd=true', '/etc/wsl.conf') }
            Fazer = {
                $Ok = NoUbuntu @('sh', '-c', 'printf "[boot]\nsystemd=true\n" >> /etc/wsl.conf')
                Reiniciar
                return $Ok
            }
        },
        [ordered]@{
            Id = 'usuario'; Admin = $false; Confirmar = $true
            Mostra = 'o usuario uid 1000 que o Ubuntu ja criou (ou useradd -m -G sudo -s /bin/bash <voce> e passwd <voce>) e default=<voce> no /etc/wsl.conf'
            Frase = 'sem o usuario Linux nao da para seguir'
            Feita = { NoUbuntu @('sh', '-c', 'grep -q "^default=" /etc/wsl.conf && getent passwd 1000 >/dev/null') }
            Fazer = {
                # O `wsl --install` abre o Ubuntu, que ja cria o uid 1000 com senha (prova de mao do
                # Matheus, 15/12/2026): esse usuario e aceito, sem criar um 2o nem pedir outra senha.
                $Existente = (& wsl.exe -d $Distro -u root -- sh -c 'getent passwd 1000 | cut -d: -f1' | Out-String).Trim()
                if ($Existente -match '^[a-z_][a-z0-9_-]{0,31}$') {
                    Linha '->' "o Ubuntu ja tem o usuario $Existente (uid 1000): uso ele"
                    $Nome = $Existente
                    # o do Ubuntu ja vem no sudo; um criado a mao talvez nao (revisora do #960)
                    if (-not (NoUbuntu @('usermod', '-aG', 'sudo', $Nome))) { return $false }
                } else {
                    $Nome = Read-Host 'o seu usuario Linux (minusculas, sem espaco)'
                    if ($Nome -notmatch '^[a-z_][a-z0-9_-]{0,31}$') { return $false }
                    if (-not (NoUbuntu @('sh', '-c', "getent passwd $Nome >/dev/null || useradd -m -G sudo -s /bin/bash $Nome"))) { return $false }
                    if (-not (Interativo @('-d', $Distro, '-u', 'root', '--', 'passwd', $Nome))) { return $false }
                }
                $Ok = NoUbuntu @('sh', '-c', "printf '[user]\ndefault=$Nome\n' >> /etc/wsl.conf")
                # o `default=` so vale depois de reiniciar a distro: sem isto o instalador rodaria como root
                Reiniciar
                return $Ok
            }
        },
        [ordered]@{
            Id = 'recursos'; Admin = $false; Confirmar = $true
            Mostra = "[wsl2] memory=$WslMemoria em ~\.wslconfig (sem processors: o sandbox pede 6 nucleos) e wsl.exe --shutdown"
            Frase = 'sem o .wslconfig o WSL usa o padrao do Windows'
            # Feita: o arquivo existe e NAO limita os nucleos (o `processors=` velho e refeito).
            Feita = { (Test-Path $WslConfig) -and -not (Select-String -Path $WslConfig -Pattern '^\s*processors\s*=' -Quiet) }
            Fazer = {
                if (Test-Path $WslConfig) {
                    # So tira a linha `processors=`; o resto do arquivo de quem instala fica.
                    $Linhas = @(Get-Content -Path $WslConfig -Encoding UTF8 | Where-Object { $_ -notmatch '^\s*processors\s*=' })
                    # UTF-8 sem BOM: no PS 5.1 o `Set-Content` grava ANSI e troca acento (revisora do #956)
                    [IO.File]::WriteAllLines($WslConfig, [string[]]$Linhas, (New-Object Text.UTF8Encoding $false))
                } else {
                    Set-Content -Path $WslConfig -Value "[wsl2]`nmemory=$WslMemoria`n"
                }
                & wsl.exe --shutdown | Out-Host
                return $true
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
                $NoWsl = ((& wsl.exe -d $Distro -- wslpath -a ($Local -replace '\\', '/')) | Out-String).Trim()
                # entre aspas: o TEMP de um usuario do Windows com espaco no nome
                return (Interativo @('-d', $Distro, '--cd', '~', '--', 'bash', "`"$NoWsl`""))
            }
        }
    )

    foreach ($e in $Etapas) {
        # a conferencia do WSL leva ~1 min calada (medido no dockur/windows): diz o que esta fazendo
        Linha '–' "conferindo $($e.Id)..."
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
