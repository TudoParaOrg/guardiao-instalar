#!/usr/bin/env bash
# O bootstrap do guardiao, do ponto zero (sub-fase 20.10, emenda 22): Linux (Arch, Debian/Ubuntu).
# Esta e a FONTE; o repo publico `TudoParaOrg/guardiao-instalar` e uma copia (ops/publicar-bootstrap.sh).
# Nada da casa aqui (nome de no, ip, tailnet): o que e da casa so chega depois do clone.
#
#   curl --proto '=https' --tlsv1.2 -fsSLO https://raw.githubusercontent.com/TudoParaOrg/guardiao-instalar/main/instalar.sh
#   bash instalar.sh
#
# Rodar de novo retoma de onde parou. Tudo mora em `principal`, chamada na ULTIMA linha: um
# download cortado no meio nao executa nada.

principal() {
  linha() { printf '%s %s\n' "$1" "$2"; }

  confirmar() {
    local resposta=""
    printf '%s [s/N] ' "$1"
    read -r resposta || true
    [ "$resposta" = "s" ] || [ "$resposta" = "S" ]
  }

  bootstrap_caminho() {
    if [ -f "${BASH_SOURCE[0]:-}" ]; then
      printf '%s\n' "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
    fi
  }

  distro() {
    local arquivo="${GUARDIAO_OS_RELEASE:-/etc/os-release}"
    if [ "$(uname -s)" = "Darwin" ]; then
      echo macos
      return 0
    fi
    local ids=""
    [ -r "$arquivo" ] && ids=$(sed -n 's/^ID\(_LIKE\)\?=//p' "$arquivo" | tr -d '"' | tr '\n' ' ')
    case " $ids " in
      *" arch "*) echo arch ;;
      *" debian "* | *" ubuntu "*) echo debian ;;
      *) echo outra ;;
    esac
  }

  # 20.12, piso do macOS (dono, 15/12/2026: "pode ser esse sim"): o `readlink -f` do atalho so
  # existe a partir do 12.3. Bash puro: o macOS nao tem `sort -V`.
  PISO_MACOS="12.3"
  macos_no_piso() {
    local maior menor piso_maior piso_menor
    IFS=. read -r maior menor _ <<<"$1"
    IFS=. read -r piso_maior piso_menor <<<"$PISO_MACOS"
    [[ "$maior" =~ ^[0-9]+$ ]] || return 1
    [[ "${menor:-0}" =~ ^[0-9]+$ ]] || menor=0
    ((maior > piso_maior || (maior == piso_maior && ${menor:-0} >= piso_menor)))
  }

  sistema_suportado() {
    case "$(distro)" in
      arch | debian) linha "✓" "sistema: $(distro)" ;;
      macos)
        local versao
        versao=$(sw_vers -productVersion 2>/dev/null || echo "?")
        if ! macos_no_piso "$versao"; then
          linha "✗" "sistema: macOS $versao, abaixo do piso $PISO_MACOS (o atalho precisa do readlink -f): atualize o macOS"
          exit 3
        fi
        linha "✗" "sistema: macOS $versao — o caminho do Mac ainda nao esta pronto; avise um dono"
        exit 3
        ;;
      *)
        linha "✗" "sistema: sem receita para esta distro (so Arch e Debian/Ubuntu); avise um dono"
        exit 3
        ;;
    esac
  }

  # O UNICO sudo do bootstrap: so quando falta git, python3 ou curl (o download do gh).
  git_e_python() {
    local falta=()
    command -v git >/dev/null 2>&1 || falta+=(git)
    command -v python3 >/dev/null 2>&1 || falta+=(python3)
    command -v curl >/dev/null 2>&1 || falta+=(curl)
    if [ "${#falta[@]}" -eq 0 ]; then
      linha "✓" "git, python3 e curl"
      return 0
    fi
    local comando aviso=""
    if [ "$(distro)" = "arch" ]; then
      # -Syu: base de pacotes nova (imagem minima) e sem atualizacao parcial — atualiza o sistema
      aviso="(no Arch isto ATUALIZA O SISTEMA INTEIRO: e o jeito seguro do pacman)"
      comando="pacman -Syu --needed --noconfirm git python curl"
    else
      comando="apt-get update && apt-get install -y git python3 curl ca-certificates"
    fi
    linha "✗" "faltam: ${falta[*]}. Vou rodar, como root:"
    printf '    sudo sh -c "%s"\n' "$comando"
    [ -z "$aviso" ] || linha "–" "$aviso"
    if ! confirmar "rodar agora?"; then
      linha "✗" "sem eles nao da para seguir: rode o comando acima e chame de novo"
      exit 1
    fi
    "${GUARDIAO_SUDO:-sudo}" sh -c "$comando"
  }

  gh_instalado() {
    if command -v "${GUARDIAO_GH:-gh}" >/dev/null 2>&1 || [ -x "$HOME/.local/bin/gh" ]; then
      linha "✓" "gh"
      return 0
    fi
    local maquina versao pasta
    case "$(uname -m)" in
      x86_64) maquina=amd64 ;;
      aarch64 | arm64) maquina=arm64 ;;
      *) linha "✗" "gh: arquitetura $(uname -m) sem binario oficial"; exit 1 ;;
    esac
    versao=$(curl --proto '=https' --tlsv1.2 -fsSL https://api.github.com/repos/cli/cli/releases/latest \
      | sed -n 's/.*"tag_name": *"v\([^"]*\)".*/\1/p' | head -n 1)
    [ -n "$versao" ] || { linha "✗" "gh: nao achei a versao mais nova"; exit 1; }
    local base="https://github.com/cli/cli/releases/download/v${versao}"
    local pacote="gh_${versao}_linux_${maquina}.tar.gz"
    pasta=$(mktemp -d)
    curl --proto '=https' --tlsv1.2 -fsSL -o "$pasta/$pacote" "$base/$pacote"
    curl --proto '=https' --tlsv1.2 -fsSL -o "$pasta/somas" "$base/gh_${versao}_checksums.txt"
    # o sha256 do pacote contra o checksums.txt da MESMA release; nao bateu, nada e instalado
    if ! (cd "$pasta" && grep " $pacote\$" somas | sha256sum -c --status); then
      rm -rf "$pasta"
      linha "✗" "gh: o sha256 do pacote nao confere com o checksums.txt da release"
      exit 1
    fi
    tar -xzf "$pasta/$pacote" -C "$pasta"
    mkdir -p "$HOME/.local/bin"
    install -m 755 "$pasta/gh_${versao}_linux_${maquina}/bin/gh" "$HOME/.local/bin/gh"
    rm -rf "$pasta"
    linha "✓" "gh $versao em ~/.local/bin (sem sudo)"
  }

  gh_logado() {
    if "$1" auth status >/dev/null 2>&1; then
      linha "✓" "gh: logado"
      return 0
    fi
    linha "–" "gh: entre na sua conta do GitHub (abre o navegador)"
    "$1" auth login --web --git-protocol https
  }

  # membro: segue; convite pendente: aceita com confirmacao; sem convite: espera o dono.
  esperar_membro() {
    local gh="$1" org="$2" intervalo="$3" estado usuario
    while :; do
      estado=$("$gh" api "user/memberships/orgs/$org" --jq .state 2>/dev/null || echo nenhum)
      case "$estado" in
        active)
          linha "✓" "membro de $org"
          return 0
          ;;
        pending)
          if confirmar "ha um convite de $org para voce: aceitar?"; then
            "$gh" api -X PATCH "user/memberships/orgs/$org" -f state=active >/dev/null
            continue
          fi
          linha "✗" "convite nao aceito: nada foi clonado"
          exit 1
          ;;
        *)
          usuario=$("$gh" api user --jq .login 2>/dev/null || echo "?")
          linha "✗" "sem convite de $org. Mande ao dono: \"meu usuario do GitHub e $usuario\""
          linha "–" "esperando o convite (confiro a cada ${intervalo}s; Ctrl+C para sair)"
          sleep "$intervalo"
          ;;
      esac
    done
  }

  clonar() {
    local gh="$1" org="$2" destino="$3"
    if [ -d "$destino/.git" ]; then
      linha "✓" "clone em $destino"
      return 0
    fi
    mkdir -p "$(dirname "$destino")"
    "$gh" repo clone "$org/guardiao" "$destino"
    linha "✓" "clonado em $destino"
  }

  passar_a_vez() {
    local destino="$1" este="$2" soma=""
    if [ -n "$este" ]; then
      soma=$(sha256sum "$este" | cut -d' ' -f1)
    fi
    linha "–" "passando a vez ao ./guardiao-cli instalar"
    cd "$destino"
    GUARDIAO_BOOTSTRAP_SHA256="$soma" exec ./guardiao-cli instalar
  }

  set -euo pipefail
  local org="TudoParaOrg"
  local destino="${GUARDIAO_DESTINO:-$HOME/Work/guardiao}"
  local intervalo="${GUARDIAO_INTERVALO_S:-30}"
  local gh="${GUARDIAO_GH:-gh}"
  local este
  este=$(bootstrap_caminho)

  linha "–" "guardiao: o bootstrap (do zero ate o ./guardiao-cli instalar)"
  sistema_suportado
  git_e_python
  gh_instalado
  gh="$(command -v "$gh" || echo "$HOME/.local/bin/gh")"
  gh_logado "$gh"
  esperar_membro "$gh" "$org" "$intervalo"
  clonar "$gh" "$org" "$destino"
  passar_a_vez "$destino" "$este"
}

principal "$@"
