#!/usr/bin/env bash
set -euo pipefail
[[ $(id -u) != 0 && $(uname -m) == aarch64 ]] || { echo 'Run as the ARM64 desktop user' >&2; exit 1; }
d=$(mktemp -d); trap 'rm -rf -- "$d"' EXIT
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
base=$HOME/.local
install -d "$base/bin" "$base/opt" "$base/share/applications"
fetch() { curl -fLSs --retry 2 "$1" -o "$2"; }
newdir() { mkdir "$1" || { echo "Already exists: $1; move it aside to reinstall" >&2; exit 1; }; }
launcher() {
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec="%s" %%U\nIcon=%s\nTerminal=false\nCategories=%s;\n' "$2" "$base/bin/$3" "$4" "$5" > "$base/share/applications/elish-$1.desktop"
}
if [[ $# == 0 ]]; then set -- firefox vscode onlyoffice steam; fi
for app in "$@"; do
  case $app in
    firefox)
      fetch https://download-installer.cdn.mozilla.net/pub/firefox/releases/161.0/linux-aarch64/ru/firefox-161.0.tar.xz "$d/firefox.tar.xz"
      printf '%s  %s\n' 377bb0a7f092587506f4272d842b3cea274bdea435ef1f0b040c9e40c017a17caceb8b6785a8c77a09d14b215d8632c9408fc1f0010c91a49b59e35996a192cb "$d/firefox.tar.xz" | sha512sum -c
      newdir "$base/opt/firefox"; tar -xJf "$d/firefox.tar.xz" --strip-components=1 -C "$base/opt/firefox"
      ln -sfn ../opt/firefox/firefox "$base/bin/firefox"
      launcher firefox Firefox firefox firefox Network
      "$base/opt/firefox/firefox-bin" --version
      ;;
    vscode)
      fetch https://vscode.download.prss.microsoft.com/dbazure/download/stable/661626d0e72f97806550790a98fb87116c9db825/code-stable-arm64-1795525818.tar.gz "$d/code.tar.gz"
      printf '%s  %s\n' fb3dddbe4eae3561c50c8ac13b5e99b85815b8a3e53c7212d1c8c116d0e4e97e "$d/code.tar.gz" | sha256sum -c
      newdir "$base/opt/vscode"; tar -xzf "$d/code.tar.gz" --strip-components=1 -C "$base/opt/vscode"
      printf '%s\n' '#!/bin/sh' 'exec "$HOME/.local/opt/vscode/code" --ozone-platform=wayland "$@"' > "$base/bin/code"
      chmod 755 "$base/bin/code"
      launcher vscode 'Visual Studio Code' code "$base/opt/vscode/resources/app/resources/linux/code.png" Development
      "$base/opt/vscode/bin/code" --version
      ;;
    onlyoffice)
      fetch https://github.com/ONLYOFFICE/DesktopEditors/releases/download/v10.0.0/onlyoffice-desktopeditors-aarch64.tar.xz "$d/onlyoffice.tar.xz"
      printf '%s  %s\n' d1276a052a5fb9d8a2ede6ab52c7f75aa5bcc2f6f01c6a0de258da0b886a1ff7 "$d/onlyoffice.tar.xz" | sha256sum -c
      newdir "$base/opt/onlyoffice"; tar -xJf "$d/onlyoffice.tar.xz" --strip-components=3 -C "$base/opt/onlyoffice" opt/onlyoffice/desktopeditors
      printf '%s\n' '#!/bin/sh' 'cd "$HOME/.local/opt/onlyoffice" || exit 1' 'export LD_LIBRARY_PATH="$PWD${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"' 'exec ./DesktopEditors "$@"' > "$base/bin/onlyoffice"
      chmod 755 "$base/bin/onlyoffice"; launcher onlyoffice 'ONLYOFFICE Desktop Editors' onlyoffice x-office-document Office
      ;;
    steam)
      while read -r hash file; do
        fetch "https://client-update.fastly.steamstatic.com/$file" "$d/$file"
        (cd "$d"; printf '%s  %s\n' "$hash" "$file" | sha256sum -c)
      done < "$repo/manifests/steam-arm64.sha256"
      s=$base/share/Steam; newdir "$s"; mkdir -p "$HOME/.steam"
      for zip in "$d"/*.zip.*; do (umask 022; unzip -oq "$zip" -d "$s"); done
      chmod -R go-w "$s"
      chmod u+x "$s/steamrtarm64/steam" "$s/steamrtarm64/steamwebhelper"
      for n in steam root; do
        [[ -e $HOME/.steam/$n || -L $HOME/.steam/$n ]] || ln -s "$s" "$HOME/.steam/$n"
        [[ $(realpath "$HOME/.steam/$n") == "$s" ]] || { echo "Existing Steam link points elsewhere: $n" >&2; exit 1; }
      done
      printf '%s\n' '#!/bin/sh' 'cd "$HOME/.local/share/Steam" || exit 1' 'export LD_LIBRARY_PATH="$PWD/steamrtarm64:$PWD/steamrtarm64/libs${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"' 'while :; do' '  ./steamrtarm64/steam -steampal -publicbeta "$@"' '  status=$?; [ "$status" = 42 ] || exit "$status"' 'done' > "$base/bin/steam"
      chmod 755 "$base/bin/steam"; launcher steam 'Steam (ARM64 beta)' steam steam Game
      ;;
    *) echo "Unknown app: $app (use firefox, vscode, onlyoffice, steam)" >&2; exit 2;;
  esac
done
command -v update-desktop-database >/dev/null && update-desktop-database "$base/share/applications" || :
