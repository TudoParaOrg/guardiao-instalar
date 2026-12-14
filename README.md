# guardiao-instalar

O bootstrap do `guardiao` da Tudo Para, do ponto zero. **A fonte oficial é só o repo
`TudoParaOrg/guardiao` (`ops/bootstrap/`); este repo é a cópia publicada.** Rode só a linha que um
dono te mandou.

Linux (Arch, Debian/Ubuntu):

    curl --proto '=https' --tlsv1.2 -fsSLO https://raw.githubusercontent.com/TudoParaOrg/guardiao-instalar/main/instalar.sh && bash instalar.sh

Windows (WSL2 com Ubuntu):

    irm https://raw.githubusercontent.com/TudoParaOrg/guardiao-instalar/main/instalar.ps1 -OutFile instalar.ps1; powershell -ExecutionPolicy Bypass -File instalar.ps1
