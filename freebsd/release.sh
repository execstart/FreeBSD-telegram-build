#!/usr/bin/env bash
# Publishes a folder from package.sh as a release. Needs GH_TOKEN.
# usage: release.sh [--show] <folder>     --show only prints what would be published
set -euo pipefail
: "${VERSION:?}" "${PKGVERSION:?}" "${TAG:?}" "${GITHUB_REPOSITORY:?}" "${GITHUB_SHA:?}"
show=false; if [ "$1" = --show ]; then show=true; shift; fi
title="Telegram Desktop $PKGVERSION for FreeBSD 15"
(cd "$1" && sha256sum -c SHA256SUMS)
files=("$1/telegram-desktop-$PKGVERSION.pkg" "$1/telegram-desktop-$PKGVERSION-source.tar.zst" "$1/SHA256SUMS")
ls -lh "${files[@]}"

notes=$(mktemp); trap 'rm -f "$notes"' EXIT
cat > "$notes" <<EOF
Unofficial FreeBSD 15 amd64 package of [Telegram Desktop $VERSION](https://github.com/telegramdesktop/tdesktop/releases/tag/v$VERSION). It is not made or supported by Telegram.

\`\`\`sh
pkg install ./telegram-desktop-$PKGVERSION.pkg
\`\`\`

It needs FreeBSD 15.1 or newer and the \`latest\` package repository: [how to set that up](https://github.com/$GITHUB_REPOSITORY/blob/main/docs/install.md).

Interactive widgets in messages, automatic updates and crash reports are off. The package was compiled automatically from Telegram's own source with the patches in this repository. The first test build of 7.6.0 was run on FreeBSD 15 and works; this build was not run before publishing. The source archive holds the exact source, under GPL-3.0 with the OpenSSL exception.
EOF

if [ "$show" = true ]; then
    echo "Not published. Title: $title. Tag: $TAG. Text:"
    cat "$notes"
else
    gh release create "$TAG" --repo "$GITHUB_REPOSITORY" --target "$GITHUB_SHA" --title "$title" --notes-file "$notes" "${files[@]}"
fi
