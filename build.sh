#!/usr/bin/env bash
set -euo pipefail
# Build YouTube GsmXteaM: modul arm64, modul universal, APK non-root
# Patch: RAMiK4/rlx-patches (Morphe) via Morphe CLI
YT_VER="${YT_VER:-21.50.522}"
OUT=out; mkdir -p "$OUT" work; cd work
# Morphe CLI + RLX patches terbaru
CLI_URL=$(curl -s https://api.github.com/repos/MorpheApp/morphe-desktop/releases | grep browser_download_url | grep '\-all\.jar' | head -1 | cut -d'"' -f4)
curl -sL "$CLI_URL" -o cli.jar
PATCH_URL=$(curl -s https://api.github.com/repos/RAMiK4/rlx-patches/releases/latest | grep browser_download_url | grep -E '\.(mpp|jar)' | head -1 | cut -d'"' -f4)
curl -sL "$PATCH_URL" -o patches.mpp
# stock YouTube versi target dari APKMirror
curl -sL -A "Mozilla/5.0" "https://www.apkmirror.com/apk/google-inc/youtube/youtube-${YT_VER//./-}-release/youtube-${YT_VER//./-}-android-apk-download/" -o page.html || true
KEY=$(grep -o 'key=[a-f0-9]*' page.html | head -1 | cut -d= -f2 || true)
[ -n "${KEY:-}" ] && curl -sL -A "Mozilla/5.0" -e "https://www.apkmirror.com/" "https://www.apkmirror.com/wp-content/themes/APKMirror/download.php?id=&key=$KEY" -o stock.apk || true
if [ ! -s stock.apk ] || ! unzip -tq stock.apk >/dev/null 2>&1; then
  echo "stock $YT_VER tidak terunduh"; exit 1
fi
patch() { java -jar cli.jar patch --patches patches.mpp --keystore ks.keystore --keystore-password 123456789 --keystore-entry-alias gsmxteam --keystore-entry-password 123456789 "$@" stock.apk; }
patch --mount --output yt-universal.apk
cp yt-universal.apk yt-arm64.apk
# arm64: buang library arsitektur lain
zip -dq yt-arm64.apk 'lib/armeabi-v7a/*' 'lib/x86/*' 'lib/x86_64/*' || true
patch --output "../$OUT/YouTube-GsmXteaM-${YT_VER}-nonroot.apk"
pack() {
  rm -rf pkg && mkdir -p pkg/stock && cp -r ../module/. pkg/
  cp "$1" pkg/base.apk && cp stock.apk pkg/stock/base.apk
  printf 'PKG_NAME=com.google.android.youtube\nPKG_VER=%s\nMODULE_ARCH=%s\n' "$YT_VER" "$2" > pkg/config
  printf 'id=youtube-gsmxteam\nname=YouTube GsmXteaM\nversion=%s %s\nversionCode=%s\nauthor=GsmXteaM\ndescription=YouTube module by GsmXteaM\nupdateJson=https://raw.githubusercontent.com/GsmXteaM77/YouTube-GsmXteaM/update/update.json\n' "$YT_VER" "$2" "$(date +%Y%m%d)" > pkg/module.prop
  (cd pkg && zip -9 -FSqr "../../$OUT/$3" .)
}
pack yt-arm64.apk arm64 "YouTube-GsmXteaM-${YT_VER}-module-arm64.zip"
pack yt-universal.apk "" "YouTube-GsmXteaM-${YT_VER}-module-universal.zip"
ls -lh "../$OUT"
