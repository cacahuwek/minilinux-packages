#!/bin/bash
# Sert le dépôt repo/ aux VM de ce PC, sur le port 8000 (Ctrl-C pour arrêter).
#   QEMU   : http://10.0.2.2:8000            (écoute sur 127.0.0.1)
#   VMware : http://<adresse de vmnet8>:8000 (réseau NAT)
# Le dépôt n'est pas visible depuis le reste du réseau (Wi-Fi, Ethernet).
cd "$(dirname "$0")/../repo" || exit 1
addrs=(127.0.0.1)
vmnet=$(ip -4 -o addr show vmnet8 2>/dev/null | awk '{sub("/.*","",$4); print $4; exit}')
[ -z "$vmnet" ] || addrs+=("$vmnet")
trap 'kill $(jobs -p) 2>/dev/null' EXIT
trap 'exit 0' INT TERM
for a in "${addrs[@]}"; do python3 -m http.server --bind "$a" 8000 & done
wait
