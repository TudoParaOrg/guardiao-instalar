# O bootstrap do guardiao no Windows (sub-fase 20.10; o WSL2 completo e a 20.11).
# Esta e a FONTE; o repo publico `TudoParaOrg/guardiao-instalar` e uma copia.
# Nada da casa aqui: o que e da casa so chega depois do clone, dentro do Ubuntu do WSL2.
#
#   irm https://raw.githubusercontent.com/TudoParaOrg/guardiao-instalar/main/instalar.ps1 -OutFile instalar.ps1
#   powershell -ExecutionPolicy Bypass -File instalar.ps1
#
# Tudo mora em `Principal`, chamada na ULTIMA linha.

function Principal {
    Set-StrictMode -Version Latest
    $ErrorActionPreference = 'Stop'
    $url = 'https://raw.githubusercontent.com/TudoParaOrg/guardiao-instalar/main/instalar.sh'

    $distros = (wsl.exe --list --quiet 2>$null) -replace "`0", '' | Where-Object { $_ -match '^Ubuntu' }
    if (-not $distros) {
        Write-Host '✗ WSL2 com Ubuntu ausente. Vou rodar, como administrador:'
        Write-Host '    wsl.exe --install -d Ubuntu'
        $resposta = Read-Host 'rodar agora? [s/N]'
        if ($resposta -notmatch '^[sS]$') {
            Write-Host '✗ sem o WSL2 nao da para seguir: rode o comando acima e chame de novo'
            exit 1
        }
        Start-Process -Verb RunAs -Wait wsl.exe -ArgumentList '--install', '-d', 'Ubuntu'
        Write-Host '– reinicie o Windows, abra o Ubuntu uma vez (crie o usuario) e rode este script de novo'
        exit 0
    }
    Write-Host '✓ WSL2 com Ubuntu'
    Write-Host '– seguindo o instalador Linux dentro do Ubuntu'
    wsl.exe -d Ubuntu -- bash -lc "curl --proto '=https' --tlsv1.2 -fsSLO $url && bash instalar.sh"
    exit $LASTEXITCODE
}

Principal
