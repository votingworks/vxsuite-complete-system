#!/bin/bash

# /vx/ui --> home directory for the vx-ui user (rw with symlink for ro files)
# /vx/services --> home directory for the vx-services user (rw with symlink for ro files)
# /vx/vendor --> home directory for the vx-vendor user (rw with symlink for ro files)
# /vx/code --> all the executable code (ro)
# /vx/data --> all the scans and sqlite database for services
# /vx/config --> machine configuration that spans all the users.

set -euo pipefail

export PATH=${PATH}:/sbin/

# Non-interactive support: each interactive prompt below can be answered via
# a command line argument instead, for automated builds.
VX_MACHINE_TYPE=""
VX_IS_QA_IMAGE=""
VX_IS_RELEASE_IMAGE=""
VX_VENDOR_PASSWORD=""
VX_SKIP_SCHEDULED_REBOOT=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --machine-type)          VX_MACHINE_TYPE="$2"; shift 2 ;;
        --qa-image)              VX_IS_QA_IMAGE="y"; shift ;;
        --prod-image)            VX_IS_QA_IMAGE="n"; shift ;;
        --release-image)         VX_IS_RELEASE_IMAGE="y"; shift ;;
        --vendor-password)       VX_VENDOR_PASSWORD="$2"; shift 2 ;;
        --skip-scheduled-reboot) VX_SKIP_SCHEDULED_REBOOT=1; shift ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done
# A scripted prod image (--prod-image) that didn't pass --release-image
# defaults to non-release; interactive runs still get the prompt.
if [[ "${VX_IS_QA_IMAGE}" == "n" && -z "${VX_IS_RELEASE_IMAGE}" ]]; then
    VX_IS_RELEASE_IMAGE="n"
fi

# which kind of machine are we setting up?
echo "Welcome to VxSuite. THIS IS A DESTRUCTIVE SCRIPT. Ctrl-C right now if you don't know for sure what you're doing."
echo "Which machine are we building today?"

CHOICES=('')
MODEL_NAMES=('')

echo
echo "${#CHOICES[@]}. VxAdmin"
CHOICES+=('admin')
MODEL_NAMES+=('VxAdmin')

echo "${#CHOICES[@]}. VxCentralScan"
CHOICES+=('central-scan')
MODEL_NAMES+=('VxCentralScan')

echo "${#CHOICES[@]}. VxMark"
CHOICES+=('mark')
MODEL_NAMES+=('VxMark')

echo "${#CHOICES[@]}. VxMarkScan"
CHOICES+=('mark-scan')
MODEL_NAMES+=('VxMarkScan')

echo "${#CHOICES[@]}. VxPrint"
CHOICES+=('print')
MODEL_NAMES+=('VxPrint')

echo "${#CHOICES[@]}. VxScan"
CHOICES+=('scan')
MODEL_NAMES+=('VxScan')

echo
if [[ -n "${VX_MACHINE_TYPE}" ]]; then
    CHOICE_INDEX=0
    for i in "${!CHOICES[@]}"; do
        if [[ "${CHOICES[$i]}" == "${VX_MACHINE_TYPE}" ]]; then
            CHOICE_INDEX=$i
        fi
    done
    echo "Machine type set via --machine-type: ${VX_MACHINE_TYPE}"
else
    read -p "Select machine: " CHOICE_INDEX
fi

if [ "${CHOICE_INDEX}" -ge "${#CHOICES[@]}" ] || [ "${CHOICE_INDEX}" -lt 1 ]
then
    echo "You need to select a valid machine type."
    exit 1
fi

CHOICE=${CHOICES[$CHOICE_INDEX]}
MODEL_NAME=${MODEL_NAMES[$CHOICE_INDEX]}

echo "Excellent, let's set up ${CHOICE}."

echo
if [[ -n "${VX_IS_QA_IMAGE}" ]]; then
    qa_image_flag="${VX_IS_QA_IMAGE}"
    echo "QA image flag set via --qa-image/--prod-image: ${VX_IS_QA_IMAGE}"
