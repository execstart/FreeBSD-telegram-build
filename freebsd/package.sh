#!/usr/bin/env bash
# Makes the files that a release holds: the package, its source and their checksums.
# usage: package.sh <output folder>             from Telegram in $WORK/stage
#        package.sh --rehearse                  the same with an empty program, before compiling
# PKG is FreeBSD's package tool and PKGVERSION the version of the package.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
repo=$(dirname "$here")
: "${WORK:?}" "${PKG:?}" "${PKGVERSION:?}"
export ABI=FreeBSD:15:amd64 OSVERSION=1500000
name=telegram-desktop-$PKGVERSION

if [ "$1" = --rehearse ]; then
    folder=$(mktemp -d); trap 'rm -rf "$folder"' EXIT
    stage=$folder/stage out=$folder/out
    install -D /dev/null "$stage/usr/local/bin/Telegram"
else
    stage=$WORK/stage out=$1
fi
mkdir -p "$out"

install -D -m 644 -t "$stage/usr/local/share/licenses/$name" "$WORK/tdesktop/LICENSE" "$WORK/tdesktop/LEGAL"
PKG="$PKG" DEPS_FILE="$WORK/deps" sh "$here/make-pkg.sh" "$stage" "$PKGVERSION" "$out"
"$PKG" info -d -l -F "$out/$name.pkg"

# The exact source and the build files, which the GPL asks to be offered with the package.
tar -cf - --exclude=.git --transform "s|^\./|$name/|" \
    -C "$WORK" ./tdesktop ./tg_owt ./rust -C "$repo" ./README.md ./LICENSE ./docs ./freebsd ./.github \
    | zstd -q -T0 -10 -o "$out/$name-source.tar.zst"
zstd -dc "$out/$name-source.tar.zst" | tar -tf - > "$out/list"
for f in tdesktop/Telegram/CMakeLists.txt tg_owt/CMakeLists.txt rust/tdesktop_rust/Cargo.toml README.md LICENSE \
    docs/building.md freebsd/build.sh .github/workflows/build.yml; do
    grep -qxF "$name/$f" "$out/list" || { echo "::error::$f is missing from the source archive"; exit 1; }
done
rm "$out/list"

(cd "$out" && sha256sum -- "$name.pkg" "$name-source.tar.zst" > SHA256SUMS && sha256sum -c SHA256SUMS && cat SHA256SUMS && ls -lh)
