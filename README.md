# xqled

OpenWrt Internet status LED monitor for the Xiaomi AX3200 and Redmi AX6S (MT7622). It uses netifd interface state and configurable IPv4 and IPv6 probes to drive the Internet LED. The LuCI app exposes status, monitor settings and LED tests.

- `package/xqled` contains the service, UCI configuration, RPC backend and migration for the stock WAN activity trigger.
- `package/luci-app-xqled` contains the LuCI interface and the English, Spanish and Russian catalogs. English is LuCI's source language.

The package sources were extracted from [openwrt-ax3200 vanilla](https://github.com/Deci8BelioS/openwrt-ax3200/tree/16ebec7d0eadf07500be42e95f4bc33c69920c8b).

## Build with OpenWrt 25.12

Copy both package directories into `package/` in an OpenWrt 25.12 build tree or an SDK matching your firmware. The SDK target for these devices is `mediatek/mt7622`. From the OpenWrt build directory, run:

```sh
./scripts/feeds update -a
./scripts/feeds install -a
make menuconfig
```

Select `luci-app-xqled` as a module to build APKs or as built-in for a firmware image. It selects `xqled` as a dependency. Select the Spanish and Russian translation packages if wanted. To build only the packages, run:

```sh
make package/xqled/compile package/luci-app-xqled/compile V=s
```

Find the APKs under `bin/packages/`. Install the backend and LuCI app together on a compatible router. The service uses `/etc/config/xqled_monitor`. On the supported board, the UCI migration removes the stock WAN activity binding for the Internet LED so xqled can control it.

## GitHub Actions

Run **Build and release xqled** manually from the Actions tab. After a
successful build it uploads the `xqled-apks` artifact, creates the version
tag (for example `v0.1.6`) and publishes the GitHub release. The release
includes the backend, LuCI app, Spanish and Russian translation APKs, the public key `xqled.pem`, and
`SHA256SUMS`. The app includes the English text. Bump `PKG_VERSION` in
both package Makefiles before publishing a new version.

Releases starting with `v0.1.6` are signed. The workflow loads the private
key from the `XQLED_APK_SIGNING_KEY` Actions secret and verifies each APK
against [the public key](keys/xqled.pem).
Vanilla firmware includes that key under `/etc/apk/keys/xqled.pem`.
On an existing installation, copy the public key to the same path before
uploading the signed APKs through LuCI. Install `xqled` first, then
`luci-app-xqled`, then any translation APKs you need.
