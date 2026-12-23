#!/bin/bash
# Construit des paquets et met à jour le dépôt local repo/.
#
#   ./pkg/build-repo.sh             tous les paquets qui ne sont pas déjà dans repo/
#   ./pkg/build-repo.sh tree nano   (re)construit seulement ceux-là
#
# Après avoir modifié une recette, augmenter pkgrel (ou pkgver) pour que pacman voie la mise à jour.
# Utilise makepkg et repo-add de build/pacman/stage (voir build-pacman.sh). Les dépendances ne sont
# pas vérifiées (-d) : la compilation se fait sur l'hôte. Journaux : build/log/PAQUET.log
set -euo pipefail
cd "$(dirname "$0")/.."
export TOP=$PWD
export STAGE=$TOP/build/pacman/stage
export REPO=$TOP/repo
[ -x "$STAGE/usr/bin/makepkg" ] || { echo "lancez d'abord ./build-pacman.sh" >&2; exit 1; }

export PATH=$STAGE/usr/bin:$PATH LD_LIBRARY_PATH=$STAGE/usr/lib
export MAKEPKG_LIBRARY=$STAGE/usr/share/makepkg LIBRARY=$STAGE/usr/share/makepkg
export PKGDEST=$REPO SRCDEST=$TOP/src BUILDDIR=$TOP/build/pkg PKGEXT=.pkg.tar.zst
export PACKAGER="minilinux <paquets@minilinux.invalid>"
export CURL_CA_BUNDLE=$TOP/src/cacert.pem
export LOG=$TOP/build/log
mkdir -p "$REPO" "$BUILDDIR" "$LOG"
# makepkg doit utiliser notre curl : celui de l'hôte ne va pas avec les bibliothèques de STAGE
export CONF=$TOP/build/makepkg.conf
{ sed "s|/usr/bin/curl|$STAGE/usr/bin/curl|g" "$STAGE/etc/makepkg.conf"
  echo 'CFLAGS="-O2 -pipe"; CXXFLAGS=$CFLAGS; MAKEFLAGS="-j${JOBS:-4}"; export NINJAFLAGS="-j4"'; } > "$CONF"

export FORCE=-f
if [ $# -eq 0 ]; then
    FORCE=
    for d in pkg/*/PKGBUILD; do set -- "$@" "$(basename "$(dirname "$d")")"; done
fi

paquet() {
    local name=$1 out
    cd "$TOP/pkg/$name" || return 1
    if [ "$name" = minilinux-keyring ] && [ ! -f minilinux.gpg ]; then
        echo "  ignoré $name (lancez d'abord pkg/creer-cle.sh)"; return 0
    fi
    out=$(makepkg --config "$CONF" --packagelist | head -1)
    if [ -z "$FORCE" ] && [ -f "$out" ]; then return 0; fi
    if makepkg --config "$CONF" -d -f -c > "$LOG/$name.log" 2>&1; then
        echo "$out" > "$LOG/$name.out"; echo "  ok     $name"
    else
        echo "  ÉCHEC  $name (voir build/log/$name.log)"; return 1
    fi
}
export -f paquet
rc=0
rm -f "$LOG"/*.out        # .out : paquets (re)construits pendant cette exécution
printf '%s\n' "$@" | xargs -P4 -I{} bash -c 'paquet "$1"' _ {} || rc=1

files=()
for name in "$@"; do [ ! -f "$LOG/$name.out" ] || files+=("$(cat "$LOG/$name.out")"); done
[ ${#files[@]} -eq 0 ] || repo-add -q "$REPO/minilinux.db.tar.gz" "${files[@]}"
# GitHub Releases n'accepte pas les liens symboliques : en faire de vrais fichiers
for db in db files; do cp --remove-destination "$REPO/minilinux.$db.tar.gz" "$REPO/minilinux.$db"; done
echo "dépôt : $(ls "$REPO"/*.pkg.tar.zst | wc -l) paquets, $(du -sh "$REPO" | cut -f1)"
exit $rc
