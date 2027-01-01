# What the patches change

[`tdesktop-freebsd.patch`](../freebsd/tdesktop-freebsd.patch) is for Telegram Desktop, and [`tg_owt-freebsd.patch`](../freebsd/tg_owt-freebsd.patch) for the WebRTC library it uses. Several changes come from the FreeBSD port [`net-im/telegram-desktop`](https://www.freshports.org/net-im/telegram-desktop/).

| Area | Reason |
|---|---|
| D-Bus callbacks, X11 event handler | From the FreeBSD port |
| WebKitGTK library names | From the FreeBSD port: loads the names without a version |
| Compiler options | Options that clang does not know are removed |
| WebRTC and abseil | FreeBSD's abseil is older: missing annotations are defined as empty, and two helper calls are replaced |
| WebRTC headers | Two headers that only Linux has are skipped |
