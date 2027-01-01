#!/usr/bin/env bash
# One step of the build, in the order of the list at the end. Everything goes into $WORK,
# where sysroot.py has put "sysroot" and "deps" before the third step.
#
# With QUICK=true, WebRTC and Telegram are configured and installed for real, but only the files
# that the FreeBSD patches change are compiled, and the program in quick/ takes Telegram's place.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
: "${WORK:?the folder to work in}"
mkdir -p "$WORK"
cmake=/usr/bin/cmake # Ubuntu's, as GitHub's image has a newer one
local=$WORK/sysroot/usr/local
src=$WORK/tdesktop
quick=${QUICK:-false}
pins=$src/Telegram/build/docker/centos_env/Dockerfile
export PATH="$WORK/bin:$PATH"
# Keeps every compiled file, so that a build that is started again only compiles what changed.
# The sloppiness is what ccache asks for with precompiled headers; nothing edits a header meanwhile.
export CCACHE_DIR=$WORK/ccache CCACHE_MAXSIZE=3G
export CCACHE_SLOPPINESS=pch_defines,time_macros,include_file_mtime,include_file_ctime

fail() { echo "::error::$*"; exit 1; }

# logged <name> <command...>: keeps the output in a file, and shows the errors when it fails.
# Reports the progress of ninja and the free space every five minutes.
logged() {
    local log=$WORK/$1.log next=$((SECONDS + 300)) begin=$SECONDS pid; shift
    "$@" > "$log" 2>&1 & pid=$!
    while sleep 2; kill -0 "$pid" 2>/dev/null; do
        if [ "$SECONDS" -ge "$next" ]; then
            next=$((SECONDS + 300))
            echo "$(((SECONDS - begin) / 60)) min: $(grep -aoE '^\[[0-9]+/[0-9]+\]' "$log" | tail -n 1)" \
                "$(df -h --output=avail "$WORK" | tail -n 1 | tr -d ' ') free," \
                "$(awk '/MemAvailable/ {printf "%.1f GB memory available", $2 / 1048576}' /proc/meminfo)"
        fi
    done
    if ! wait "$pid"; then
        tail -n 60 "$log" | cut -c1-600
        grep -aE 'error:|Error:|CMake Error|FAILED:|No space left|^error' -A2 "$log" | cut -c1-300 | head -n 200 || true
        { grep -aE 'error:|Error:|CMake Error|No space left|^error' "$log" || tail -n 3 "$log"; } \
            | cut -c1-400 | awk '!seen[$0]++' | head -n 8 | sed 's/^/::error::/'
        exit 1
    fi
    echo "$(basename "$log" .log): $(((SECONDS - begin) / 60)) min $(((SECONDS - begin) % 60)) s"
}

# The files of a ninja folder that are compiled from the sources that a patch changes.
patched_objects() { # patched_objects <patch> <ninja folder>
    local targets sources source found
    targets=$(ninja -C "$2" -t targets all)
    sources=$(sed -nE 's#^[+]{3} b/(.*[.](cpp|cc))$#\1#p' "$1")
    while read -r source; do
        found=$(grep -oE "^[^ ]*/$(basename "$source")[.]o: " <<<"$targets") || fail "nothing compiles $source" >&2
        echo "${found//: /}"
    done <<<"$sources"
}

# The commit of a library that this Telegram is built with upstream.
pin() {
    local commit
    commit=$(awk -v url="https://github.com/$1.git" \
        '$0 == "git remote add origin " url {found = 1; next} found && /^git fetch / {print $NF; exit}' "$pins")
    [[ $commit =~ ^[0-9a-f]{40}$ ]] || fail "Telegram's Dockerfile no longer names a commit of $1"
    echo "$commit"
}

