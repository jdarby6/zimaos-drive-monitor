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

@test "disks_list keeps a previously seen disk that has vanished" {
  disks_list >/dev/null            # records sda sdb sdc
  rm "$SYSFS_ROOT/block/sdc"
  run disks_list; [ "$output" = "sda:auto sdb:sat sdc:sat" ]
}
@test "check_temps alerts cannot read for a vanished disk" {
  export SMARTCTL="$BATS_TEST_DIRNAME/fake_smartctl" FAKE_SMART_DIR="$BATS_TEST_TMPDIR/smart"
  mkdir -p "$FAKE_SMART_DIR"
  for d in sda sdb sdc; do cp "$FIXTURES/smart/attrs_48c.txt" "$FAKE_SMART_DIR/$d.txt"; done
  check_temps.sh
  rm "$SYSFS_ROOT/block/sdc" "$FAKE_SMART_DIR/sdc.txt"
  check_temps.sh
  [[ "$(notify_log)" == "NOTIFY|urgent|cannot read sdc|"* ]]
}