else
    read -p "Is this image for QA, where you want sudo privileges, terminal access via TTY2, and the ability to record screengrabs? [y/N] " qa_image_flag
fi

IS_RELEASE_IMAGE=0
if [[ $qa_image_flag == 'y' || $qa_image_flag == 'Y' ]]; then
    IS_QA_IMAGE=1
    VENDOR_PASSWORD='insecure'
    echo "OK, creating a QA image with sudo privileges for the vx-vendor user and terminal access via TTY2."
    echo "Using password insecure for the vx-vendor user."
else
    IS_QA_IMAGE=0
    echo "Ok, creating a production image. No sudo privileges for anyone!"
    echo
    if [[ -n "${VX_IS_RELEASE_IMAGE}" ]]; then
        release_image_flag="${VX_IS_RELEASE_IMAGE}"
        confirm_release_image_flag="${VX_IS_RELEASE_IMAGE}"
        echo "Release image flag set via --release-image: ${VX_IS_RELEASE_IMAGE}"
    else
        read -p "Is this additionally an official release image? [y/N] " release_image_flag
    fi
    if [[ "${release_image_flag}" == 'y' || "${release_image_flag}" == 'Y' ]]; then
        [[ -n "${VX_IS_RELEASE_IMAGE}" ]] || read -p "Are you sure? [y/N] " confirm_release_image_flag
        if [[ "${confirm_release_image_flag}" == 'y' || "${confirm_release_image_flag}" == 'Y' ]]; then
            IS_RELEASE_IMAGE=1
            VERSION="$(< VERSION)"
            echo "OK, will set the displayed code version to: ${VERSION}"
        else
            echo "OK, not an official release image."
        fi
    else
        echo "OK, not an official release image."
    fi
    echo
    echo "Next, we need to set a password for the vx-vendor user."
    if [[ -n "${VX_VENDOR_PASSWORD}" ]]; then
        VENDOR_PASSWORD="${VX_VENDOR_PASSWORD}"
        echo "vx-vendor password set via --vendor-password."
    fi
    while [[ -z "${VX_VENDOR_PASSWORD}" ]]; do
        read -s -p "Set vx-vendor password: " VENDOR_PASSWORD
        echo
        read -s -p "Confirm vx-vendor password: " CONFIRM_PASSWORD
        echo
        if [[ "${VENDOR_PASSWORD}" = "${CONFIRM_PASSWORD}" ]]
        then
            echo "Password confirmed."
            break
        else
            echo "Passwords do not match, try again."
        fi
    done
fi

echo
echo "The script will take it from here and set up the machine."
echo

# Disable terminal access via TTY2 for production images
if [[ "${IS_QA_IMAGE}" == 0 ]]
then
    sudo cp config/11-disable-tty.conf /etc/X11/xorg.conf.d/
fi

sudo chown :lpadmin /sbin/lpinfo

sudo ln -sf /var/vx/data /vx/data

### set up CUPS to read/write all config out of /var to be compatible with read-only root filesystem

# copy existing cups config structure to new /var location
sudo mkdir -p /var/etc
sudo cp -rp /etc/cups /var/etc/
sudo rm -rf /etc/cups

# set up cups config files that internally include appropriate paths with /var
sudo cp config/cupsd.conf /var/etc/cups/
sudo cp config/cups-files.conf /var/etc/cups/

# modify cups systemd service to read config files from /var
sudo cp config/cups.service /usr/lib/systemd/system/

# modified apparmor profiles to allow cups to access config files in /var
sudo cp config/apparmor.d/usr.sbin.cupsd /etc/apparmor.d/

# copy any modprobe configs we might use
sudo cp config/modprobe.d/10-i915.conf /etc/modprobe.d/
sudo cp config/modprobe.d/50-bluetooth.conf /etc/modprobe.d/
if [ "${CHOICE}" != "mark-scan" ] # Likely safe for VxMarkScan but I don't have hardware to test
then
    sudo cp config/modprobe.d/60-usblp.conf /etc/modprobe.d/
