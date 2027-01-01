# Telegram Desktop packages for FreeBSD

**Unofficial FreeBSD 15 amd64 packages of [Telegram Desktop](https://github.com/telegramdesktop/tdesktop), built by GitHub Actions.** They are not made or supported by Telegram.

## Install

Download a package from the [releases](../../releases), then as root:

```sh
pkg install ./telegram-desktop-<version>.pkg
```

It needs FreeBSD 15.1 or newer and the `latest` package repository. [Installing](docs/install.md) shows how to set that up.

## More

- [Installing](docs/install.md): package repository, updates and differences from Linux
- [Building](docs/building.md): how the build works, the API ID, and fixing a failed build
- [Patches](docs/patches.md): what is changed for FreeBSD and why

## Credits and license

Telegram Desktop is made by [its authors](https://github.com/telegramdesktop/tdesktop) and licensed under [GPL-3.0 with the OpenSSL exception](https://github.com/telegramdesktop/tdesktop/blob/dev/LEGAL). The patches and scripts here have the [same license](LICENSE), and some come from the [FreeBSD port](https://www.freshports.org/net-im/telegram-desktop/).
