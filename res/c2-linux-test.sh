#!/usr/bin/env bash
# C2 Remote Helper: teste do pacote do Linux no GitHub Actions, antes de publicar.
# Uso: c2-linux-test.sh deb|appimage arquivo
set -euo pipefail

kind=$1
file=$(readlink -f "$2")
name=c2remotehelper
fail() { echo "::error::$1"; exit 1; }

sudo apt-get update -y
sudo apt-get install -y xvfb xdotool imagemagick dbus-x11

if [ "$kind" = deb ]; then
  sudo apt-get install -y "$file"
  app=/usr/bin/$name
  lib=/usr/share/$name/lib/librustdesk.so
  dpkg -L "$name" | grep -E '/rustdesk[^/]*$' && fail "o pacote ainda instala arquivos com o nome rustdesk"
  sleep 5
  systemctl is-active "$name" || { sudo journalctl -u "$name" --no-pager | tail -50; fail "o servico $name nao subiu"; }
else
  chmod +x "$file"
  app=$file
  export APPIMAGE_EXTRACT_AND_RUN=1
  (cd "$(mktemp -d)" && "$file" --appimage-extract >/dev/null && pwd > /tmp/appdir)
  lib=$(cat /tmp/appdir)/squashfs-root/usr/share/$name/lib/librustdesk.so
fi

[ -n "${C2_RENDEZVOUS_SERVER:-}" ] || fail "C2_RENDEZVOUS_SERVER vazia"
grep -qaF -- "$C2_RENDEZVOUS_SERVER" "$lib" || fail "o programa nao aponta para o nosso servidor"
grep -qaF -- "$C2_RS_PUB_KEY" "$lib" || fail "o programa nao tem a nossa chave publica"

version=$(timeout 60 xvfb-run -a "$app" --version | tail -1) || fail "--version falhou"
echo "::notice::$kind: versao $version"

# Abre a janela de verdade e tira uma foto. So informa: tela virtual falha por motivos alheios ao pacote.
cat > /tmp/c2-window.sh <<'INNER'
"$1" >/tmp/c2-app.log 2>&1 &
sleep 30
xdotool search --onlyvisible --name . getwindowname %@ 2>/dev/null | sort -u | tr '\n' ',' > /tmp/c2-windows.txt || true
import -window root "$2" || true
INNER
timeout 120 xvfb-run -a -s "-screen 0 1280x800x24" dbus-run-session -- bash /tmp/c2-window.sh "$app" "$PWD/c2-linux-screenshot.png" || true
tail -20 /tmp/c2-app.log || true
echo "::notice::$kind: janelas abertas: $(cat /tmp/c2-windows.txt 2>/dev/null || true)"
