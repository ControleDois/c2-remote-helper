#!/usr/bin/env bash
# C2 Remote Helper: teste do pacote do Linux no GitHub Actions, antes de publicar.
# Uso: c2-linux-test.sh deb|appimage arquivo
set -euo pipefail

kind=$1
file=$(readlink -f "$2")
name=c2remotehelper
fail() { echo "::error::$1"; exit 1; }

sudo apt-get update -y
sudo apt-get install -y xvfb x11-utils openbox imagemagick dbus-x11 libgl1-mesa-dri libegl1 libgles2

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

# Abre a janela de verdade, numa tela virtual, e tira uma foto.
cat > /tmp/c2-window.sh <<'INNER'
openbox >/dev/null 2>&1 &
"$1" >/tmp/c2-app.log 2>&1 &
pid=$!
sleep 30
kill -0 "$pid" 2>/dev/null && echo sim > /tmp/c2-alive.txt || echo nao > /tmp/c2-alive.txt
xwininfo -root -tree | grep -E '"[^"]+"' | grep -viE 'openbox' > /tmp/c2-windows.txt || true
import -window root "$2" || true
INNER
rm -f /tmp/c2-alive.txt /tmp/c2-windows.txt
timeout 120 xvfb-run -a -s "-screen 0 1280x800x24" dbus-run-session -- bash /tmp/c2-window.sh "$app" "$PWD/c2-linux-screenshot.png" || true

one_line() { tr '\n' '|' | cut -c1-3000; }
echo "::notice::$kind: continua aberto depois de 30s: $(cat /tmp/c2-alive.txt 2>/dev/null || echo '?')"
echo "::notice::$kind: janelas: $(one_line < /tmp/c2-windows.txt || true)"
echo "::notice::$kind: cores na foto: $(identify -format %k c2-linux-screenshot.png 2>/dev/null || echo '?')"
echo "::notice::$kind: log: $(tail -15 /tmp/c2-app.log | one_line || true)"
grep -q C2RemoteHelper /tmp/c2-windows.txt || fail "a janela do C2RemoteHelper nao abriu"
