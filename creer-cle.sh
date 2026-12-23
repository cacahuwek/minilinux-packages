#!/bin/bash
# Crée la clé qui signe les paquets de minilinux, et prépare le paquet minilinux-keyring.
# À lancer une seule fois. La phrase de passe est demandée par gpg.
#
# La clé privée reste dans ~/.gnupg-minilinux, hors du dépôt git. Seule la partie publique
# est copiée dans pkg/minilinux-keyring/.
set -euo pipefail
cd "$(dirname "$0")"
H=${MINILINUX_GNUPG:-$HOME/.gnupg-minilinux}
G=(/usr/bin/gpg --homedir "$H" ${MINILINUX_GPG_OPTS:-})
GPG_TTY=$(tty || true); export GPG_TTY
mkdir -p -m 700 "$H"
if ! "${G[@]}" --list-secret-keys --with-colons 2>/dev/null | grep -q '^sec'; then
    "${G[@]}" --quick-generate-key "minilinux (signature des paquets)" ed25519 sign 5y
fi
FPR=$("${G[@]}" --list-secret-keys --with-colons | awk -F: '$1=="fpr"{print $10; exit}')
"${G[@]}" --export "$FPR" > minilinux-keyring/minilinux.gpg
echo "$FPR:4:" > minilinux-keyring/minilinux-trusted
echo
echo "Clé publique : pkg/minilinux-keyring/minilinux.gpg"
echo "Empreinte    : $FPR"
echo "Sauvegardez le dossier $H sur un support hors de ce PC, ainsi que la phrase de passe."
