### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers
## Galaxy A55 SM-A556B (a55x) setup by der-meddler & Claude

### AnyKernel setup
# global properties
properties() { '
kernel.string=Kernel for Galaxy A55 (SM-A556B)
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=a55x
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties


### AnyKernel install
# boot shell variables
BLOCK=boot_a; # always slot A: slot B of this phone does not boot, so AnyKernel must never pick the slot itself
IS_SLOT_DEVICE=0; # 1 or auto would follow the reported slot, which a flasher app can set to B
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=0; # leave boot's own vbmeta flags alone, the top-level vbmeta must already be disabled
NO_MAGISK_CHECK=1; # boot has no ramdisk on this phone, so there is no Magisk in it to detect

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# a kernel in boot_a would do nothing while slot B is active, so say so instead of flashing
active=$(getprop ro.boot.slot_suffix 2>/dev/null);
[ "$active" ] || active=$(grep 'androidboot.slot_suffix' /proc/bootconfig 2>/dev/null | cut -d\" -f2);
case $active in
  _a|"") ;; # unknown is fine too: boot_a is the only target either way
  *) abort "Slot $active is active, but this zip only flashes slot _a. Aborting...";;
esac;

# without a kernel in the zip flash_boot would silently reflash the current one
[ -f Image ] || abort "No raw kernel Image found in zip. Aborting...";

# the modules in vendor_boot and super (storage, touch, Wi-Fi) are built for 6.1 and load into nothing else
release=$(strings Image | grep -o 'Linux version [^ ]*' | head -n 1 | cut -d\  -f3);
case $release in
  6.1.*) ui_print "Linux $release";;
  *) abort "Linux ${release:-(unknown version)} is not a 6.1 kernel for the A55. Aborting...";;
esac;

# boot install
split_boot; # kernel only: ramdisks and fstabs are in init_boot, vendor_boot and super
flash_boot; # stores the Image raw, as Samsung does, and keeps the rest of the installed boot image
## end boot install
