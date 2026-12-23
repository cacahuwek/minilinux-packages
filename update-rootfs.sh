#!/bin/bash
# Met rootfs/ à jour avec pacman, depuis le dépôt local repo/. À lancer après build-repo.sh.
#
#   ./pkg/update-rootfs.sh            met à jour les paquets installés dans rootfs/
#   ./pkg/update-rootfs.sh tree       ajoute aussi un paquet : il sera présent dans l'ISO
#   (les options de pacman sont acceptées, par exemple --overwrite '*')
set -euo pipefail
cd "$(dirname "$0")/.."
STAGE=$PWD/build/pacman/stage
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir "$W/cache" "$W/hooks"
cat > "$W/pacman.conf" <<CONF
[options]
Architecture = x86_64
DisableSandbox
SigLevel = Never
[minilinux]
Server = file://$PWD/repo
CONF
# fakeroot : les fichiers restent à notre utilisateur, les scripts de construction les donnent à root
LD_LIBRARY_PATH=$STAGE/usr/lib fakeroot "$STAGE/usr/bin/pacman" --root rootfs --dbpath rootfs/var/lib/pacman \
    --cachedir "$W/cache" --hookdir "$W/hooks" --config "$W/pacman.conf" --logfile "$W/log" \
    --noconfirm --noprogressbar -Syu --needed "$@"
rm -rf rootfs/var/lib/pacman/sync        # la liste des paquets disponibles se recharge avec pacman -Sy
