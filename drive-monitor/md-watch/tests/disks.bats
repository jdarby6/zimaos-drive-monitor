load helpers

setup() {
  common_setup; source "$ROOT/lib/smart.sh"
  export SYSFS_ROOT="$BATS_TEST_TMPDIR/sys"; mkdir -p "$SYSFS_ROOT/block"
  ln -s ../devices/pci0000:00/0000:00:17.0/ata1/host0/target0:0:0/0:0:0:0/block/sda "$SYSFS_ROOT/block/sda"
  for d in sdb sdc; do
    ln -s ../devices/pci0000:00/0000:00:14.0/usb2/2-1/2-1:1.0/host1/target1:0:0/block/$d "$SYSFS_ROOT/block/$d"
  done
  ln -s ../devices/virtual/block/md0 "$SYSFS_ROOT/block/md0"
  ln -s ../devices/virtual/block/loop0 "$SYSFS_ROOT/block/loop0"
  unset DISKS
}

@test "disks_list auto-detects sd* disks, sat for USB" {
  run disks_list; [ "$output" = "sda:auto sdb:sat sdc:sat" ]
}
@test "disks_list DISKS=auto also auto-detects" {
  DISKS=auto run disks_list; [ "$output" = "sda:auto sdb:sat sdc:sat" ]
}
@test "disks_list honours explicit DISKS" {
  DISKS="sdx:sat" run disks_list; [ "$output" = "sdx:sat" ]
}