get() { # get <owner/name> <folder> [<only these folders>...]
    local commit; commit=$(pin "$1")
    git init -q "$2"
    git -C "$2" remote add origin "https://github.com/$1.git"
    [ $# -eq 2 ] || git -C "$2" sparse-checkout set --cone "${@:3}"
    git -C "$2" fetch -q --depth 1 --filter=blob:none origin "$commit"
    git -C "$2" checkout -q --detach FETCH_HEAD
    echo "$1 $commit"
}

source_() {
    : "${VERSION:?}" "${SOURCE_URL:?}" "${SOURCE_SHA256:?}"
    curl -sSfL --retry 5 -o "$WORK/source.tar.gz" "$SOURCE_URL"
    echo "$SOURCE_SHA256  $WORK/source.tar.gz" | sha256sum -c
    tar -xzf "$WORK/source.tar.gz" -C "$WORK"
    mv "$WORK/tdesktop-$VERSION-full" "$src"
    rm "$WORK/source.tar.gz"
    grep -qE "^AppVersionStr +${VERSION//./\\.}$" "$src/Telegram/build/version" || fail "the source is not version $VERSION"
    grep -qE '^BetaChannel +0$' "$src/Telegram/build/version" || fail "$VERSION is a beta version"

    patch -d "$src" -p1 --no-backup-if-mismatch < "$here/tdesktop-freebsd.patch" \
        || fail "tdesktop-freebsd.patch doesn't fit Telegram $VERSION any more and needs an update"
    # FreeBSD's packages are used instead of these copies.
    local name
    for name in GSL QR TooManyCooks expected fcitx5-qt hime hunspell kcoreaddons kimageformats lz4 minizip range-v3 xxHash; do
        rm -rf "${src:?}/Telegram/ThirdParty/$name"
    done

    get desktop-app/tg_owt "$WORK/tg_owt"
    git -C "$WORK/tg_owt" submodule update -q --init --depth 1 src/third_party/libyuv src/third_party/sframe/src
    git -C "$WORK/tg_owt" apply "$here/tg_owt-freebsd.patch" \
        || fail "tg_owt-freebsd.patch doesn't fit the WebRTC of Telegram $VERSION any more and needs an update"

    local rust=$WORK/rust patches=$src/Telegram/ThirdParty/patches
    get dkaraush/tlottie "$rust/tlottie"
    get i582/wallet-engine "$rust/wallet-engine"
    get dkaraush/tinyasr "$rust/tinyasr" include src
    get dkaraush/tinylid "$rust/tinylid"
    get desktop-app/tmath "$rust/tmath"
    get desktop-app/tmarkdown "$rust/tmarkdown"
    git -C "$rust/wallet-engine" apply "$patches/wallet-engine.patch"
    mkdir -p "$rust/tdesktop_rust/src"
    cp "$patches"/tdesktop_rust/Cargo.* "$rust/tdesktop_rust/"
    printf 'pub use ::%s;\n' tlottie wallet_engine tinyasr tinylid tmath_c tmarkdown_c > "$rust/tdesktop_rust/src/lib.rs"
}

qt_version() { # of FreeBSD's package: the generators must come from the same version
    sed -nE 's/^  "qt6-base": .*version: "([0-9]+\.[0-9]+\.[0-9]+).*/\1/p' "$WORK/deps"
}

# Changes with everything that the build of Qt's tools depends on.
qt_key() { echo "host-qt-$(qt_version)-$(declare -f host_qt | sha256sum | cut -c1-16)"; }

host_qt() {
    local version qt=$WORK/host-qt repo
    version=$(qt_version)
    [ -n "$version" ] || fail "no qt6-base in FreeBSD's package list"
    for repo in qtbase qtshadertools qtsvg; do
        mkdir -p "$WORK/qt/$repo"
        curl -sSfL --retry 5 "https://codeload.github.com/qt/$repo/tar.gz/refs/tags/v$version" | tar -xz -C "$WORK/qt/$repo" --strip 1
        local options=()
        if [ $repo = qtbase ]; then
            options=(-DQT_BUILD_EXAMPLES=OFF -DQT_BUILD_TESTS=OFF -DFEATURE_opengl=OFF -DINPUT_opengl=no -DFEATURE_xcb=OFF
                -DFEATURE_dbus=OFF -DFEATURE_sql=OFF -DFEATURE_widgets=OFF -DFEATURE_testlib=OFF -DFEATURE_printsupport=OFF
                -DFEATURE_vulkan=OFF -DFEATURE_icu=OFF)
        fi
        logged "configure-$repo" "$cmake" -S "$WORK/qt/$repo" -B "$WORK/qt/build-$repo" -GNinja -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_PREFIX_PATH="$qt" -DCMAKE_INSTALL_PREFIX="$qt" "${options[@]}"
        logged "$repo" ninja -C "$WORK/qt/build-$repo"
        logged "install-$repo" "$cmake" --install "$WORK/qt/build-$repo"
    done
    rm -rf "$WORK/qt"
}

host_tools() {
    logged configure-hosttools "$cmake" -S "$here/hosttools" -B "$WORK/build-hosttools" -GNinja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_PREFIX_PATH="$WORK/host-qt" -DTDESKTOP="$src"
    logged hosttools ninja -k 0 -C "$WORK/build-hosttools" codegen_lang codegen_style codegen_emoji zxcvbn_dictgen zxcvbn_translit cppgir

    # Qt's CMake files run these from the FreeBSD folder.
    local tool tools=$local/libexec/qt6
    for tool in moc rcc uic qtwaylandscanner cmake_automoc_parser qvkgen tracegen tracepointgen syncqt qlalr; do
        ln -sf "$WORK/host-qt/libexec/$tool" "$tools/$tool"
    done
    "$tools/moc" -v
}

# Changes with everything that the Rust libraries depend on.
rust_key() {
    echo "rust-$({
        declare -f rust_build source_
        cat "$pins" "$src"/Telegram/ThirdParty/patches/tdesktop_rust/Cargo.* "$src/Telegram/ThirdParty/patches/wallet-engine.patch"
        rustc --version
    } | sha256sum | cut -c1-16)"
}

