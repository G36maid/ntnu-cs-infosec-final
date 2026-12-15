#!/bin/sh
{
echo "=== uname ==="
uname -a
echo "=== cpuinfo hypervisor/kvm flags ==="
grep -oE 'hypervisor|kvm' /proc/cpuinfo | sort | uniq -c
echo "=== dmesg hypervisor ==="
dmesg 2>/dev/null | grep -i hypervisor
echo "=== lspci ==="
if command -v lspci >/dev/null 2>&1; then
  lspci
else
  echo "lspci not present; listing /sys/bus/pci/devices:"
  ls /sys/bus/pci/devices
  for d in /sys/bus/pci/devices/*; do echo "$d: $(cat "$d/vendor" 2>/dev/null) $(cat "$d/device" 2>/dev/null)"; done
fi
echo "MARKER-SMOKE-$(date +%s)" > /mnt/smoke-out.txt
echo "payload done"
} > /mnt/guest-out.txt 2>&1
poweroff -f
