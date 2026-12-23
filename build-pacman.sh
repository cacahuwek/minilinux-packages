#!/bin/bash
# Compile pacman et toutes ses dépendances à partir des archives de src/.
#
#   ./build-pacman.sh            compile ce qui ne l'est pas encore, dans build/pacman/
#   ./build-pacman.sh install    copie ensuite le nécessaire dans rootfs/ (premier amorçage
#                                seulement : depuis, rootfs/ se met à jour par pkg/update-rootfs.sh)
#
# build/pacman/stage contient tout (en-têtes compris) et sert aussi à lancer pacman et
# makepkg sur l'hôte (voir pkg/). rootfs/ ne reçoit que ce qui sert à l'exécution.
set -euo pipefail
cd "$(dirname "$0")"

TOP=$PWD
SRC=$TOP/src
B=$TOP/build/pacman
STAGE=$B/stage
ROOTFS=$TOP/rootfs
JOBS=$(nproc)
mkdir -p "$B/work" "$B/log" "$B/done" "$STAGE"

# Ne chercher les bibliothèques que dans STAGE, jamais celles de l'hôte (sauf la glibc)
export PKG_CONFIG_LIBDIR=$STAGE/usr/lib/pkgconfig:$STAGE/usr/share/pkgconfig
export PKG_CONFIG_SYSROOT_DIR=$STAGE
export CPPFLAGS="-I$STAGE/usr/include"
export CFLAGS="-O2 -pipe"
export LDFLAGS="-L$STAGE/usr/lib -Wl,-rpath-link,$STAGE/usr/lib"
export PATH=$STAGE/usr/bin:$PATH
export LD_LIBRARY_PATH=$STAGE/usr/lib

# build NOM-VERSION ARCHIVE FONCTION : extrait, compile et installe dans STAGE, une seule fois
build() {
    local name=$1 archive=$2 fn=$3
    [ -e "$B/done/$name" ] && return 0
    echo "==> $name"
    rm -rf "$B/work/$name"
    tar xf "$SRC/$archive" -C "$B/work"
    if ! (cd "$B/work/$name" && set -e && $fn) > "$B/log/$name.log" 2>&1; then
        echo "*** échec de $name, fin du journal $B/log/$name.log :" >&2
        tail -30 "$B/log/$name.log" >&2
        exit 1
    fi
    # Les .la contiennent des chemins /usr/lib qui feraient lier avec l'hôte
    find "$STAGE" -name '*.la' -delete
    touch "$B/done/$name"
}

autotools() { ./configure --prefix=/usr --sysconfdir=/etc --localstatedir=/var --disable-static "$@"
              make -j"$JOBS"; make DESTDIR="$STAGE" install; }

b_zlib()     { ./configure --prefix=/usr; make -j"$JOBS"; make DESTDIR="$STAGE" install; rm -f "$STAGE/usr/lib/libz.a"; }
b_xz()       { autotools --disable-nls --disable-doc; }
b_zstd()     { make -j"$JOBS" -C lib lib-release; make -j"$JOBS" -C programs zstd-release HAVE_LZMA=0 HAVE_LZ4=0 HAVE_ZLIB=0
               make PREFIX=/usr DESTDIR="$STAGE" -C lib install; make PREFIX=/usr DESTDIR="$STAGE" -C programs install
               rm -f "$STAGE/usr/lib/libzstd.a"; }
b_openssl()  { ./Configure linux-x86_64 --prefix=/usr --libdir=lib --openssldir=/etc/ssl shared no-tests no-docs
               make -j"$JOBS"; make DESTDIR="$STAGE" install_sw install_ssldirs; rm -f "$STAGE"/usr/lib/lib{ssl,crypto}.a; }
b_archive()  { autotools --without-xml2 --without-expat --without-bz2lib --without-lz4 --without-libb2 --without-nettle \
                         --without-iconv --disable-acl --disable-xattr; }
b_curl()     { autotools --with-openssl --with-zlib --with-zstd --with-ca-bundle=/etc/ssl/cert.pem --without-libpsl --without-libidn2 \
                         --without-brotli --without-nghttp2 --without-libssh2 --disable-ldap --disable-manual --disable-docs; }
gnu()        { autotools --disable-nls --disable-doc "$@"; }
b_gpgerror() { gnu --enable-install-gpg-error-config; }
GPGRT()      { gnu --with-libgpg-error-prefix="$STAGE/usr" "$@"; }
b_npth()     { gnu; }
b_gnupg()    { GPGRT --with-libassuan-prefix="$STAGE/usr" --with-libgcrypt-prefix="$STAGE/usr" --with-ksba-prefix="$STAGE/usr" \
                     --with-npth-prefix="$STAGE/usr" --disable-ldap --disable-gnutls --disable-ntbtls --disable-sqlite \
                     --disable-scdaemon --disable-tpm2d --disable-gpgsm --disable-bzip2 --without-readline --disable-tests; }
