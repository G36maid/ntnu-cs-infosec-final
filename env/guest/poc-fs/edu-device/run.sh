#!/bin/sh
/tmp/edu-poc stage2 'touch /tmp/g16-edu-edu-baseline-1' > /mnt/guest-out.txt 2>&1
sync
sleep 5
poweroff -f
