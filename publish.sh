#!/bin/bash
# Signe les paquets de repo/ et les publie sur GitHub Releases.
#
#   ./pkg/publish.sh --sign-only    signe seulement (pour tester avec serve.sh)
#   ./pkg/publish.sh                signe, demande confirmation, puis publie
#
# Prérequis : ./pkg/creer-cle.sh, et gh connecté (gh auth login).
# Release des paquets : VERSION-x86_64. Release des sources (exigées par la GPL) : VERSION-sources.
set -euo pipefail
cd "$(dirname "$0")/.."
GH_REPO=${GH_REPO:-cacahuwek/minilinux-packages}
VERSION=${VERSION:-1.0}
H=${MINILINUX_GNUPG:-$HOME/.gnupg-minilinux}
G=(/usr/bin/gpg --homedir "$H" ${MINILINUX_GPG_OPTS:-})
GPG_TTY=$(tty || true); export GPG_TTY
die() { echo "*** $*" >&2; exit 1; }
[ -f pkg/minilinux-keyring/minilinux.gpg ] || die "pas de clé : lancez ./pkg/creer-cle.sh"

# Seulement les paquets de la base de données (repo/ garde aussi les anciennes versions)
mapfile -t pkgs < <(bsdtar -xOf repo/minilinux.db '*/desc' | awk '/^%FILENAME%$/{getline; print "repo/" $0}')
[ ${#pkgs[@]} -gt 0 ] || die "dépôt vide : lancez ./pkg/build-repo.sh"
files=()
for f in "${pkgs[@]}" repo/minilinux.db repo/minilinux.files; do
    [ -f "$f" ] || die "$f est dans la base de données mais absent"
    if ! "${G[@]}" --verify "$f.sig" "$f" 2>/dev/null; then
        rm -f "$f.sig"; "${G[@]}" --detach-sign -o "$f.sig" "$f"
    fi
    files+=("$f" "$f.sig")
done
echo "${#pkgs[@]} paquets signés"
[ "${1:-}" != --sign-only ] || exit 0

command -v gh > /dev/null || die "gh n'est pas installé : sudo apt install gh, puis gh auth login"
gh auth status > /dev/null 2>&1 || die "gh n'est pas connecté : gh auth login"
mapfile -t srcs < <(grep -hoE '"[^":]+::https?://[^"]+"' pkg/*/PKGBUILD | sed 's/^"//; s/::.*//' |
                    grep -vE '\.deb$|cacert|\$' | sort -u | sed 's|^|src/|')
srcs+=(src/tree-*.tar.gz)
echo "À publier, PUBLIQUEMENT, sur https://github.com/$GH_REPO :"
echo "  - les recettes de pkg/"
echo "  - release $VERSION-x86_64 : ${#pkgs[@]} paquets et leurs signatures"
echo "  - release $VERSION-sources : ${#srcs[@]} archives de sources"
read -rp "Tapez « oui » pour continuer : " r; [ "$r" = oui ] || die "annulé"

W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
gh repo view "$GH_REPO" > /dev/null 2>&1 || gh repo create "$GH_REPO" --public --description "Paquets de minilinux"
git clone -q "git@github.com:$GH_REPO.git" "$W/r"
cp -a pkg/. "$W/r/"
cp build-pacman.sh "$W/r/"
cat > "$W/r/README.md" <<MD
# Paquets de minilinux

Recettes des paquets de minilinux. Les paquets sont dans la release \`$VERSION-x86_64\`, les sources
correspondantes dans \`$VERSION-sources\`.

glibc, ncurses, gmp et libxcrypt sont repris des paquets binaires d'Ubuntu, dont les sources sont sur
https://launchpad.net/ubuntu/+source/ (glibc, ncurses, gmp, libxcrypt), aux versions indiquées dans les PKGBUILD.
MD
# identité neutre : ne pas publier l'adresse e-mail de git
( cd "$W/r" && git add -A && { git diff --cached --quiet || git -c user.name=minilinux \
    -c user.email=minilinux@users.noreply.github.com commit -qm "Recettes, version $VERSION"; } && git push -q origin HEAD:main )

for r in "$VERSION-sources" "$VERSION-x86_64"; do
    gh release view "$r" -R "$GH_REPO" > /dev/null 2>&1 || gh release create "$r" -R "$GH_REPO" --title "$r" --notes ""
done
gh release upload "$VERSION-sources" -R "$GH_REPO" --clobber "${srcs[@]}"
# la base de données en dernier : elle ne doit annoncer que des paquets déjà en ligne
n=$(( ${#files[@]} - 4 ))
gh release upload "$VERSION-x86_64" -R "$GH_REPO" --clobber "${files[@]:0:n}"
gh release upload "$VERSION-x86_64" -R "$GH_REPO" --clobber "${files[@]:n}"
echo "publié : https://github.com/$GH_REPO/releases/tag/$VERSION-x86_64"
