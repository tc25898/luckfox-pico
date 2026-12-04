#!/bin/sh

SD_DEVICES="mmcblk1 mmcblk2"
DEV_NAME=""
MOUNT_PATH=""
UPDATE_PACKAGE=""
UPDATE_OTA_DIR_PATH=""
delay_time=""
input_file="$1"
input_path="$2"

# backyard-defense ota-ssh.sh leaves a verified package here; S15linkmount_recovery
# mounts /userdata. Other boards never create it and keep the SD card path.
OTA_DIR=/userdata/ota
ota_result() {
  [ "$input_path" = "$OTA_DIR" ] && echo "$(date) $*" > "$OTA_DIR/result"
  return 0
}
# Verify exactly the image files and writer extracted from this package.
# The manifest is unsigned: this checks corruption, not provenance.
verify_package() (
  cd "$1" || exit 1
  [ -s SHA256SUMS ] && [ -f RK_OTA_update.sh ] || exit 1
  set -- RK_OTA_update.sh
  for image in *.img *.img.gz; do
    [ ! -f "$image" ] || set -- "$@" "$image"
  done
  [ "$#" -gt 1 ] || exit 1
  actual=$(sha256sum "$@") || exit 1
  expected=$(sort SHA256SUMS) || exit 1
  [ "$(printf '%s\n' "$actual" | sort)" = "$expected" ]
)

unpack_package() {
  # Never let an interrupted extraction supply stale images or a manifest.
  rm -rf "$2" && mkdir -p "$2" && tar -xvf "$1" -C "$2"
}

if [ -z "$input_file" ] && [ -f "$OTA_DIR/update_ota.tar" ]; then
  input_file=$OTA_DIR/update_ota.tar
  input_path=$OTA_DIR
fi
# Recovery has no network; this log is the only record of what it did.
if [ -d "$OTA_DIR" ]; then
  exec >>"$OTA_DIR/recovery.log" 2>&1
  echo "=== recovery $(cat /proc/uptime) package=${input_file:-none}"
fi

sleep 1
echo "Ready to update."

# Use the specified update package in preference.
if [ -f "$input_file" ]; then
  UPDATE_PACKAGE=$(realpath $input_file)
  UPDATE_OTA_DIR_PATH=$(dirname $UPDATE_PACKAGE)/update
  [ -d "$input_path" ] && UPDATE_OTA_DIR_PATH="$input_path/update"

  echo "Update package: $UPDATE_PACKAGE"
  if ! unpack_package "$UPDATE_PACKAGE" "$UPDATE_OTA_DIR_PATH"; then
    echo "Error: Decompression failed, please check the update package(tar)."
    if [ "$input_path" = "$OTA_DIR" ]; then
      ota_result "failed: package could not be unpacked, nothing written"
      rm -rf $UPDATE_OTA_DIR_PATH
      sh /usr/bin/RK_OTA_erase_misc.sh && reboot
    fi
    exit 1
  fi

  if ! verify_package "$UPDATE_OTA_DIR_PATH"; then
    echo "Error: missing, incomplete or invalid checksums; no images written."
    ota_result "failed: missing, incomplete or invalid checksums; no images written"
    rm -rf $UPDATE_OTA_DIR_PATH
    sh /usr/bin/RK_OTA_erase_misc.sh && reboot
    exit 1
  fi

  sh $UPDATE_OTA_DIR_PATH/RK_OTA_update.sh
  if [ $? -eq 0 ]; then
    echo "Upgrade successfully."
    ota_result "ok"
    rm -rf $UPDATE_OTA_DIR_PATH
    [ "$input_path" = "$OTA_DIR" ] && rm -f "$UPDATE_PACKAGE" "$OTA_DIR/attempts"
    reboot
    return
  else
    echo "Error: Upgrade failed, please check the partition."
    rm -rf $UPDATE_OTA_DIR_PATH
    if [ "$input_path" = "$OTA_DIR" ]; then
      # misc still requests recovery, so the next boot retries; give up after
      # three failed writes instead of looping.
      attempts=$(( $(cat "$OTA_DIR/attempts" 2>/dev/null || echo 0) + 1 ))
      echo $attempts > "$OTA_DIR/attempts"
      ota_result "failed: write error, attempt $attempts"
      [ $attempts -lt 3 ] || sh /usr/bin/RK_OTA_erase_misc.sh
      reboot
    fi
    exit 1
  fi
else
  echo "Warning: Update package ($1) was not found, checking SD card..."
fi

# Check SD card when not input update package path.
for DEV_NAME in $SD_DEVICES
do
  echo "************** DEV_NAME=$DEV_NAME **************"
  delay_time=1
  mount | grep -i "$DEV_NAME"
  if [ $? -eq 0 ]; then
    MOUNT_PATH=`mount | grep -i "$DEV_NAME" | awk '{printf $3}'`
    echo "SDcard is already mounted in $MOUNT_PATH"
  else
    MOUNT_PATH=/mnt/sdcard
  fi

  while [ $delay_time -le 5 ]
  do
    usleep 200000
    dev=$(ls /dev/$DEV_NAME*)
    if [ -n "$dev" ]; then
      echo Find the device: $dev
      break 2
    fi
    echo "Find $DEV_NAME failed $delay_time times"
    delay_time=$(($delay_time+1))
  done
done

if [ -z "$dev" ]; then
  echo "Error: Not found device, skipping upgrade."
  sh /usr/bin/RK_OTA_erase_misc.sh
  [ $? -eq 0 ] && reboot
  exit 1
fi

mkdir -p $MOUNT_PATH
UPDATE_OTA_DIR_PATH=$MOUNT_PATH/update
UPDATE_PACKAGE=$MOUNT_PATH/update_ota.tar

for SD_DEV in $dev
do
  echo "************** SD_DEV=$SD_DEV **************"
  if mount -t vfat $SD_DEV $MOUNT_PATH ; then
    if [ -f $UPDATE_PACKAGE ]; then
      echo "Update package: $UPDATE_PACKAGE"
      if ! unpack_package "$UPDATE_PACKAGE" "$UPDATE_OTA_DIR_PATH" ||
         ! verify_package "$UPDATE_OTA_DIR_PATH"; then
        echo "Error: unpack or checksum verification failed; no images written."
        rm -rf "$UPDATE_OTA_DIR_PATH"
        sh /usr/bin/RK_OTA_erase_misc.sh && reboot
        exit 1
      fi

      sh $UPDATE_OTA_DIR_PATH/RK_OTA_update.sh
      if [ $? -eq 0 ]; then
        echo "Upgrade successfully."
        rm -rf $UPDATE_OTA_DIR_PATH
        reboot
        return
      else
        echo "Error: Upgrade failed, please check the partition."
        rm -rf $UPDATE_OTA_DIR_PATH
        exit 1
      fi
    else
      echo "Warning: Not found update package: $UPDATE_PACKAGE"
    fi
    umount $MOUNT_PATH
  fi
done

echo "Recovery upgrade failed, skipping."
sh /usr/bin/RK_OTA_erase_misc.sh
[ $? -eq 0 ] && reboot
exit 1
