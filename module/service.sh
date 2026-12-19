#!/system/bin/sh
MODDIR="$(dirname "$(readlink -f "$0")")"
export MODDIR
. "$MODDIR/utils.sh"

run() {
	until [ "$(getprop sys.boot_completed)" = 1 ]; do sleep 1; done
	until [ -d "/sdcard/Android" ]; do sleep 1; done

	while
		BASEPATH=$(get_basepath)
		SVCL=$?
		[ $SVCL = 20 ]
	do sleep 2; done

	if [ $SVCL != 0 ]; then
		ch_desc_err "App not installed: '$BASEPATH'. If this was unexpected, consider using rvmm-zygisk-mount."
		return
	fi
	sleep 4

	# Fix GsmXteaM: update stock bisa hilang/rusak (folder deleted)
	# setelah soft reboot. Lepas mount lama, bersihkan, pasang ulang
	# stock dari modul, ekstrak lib, lalu mount.
	umount_all
	VERSION=$(get_app_version)
	case "$BASEPATH" in *deleted*) BROKEN=1;; *) BROKEN=0;; esac
	if { [ "$VERSION" != "$PKG_VER" ] || [ "$BROKEN" = 1 ]; } && [ -f "$MODDIR/stock/base.apk" ]; then
		settings put global verifier_verify_adb_installs 0
		settings put global package_verifier_enable 0
		pm uninstall-system-updates "$PKG_NAME" >/dev/null 2>&1
		pm install -r -i com.android.vending "$MODDIR/stock/base.apk" >/dev/null 2>&1
		BASEPATH=$(get_basepath)
		if [ -n "$BASEPATH" ]; then
			mkdir -p "$BASEPATH/lib/arm64"
			unzip -o -j "$MODDIR/stock/base.apk" "lib/arm64-v8a/*" -d "$BASEPATH/lib/arm64" >/dev/null 2>&1
			set_perm_recursive "$BASEPATH/lib" 1000 1000 755 755 u:object_r:apk_data_file:s0 2>/dev/null
		fi
	fi

	mount_rv "$BASEPATH"
}

if [ -d "/data/adb/modules/rvmm-zygisk-mount/" ] && [ ! -f "/data/adb/modules/rvmm-zygisk-mount/disable" ]; then
	ch_desc "✅ Mounting is being handled by rvmm-zygisk-mount"
elif [ ! -f "$MODDIR/disabled_by_action" ]; then
	run
fi
