#!/usr/bin/env bash
set -euo pipefail

# ========= CONFIG =========
DISK="/dev/nvme0n1" # CHANGE THIS (e.g. /dev/sda)
HOSTNAME="arch"
USERNAME="ruohao"
TIMEZONE="America/Toronto"
LOCALE="en_US.UTF-8"

# Packages to install into new system (base + network + boot + tooling)
BASE_PKGS=(base linux linux-firmware sudo networkmanager grub efibootmgr nvim git)

# ========= SAFETY =========
if [[ $EUID -ne 0 ]]; then
	echo "Run as root."
	exit 1
fi

if lsblk -nrpo NAME,MOUNTPOINT "$DISK" | awk 'NF==2 {exit 0} END{exit 1}'; then
	echo "Refusing: $DISK has mounted partitions."
	exit 1
fi

echo "!!! ABOUT TO WIPE: $DISK"
lsblk -o NAME,SIZE,TYPE,MOUNTPOINT "$DISK" || true
read -rp "Type WIPE to continue: " ans
[[ "$ans" == "WIPE" ]] || exit 1

# ========= PREP =========
timedatectl set-ntp true

# ========= PARTITION (UEFI/GPT) =========
# 1: EFI 1GiB, 2: ROOT rest
wipefs -af "$DISK"
sgdisk -Z "$DISK"
sgdisk -n 1:0:+2G -t 1:ef00 -c 1:"EFI" "$DISK"
sgdisk -n 2:0:+1G -t 2:8200 -c 2:"SWAP" "$DISK"
sgdisk -n 3:0:+512G -t 3:8300 -c 3:"ROOT" "$DISK"
sgdisk -n 4:0:0 -t 4:8300 -c 4:"HOME" "$DISK"
partprobe "$DISK"
udevadm settle

part() {
	local disk="$1" num="$2"
	if [[ "$disk" =~ (nvme|mmcblk|loop) ]]; then
		echo "${disk}p${num}"
	else
		echo "${disk}${num}"
	fi
}
EFI_PART="$(part "$DISK" 1)"
SWAP_PART="$(part "$DISK" 2)"
ROOT_PART="$(part "$DISK" 3)"
HOME_PART="$(part "$DISK" 4)"

# ========= FORMAT =========
mkfs.fat -F32 "$EFI_PART"
mkswap "$SWAP_PART"
mkfs.ext4 -F "$ROOT_PART"
mkfs.ext4 -F "$HOME_PART"

# ========= MOUNT =========
mount "$ROOT_PART" /mnt
swapon "$SWAP_PART"
mount "$HOME_PART" /mnt/home --mkdir
mount "$EFI_PART" /mnt/boot/efi --mkdir

# ========= PACSTRAP =========
pacman -Sy --noconfirm archlinux-keyring
pacstrap -K /mnt "${BASE_PKGS[@]}"

genfstab -U /mnt >>/mnt/etc/fstab

# ========= DROP CHROOT SCRIPT =========
cat >/mnt/root/postinstall.sh <<EOF
#!/usr/bin/env bash
set -euo pipefail

ln -sf /usr/share/zoneinfo/${TIMEZONE} /etc/localtime
hwclock --systohc

sed -i "s/^#\(${LOCALE} UTF-8\)/\1/" /etc/locale.gen
grep -q "^${LOCALE} UTF-8" /etc/locale.gen || echo "${LOCALE} UTF-8" >> /etc/locale.gen
locale-gen
echo "LANG=${LOCALE}" > /etc/locale.conf

echo "${HOSTNAME}" > /etc/hostname
cat > /etc/hosts <<HOSTS
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${HOSTNAME}.localdomain ${HOSTNAME}
HOSTS

# Network
systemctl enable NetworkManager
systemctl enable systemd-resolved
ln -sf /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf

# Users + sudoers (drop-in only)
useradd -m -G wheel -s /bin/bash ${USERNAME}

install -d -m 0750 /etc/sudoers.d
cat > /etc/sudoers.d/10-wheel <<'SUDOERS'
%wheel ALL=(ALL:ALL) ALL
SUDOERS
chmod 0440 /etc/sudoers.d/10-wheel
visudo -cf /etc/sudoers.d/10-wheel

echo "Set root password:"
passwd
echo "Set ${USERNAME} password:"
passwd ${USERNAME}


cpu_vendor="$(awk -F: '/vendor_id/ {gsub(/^[ \t]+/,"",$2); print $2; exit}' /proc/cpuinfo || true)"

case "$cpu_vendor" in
  GenuineIntel) pacman -S --noconfirm --needed intel-ucode ;;
  AuthenticAMD) pacman -S --noconfirm --needed amd-ucode ;;
  *) echo "Unknown CPU vendor, skipping ucode" ;;
esac

pacman -S --noconfirm --needed pciutils

# Bootloader (UEFI GRUB)
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=GRUB
grub-mkconfig -o /boot/grub/grub.cfg

echo "Postinstall done."
EOF

chmod +x /mnt/root/postinstall.sh

# ========= CHROOT =========
arch-chroot /mnt /root/postinstall.sh

echo "All done. You can reboot."