fi

# On non-vsap systems, there can be varying levels of screen flickering
# depending on the system components. To fix it, we use an xorg config
# that switches the acceleration method to uxa instead of sna
# Note: The logic below is not an ideal long-term solution since it's 
# possible a future mark or mark-scan system would also have this issue.
# As of now (202402725), we use VSAP units that do not exhibit flickering
# and applying this change can not be used on them without causing other
# undesireable graphical behaviors. Longer term, it would be better to 
# detect during initial boot whether to apply this xorg config.
if [ "${CHOICE}" != "mark" ] && [ "${CHOICE}" != "mark-scan" ]
then
    sudo cp config/10-intel-xorg.conf /etc/X11/xorg.conf.d/10-intel.conf
fi

# VxMark screen is rotated 90 degrees via .xinitrc
# This requires changing the coordinate transformation matrix so touch events
# are accurately mapped to the rotated screen
# To survive ESD events, that transformation is now handled via an xorg config
# rather than the .xinitrc config (which is only sourced at boot / X restart)
if [ "${CHOICE}" == "mark" ]
then
    sudo cp config/10-vxmark-transform-matrix.conf /etc/X11/xorg.conf.d/10-vxmark-transform-matrix.conf
fi

if [ "${CHOICE}" == "mark-scan" ]
then
    # uinput module must be loaded explicitly
    sudo sh -c 'echo "uinput" >> /etc/modules-load.d/modules.conf'
fi

if [ "${CHOICE}" == "mark" ]
then
    sudo cp config/65-honeywell-barcode-reader.rules /etc/udev/rules.d/
fi

if [ "${CHOICE}" == "print" ]
then
    sudo cp config/70-cino-s680-plugdev-usb.rules /etc/udev/rules.d/
    sudo cp config/99-cino-s680-dialout-tty.rules /etc/udev/rules.d/
fi

echo "Setting up the code"
pushd /home/vx/code/vxsuite
sudo rsync -avz build/${CHOICE}/ /vx/code/

# temporary hack cause of precinct-scanner runtime issue
#
sudo rm /vx/code/vxsuite # it's a symlink
# We have limited space on the root partition so don't copy over the unneeded VxHub and
# VxPollBook directories
rm -r apps/hub apps/pollbook
sudo cp -rp . /vx/code/vxsuite
popd

# symlink the code and run-*.sh in /vx/services
sudo ln -s /vx/code/vxsuite /vx/services/vxsuite
sudo ln -s /vx/code/run-${CHOICE}.sh /vx/services/run-${CHOICE}.sh

# Copy and symlink Playwright Chromium to the path that Playwright will expect when run as
# vx-services. The apps only launch Chromium headless, which Playwright runs from
# chromium_headless_shell-*, so leave out the full Chromium and ffmpeg (~600M) to save
# space on the root partition.
sudo mkdir -p /vx/code/ms-playwright
sudo cp -rp ~/.cache/ms-playwright/chromium_headless_shell-* /vx/code/ms-playwright/
sudo cp -rp ~/.cache/vx-playwright-deps /vx/code/
sudo mkdir -p /vx/services/.cache
sudo ln -s /vx/code/ms-playwright /vx/services/.cache/ms-playwright
sudo ln -s /vx/code/vx-playwright-deps /vx/services/.cache/vx-playwright-deps

# symlink appropriate vx/ui files
sudo ln -s /vx/code/config/Xresources /vx/ui/.Xresources
sudo ln -s /vx/code/config/xinitrc /vx/ui/.xinitrc
sudo ln -s /vx/code/config/chime.wav /vx/ui/chime.wav
sudo ln -s /vx/code/config/chime-short.wav /vx/ui/chime-short.wav

# symlink the GTK .settings.ini
sudo mkdir -p /vx/ui/.config/gtk-3.0
sudo ln -s /vx/code/config/gtksettings.ini /vx/ui/.config/gtk-3.0/settings.ini

