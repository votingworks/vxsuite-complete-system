#!/usr/bin/env bash

set -euo pipefail

echo "Let's copy the logs to a USB stick."

# check for USB stick
shopt -s nullglob
USB_PARTITIONS=(/dev/disk/by-id/usb*part*)
shopt -u nullglob

# If no devices
if [ ${#USB_PARTITIONS[@]} -eq 0 ]
then
    echo "No USB drives plugged in."
    exit 0
fi

if [ ${#USB_PARTITIONS[@]} -gt 1 ]
then
    echo "More than one USB drive partition found. Plug in a single USB drive with a single partition."
    exit 1
fi

DEVICE=$( readlink -f "${USB_PARTITIONS[0]}" )

# mount if needed
MOUNTPOINT=$( lsblk -n "${DEVICE}" | awk '{ print $7 }' )
if [ -z "$MOUNTPOINT" ]
then
    echo "USB drive not mounted, mounting now..."
    MOUNTPOINT="/media/vx/usb-drive"
    sudo /vx/code/app-scripts/mount-usb.sh "$DEVICE"
fi

# create a directory
DIRECTORY="$MOUNTPOINT/logs-$( date +%Y%m%d-%H%M%S )"
mkdir -p "$DIRECTORY"

# copy logs
cp -r /var/log/votingworks/syslog* "$DIRECTORY"
cp -r /var/log/votingworks/auth.log* "$DIRECTORY"
cp -r /var/log/votingworks/vx-logs.log* "$DIRECTORY"

# unmount the USB stick to make sure it's all written to disk
echo "Saving logs to USB drive..."
sync
if [[ $MOUNTPOINT == "/media/vx/usb-drive" ]]; then
    sudo /vx/code/app-scripts/unmount-usb.sh
fi

echo "All done. You may remove the USB drive."
echo "Type Enter to continue."
read -r