rust() {
    [ -e "$WORK/rust-out" ] || rust_build
    cp -R "$WORK/rust-out/." "$local/"
}

rust_build() {
    local compiler out=target/x86_64-unknown-freebsd/release name into=$WORK/rust-out
    mkdir -p "$WORK/bin"
    for compiler in clang clang++; do
        printf '#!/bin/sh\nexec %s-19 --target=x86_64-unknown-freebsd15.1 --sysroot=%s --ld-path=/usr/bin/ld.lld-19 "$@"\n' \
            "/usr/bin/$compiler" "$WORK/sysroot" > "$WORK/bin/fbsd-$compiler"
        chmod +x "$WORK/bin/fbsd-$compiler"
    done
    export CC_x86_64_unknown_freebsd=$WORK/bin/fbsd-clang CXX_x86_64_unknown_freebsd=$WORK/bin/fbsd-clang++
    export AR_x86_64_unknown_freebsd=/usr/bin/llvm-ar-19 CARGO_TARGET_X86_64_UNKNOWN_FREEBSD_LINKER=$WORK/bin/fbsd-clang

    cd "$WORK/rust/tdesktop_rust"
    logged rust cargo rustc --locked --lib --release --target x86_64-unknown-freebsd --crate-type staticlib --crate-type cdylib
    mkdir -p "$into/lib" "$into/include"/{tlottie,wallet_engine,tinyasr,tinylid,tmath,tmarkdown}
    cp "$out/libtdesktop_rust.a" "$into/lib/"
    for name in tlottie tinyasr tinylid tmath tmarkdown; do cp "../$name/include/$name.h" "$into/include/$name/"; done
    cp -R ../tmath/replay/. "$into/include/tmath/"
    logged wallet-bindings cargo run --manifest-path ../wallet-engine/bindgen/cpp/bindgen/Cargo.toml --locked -- \
        --library --out-dir "$into/include/wallet_engine" "$PWD/$out/libtdesktop_rust.so"
    rm -rf target ../wallet-engine/bindgen/cpp/target
}

webrtc() {
    logged configure-webrtc "$cmake" -S "$WORK/tg_owt" -B "$WORK/build-webrtc" -GNinja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_TOOLCHAIN_FILE="$here/toolchain.cmake" -DTG_OWT_PACKAGED_BUILD=ON -DCMAKE_INSTALL_PREFIX=/usr/local
    if [ "$quick" = true ]; then
        local objects lib
        objects=$(patched_objects "$here/tg_owt-freebsd.patch" "$WORK/build-webrtc")
        mapfile -t objects <<<"$objects"
        logged webrtc-patched ninja -k 0 -C "$WORK/build-webrtc" "${objects[@]}"
        # Empty libraries, so that the rest can be installed.
        grep -oE '"[^"]*\.a"' "$WORK/build-webrtc/cmake_install.cmake" | tr -d '"' | sort -u | while read -r lib; do
            [ -e "$lib" ] || llvm-ar-19 rc "$lib"
        done
    else
        logged webrtc ninja -k 0 -C "$WORK/build-webrtc"
    fi
    DESTDIR=$WORK/sysroot logged install-webrtc "$cmake" --install "$WORK/build-webrtc"
    rm -rf "$WORK/build-webrtc"
}

