#!/usr/bin/env bash
# pack vendor_boot, dtbo and vendor_dlkm for sky on android 17 qpr2
set -euo pipefail
WORK="$1"; DIST="$2"; MOD_DIR="$3"; TOOLS="$4"
HERE="$(cd "$(dirname "$0")" && pwd)"; OUT="${DIST}/sky"; W="${WORK}/pack_sky"
command -v mkfs.erofs >/dev/null || sudo apt-get install -y -qq --no-install-recommends erofs-utils
rm -rf "${W}" "${OUT}"; mkdir -p "${W}/vr/lib" "${W}/dl/lib/modules" "${W}/dl/etc" "${W}/dep/lib/modules/0.0" "${OUT}"

# vendor_boot
tar -C "${W}/vr" --no-same-owner -xJf "${HERE}/config/sky_ramdisk.tar.xz"
cp -a "${DIST}/in_tree_modules" "${W}/vr/lib/modules"
GUARD="${WORK}/guard/sky_guard.ko"
VM="${W}/vr/lib/modules"
cp "${GUARD}" "${VM}/"
sed -i "1i sky_guard.ko" "${VM}/modules.load"
GDEP="$(modinfo -F depends "${GUARD}" | tr ',' '\n' | sed '/^$/d; s#^#/lib/modules/#; s#$#.ko#' | tr '\n' ' ')"
echo "/lib/modules/sky_guard.ko: ${GDEP}" >> "${VM}/modules.dep"
echo "guard depends: ${GDEP}"
cp "${W}/vr/lib/modules/modules.load" "${W}/vr/lib/modules/modules.load.recovery"
chmod 755 "${W}/vr"
(cd "${W}/vr" && { echo .; find lib | LC_ALL=C sort; find system | LC_ALL=C sort; } |
  cpio -o -H newc -R 0:0 --quiet | lz4 -l -12 -c > "${W}/vendor_ramdisk00")
CMD="bootconfig printk.devkmsg=on fw_devlink=permissive panic=10 bringup_usb_diag qcom_apps_smmu_mode=10 initcall_blacklist=simpledrm_platform_driver_init deferred_probe_timeout=60 log_buf_len=4M"
python3 "${TOOLS}/mkbootimg/mkbootimg.py" --header_version 4 --pagesize 0x1000 --base 0 \
  --kernel_offset 0x8000 --ramdisk_offset 0x1000000 --tags_offset 0x100 --dtb_offset 0x1f00000 \
  --vendor_cmdline "${CMD}" --dtb "${DIST}/dtb" --vendor_bootconfig "${HERE}/config/sky_bootconfig" \
  --ramdisk_type 1 --ramdisk_name '' --vendor_ramdisk_fragment "${W}/vendor_ramdisk00" \
  --vendor_boot "${OUT}/vendor_boot.img"
cp "${DIST}/dtbo.img" "${OUT}/dtbo.img"

# vendor_dlkm
DL="${W}/dl/lib/modules"
EXTRA=(qfprom-sys qcom_adsp_boot qti_pmic_glink qti_battery_charger
  qcom_sysmon msm_sharedmem ath10k_snoc rfkill leds-qpnp-vibrator-ldo)
OOT=(hardware_info xiaomi_touch_notifier xiaomi_usb_touch_notifier xiaomi_headset_touch_notifier xiaomi_panel_notifier
  sync_fence ocp2131_bias ktd3136_bl xiaomi_touch msm_kgsl msm_drm nvt_36672c fts_8720)
cp "${DIST}"/in_tree_modules/*.ko "${DIST}"/oot_display/*.ko "${DIST}/msm_kgsl.ko" "${DL}/"
cp "${WORK}"/extra_oot/*.ko "${DL}/"
for m in "${EXTRA[@]}"; do
  ko="$(find "${MOD_DIR}" -name "${m}.ko" | head -n 1)"
  [ -n "${ko}" ] || { echo "ERROR: ${m}.ko was not built" >&2; exit 1; }
  cp "${ko}" "${DL}/"
  # and everything it depends on
  for d in $(grep -E "(^|/)${m}\.ko:" "${MOD_DIR}/modules.dep" | cut -d: -f2); do
    [ -f "${DL}/$(basename "${d}")" ] || cp "${MOD_DIR}/${d}" "${DL}/"
  done
done
cp "${DL}"/*.ko "${W}/dep/lib/modules/0.0/"
depmod -b "${W}/dep" 0.0
sed -E 's#(^| )([^ :/]+\.ko)#\1/vendor_dlkm/lib/modules/\2#g' "${W}/dep/lib/modules/0.0/modules.dep" > "${DL}/modules.dep"
cp "${W}"/dep/lib/modules/0.0/modules.{alias,softdep} "${DL}/"
cp "${HERE}/config/modules.blocklist" "${DL}/"
{ cat "${DIST}/in_tree_modules/modules.load"; printf '%s.ko\n' "${EXTRA[@]}" "${OOT[@]}"; (cd "${WORK}/extra_oot" && ls -- *.ko); } > "${DL}/modules.load"
# bring-up only: usb adb without the gadget hal, audio hal without a sound card
printf 'vendor.usb.use_gadget_hal=0\npersist.sys.usb.config=adb\n' > "${W}/dl/etc/build.prop"
[ -f "${WORK}/extra_oot/machine_dlkm.ko" ] || echo 'vendor.audio.hal.stubmode=1' >> "${W}/dl/etc/build.prop"
find "${W}/dl" -type d -exec chmod 755 {} +; find "${W}/dl" -type f -exec chmod 644 {} +
echo '/(.*)? u:object_r:vendor_file:s0' > "${W}/fc"
mkfs.erofs -zlz4hc --all-root --file-contexts="${W}/fc" "${OUT}/vendor_dlkm.img" "${W}/dl"

# checks
fsck.erofs "${OUT}/vendor_dlkm.img"
while read -r k; do [ -f "${DL}/${k}" ] || { echo "ERROR: missing ${k}" >&2; exit 1; }; done < "${DL}/modules.load"
find "${DL}" "${W}/vr" -name '*.ko' -print0 | xargs -0 modinfo -F vermagic | sort | uniq -c
for m in socinfo nvmem_qcom-spmi-sdam qcom-reboot-reason qcom_q6v5_pas; do
  grep -qx "${m}.ko" "${W}/vr/lib/modules/modules.load" || { echo "ERROR: ${m} is not in vendor_boot" >&2; exit 1; }
done
cp "${DIST}/Image" "${OUT}/Image"
(cd "${OUT}" && sha256sum * > SHA256SUMS && ls -l)
