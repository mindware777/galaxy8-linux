#!/bin/sh
# Write a boot image to the phone's BOOT partition from the running Debian,
# without Download mode, then verify it and (optionally) reboot.
#   sh tools/flash-boot-ssh.sh out/images/boot-rc6.img [--reboot]
# After a reboot the USB gadget needs a cable replug (docs 5b).
# Keep the previous image: if the new one does not boot, Download mode +
# heimdall flash --BOOT <previous> is the way back.
set -e
IMG=$1
[ -f "$IMG" ] || { echo "usage: $0 <boot.img> [--reboot]"; exit 1; }
S="ssh -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes root@172.16.42.1"
SZ=$(stat -c %s "$IMG")
SUM=$(sha256sum "$IMG" | cut -d' ' -f1)
$S 'P=; for u in /sys/class/block/sd*/uevent; do grep -qx PARTNAME=BOOT $u && { d=${u%/uevent}; P=/dev/${d##*/}; }; done
    [ -n "$P" ] || { echo "no BOOT partition" >&2; exit 1; }
    [ $(( $(cat /sys/class/block/${P#/dev/}/size) * 512 )) -ge '"$SZ"' ] || { echo "image larger than $P" >&2; exit 1; }
    cat > /root/boot-new.img
    [ "$(sha256sum /root/boot-new.img | cut -d" " -f1)" = '"$SUM"' ] || { echo "transfer checksum mismatch" >&2; exit 1; }
    dd if=/root/boot-new.img of=$P bs=1M conv=fsync status=none; sync
    echo 3 > /proc/sys/vm/drop_caches
    [ "$(head -c '"$SZ"' $P | sha256sum | cut -d" " -f1)" = '"$SUM"' ] || { echo "readback mismatch on $P" >&2; exit 1; }
    echo "BOOT ($P) = '"$(basename "$IMG")"' ('"$SUM"')"' < "$IMG"
[ "$2" = --reboot ] && $S 'systemctl reboot' || true
