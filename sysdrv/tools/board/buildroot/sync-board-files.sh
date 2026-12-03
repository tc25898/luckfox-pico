#!/bin/sh
# Keeps an existing Buildroot tree in step with the SDK's board files.
#   sync-board-files.sh copy  BUILDROOT_TREE
#       Copy defconfigs, the BusyBox config and package patches. Patches an
#       earlier run copied are removed first, so a patch dropped from the SDK
#       is not applied again.
#   sync-board-files.sh clean BUILDROOT_TREE MAKE_ARGS...
#       Buildroot does not rebuild a built package whose patches or BusyBox
#       config changed: run <pkg>-dirclean for those packages.
set -eu
board=$(cd "$(dirname "$0")" && pwd)
mode=$1
tree=$2
shift 2
cd "$tree"

# package directory in Buildroot -> SDK patch directory
patch_dirs="busybox:busybox_patch bluez5_utils:hcitool_patch mpv:mpv_patch"

case $mode in
copy)
    if [ -f .sdk-copied-patches ]; then
        while read -r copied; do rm -f "$copied"; done < .sdk-copied-patches
    fi
    cp "$board/luckfox_pico_defconfig" "$board/luckfox_pico_w_defconfig" configs/
    cp "$board/busybox.config" package/busybox/
    : > .sdk-copied-patches
    for entry in $patch_dirs; do
        pkg=${entry%%:*}
        for patch in "$board/${entry#*:}"/*.patch; do
            [ -f "$patch" ] || continue
            cp "$patch" "package/$pkg/"
            echo "package/$pkg/${patch##*/}" >> .sdk-copied-patches
        done
    done
    ;;
clean)
    for entry in $patch_dirs; do
        pkg=${entry%%:*}
        extra=
        [ "$pkg" != busybox ] || extra=package/busybox/busybox.config
        inputs=$(cat package/"$pkg"/*.patch $extra 2>/dev/null | sha256sum)
        if [ "$inputs" != "$(cat ".sdk-inputs-$pkg" 2>/dev/null)" ]; then
            make "$@" "$pkg-dirclean"
            echo "$inputs" > ".sdk-inputs-$pkg"
        fi
    done
    ;;
*)
    echo "usage: $0 copy|clean BUILDROOT_TREE [MAKE_ARGS...]" >&2
    exit 2
    ;;
esac