# Make sure our cmdline file is readable by vx-vendor
sudo mkdir -p /vx/vendor/config
sudo cp config/cmdline /vx/code/config/cmdline
sudo cp config/grub.cfg /vx/code/config/grub.cfg
sudo ln -s /vx/code/config/cmdline /vx/vendor/config/cmdline
sudo ln -s /vx/code/config/grub.cfg /vx/vendor/config/grub.cfg

# All our logo files are 16-color BMP files. VxScan requires an 800x600 image, per
# https://up-shop.org/up-bios-splash-service.html
if [[ "${CHOICE}" == "mark-scan" ]]; then
  sudo cp config/logo-vertical.bmp /vx/code/config/logo.bmp
elif [[ "${CHOICE}" == "mark" ]]; then
  sudo cp config/logo-vertical.bmp /vx/code/config/logo.bmp
elif [[ "${CHOICE}" == "scan" ]]; then
  sudo cp config/logo-horizontal-800x600.bmp /vx/code/config/logo.bmp
else
  sudo cp config/logo-horizontal.bmp /vx/code/config/logo.bmp
fi
sudo ln -s /vx/code/config/logo.bmp /vx/vendor/config/logo.bmp

sudo ln -sf /var/vx/config /vx/config

sudo ln -s /vx/code/config/read-vx-machine-config.sh /vx/config/read-vx-machine-config.sh

# To support new images installed via older vx-iso releases
# explicitly set the EXPAND_VAR flag file
# (This gets set by new vx-iso releases, so we can eventually remove
# setting the flag here, but it doesn't hurt to leave it)
sudo touch /vx/config/EXPAND_VAR

# record the machine type in the configuration (-E keeps the environment variable around, CHOICE prefix sends it in)
CHOICE="${CHOICE}" sudo -E sh -c 'echo "${CHOICE}" > /vx/config/machine-type'

# machine manufacturer
sudo sh -c 'echo "VotingWorks" > /vx/config/machine-manufacturer'

# machine model name i.e. "VxScan"
MODEL_NAME="${MODEL_NAME}" sudo -E sh -c 'echo "${MODEL_NAME}" > /vx/config/machine-model-name'

# code version, e.g. "2021.03.29-d34db33fcd"
GIT_HASH=$(git rev-parse HEAD | cut -c -10) sudo -E sh -c 'echo "$(date +%Y.%m.%d)-${GIT_HASH}" > /vx/code/code-version'

if [[ "${IS_RELEASE_IMAGE}" == 1 ]]; then
    # Still keep the full code version for reference
    sudo cp /vx/code/code-version /vx/code/code-version-full
    # But use the nicely formatted version, e.g., "v4.0.0", for display
    VERSION="${VERSION}" sudo -E sh -c 'echo "${VERSION}" > /vx/code/code-version'
fi

# code tag, e.g. "m11c-rc3"
GIT_TAG=$(git tag --points-at HEAD) sudo -E sh -c 'echo "${GIT_TAG}" > /vx/code/code-tag'

# qa image flag, 0 (prod image) or 1 (qa image)
IS_QA_IMAGE="${IS_QA_IMAGE}" sudo -E sh -c 'echo "${IS_QA_IMAGE}" > /vx/config/is-qa-image'

# machine ID
sudo sh -c 'echo "0000" > /vx/config/machine-id'

# vx-ui OpenBox configuration
sudo mkdir -p /vx/ui/.config/openbox
sudo ln -s /vx/code/config/openbox-menu.xml /vx/ui/.config/openbox/menu.xml
sudo ln -s /vx/code/config/openbox-rc.xml /vx/ui/.config/openbox/rc.xml

# permissions on directories
sudo chown -R vx-ui:vx-ui /var/vx/ui
sudo chmod -R u=rwX /var/vx/ui
sudo chmod -R go-rwX /var/vx/ui

sudo chown -R vx-vendor:vx-vendor /var/vx/vendor
sudo chmod -R u=rwX /var/vx/vendor
sudo chmod -R go-rwX /var/vx/vendor