b_gpgme()    { GPGRT --with-libassuan-prefix="$STAGE/usr" --enable-languages= --disable-gpg-test --disable-gpgsm-test; }
b_pacman()   { meson setup build --prefix=/usr --sysconfdir=/etc --localstatedir=/var --libdir=lib --buildtype=release \
                     -Dcrypto=openssl -Dcurl=enabled -Dgpgme=enabled -Di18n=false -Ddoc=disabled -Dfile-seccomp=disabled \
                     -Dpkg-ext=.pkg.tar.zst -Dsrc-ext=.src.tar.gz -Dscriptlet-shell=/usr/bin/bash -Dldconfig=/usr/bin/ldconfig
               ninja -C build; DESTDIR="$STAGE" ninja -C build install; }

build zlib-1.4            zlib-1.4.tar.gz            b_zlib
build xz-5.8.5            xz-5.8.5.tar.gz            b_xz
build zstd-1.6.0          zstd-1.6.0.tar.gz          b_zstd
build openssl-3.5.10      openssl-3.5.10.tar.gz      b_openssl
build libarchive-3.8.12   libarchive-3.8.12.tar.gz   b_archive
build curl-8.24.0         curl-8.24.0.tar.gz         b_curl
build libgpg-error-1.62   libgpg-error-1.62.tar.bz2  b_gpgerror
build libassuan-3.0.2     libassuan-3.0.2.tar.bz2    GPGRT
build libgcrypt-1.12.5    libgcrypt-1.12.5.tar.bz2   GPGRT
build libksba-1.9.2       libksba-1.9.2.tar.bz2      GPGRT
build npth-1.8            npth-1.8.tar.bz2           b_npth
build gnupg-2.5.25        gnupg-2.5.25.tar.bz2       b_gnupg
build gpgme-2.3.1         gpgme-2.3.1.tar.bz2        b_gpgme
build pacman-7.1.0        pacman-7.1.0.tar.xz        b_pacman
echo "==> compilation terminée : $STAGE"

[ "${1:-}" = install ] || exit 0

echo "==> installation dans rootfs/"
# Programmes (makepkg et les outils de dépôt restent sur l'hôte : pas de compilateur dans minilinux)
for f in pacman pacman-conf pacman-key pacman-db-upgrade testpkg vercmp \
         gpg gpg-agent gpgconf gpg-connect-agent gpgv curl openssl bsdtar xz zstd; do
    install -m755 "$STAGE/usr/bin/$f" "$ROOTFS/usr/bin/$f"
    strip --strip-unneeded "$ROOTFS/usr/bin/$f" 2>/dev/null || true    # (scripts : rien à faire)
done
ln -sf xz "$ROOTFS/usr/bin/unxz"; ln -sf xz "$ROOTFS/usr/bin/xzcat"; ln -sf zstd "$ROOTFS/usr/bin/unzstd"
# Bibliothèques partagées, sans les liens .so qui ne servent qu'à compiler
for f in "$STAGE"/usr/lib/lib*.so.*; do
    cp -a "$f" "$ROOTFS/usr/lib/"
    [ -L "$f" ] || strip --strip-unneeded "$ROOTFS/usr/lib/$(basename "$f")"
done
# ldconfig (lié statiquement) vient de la même glibc que libc.so.6
install -m755 "$(readlink -f /sbin/ldconfig)" "$ROOTFS/usr/bin/ldconfig"
# Bibliothèque de scripts utilisée par pacman-key
mkdir -p "$ROOTFS/usr/share/makepkg/util"
cp "$STAGE"/usr/share/makepkg/util/{message,parseopts}.sh "$ROOTFS/usr/share/makepkg/util/"
# Certificats racine de Mozilla (extraits par curl.se)
install -Dm644 "$STAGE/etc/ssl/openssl.cnf" "$ROOTFS/etc/ssl/openssl.cnf"
install -Dm644 "$SRC/cacert.pem" "$ROOTFS/etc/ssl/cert.pem"
# Configuration : jamais écrasée si elle existe déjà
mkdir -p "$ROOTFS"/etc/pacman.d/hooks "$ROOTFS"/var/lib/pacman "$ROOTFS"/var/cache/pacman/pkg \
         "$ROOTFS"/usr/share/pacman/keyrings "$ROOTFS"/usr/share/libalpm/hooks
for f in pacman.conf pacman.d/mirrorlist; do
    [ -e "$ROOTFS/etc/$f" ] || install -m644 "$TOP/pkg/conf/$(basename "$f")" "$ROOTFS/etc/$f"
done
# Les paquets attendent des dossiers en 755 (pas 775) ; /tmp et /var/tmp restent en 1777
find "$ROOTFS" -type d -perm -020 ! -perm -1000 -exec chmod g-w {} +
du -sh "$ROOTFS"
