#!/usr/bin/env bash
set -euo pipefail
# Build YouTube anddea oleh GsmXteaM: modul arm64, modul universal, APK non-root
YT_VER="${YT_VER:-21.45.90}"
OUT=out; mkdir -p "$OUT" work; cd work
# unduh reseam + bundle anddea terbaru
RESEAM_URL=$(curl -s https://api.github.com/repos/Reseam/reseam/releases/latest | grep browser_download_url | grep linux-x64 | cut -d'"' -f4)
curl -sL "$RESEAM_URL" -o reseam && chmod +x reseam
BUNDLE_URL=$(curl -s https://api.github.com/repos/anddea/revanced-patches/releases | grep browser_download_url | grep 'rvx-patches.reseam' | head -1 | cut -d'"' -f4)
curl -sL "$BUNDLE_URL" -o rvx-patches.reseam
TRUST=db2e5a51daef4effaae1e8bf487aa7483e56f706f2428f123174f0dea663241e
# stock YouTube dari APKMirror (universal)
curl -sL -A "Mozilla/5.0" "https://www.apkmirror.com/apk/google-inc/youtube/youtube-${YT_VER//./-}-release/youtube-${YT_VER//./-}-android-apk-download/" -o page.html || true
# fallback: pakai stock dari rilis builder peternmuller bila APKMirror gagal
if [ ! -s stock.apk ]; then
  ZIP_URL=$(curl -s https://raw.githubusercontent.com/peternmuller/revanced-morphe-builder/update/youtube-anddea-update.json | grep -o 'https://[^"]*\.zip' | head -1)
  curl -sL "$ZIP_URL" -o mod.zip && unzip -o -q mod.zip 'stock/base.apk' && mv stock/base.apk stock.apk
fi
# keystore
[ -f ks.p12 ] || keytool -genkeypair -keystore ks.p12 -storetype PKCS12 -storepass 123456789 -keypass 123456789 -alias gsmxteam -keyalg EC -groupname secp256r1 -dname "CN=GsmXteaM" -validity 10000
patch() { ./reseam patch stock.apk --bundle rvx-patches.reseam --trust "$TRUST" --keystore ks.p12 --keystore-password 123456789 --disable 'Custom Shorts action buttons' --enable 'Theme' --option 'Theme.darkThemeColor=@android:color/black' "$@"; }
patch --mount --abi arm64-v8a --output yt-arm64.apk
patch --mount --output yt-universal.apk
patch --output "../$OUT/YouTube-GsmXteaM-${YT_VER}-nonroot.apk"
pack() { # $1 apk $2 arch $3 zip
  rm -rf pkg && mkdir -p pkg/stock && cp -r ../module/. pkg/
  cp "$1" pkg/base.apk && cp stock.apk pkg/stock/base.apk
  printf 'PKG_NAME=com.google.android.youtube\nPKG_VER=%s\nMODULE_ARCH=%s\n' "$YT_VER" "$2" > pkg/config
  printf 'id=youtube-gsmxteam\nname=YouTube GsmXteaM\nversion=%s (anddea) %s\nversionCode=%s\nauthor=GsmXteaM\ndescription=YouTube anddea module by GsmXteaM\nupdateJson=https://raw.githubusercontent.com/GsmXteaM77/YouTube-GsmXteaM/update/update.json\n' "$YT_VER" "$2" "$(date +%Y%m%d)" > pkg/module.prop
  (cd pkg && zip -9 -FSqr "../../$OUT/$3" .)
}
pack yt-arm64.apk arm64 "YouTube-GsmXteaM-${YT_VER}-module-arm64.zip"
pack yt-universal.apk "" "YouTube-GsmXteaM-${YT_VER}-module-universal.zip"
ls -lh "../$OUT"