sudo chown -R vx-services:vx-services /var/vx/services
sudo chmod -R u=rwX /var/vx/services
sudo chmod -R go-rwX /var/vx/services

sudo chown -R vx-services:vx-services /var/vx/data
sudo chmod -R u=rwX /var/vx/data
sudo chmod -R go-rwX /var/vx/data

# Custom login shells for vx-ui and vx-vendor users
for user in vx-ui vx-vendor
do
  user_home_dir=$( getent passwd "${user}" | cut -d: -f6 )
  sudo cp config/${user}-shell ${user_home_dir}/.
  sudo chown ${user}:${user} ${user_home_dir}/${user}-shell
  sudo chmod 700 ${user_home_dir}/${user}-shell
  sudo chsh -s ${user_home_dir}/${user}-shell ${user}
done

# Config is writable by the vx-vendor user and readable/executable by all vx-* users. Other users
# can also write config as root via scripts made accessible via sudoers.
sudo chown -R vx-vendor:vx-group /var/vx/config
sudo chmod -R u=rwX /var/vx/config
sudo chmod -R g=rX /var/vx/config
sudo chmod -R o-rwX /var/vx/config

# Prep the symlink structure for swapping of the default OpenSSL config file in a way that doesn't
# change the contents of the locked-down partition, for the rare circumstance where that's needed:
#
# /etc/ssl/openssl.cnf --> /vx/config/openssl.cnf -->
#   EITHER /etc/ssl/openssl.default.cnf
#   OR     /vx/code/vxsuite/libs/auth/config/openssl.vx-tpm.cnf
# Where:
# /vx/code/vxsuite/libs/auth/config/openssl.vx-tpm.cnf includes
#   /vx/code/vxsuite/libs/auth/config/openssl.vx.cnf, which in turn includes
#   /etc/ssl/openssl.default.cnf.
#
sudo cp /etc/ssl/openssl.cnf /etc/ssl/openssl.default.cnf
sudo sed -i 's|^\.include /etc/ssl/openssl\.cnf$|.include /etc/ssl/openssl.default.cnf|' \
    /vx/code/vxsuite/libs/auth/config/openssl.vx.cnf
sudo ln -fs /etc/ssl/openssl.default.cnf /vx/config/openssl.cnf
sudo ln -fs /vx/config/openssl.cnf /etc/ssl/openssl.cnf
sudo chown -h vx-vendor:vx-group /vx/config/openssl.cnf

# turn off grub
sudo cp config/grub /etc/default/grub
sudo update-grub

# admin types now have support for limited local ethernet
# set up various paths for config persistence and secure boot
if [[ "${CHOICE}" == "admin" || "${CHOICE}" == "central-scan" ]]; then
  sudo mkdir -p /vx/config/etc
  sudo mv /etc/swanctl/ /vx/config/etc/
  sudo ln -fs /vx/config/etc/swanctl /etc/swanctl

  # the build-system ships one strongswan config for every machine type; point
  # it at the strongswan cert this machine type creates (see create-machine-cert.sh)
  sudo sed -i "s/@VX_MACHINE_TYPE@/${CHOICE}/g" /etc/swanctl/conf.d/vxswan.conf
  sudo cp config/apparmor.d/usr.sbin.swanctl /etc/apparmor.d/

  # Note: this does not enable local ethernet connections
  # This enables a service that can manage the connection state
  # depending on the choice made during basic configuration
  sudo systemctl enable --now oneshot-local-ethernet
