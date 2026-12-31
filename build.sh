#!/usr/bin/env bash
set -euxo pipefail
# Build YouTube GsmXteaM: modul arm64, modul universal, APK non-root
# Patch: RAMiK4/rlx-patches (Morphe) via Morphe CLI
YT_VER="${YT_VER:-21.51.370}"
YTM_VER="${YTM_VER:-9.51.51}"
OUT=out; mkdir -p "$OUT" work; cd work
# Morphe CLI + RLX patches terbaru
CLI_URL=$(curl -s https://api.github.com/repos/MorpheApp/morphe-desktop/releases | grep browser_download_url | grep '\-all\.jar' | head -1 | cut -d'"' -f4 || true)
[ -n "$CLI_URL" ] || CLI_URL="https://github.com/MorpheApp/morphe-desktop/releases/download/v2.7.0/morphe-desktop-2.7.0-all.jar"
curl -sL "$CLI_URL" -o cli.jar
PATCH_URL=$(curl -s https://api.github.com/repos/RAMiK4/rlx-patches/releases/latest | grep browser_download_url | grep -E '\.(mpp|jar)' | head -1 | cut -d'"' -f4 || true)
[ -n "$PATCH_URL" ] || PATCH_URL="https://github.com/RAMiK4/rlx-patches/releases/download/v2.7.6/rlx-patches-2.7.6.mpp"
curl -sL "$PATCH_URL" -o patches.mpp
# stock YouTube versi target: utama dari draft release "source" repo sendiri
# (cara RAMiK4/yt-morphe), fallback archive.org. Aset stock di draft release
# bisa berupa APK utuh bernama mengandung versi target, mis.
# com.google.android.youtube-21.51.370-all.apk (bila ada beberapa varian,
# yang terbesar/universal dipilih), atau potongan bernama stock.part-*
# (mis. stock.part-00, stock.part-01, ...) yang digabungkan berurutan
# menjadi APK utuh sebelum dipakai. Hasil gabungan diverifikasi SHA256-nya.
STOCK_SHA256="${STOCK_SHA256:-e1a6f4324d2ba6cdf60a21c3e0d0892f8eecce79a1549b351a3e1c88b546534e}"
download_stock() {
  set +x
  local from_draft=0
  if [ -n "${GH_TOKEN:-}" ] && command -v gh >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    local releases_json part_list asset_id
    releases_json=$(gh api "repos/GsmXteaM77/YouTube-GsmXteaM/releases?per_page=100" 2>/dev/null || true)
    if [ -n "$releases_json" ]; then
      # Potongan stock.part-* didahulukan: gabungkan berurutan nama.
      part_list=$(printf '%s' "$releases_json" | jq -r \
        '[.[] | select(.tag_name == "source") | .assets[]
          | select(.name | contains("stock.part-"))]
         | sort_by(.name)[] | "\(.id) \(.name)"' 2>/dev/null || true)
      if [ -n "$part_list" ]; then
        echo "stock $YT_VER dari potongan stock.part-* draft release source, menggabungkan..."
        rm -f stock.apk.tmp
        local part_id part_name ok=1
        while read -r part_id part_name; do
          [ -n "$part_id" ] || continue
          echo "  unduh $part_name"
          if ! gh api "repos/GsmXteaM77/YouTube-GsmXteaM/releases/assets/$part_id" \
              -H "Accept: application/octet-stream" >> stock.apk.tmp; then
            ok=0; break
          fi
        done <<EOF_PARTS
$part_list
EOF_PARTS
        if [ "$ok" = 1 ] && [ -s stock.apk.tmp ]; then
          mv stock.apk.tmp stock.apk
          from_draft=1
        else
          rm -f stock.apk.tmp
          echo "GAGAL: potongan stock.part-* tidak terunduh lengkap"
        fi
      else
        asset_id=$(printf '%s' "$releases_json" | jq -r \
          "[.[] | select(.tag_name == \"source\") | .assets[]
            | select(.name | contains(\"$YT_VER\")) | select(.name | endswith(\".apk\"))]
           | sort_by(.size) | last | .id // empty" 2>/dev/null || true)
        if [ -n "$asset_id" ]; then
          echo "stock $YT_VER dari draft release source repo sendiri"
          if gh api "repos/GsmXteaM77/YouTube-GsmXteaM/releases/assets/$asset_id" \
              -H "Accept: application/octet-stream" > stock.apk; then
            from_draft=1
          fi
        fi
      fi
    fi
  fi
  # Verifikasi SHA256 stock dari draft release untuk versi target ini.
  if [ "$from_draft" = 1 ] && [ "$YT_VER" = "21.51.370" ] && [ -s stock.apk ]; then
    local actual_sha
    actual_sha=$(sha256sum stock.apk | cut -d' ' -f1)
    if [ "$actual_sha" != "$STOCK_SHA256" ]; then
      echo "GAGAL: SHA256 stock $YT_VER tidak cocok"
      echo "  diharapkan: $STOCK_SHA256"
      echo "  didapat   : $actual_sha"
      set -x
      exit 1
    fi
    echo "SHA256 stock $YT_VER cocok: $actual_sha"
  fi
  set -x
  if [ ! -s stock.apk ] || ! unzip -tq stock.apk >/dev/null 2>&1; then
    echo "stock dari draft release source tidak tersedia, fallback archive.org"
    curl -sL "https://archive.org/download/jhc-apks/apks/com.google.android.youtube/com.google.android.youtube-${YT_VER}-all.apk" -o stock.apk || true
  fi
}
download_stock
unzip -tq stock.apk >/dev/null 2>&1 || { echo "GAGAL: stock YouTube tidak terunduh"; exit 1; }
if [ ! -s stock.apk ] || ! unzip -tq stock.apk >/dev/null 2>&1; then
  echo "stock $YT_VER tidak terunduh"; exit 1
fi
[ -f ks.keystore ] || keytool -genkeypair -keystore ks.keystore -storepass 123456789 -keypass 123456789 -alias gsmxteam -keyalg RSA -keysize 2048 -dname "CN=GsmXteaM" -validity 10000
patch() { java -jar cli.jar patch stock.apk -p patches.mpp --keystore=ks.keystore --keystore-password=123456789 --keystore-entry-alias=gsmxteam --keystore-entry-password=123456789 "$@"; }

run_checked() {
  local name="$1"; shift
  local log; log=$(mktemp)
  set +e
  "$@" 2>&1 | tee "$log"
  local rc=${PIPESTATUS[0]}
  set -e
  if [ "$rc" -ne 0 ]; then echo "GAGAL: $name exit $rc"; rm -f "$log"; exit "$rc"; fi
  if grep -q "Applying 0 patches" "$log" || ! grep -qE "Applying [1-9][0-9]* patches" "$log"; then
    echo "GAGAL: $name tidak menerapkan patch (Applying 0 patches), build dibatalkan sebelum rilis tertimpa"
    rm -f "$log"; exit 1
  fi
  grep -E "Applying [0-9]+ patches" "$log" | tail -1
  rm -f "$log"
}
run_checked "YouTube" patch -d "MicroG support" -d "GmsCore support" -d "Custom branding" --mount -o yt-universal.apk
cp yt-universal.apk yt-arm64.apk
# arm64: buang library arsitektur lain
zip -dq yt-arm64.apk 'lib/armeabi-v7a/*' 'lib/x86/*' 'lib/x86_64/*' || true
# Non-root: dibangun sendiri dari stock yang sama dengan modul, tanpa --mount
# dan MicroG/GmsCore support tetap aktif untuk login lewat Morphe MicroG
run_checked "YouTube non-root" patch -d "Custom branding" -o "../$OUT/YouTube-GsmXteaM-${YT_VER}-nonroot.apk"
pack() {
  rm -rf pkg && mkdir -p pkg/stock && cp -r ../module/. pkg/
  cp "$1" pkg/base.apk && cp stock.apk pkg/stock/base.apk
  printf 'PKG_NAME=com.google.android.youtube\nPKG_VER=%s\nMODULE_ARCH=%s\n' "$YT_VER" "$2" > pkg/config
  printf 'id=youtube-gsmxteam\nname=YouTube GsmXteaM\nversion=%s\nversionCode=%s\nauthor=GsmXteaM\ndescription=YouTube module by GsmXteaM\nupdateJson=https://raw.githubusercontent.com/GsmXteaM77/YouTube-GsmXteaM/update/update.json\n' "$YT_VER" "${VC:-$(date +%s)}" > pkg/module.prop
  (cd pkg && zip -9 -FSqr "../../$OUT/$3" .)
}
pack yt-arm64.apk arm64 "YouTube-GsmXteaM-${YT_VER}-module-arm64.zip"
pack yt-universal.apk "" "YouTube-GsmXteaM-${YT_VER}-module-universal.zip"

# YouTube Music: modul root + APK non-root, stock dari archive.org
curl -sL "https://archive.org/download/jhc-apks/apks/com.google.android.apps.youtube.music/com.google.android.apps.youtube.music-${YTM_VER}-arm64-v8a.apk" -o music-stock.apk
curl -sL "https://archive.org/download/jhc-apks/apks/com.google.android.apps.youtube.music/com.google.android.apps.youtube.music-${YTM_VER}-arm-v7a.apk" -o music-stock-arm.apk
if [ -s music-stock.apk ] && unzip -tq music-stock.apk >/dev/null 2>&1; then
  run_checked "Music" java -jar cli.jar patch music-stock.apk -p patches.mpp -d "Custom branding" --keystore=ks.keystore --keystore-password=123456789 --keystore-entry-alias=gsmxteam --keystore-entry-password=123456789 -d "MicroG support" -d "GmsCore support" --mount -o music-mount.apk
  run_checked "Music" java -jar cli.jar patch music-stock.apk -p patches.mpp -d "Custom branding" --keystore=ks.keystore --keystore-password=123456789 --keystore-entry-alias=gsmxteam --keystore-entry-password=123456789 -o "../$OUT/YouTube-Music-GsmXteaM-${YTM_VER}-nonroot.apk"
  rm -rf pkg && mkdir -p pkg/stock && cp -r ../module/. pkg/
  cp music-mount.apk pkg/base.apk && cp music-stock.apk pkg/stock/base.apk
  printf 'PKG_NAME=com.google.android.apps.youtube.music\nPKG_VER=%s\nMODULE_ARCH=arm64\n' "$YTM_VER" > pkg/config
  printf 'id=youtube-music-gsmxteam\nname=YouTube Music GsmXteaM\nversion=%s\nversionCode=%s\nauthor=GsmXteaM\ndescription=YouTube Music module by GsmXteaM\nupdateJson=https://raw.githubusercontent.com/GsmXteaM77/YouTube-GsmXteaM/update/update-music.json\n' "$YTM_VER" "${VC:-$(date +%s)}" > pkg/module.prop
  (cd pkg && zip -9 -FSqr "../../$OUT/YouTube-Music-GsmXteaM-${YTM_VER}-module-arm64.zip" .)

  # Music universal: gabung library arm ke hasil patch arm64
  if [ -s music-stock-arm.apk ] && unzip -tq music-stock-arm.apk >/dev/null 2>&1; then
    rm -rf musiclib && mkdir musiclib && (cd musiclib && unzip -qo ../music-stock-arm.apk 'lib/*' || true)
    cp music-mount.apk music-universal.apk
    if [ -d musiclib/lib ]; then (cd musiclib && zip -qr ../music-universal.apk lib) || true; fi
    rm -rf pkg && mkdir -p pkg/stock && cp -r ../module/. pkg/
    cp music-universal.apk pkg/base.apk && cp music-stock.apk pkg/stock/base.apk
    printf 'PKG_NAME=com.google.android.apps.youtube.music\nPKG_VER=%s\nMODULE_ARCH=\n' "$YTM_VER" > pkg/config
    printf 'id=youtube-music-gsmxteam\nname=YouTube Music GsmXteaM\nversion=%s\nversionCode=%s\nauthor=GsmXteaM\ndescription=YouTube Music module by GsmXteaM\nupdateJson=https://raw.githubusercontent.com/GsmXteaM77/YouTube-GsmXteaM/update/update-music.json\n' "$YTM_VER" "${VC:-$(date +%s)}" > pkg/module.prop
    (cd pkg && zip -9 -FSqr "../../$OUT/YouTube-Music-GsmXteaM-${YTM_VER}-module-universal.zip" .)
  fi
else
  echo "stock Music $YTM_VER tidak terunduh, dilewati"
fi
# Morphe MicroG terbaru untuk non-root (dulu MicroG RE)
# semua varian Morphe MicroG sama persis rilis aslinya
MG_TAG=$(curl -sI https://github.com/MorpheApp/morphe-microg/releases/latest | grep -i '^location:' | grep -oE '[^/[:space:]]+$' | tr -d '\r' || true)
[ -n "$MG_TAG" ] || MG_TAG=8.0.2
for f in "microg-${MG_TAG}.apk" "microg-${MG_TAG}-noicon.apk" "microg-${MG_TAG}-icon-arm64-v8a.apk" "microg-${MG_TAG}-icon-armeabi-v7a.apk" "microg-${MG_TAG}-noicon-arm64-v8a.apk" "microg-${MG_TAG}-noicon-armeabi-v7a.apk"; do
  curl -sL "https://github.com/MorpheApp/morphe-microg/releases/download/${MG_TAG}/$f" -o "../$OUT/$f" || echo "MicroG $f tidak terunduh"
done
ls -lh "../$OUT"
