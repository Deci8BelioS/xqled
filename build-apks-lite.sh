#!/usr/bin/env bash
# Package the OpenWrt scripts, LuCI files and translations with native host tools.
set -euo pipefail
umask 022
cd "$(dirname "${BASH_SOURCE[0]}")"

apk=$(command -v "${APK_BIN:-apk}")
po2lmo=$(command -v "${PO2LMO_BIN:-po2lmo}")
owner=()
if [[ "$(id -u)" != 0 ]]; then
    if command -v fakeroot >/dev/null; then
        owner=(fakeroot)
    else
        unshare --user --map-root-user true
        owner=(unshare --user --map-root-user)
    fi
fi

backend=package/xqled
luci=package/luci-app-xqled
version=$(sed -n 's/^PKG_VERSION:=//p' "$backend/Makefile")
revision=$(sed -n 's/^PKG_RELEASE:=//p' "$backend/Makefile")
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ && "$revision" =~ ^[0-9]+$ ]]
grep -Fxq "PKG_VERSION:=$version" "$luci/Makefile"
grep -Fxq "PKG_RELEASE:=$revision" "$luci/Makefile"
version="$version-r$revision"
backend_deps=$(sed -n 's/^[[:space:]]*DEPENDS:=//p' "$backend/Makefile" | tr -d '+')
luci_deps=$(sed -n 's/^LUCI_DEPENDS:=//p' "$luci/Makefile" | tr -d '+')

work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
x="$work/xqled"
l="$work/luci-app-xqled"
f="$backend/files"
install -Dm0644 "$f/xqled_monitor.config" "$x/etc/config/xqled_monitor"
install -Dm0755 "$f/xqled.init" "$x/etc/init.d/xqled"
install -Dm0755 "$f/xqled-monitor" "$x/usr/sbin/xqled-monitor"
install -Dm0644 "$f/90-xqled-monitor" "$x/etc/hotplug.d/iface/90-xqled-monitor"
install -Dm0644 "$f/98-xqled-drop-stock-wan-led" "$x/etc/uci-defaults/98-xqled-drop-stock-wan-led"
install -Dm0755 "$f/xqled.rpc" "$x/usr/libexec/rpcd/xqled"
mkdir -p "$x/lib/apk/packages" "$l/www"
printf '/etc/config/xqled_monitor\n' > "$x/lib/apk/packages/xqled.conffiles"
hash=$(sha256sum "$x/etc/config/xqled_monitor")
printf '/etc/config/xqled_monitor %s\n' "${hash%% *}" > "$x/lib/apk/packages/xqled.conffiles_static"
cp -R "$luci/htdocs/." "$l/www/"
cp -R "$luci/root/." "$l/"
find "$l" -type f -exec chmod 0644 {} +

mkdir "$work/out"
pack() {
    local name=$1 pkg_version=$2 deps=$3 description=$4
    local tree="$work/$name" hook="$work/$name.post-install"
    mkdir -p "$tree/lib/apk/packages"
    (cd "$tree" && find . \( -type f -o -type l \) -printf '/%P\n' | LC_ALL=C sort) > "$work/$name.list"
    mv "$work/$name.list" "$tree/lib/apk/packages/$name.list"

    # Mirror OpenWrt's APK lifecycle hooks and LuCI's post-install cache refresh.
    {
        printf '%s\n' '#!/bin/sh' '[ "${IPKG_NO_SCRIPT:-}" = 1 ] && exit 0' \
            '[ -s "${IPKG_INSTROOT:-}/lib/functions.sh" ] || exit 0' \
            '. "${IPKG_INSTROOT:-}/lib/functions.sh"' 'export root="${IPKG_INSTROOT:-}"'
        printf 'export pkgname="%s"\n' "$name"
    } > "$work/$name.hook"
    cp "$work/$name.hook" "$hook"
    printf '%s\n' add_group_and_user default_postinst >> "$hook"
    if [[ "$name" == luci-app-xqled ]]; then
        cat >> "$hook" <<'HOOK'
if [ -z "${IPKG_INSTROOT:-}" ]; then
    rm -f /tmp/luci-indexcache.*
    rm -rf /tmp/luci-modulecache/
    /etc/init.d/rpcd reload 2>/dev/null || :
fi
HOOK
    fi
    sed '1a export PKG_UPGRADE=1' "$hook" > "$work/$name.post-upgrade"
    { cat "$work/$name.hook"; printf '%s\n' default_prerm; } > "$work/$name.pre-deinstall"

    "${owner[@]}" "$apk" mkpkg --compression deflate --info "name:$name" \
        --info "version:$pkg_version" --info 'arch:noarch' --info 'license:MIT' \
        --info "description:$description" --info "depends:$deps" \
        --script "post-install:$hook" --script "post-upgrade:$work/$name.post-upgrade" \
        --script "pre-deinstall:$work/$name.pre-deinstall" \
        --files "$tree" --output "$work/out/$name-$pkg_version.apk"
}

pack xqled "$version" "$backend_deps" 'Internet LED monitor for Xiaomi AX3200 and Redmi AX6S'
pack luci-app-xqled "$version" "$luci_deps" 'LuCI configuration for xqled'
for lang in es ru; do
    case "$lang" in
        es) label=Español ;;
        ru) label=Русский ;;
    esac
    name="luci-i18n-xqled-$lang"
    tree="$work/$name"
    mkdir -p "$tree/usr/lib/lua/luci/i18n" "$tree/etc/uci-defaults"
    lmo="$tree/usr/lib/lua/luci/i18n/xqled.$lang.lmo"
    "$po2lmo" "$luci/po/$lang/xqled.po" "$lmo"
    test -s "$lmo"
    printf "uci set luci.languages.%s='%s'; uci commit luci\n" "$lang" "$label" > "$tree/etc/uci-defaults/$name"
    pack "$name" "1.$version" luci-app-xqled "Translation for luci-app-xqled ($lang)"
done
mkdir dist
mv "$work/out/"*.apk dist/
