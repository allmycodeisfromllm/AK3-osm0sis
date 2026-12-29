### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers
## Galaxy A55 (a55x) on LineageOS 24.0, setup by der-meddler & Claude

### AnyKernel setup
# global properties
properties() { '
kernel.string=Kernel for Galaxy A55 (a55x) on LineageOS 24.0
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
BLOCK=boot;
# LineageOS uses both slots. The zip writes boot of the slot that is running. After a system update
# that means: reboot into the new build first, then flash.
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=0; # LineageOS ships its own vbmeta with verification off
NO_MAGISK_CHECK=1; # boot has no ramdisk on this phone, so there is no Magisk in it to detect

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# AnyKernel3 takes the other slot when SLOT_SELECT=inactive is set or an update's /postinstall is
# mounted (it sets the variable itself then). This zip is for the running slot only.
if [ "$SLOT_SELECT" = inactive ]; then
  abort "This zip only writes boot of the slot that is running. After a system update, reboot into the new build first." "Nothing was written. Aborting...";
fi;

# kernel_release <file>: the release in the first kernel banner of a file, e.g. 6.1.177-g9032d07c2a10-Wild
kernel_release() {
  strings "$1" 2>/dev/null | grep -o 'Linux version [^ ]*' | head -n 1 | cut -d\  -f3;
}
# source_id <release>: the leading "<version>-g<commit>" of a release. The kernel build puts the
# commit right behind the version (CONFIG_LOCALVERSION_AUTO; this kernel sets no CONFIG_LOCALVERSION).
# Behind it may follow a build number ("-ab123"), "-dirty", or the suffix our build appends
# ("-Wild"). Empty for a release of any other form (One UI: 6.1.93-android14-11-...).
source_id() {
  echo "$1" | sed -n 's/^\([0-9][0-9.]*-g[0-9a-f]\{12\}\).*/\1/p';
}

# without a kernel in the zip flash_boot would silently reflash the current one
[ -f Image ] || abort "No raw kernel Image found in zip. Aborting...";

release=$(kernel_release Image);
case $release in
  6.1.*) ui_print "Linux $release";;
  *) abort "Linux ${release:-(unknown version)} is not a 6.1 kernel for the A55. Aborting...";;
esac;
new_id=$(source_id "$release");
[ "$new_id" ] || abort "The kernel in this zip does not name the LineageOS kernel commit it was built from. Aborting...";

# The work directory has to hold the partition's image twice and the kernel twice. In recovery it
# is in RAM, which is plenty; a full one would leave a cut image to be written.
part_bytes=$(blockdev --getsize64 $BLOCK 2>/dev/null);
[ "$part_bytes" ] || part_bytes=$(wc -c < $BLOCK);
case $part_bytes in ''|*[!0-9]*) part_bytes=0;; esac; # no size to be had: the image checks below still stand
need_kb=$(( (part_bytes * 2 + $(wc -c < Image) * 2) / 1024 + 8192 ));
free_kb=$(df -Pk $AKHOME 2>/dev/null | tail -n 1 | tr -s ' ' | cut -d' ' -f4);
case $free_kb in
  ''|*[!0-9]*) ;; # no usable answer: the checks of the built image further down still stand
  *) [ $free_kb -ge $need_kb ] || abort "$AKHOME has $((free_kb / 1024)) MB free, $((need_kb / 1024)) MB are needed." "Nothing was written. Aborting...";;
esac;

# boot install
split_boot; # only reads the partition: kernel only, ramdisks and fstabs are in init_boot, vendor_boot and super

# The modules LineageOS ships (storage, display, touch, Wi-Fi; 243 of them are loaded before anything
# else, in recovery too) only load into a kernel built from the same kernel commit. The kernel that
# is in the target partition now was built together with them, so its release names that commit.
# A One UI kernel has no such release and is refused here as well.
old_release=$(kernel_release $SPLITIMG/kernel);
old_id=$(source_id "$old_release");
ui_print "boot$SLOT holds Linux ${old_release:-(no kernel banner found)}";
if [ "$old_id" != "$new_id" ]; then
  abort "This zip is built from kernel source $new_id and only fits a LineageOS build whose own kernel is $new_id." "Nothing was written. Aborting...";
fi;

# flash_boot builds the new image (the old one with the kernel exchanged), then overwrites the whole
# partition with zeros and writes the image. If that stops in between, the slot has no kernel, and
# recovery runs from this kernel too. So from here on the zip ends in one of three ways and says
# which: the new image is in place and reads back correctly; the previous image is (still or again)
# in place; or neither, with what to do next.

# image_ok: the image that was built is as large as the one read from the partition and carries
# the zip's kernel, whole. (A boot image of header version 3 or 4, as this phone's, has the kernel
# size at byte 8 and the kernel from byte 4096 on.)
image_ok() {
  local n=$(wc -c < $AKHOME/Image);
  [ "$(wc -c < $AKHOME/boot-new.img)" = "$(wc -c < $BOOTIMG)" ] || return 1;
  [ "$(hexdump -n 4 -s 8 -e '1/4 "%u"' $AKHOME/boot-new.img)" = "$n" ] || return 1;
  tail -c +4097 $AKHOME/boot-new.img | head -c $n | cmp -s - $AKHOME/Image;
}
# flash_boot calls blockdev right before its first write: the last look at the image it built.
image_checked=;
blockdev() {
  if [ -f $AKHOME/boot-new.img -a ! "$image_checked" ]; then
    image_ok || abort "The new boot image was not built completely (is $AKHOME out of space?)." "Nothing was written. Aborting...";
    image_checked=1;
  fi;
  command blockdev "$@";
}
# settle: have the partition written out and the kernel's own copy of it dropped, so that what is
# read back next comes from the partition itself
settle() {
  command blockdev --flushbufs $BLOCK 2>/dev/null || fsync $BLOCK 2>/dev/null;
}
written() {
  image_ok || return 1;
  settle;
  head -c $(wc -c < $AKHOME/boot-new.img) $BLOCK | cmp -s - $AKHOME/boot-new.img;
}
restore_boot() {
  settle;
  if cmp -s $BOOTIMG $BLOCK; then
    ui_print "boot$SLOT still holds the previous image.";
    return;
  fi;
  ui_print " " "boot$SLOT does not hold a verified new image. Putting the previous image back...";
  dd if=$BOOTIMG of=$BLOCK bs=1048576 2>/dev/null;
  settle;
  if cmp -s $BOOTIMG $BLOCK; then
    ui_print "The previous image is back in boot$SLOT and reads back correctly.";
  else
    ui_print "COULD NOT PUT IT BACK: boot$SLOT holds no complete kernel now." "Do NOT reboot and do NOT run this zip again (that would delete the copies below)." "Previous image: $BOOTIMG" "New image: $AKHOME/boot-new.img" "Write the previous image to $BLOCK by hand (adb shell, dd)," "or flash the boot.img of your LineageOS build in Download mode.";
  fi;
}
SIGNALS="HUP INT QUIT TERM PIPE ALRM USR1 USR2";
trap restore_boot EXIT;
# an interrupted run ends like a failed one; while the previous image is put back, nothing interrupts
trap 'trap - EXIT; trap "" $SIGNALS; restore_boot; exit 1' $SIGNALS;
flash_boot; # stores the Image raw, as the installed boot image does, and keeps the rest of it
written || abort "boot$SLOT does not read back as the image that was written. Aborting...";
trap "" $SIGNALS; # the result stands: nothing cuts the run short before it is said
trap - EXIT;
ui_print "boot$SLOT reads back as the new image.";
## end boot install
