#!/bin/sh
set -e
modprobe -r virtio_gpu 2>/dev/null || true
/mnt/vgpu-poc /mnt 2>&1
sync
sleep 1
poweroff -f
