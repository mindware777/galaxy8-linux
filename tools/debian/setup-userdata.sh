#!/bin/sh
# Run ON THE PHONE in the initramfs (busybox), after the Debian cloud rootfs
# image has been written to USERDATA. Turns it into a root the initramfs
# switches to: fstab, marker, USB network, ssh, hostname.
#   [ROOTPW=...] sh setup-userdata.sh [authorized_keys-file]
set -e
P=
for u in /sys/class/block/sd*/uevent; do
	grep -qx PARTNAME=USERDATA "$u" && { d=${u%/uevent}; P=/dev/${d##*/}; }
done
[ -n "$P" ] || { echo "no USERDATA partition"; exit 1; }
R=/newroot
mount -t ext4 "$P" $R
trap 'sync; umount $R' EXIT
[ -e $R/usr/lib/systemd/systemd ] || { echo "$P does not look like the Debian image"; exit 1; }

# Root by label; systemd-growfs grows it to the whole USERDATA on boot.
printf 'LABEL=debian-root\t/\text4\tdefaults,noatime,errors=remount-ro,x-systemd.growfs\t0\t1\n' > $R/etc/fstab
# The initramfs only boots a UFS root that carries this marker.
echo "installed $(date -Iseconds 2>/dev/null || date) by tools/debian/setup-userdata.sh" > $R/etc/s8-ufs-root

# No cloud datasource here.
touch $R/etc/cloud/cloud-init.disabled
rm -f $R/etc/systemd/system/multi-user.target.wants/unattended-upgrades.service

echo dreamlte > $R/etc/hostname
printf '127.0.0.1\tlocalhost\n127.0.1.1\tdreamlte\n::1\tlocalhost ip6-localhost ip6-loopback\n' > $R/etc/hosts

# usb0 (NCM gadget, bound by the initramfs and kept across switch_root):
# same address and DHCP lease for the host as the initramfs.
mkdir -p $R/etc/systemd/network
cat > $R/etc/systemd/network/50-usb0.network <<'EOF'
[Match]
Name=usb0

[Network]
Address=172.16.42.1/24
DHCPServer=yes
ConfigureWithoutCarrier=yes

[DHCPServer]
PoolOffset=2
PoolSize=1
EmitDNS=no
EmitRouter=no
EOF

# ssh: the cloud image ships without host keys (cloud-init made them).
mkdir -p $R/etc/systemd/system/ssh.service.d
printf '[Service]\nExecStartPre=\nExecStartPre=/usr/bin/ssh-keygen -A\nExecStartPre=/usr/sbin/sshd -t\n' \
	> $R/etc/systemd/system/ssh.service.d/hostkeys.conf
if [ -n "$1" ] && [ -f "$1" ]; then
	mkdir -p $R/root/.ssh
	cat "$1" > $R/root/.ssh/authorized_keys
	chmod 700 $R/root/.ssh
	chmod 600 $R/root/.ssh/authorized_keys
fi

# Console login on the panel (tty1): root password only if ROOTPW is given
# (ROOTPW=... sh setup-userdata.sh ...); otherwise root stays key-only.
if [ -n "$ROOTPW" ]; then
	echo "root:$ROOTPW" | chroot $R /usr/sbin/chpasswd
fi

echo "USERDATA ($P) set up as Debian root:"
cat $R/etc/fstab
