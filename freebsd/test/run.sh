#!/usr/bin/env bash
# Tests the steps of the build without compiling anything.
# usage: run.sh scripts|source|packages|packaging
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
repo=$(dirname "$here")
workflow=$repo/.github/workflows/build.yml
WORK=${WORK:-$(mktemp -d)}; export WORK

pass() { echo "ok: $*"; }
fail() { echo "::error::$*"; exit 1; }
refuses() { # refuses <what> <command...>: the command has to fail
    local what=$1; shift
    if "$@" > /dev/null 2>&1; then fail "$what was not noticed"; else pass "$what is noticed"; fi
}

# The scripts and workflows have no mistakes that can be seen without running them.
scripts() {
    shellcheck "$here"/*.sh "$here"/test/run.sh "$here"/test/pkg "$here"/hosttools/hosttool; pass "shellcheck"
    python3 - "$here" <<'EOF'
import ast, pathlib, sys
for f in [*pathlib.Path(sys.argv[1]).glob("*.py"), pathlib.Path(sys.argv[1], "hosttools/g-ir-scanner")]:
    if f.suffix == ".py" or "python" in f.read_text().splitlines()[0]:
        ast.parse(f.read_text(), str(f)); print("ok:", f.name)
EOF
    actionlint "$repo"/.github/workflows/*.yml; pass "workflows"

    local f n=0
    while read -r f; do
        case "$f" in *'*'*) compgen -G "$repo/$f" > /dev/null ;; *) [ -e "$repo/$f" ] ;; esac || fail "build.yml uses $f, which doesn't exist"
        case "$f" in *.sh|*.py) [ -x "$repo/$f" ] || fail "$f can't be run" ;; esac
        n=$((n + 1))
    done < <(grep -v '^ *#' "$workflow" | sed 's#github\.com/freebsd/##g' | grep -oE 'freebsd/[A-Za-z0-9_./*-]+' | sort -u)
    [ "$n" -gt 5 ] || fail "found only $n files in build.yml"
    pass "all $n files that build.yml uses exist"
    ! grep -q 'sparse-checkout' "$workflow" || fail "build.yml leaves out part of the repository, which the source archive needs"
    while read -r f; do
        grep -qE "^ +$f\) " "$here/build.sh" || fail "build.yml calls 'build.sh $f', which doesn't exist"
    done < <(grep -oE 'freebsd/build\.sh [a-z-]+' "$workflow" | cut -d ' ' -f 2 | sort -u)
    pass "all steps that build.yml calls exist"

    local hash=0123456789abcdef0123456789abcdef
    API_ID=12345678 API_HASH=$hash "$here/check-api-id.sh"
    refuses "a missing API ID" env API_ID= API_HASH=$hash "$here/check-api-id.sh"
    refuses "a wrong API hash" env API_ID=12345678 API_HASH=abc "$here/check-api-id.sh"
    refuses "the API ID of FreeBSD's port" env API_ID=601761 API_HASH=$hash "$here/check-api-id.sh"
}

# The patches fit the source that the next build would use. This is the build's own step.
source_() {
    "$here/version.sh" | tee "$WORK/version"
    VERSION=$(sed -n 's/^version=//p' "$WORK/version") SOURCE_URL=$(sed -n 's/^url=//p' "$WORK/version") \
        SOURCE_SHA256=$(sed -n 's/^sha256=//p' "$WORK/version") "$here/build.sh" source
}

# Every FreeBSD package that the build and the package need still exists.
packages() { "$here/sysroot.py" --check; }

# The package, the source archive, the last check and the release, all with stand-in files.
packaging() {
    local stage=$WORK/stage program=$WORK/stage/usr/local/bin/Telegram sysroot=$WORK/sysroot out=$WORK/out
    export PKG=$here/test/pkg VERSION=0.0 PKGVERSION=0.0_1 TAG=v0.0_1
    grep -v '^#' "$here/depends" | while read -r f; do echo "  \"$f\": {origin: \"test/$f\", version: \"1.0\"}"; done > "$WORK/deps"
    for f in tdesktop/LICENSE tdesktop/LEGAL tdesktop/Telegram/CMakeLists.txt tg_owt/CMakeLists.txt rust/tdesktop_rust/Cargo.toml; do
        mkdir -p "$(dirname "$WORK/$f")"; echo test > "$WORK/$f"
    done

    # A Linux program that is marked as one for FreeBSD, and its library in a folder that a package registers.
    mkdir -p "$stage/usr/local/bin" "$sysroot/usr/local/lib/registered" "$sysroot/usr/local/libdata/ldconfig"
    cp /bin/true "$program"
    printf '\x09' | dd of="$program" bs=1 seek=7 conv=notrunc status=none
    echo libwebkitgtk-6.0.so >> "$program"
    cp "$(ldd /bin/true | awk '$1 == "libc.so.6" {print $3}')" "$sysroot/usr/local/lib/registered/"
    echo /usr/local/lib/registered > "$sysroot/usr/local/libdata/ldconfig/test"
    touch "$sysroot/usr/local/lib/libwebkitgtk-6.0.so"

    "$here/package.sh" --rehearse
    "$here/package.sh" "$out"
    pass "package and source archive"
    "$here/check-binary.py" "$program" "$sysroot" libwebkitgtk-6.0.so
    pass "check of the program"
    "$here/release.sh" --show "$out"
    pass "release, without publishing"

    rm "$sysroot/usr/local/libdata/ldconfig/test"
    refuses "a missing library" "$here/check-binary.py" "$program" "$sysroot" libwebkitgtk-6.0.so
    echo >> "$out/telegram-desktop-$PKGVERSION.pkg"
    refuses "a damaged package" "$here/release.sh" --show "$out"
}

case "${1:-}" in
    source) source_ ;;
    scripts|packages|packaging) "$1" ;;
    *) echo "usage: run.sh scripts|source|packages|packaging" >&2; exit 2 ;;
esac