else
  # remove network packages
  sudo apt purge -y network-manager iw > /dev/null 2>&1 || true

  # remove most avahi packages
  # Note: the avahi-daemon package remains because it is a dependency for
  # ipp-usb. As a result, we explicitly disable related services
  sudo apt purge -y avahi-utils avahi-autoipd > /dev/null 2>&1 || true
  sudo systemctl disable --now avahi-daemon.service avahi-daemon.socket
  sudo systemctl mask avahi-daemon.service avahi-daemon.socket

  # remove strongswan packages
  sudo apt purge -y strongswan-swanctl libstrongswan-extra-plugins libstrongswan-standard-plugins charon-systemd strongswan-pki libcharon-extra-plugins strongswan-libcharon libstrongswan > /dev/null 2>&1 || true

  # remove network modules
  sudo rm -rf /lib/modules/*/kernel/drivers/net/*

  # delete any remembered existing network connections (e.g. wifi passwords)
  sudo rm -f /etc/NetworkManager/system-connections/*

  # disabled by default in build system, but explicitly do it again
  sudo systemctl disable --now oneshot-local-ethernet
  sudo systemctl disable --now systemd-networkd.socket
  sudo systemctl disable --now systemd-networkd
fi

# DeskPro setup, if available
if [[ "${CHOICE}" == "central-scan" ]]; then
  deskpro_tarball="/mnt/install_scamaxusb3.tar.gz"
  deskpro_driver_dir="/opt/inotec/scamaxusb3"
  sudo umount /dev/sda || true
  sudo mount /dev/sda /mnt || true
  if [[ -f "${deskpro_tarball}" ]]; then
    sudo mkdir -p "${deskpro_driver_dir}"/{lib,conf}
    sudo tar -xf "${deskpro_tarball}" -C "${deskpro_driver_dir}/lib" --no-same-owner libinoapi.so libinousb.so
    sudo chmod 0644 "${deskpro_driver_dir}/lib/"*.so
    sudo cp config/deskpro.ini "${deskpro_driver_dir}/conf/config.ini"
    sudo cp config/98-deskpro.rules /etc/udev/rules.d/
    sudo umount /mnt
  fi
fi

# set up the service for the selected machine type
sudo cp config/${CHOICE}.service /etc/systemd/system/
sudo chmod 644 /etc/systemd/system/${CHOICE}.service
sudo systemctl enable ${CHOICE}.service
sudo systemctl start ${CHOICE}.service

# print requires a barcode scanner daemon
if [[ "${CHOICE}" == "print" ]]; then
  sudo cp config/barcode-scanner-daemon.service /etc/systemd/system/
  sudo cp run-scripts/run-barcode-scanner-daemon.sh /vx/code/
  sudo chmod 644 /etc/systemd/system/barcode-scanner-daemon.service
  sudo ln -s /vx/code/run-barcode-scanner-daemon.sh /vx/services/run-barcode-scanner-daemon.sh
  sudo systemctl enable barcode-scanner-daemon.service
  sudo systemctl start barcode-scanner-daemon.service
fi

# mark-scan requires additional service daemons
if [[ "${CHOICE}" == "mark-scan" ]]; then
  # default to 155 daemons
  vx_daemons="controller pat"
  vxsuite_env_file="/vx/code/vxsuite/.env"

  # check for the 150 env var to use 150 daemon
  if grep REACT_APP_VX_MARK_SCAN_USE_BMD_150 $vxsuite_env_file | grep -i true > /dev/null 2>&1
  then
    vx_daemons="fai-100"
  fi 

  for vx_daemon in ${vx_daemons}
  do
    sudo cp config/mark-scan-${vx_daemon}-daemon.service /etc/systemd/system/
    sudo cp run-scripts/run-mark-scan-${vx_daemon}-daemon.sh /vx/code/
    sudo chmod 644 /etc/systemd/system/mark-scan-${vx_daemon}-daemon.service
    sudo ln -s /vx/code/run-mark-scan-${vx_daemon}-daemon.sh /vx/services/run-mark-scan-${vx_daemon}-daemon.sh
    sudo systemctl enable mark-scan-${vx_daemon}-daemon.service
    sudo systemctl start mark-scan-${vx_daemon}-daemon.service
  done
fi

# Remove git
sudo apt remove -y git > /dev/null 2>&1 || true

# Base debian images include openssh-server so that image builds can be
# driven over ssh; it must never ship in a machine image. Purging here (with
# a live system, before the lockdown below) covers manual and automated
# builds alike. No-op if the base image did not include it.
sudo apt-get -y purge openssh-server openssh-sftp-server > /dev/null

echo "Successfully setup machine."

# now we remove permissions, reset passwords, and ready for production.

USER=$(whoami)

# set password for vx-vendor
(echo $VENDOR_PASSWORD; echo $VENDOR_PASSWORD) | sudo passwd vx-vendor

# We need to schedule a reboot since the vx user will no longer have sudo privileges. 
# One minute is the shortest option, and that's plenty of time for final steps.
# Automated builds pass --skip-scheduled-reboot and manage shutdown themselves
# (the scheduled reboot can otherwise fire before an automation wrapper's
# post-setup-machine steps finish).
if [[ "${VX_SKIP_SCHEDULED_REBOOT}" != "1" ]]; then
    sudo shutdown --no-wall -r +1
fi

# disable all passwords
sudo passwd -l root
sudo passwd -l ${USER}
sudo passwd -l vx-ui
sudo passwd -l vx-services

# set a clean hostname
sudo sh -c 'echo "\n127.0.1.1\tVotingWorks" >> /etc/hosts'
sudo hostnamectl set-hostname "VotingWorks" 2>/dev/null

# QA images are certified using the dev VotingWorks private key so root all verification with the
# dev VotingWorks cert by writing it to the expected file path
if [[ "${IS_QA_IMAGE}" == 1 ]] ; then
    sudo cp \
        /vx/code/vxsuite/libs/auth/certs/dev/vx-cert-authority-cert.pem \
        /vx/code/vxsuite/libs/auth/certs/prod/vx-cert-authority-cert.pem
fi

# pnpm 9 and 10 self-manage their version at runtime. On startup, pnpm compares
# the version of the binary being run against the `packageManager` field in the
# relevant package.json, and if they differ, it tries to download and install
# the pinned version globally. While builds will complete without issue, a
# production image generated by a true Trusted Build process will fail at
# runtime because an attempt will be made to fetch pnpm and will fail because
# of the lack of network connectivity. We already pin pnpm so disable this
# behavior entirely as a remedy.
#
# Note: pnpm 11 removes the manage-package-manager-versions setting and will
# require another update.
#
grep 'manage-package-manager-versions=false' /vx/code/vxsuite/.npmrc > /dev/null 2>&1 || echo 'manage-package-manager-versions=false' >> /vx/code/vxsuite/.npmrc

# pnpm 10 also verifies node_modules against the lockfile before running any
# script and attempts a `pnpm install` when they differ. /vx/code is read-only
# at runtime and there is no network, so the install fails with EACCES and the
# app does not start. This setting lives in pnpm-workspace.yaml, which takes
# precedence over .npmrc in pnpm 10, so it has to be patched there.
if grep -q '^verifyDepsBeforeRun:' /vx/code/vxsuite/pnpm-workspace.yaml 2>/dev/null; then
    sudo sed -i 's/^verifyDepsBeforeRun:.*/verifyDepsBeforeRun: false/' /vx/code/vxsuite/pnpm-workspace.yaml
fi

# Set up a one-time run to wipe the vx user directory
sudo cp config/vx-cleanup.service /etc/systemd/system/
sudo cp config/vx-cleanup.sh /var/opt/vx-cleanup.sh
sudo systemctl daemon-reload
sudo systemctl enable vx-cleanup.service

# Set up a one-time run of fstrim to reduce VM size
sudo cp config/vm-fstrim.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable vm-fstrim.service

# copy in our sudoers file 
# NOTE: you cannot use sudo commands after this section runs
if [[ "${IS_QA_IMAGE}" == 1 ]] ; then
    sudo cp config/sudoers-for-dev /etc/sudoers
else
    sudo cp config/sudoers /etc/sudoers
fi

# NOTE AGAIN: no more sudo commands below this line. Privileges have been removed.
echo "Machine setup is complete. Please wait for the VM to reboot."

#-- Just to prevent an active prompt
sleep 60 

exit 0;
