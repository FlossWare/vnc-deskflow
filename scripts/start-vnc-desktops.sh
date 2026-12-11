#!/bin/sh
# start-vnc-desktops.sh — bring up the VNC desktops (and their embedded
# deskflow clients) after a reboot.
#
# Each line: display number, TCP port (= 5900 + display), geometry sized to
# the VIEWING device's native panel, and server DPI for WM/WM-font scaling.
# See the README tuning table; GTK app fonts are scaled separately via
# Xft.dpi inside configs/xstartup.

set -e
VNC="/opt/TurboVNC/bin/vncserver"
XSTARTUP="$HOME/.vnc/xstartup"

start() { # display geometry dpi
  if "$VNC" -list 2>/dev/null | grep -q "^:$1\b"; then
    echo ":$1 already running — leaving it alone"
  else
    # stale locks from a hard kill — only remove what WE own, and only if no
    # live server holds the display (CEF C5: never blind-unlink)
    for f in "/tmp/.X$1-lock" "/tmp/.X11-unix/X$1"; do
      if [ -e "$f" ] && [ -O "$f" ]; then rm -f "$f"; fi
    done
    "$VNC" ":$1" -geometry "$2" -dpi "$3" -securitytypes None -xstartup "$XSTARTUP"
  fi
}

#        DISP  GEOMETRY      DPI  -> VIEWED BY
start      3   1440x3120     240  # phone, portrait, native panel
start      4   2000x1200     192  # tablet, landscape, native panel

echo
echo "Listening ports (ss -tln):"
ss -tln | grep -E '5903|5904' || true
echo
echo "Now start the deskflow GUI on your main desktop and press Start:"
echo "    deskflow"