# Tells which API ID a compiled Telegram has, without giving it away.
id_mark() { printf '%s:%s' "$API_ID" "$API_HASH" | sha256sum | cut -d ' ' -f 1; }

# Whether $WORK/stage holds the Telegram of an earlier build, with today's API ID.
reuse() {
    "$here/check-api-id.sh" >&2
    if [ -x "$WORK/stage/usr/local/bin/Telegram" ] && [ "$(cat "$WORK/stage.id")" = "$(id_mark)" ]; then
        echo "reuse=true"
    else
        rm -rf "$WORK/stage" "$WORK/stage.id"
        echo "reuse=false"
    fi
}

telegram() {
    "$here/check-api-id.sh"
    local mark; mark=$(id_mark)
    local id=$API_ID hash=$API_HASH
    unset API_ID API_HASH
    logged configure-telegram "$cmake" -S "$src" -B "$WORK/build-telegram" -GNinja -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_TOOLCHAIN_FILE="$here/toolchain.cmake" -DCMAKE_INSTALL_PREFIX=/usr/local \
        -DTDESKTOP_API_ID="$id" -DTDESKTOP_API_HASH="$hash" -DQT_VERSION_MAJOR=6 -DLINUX=true \
        -DDESKTOP_APP_USE_PACKAGED=ON -DDESKTOP_APP_DISABLE_CRASH_REPORTS=ON -DDESKTOP_APP_DISABLE_QT_PLUGINS=ON \
        -DQSB_EXECUTABLE="$WORK/host-qt/bin/qsb" -DDESKTOP_APP_GIRSCANNER="$here/hosttools/g-ir-scanner"
    local ninja=$WORK/build-telegram/build.ninja
    if ! grep -qE -- "-DTDESKTOP_API_ID=$id( |\$)" "$ninja" || ! grep -qE -- "-DTDESKTOP_API_HASH=$hash( |\$)" "$ninja"; then
        fail "Telegram's build did not take the API ID"
    fi
    echo "Telegram compiles with this repository's own API ID"
    if [ "$quick" = true ]; then
        local objects
        objects=$(patched_objects "$here/tdesktop-freebsd.patch" "$WORK/build-telegram")
        mapfile -t objects <<<"$objects"
        logged telegram-patched ninja -k 30 -C "$WORK/build-telegram" "${objects[@]}"
        logged configure-quick "$cmake" -S "$here/quick" -B "$WORK/build-quick" -GNinja -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_TOOLCHAIN_FILE="$here/toolchain.cmake" -DTDESKTOP_API_ID="$id" -DTDESKTOP_API_HASH="$hash"
        logged quick ninja -C "$WORK/build-quick"
        install -D -t "$WORK/build-telegram/bin" "$WORK/build-quick/Telegram"
    else
        logged telegram ninja -k 30 -C "$WORK/build-telegram"
    fi
    du -sh "$WORK/build-telegram"
    DESTDIR=$WORK/stage logged install-telegram "$cmake" --install "$WORK/build-telegram" --strip
    echo "$mark" > "$WORK/stage.id"
    rm -rf "$WORK/build-telegram"
    ccache --show-stats
}

case "${1:-}" in
    source) source_ ;;
    qt-key) qt_key; exit ;;
    rust-key) rust_key; exit ;;
    reuse) reuse; exit ;;
    host-qt) host_qt ;;
    host-tools) host_tools ;;
    rust) rust ;;
    webrtc) webrtc ;;
    telegram) telegram ;;
    *) echo "usage: build.sh source|qt-key|rust-key|reuse|host-qt|host-tools|rust|webrtc|telegram" >&2; exit 2 ;;
esac
echo "$1: $((SECONDS / 60)) min, $(df -h --output=avail "$WORK" | tail -n 1 | tr -d ' ') free" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
