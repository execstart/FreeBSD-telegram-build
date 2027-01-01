#!/usr/bin/env bash
# Stops the build unless API_ID and API_HASH hold an ID of this repository's own. They come from
# the secrets TDESKTOP_API_ID and TDESKTOP_API_HASH. Says what is wrong, never a value.
set -euo pipefail
ok=true
complain() { echo "::error::$*"; ok=false; }

if [ -z "${API_ID:-}" ]; then complain "the secret TDESKTOP_API_ID is missing or empty"
elif ! [[ $API_ID =~ ^[1-9][0-9]*$ ]]; then complain "the secret TDESKTOP_API_ID is not a plain number: it has to be the api_id alone, without spaces or line breaks"
# The IDs of FreeBSD's port, of Telegram's own apps and of its test builds.
elif [[ $API_ID =~ ^(601761|2040|611335|17349)$ ]]; then complain "the secret TDESKTOP_API_ID holds the published ID of another build, not one of this repository's own"
fi
if [ -z "${API_HASH:-}" ]; then complain "the secret TDESKTOP_API_HASH is missing or empty"
elif ! [[ $API_HASH =~ ^[0-9a-f]{32}$ ]]; then complain "the secret TDESKTOP_API_HASH is not 32 characters of 0-9 and a-f: it has to be the api_hash alone, without spaces or line breaks"
fi
$ok || exit 1
echo "Both secrets are set, and the API ID is this repository's own, not that of FreeBSD's port."
