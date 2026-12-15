#!/bin/sh
/mnt/payload > /mnt/guest-out.txt 2>&1
dmesg | tail -40 > /mnt/dmesg.txt 2>&1
echo POC_RAN
poweroff -f
