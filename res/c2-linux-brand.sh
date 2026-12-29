#!/usr/bin/env bash
# C2 Remote Helper: aplica a marca nos arquivos de empacotamento do Linux antes do build.
#
# O programa ja se chama C2RemoteHelper por dentro (libs/hbb_common, APP_NAME) e, no Linux, ele
# usa esse nome em minusculas para achar o proprio executavel, o servico do systemd, a pasta de
# configuracao e o link c2remotehelper://. Se o pacote continuasse instalando "rustdesk", o servico
# e a bandeja nao se encontrariam, e ele entraria em conflito com o RustDesk original.
#
# Roda no GitHub Actions (flutter-build.yml, only-linux) sobre uma copia limpa do repositorio.
# Fica num script, e nao direto nos arquivos, para nao dar conflito ao atualizar do RustDesk.
set -euo pipefail

cd "$(dirname "$0")/.."
name=c2remotehelper
title=C2RemoteHelper

# Troca com conferencia: se o RustDesk mudar o arquivo e o texto sumir, o build para aqui.
swap() { # arquivo, texto (regex), novo texto
  grep -qE -- "$2" "$1" || { echo "c2-linux-brand: '$2' nao encontrado em $1" >&2; exit 1; }
  sed -i -E "s#$2#$3#g" "$1"
}

# Executavel e janela
swap flutter/linux/CMakeLists.txt 'BINARY_NAME "rustdesk"' "BINARY_NAME \"$name\""
swap flutter/linux/CMakeLists.txt 'com\.carriez\.flutter_hbb' "br.com.controledois.$name"
swap flutter/linux/my_application.cc '(load_icon\(theme, )"rustdesk"' "\\1\"$name\""
swap flutter/linux/my_application.cc '(set_title\([a-z_]+, )"rustdesk"' "\\1\"$title\""

swap flutter/lib/desktop/widgets/tabbar_widget.dart '"RustDesk"' "\"$title\""

# Servico, atalhos e scripts de instalacao
mv res/rustdesk.service "res/$name.service"
mv res/rustdesk.desktop "res/$name.desktop"
mv res/rustdesk-link.desktop "res/$name-link.desktop"
swap "res/$name.service" 'RustDesk' "$title"
swap "res/$name.service" 'rustdesk' "$name"
for f in "res/$name.desktop" "res/$name-link.desktop"; do
  swap "$f" 'Name=RustDesk' "Name=$title"
  swap "$f" 'rustdesk' "$name"
done
swap "res/$name.desktop" 'Comment=Remote Desktop' 'Comment=Suporte remoto da Controle Dois'
for f in postinst postrm preinst prerm; do
  swap "res/DEBIAN/$f" 'rustdesk' "$name"
done

# Pacote .deb (build.py). librustdesk.so e o nome do arquivo gerado continuam os originais.
swap build.py 'usr/share/rustdesk' "usr/share/$name"
swap build.py 'usr/bin/rustdesk' "usr/bin/$name"
swap build.py 'apps/rustdesk\.' "apps/$name."
swap build.py 'applications/rustdesk' "applications/$name"
swap build.py 'res/rustdesk\.' "res/$name."
swap build.py 'res/rustdesk-link' "res/$name-link"
swap build.py '"""Package: rustdesk' "\"\"\"Package: $name"
swap build.py 'Maintainer: rustdesk <info@rustdesk.com>' 'Maintainer: Controle Dois'
swap build.py 'Homepage: https://rustdesk.com' 'Homepage: https://controledois.com.br/suporte-remoto'
swap build.py 'Description: A remote control software\.' 'Description: Suporte remoto da Controle Dois (baseado no RustDesk, AGPL-3.0)'

# Pacotes .rpm (Fedora e openSUSE)
for f in res/rpm-flutter.spec res/rpm-flutter-suse.spec; do
  swap "$f" 'https://rustdesk\.com' 'https://controledois.com.br/suporte-remoto'
  swap "$f" 'rustdesk <info@rustdesk\.com>' 'Controle Dois'
  swap "$f" 'The best open-source remote desktop client software, written in Rust\.' 'Suporte remoto da Controle Dois (baseado no RustDesk, AGPL-3.0).'
  swap "$f" 'rustdesk' "$name"
done

# AppImage
for f in appimage/AppImageBuilder-*.yml; do
  swap "$f" 'usr/share/rustdesk/rustdesk' "usr/share/$name/$name"
  swap "$f" 'usr/share/rustdesk' "usr/share/$name"
  swap "$f" 'apps/rustdesk\.' "apps/$name."
  swap "$f" '^( +)(id|icon): rustdesk' "\\1\\2: $name"
  swap "$f" '^( +)name: rustdesk' "\\1name: $title"
done

echo "c2-linux-brand: marca aplicada"
