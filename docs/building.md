# How the packages are built

The [workflow](../.github/workflows/build.yml) cross-compiles on Linux, with the scripts in [`freebsd`](../freebsd):

1. `version.sh` finds Telegram's newest stable release. Beta versions are skipped.
2. `sysroot.py` downloads FreeBSD's base system and libraries, checking checksums and FreeBSD's signature on its package list.
3. `build.sh` does the rest in steps: the source with the patches applied, Qt's tools and Telegram's code generators for Linux, the Rust libraries, WebRTC and Telegram itself. WebRTC and the Rust libraries have the commits that Telegram's own Linux build uses.
4. `make-pkg.sh` creates the package. `depends` lists the FreeBSD packages it needs.
5. `check-binary.py` makes sure every library and symbol the program needs exists on FreeBSD.

| Trigger | Result |
|---|---|
| Every day | A build when Telegram has a new stable release, about 3 hours |
| **Run workflow** in the Actions tab | A build of the newest stable release, or of the one entered |
| A change in `freebsd/` or the workflows | Only the [test](../.github/workflows/test.yml), about a minute |

The package is attached to the run as an artifact, kept for 14 days. It is also published as a release only while `PUBLISH_RELEASES` in the workflow is `"true"`, and never twice for the same package version. A version that was already built is published from that build, without compiling again.

The packaging is tried on an empty program before anything is compiled. GitHub's free cache keeps the compiled Telegram and every compiled file, so a build that is started again after a failure only does what is left.

## The test

`test/run.sh` checks the steps of the build without compiling anything. Small stand-in files take the place of Telegram and its libraries:

- the scripts and workflows have no mistakes, and every file they use exists
- the patches fit the source that the next build would use
- FreeBSD still has every package that is needed
- the package, the source archive, the last check and the release text work, without publishing

It can't tell whether Telegram compiles and links, or whether the package starts on FreeBSD. Only a build shows that.

## Telegram API ID

Telegram asks every build that is given to others to use [an API ID of its own](https://core.telegram.org/api/obtaining_api_id). The workflow reads it from two repository secrets, under **Settings > Secrets and variables > Actions**:

| Secret | Value from [my.telegram.org](https://my.telegram.org) |
|---|---|
| `TDESKTOP_API_ID` | `api_id`, a number |
| `TDESKTOP_API_HASH` | `api_hash`, 32 characters |

A build stops at its first step when one of them is missing or wrong. The log says which one, never its value.

## When a build fails

A daily build that fails is tried again the next day.

| Message | Fix |
|---|---|
| A secret is missing or wrong | Set it again under **Settings > Secrets and variables > Actions** |
| A patch does not fit | Telegram or its WebRTC changed the same lines: update `tdesktop-freebsd.patch` or `tg_owt-freebsd.patch` |
| No Linux build of a code generator | Telegram has a new one: add it to `hosttools/CMakeLists.txt` |
| Not in FreeBSD's package repository | A package was renamed, or is missing for now: update `depends` or `build-depends`, or wait |
| A library or symbol is missing | Telegram uses something new: add its package to `depends`, or extend the patch |
| `base.txz` cannot be downloaded | FreeBSD retired that release: update `RELEASE` and `BASE_SHA256` in `sysroot.py`, and the version in `toolchain.cmake` and `build.sh` |

Telegram uses private parts of Qt, so an installed package can stop starting after FreeBSD moves to a new Qt version. It then needs a rebuild: raise the version's number in `revisions` and press **Run workflow**. The same goes for a change to the patches or scripts of a version that already has a package.

GitHub turns off a scheduled workflow after 60 days without repository activity. **Enable workflow** in the Actions tab turns it on again.
