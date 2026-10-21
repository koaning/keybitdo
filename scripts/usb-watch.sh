#!/bin/zsh
# Prints every USB device that appears (+) or disappears (-), with vendor/product IDs.
# Use it next to `swift run keybitdo probe` to see what the pad does when you plug it in:
#   2DC8:3106 "8BitDo Pro 2"   = Xbox/XInput mode (what keybitdo wants)
#   057E:2009 "Pro Controller" = fell back to Switch mode: nothing claimed it in time
# Usage: scripts/usb-watch.sh            (runs until Ctrl-C)
snap() {
  ioreg -p IOUSB -l -w0 | awk -F' = ' '/"USB Product Name"/{n=$2} /"idVendor"/{v=$2} /"idProduct"/{p=$2} /^[ |]*\}/{ if(n!=""&&v!=""&&p!="") printf "%s VID=0x%04X PID=0x%04X\n", n, v, p; n=v=p=""}' | sort -u
}
before=$(snap)
echo "$(date +%T) watching USB (Ctrl-C to stop)"
while true; do
  now=$(snap)
  comm -13 <(echo "$before") <(echo "$now") | sed "s/^/$(date +%T) + /"
  comm -23 <(echo "$before") <(echo "$now") | sed "s/^/$(date +%T) - /"
  before=$now
  sleep 0.2
done
