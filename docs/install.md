# Installing

FreeBSD 15.1 or newer is required, with the `latest` package repository. The default one, `quarterly`, lacks the library `libtde2e` and has an older Qt. As root:

```sh
mkdir -p /usr/local/etc/pkg/repos
echo 'FreeBSD-ports: { url: "pkg+https://pkg.FreeBSD.org/${ABI}/latest" }' > /usr/local/etc/pkg/repos/latest.conf
pkg update -f
pkg upgrade
```

`pkg upgrade` moves every installed package to the newer set.

Then, as root, with a package from the [releases](../../../releases):

```sh
pkg install ./telegram-desktop-<version>.pkg
```

The first test build of 7.6.0 was run on FreeBSD 15 and works. Later packages are compiled automatically and are not run before they are published.

The package has the same name as FreeBSD's own, so `pkg upgrade` replaces it once FreeBSD has a newer version. `pkg lock telegram-desktop` prevents that.

The package version is Telegram's own, followed by a revision such as `_1` only when the same version had to be rebuilt.

## Differences from the Linux version

| Area | On FreeBSD |
|---|---|
| Interactive widgets in messages | Off: Telegram's sandbox for them exists only for Linux, Windows and macOS |
| Automatic updates | Off: a new version is a new package |
| Crash reports | Off |
| Camera | Needs `webcamd` |
