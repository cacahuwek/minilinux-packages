# Fonctions partagées par les PKGBUILD de minilinux (lu avec « . "$startdir/../commun.sh" »).

SYSROOT=$startdir/../../build/pacman/stage

# Compiler avec les bibliothèques de build/pacman/stage (voir build-pacman.sh) plutôt que celles de l'hôte
sysroot_env() {
    SYSROOT=$(realpath "$SYSROOT")
    export PKG_CONFIG_LIBDIR=$SYSROOT/usr/lib/pkgconfig:$SYSROOT/usr/share/pkgconfig
    export PKG_CONFIG_SYSROOT_DIR=$SYSROOT
    export CPPFLAGS="-I$SYSROOT/usr/include"
    export LDFLAGS="-L$SYSROOT/usr/lib -Wl,-rpath-link,$SYSROOT/usr/lib"
}

# minilinux n'a qu'un dossier de programmes : /bin, /sbin et /usr/sbin vont dans /usr/bin
fusionner_sbin() {
    local d
    mkdir -p "$pkgdir/usr/bin"
    for d in bin sbin usr/sbin; do
        if [ -d "$pkgdir/$d" ] && [ ! -L "$pkgdir/$d" ]; then
            cp -a "$pkgdir/$d/." "$pkgdir/usr/bin/"
            rm -rf "${pkgdir:?}/$d"
        fi
    done
    # de même pour /lib (util-linux)
    if [ -d "$pkgdir/lib" ] && [ ! -L "$pkgdir/lib" ]; then
        mkdir -p "$pkgdir/usr/lib"
        cp -a "$pkgdir/lib/." "$pkgdir/usr/lib/"
        rm -rf "${pkgdir:?}/lib"
    fi
}

# Ne garder dans le paquet que les chemins listés dans le fichier « fichiers » de la recette
garder() {
    fusionner_sbin
    local tri=$srcdir/garder f manquants=0
    rm -rf "$tri"; mkdir -p "$tri"
    while IFS= read -r f; do
        if [ ! -e "$pkgdir/$f" ] && [ ! -L "$pkgdir/$f" ]; then
            echo "MANQUANT : $f" >&2; manquants=1; continue
        fi
        mkdir -p "$tri/$(dirname "$f")"
        cp -a "$pkgdir/$f" "$tri/$f"
    done < "$startdir/fichiers"
    [ $manquants = 0 ] || return 1
    find "$pkgdir" -mindepth 1 -delete
    cp -a "$tri/." "$pkgdir/"
    chmod 755 "$pkgdir"
}

# Extraire les .deb d'Ubuntu en rangeant les bibliothèques comme minilinux (/usr/lib, sans multiarch)
extraire_debs() {
    local deb t=$srcdir/deb f
    rm -rf "$t"; mkdir -p "$t"
    for deb in "$srcdir"/*.deb; do
        bsdtar -xOf "$deb" 'data.tar*' | bsdtar -xf - -C "$t"
    done
    mkdir -p "$pkgdir"/usr/{bin,lib,lib64,share/terminfo}
    for f in "$t"/usr/lib/x86_64-linux-gnu/*.so*; do
        [ -f "$f" ] && cp -L "$f" "$pkgdir/usr/lib/"
    done
    [ ! -e "$pkgdir/usr/lib/ld-linux-x86-64.so.2" ] || mv "$pkgdir/usr/lib/ld-linux-x86-64.so.2" "$pkgdir/usr/lib64/"
    for f in "$t"/usr/sbin/ldconfig "$t"/sbin/ldconfig; do [ ! -f "$f" ] || cp "$f" "$pkgdir/usr/bin/"; done
    for f in "$t"/lib/terminfo "$t"/usr/lib/terminfo "$t"/usr/share/terminfo; do
        [ ! -d "$f" ] || cp -a "$f/." "$pkgdir/usr/share/terminfo/"
    done
}
