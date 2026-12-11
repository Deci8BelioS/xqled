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

The workflow uses `build-apks-lite.sh` with native APK v3 tools and LuCI's
`po2lmo`. Both tools are built from pinned source revisions. The SDK commands
above are available for building inside an OpenWrt tree.

Run **Build and release xqled** manually from the Actions tab. After a
successful build it uploads the `xqled-apks` artifact, creates the version
tag (for example `v0.1.7`) and publishes the GitHub release. The release
includes the backend, LuCI app, Spanish and Russian translation APKs, the public key `xqled.pem`, and
`SHA256SUMS`. The app includes the English text. Bump `PKG_VERSION` in
both package Makefiles before publishing a new version.

Releases starting with `v0.1.6` are signed. The workflow loads the private
key from the `XQLED_APK_SIGNING_KEY` Actions secret and verifies each APK
against [the public key](keys/xqled.pem).
Vanilla firmware includes that key under `/etc/apk/keys/xqled.pem`.
### Install on stock OpenWrt 25.12

1. Download the public key `xqled.pem` from the [release](https://github.com/Deci8BelioS/xqled/releases) or [this repository](keys/xqled.pem). The router needs only the public key.
2. On your computer, open a terminal in the folder containing the public key. Replace `192.168.1.1` with your router's IP address and run:

   ```sh
   ssh root@192.168.1.1 'mkdir -p /etc/apk/keys && cat > /etc/apk/keys/xqled.pem && chmod 0644 /etc/apk/keys/xqled.pem' < xqled.pem
   ```

3. Once the latest release includes a signed `packages.adb`, add this line to
   the custom feeds under **System → Software → Configure opkg/apk** (or to
   `/etc/apk/repositories.d/customfeeds.list`):

   ```text
   https://github.com/Deci8BelioS/xqled/releases/latest/download/packages.adb
   ```

4. In LuCI, update the package lists and install or upgrade `luci-app-xqled`
   from the package list. APK can resolve the backend and other dependencies
   from the feed in the same transaction. Install the translations you need
   from the package list as well.

For releases without `packages.adb`, copy the signed APKs you use to a clean
directory on the router, change to that directory by SSH and run
`apk add ./*.apk` to install or upgrade them together. If a package installed
from a local APK is still held by a constraint in `/etc/apk/world`, use a
targeted `apk add --simulate --upgrade xqled luci-app-xqled` after adding the
feed to preview replacing the local constraints. Include the installed
`luci-i18n-xqled-es` or `luci-i18n-xqled-ru` package names in the same
command if needed.

## Discussion

[Discuss xqled on the OpenWrt Forum](https://forum.openwrt.org/t/xqled-internet-status-led-and-luci-controls-for-xiaomi-ax3200-redmi-ax6s/256249).

## Screenshots

![Service status and settings](docs/screenshots/service-status.webp)

**Service status and settings** — Configure IPv4 and IPv6 probes and control the service.

![LED testing](docs/screenshots/led-testing.webp)

**LED testing** — Preview the LED colors and blinking modes for 10 seconds.

![LED state reference](docs/screenshots/led-state-reference.webp)

**LED state reference** — See what each color and blinking pattern means.
