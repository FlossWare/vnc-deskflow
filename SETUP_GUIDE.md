# Setup Guide — VNC desktops + deskflow edge crossing on Wayland

Tested on: Fedora 44, KDE Plasma 6 (Wayland), TurboVNC 3.1, Deskflow 1.27,
jwm 2.4. Everything here runs as your normal user — no root beyond the
one-time firewall command.

## 0. Prerequisites

```bash
# TurboVNC (provides Xvnc with the Tight/Extended-Desktop-Size extensions)
#    Fedora: install from https://turbovnc.org (RPM).
#    TigerVNC substitution: possible but NOT equivalent — tigervnc has no
#    `-xstartup` flag (it reads ~/.vnc/xstartup automatically) and its
#    geometry/DPI flags differ. These instructions assume TurboVNC; if you
#    substitute TigerVNC, remove the `-xstartup` argument from
#    scripts/start-vnc-desktops.sh and expect small divergences.
# Deskflow — the maintained Synergy/Barrier fork, Wayland-capable
sudo dnf install deskflow
# A lightweight window manager for the VNC desktops
sudo dnf install jwm
# A terminal that works well under X11 with big fonts
sudo dnf install terminator
```

## 1. Install the config files

- `configs/xstartup` → `~/.vnc/xstartup`
- `configs/jwmrc` → `~/.jwmrc`
- `scripts/start-vnc-desktops.sh` → anywhere on your PATH

The executable bit matters — TurboVNC silently skips a non-executable
xstartup and you get a blank desktop:

```bash
chmod +x ~/.vnc/xstartup
```

Adjust the display-number-to-device mapping and geometry/DPI values inside
`start-vnc-desktops.sh` and `~/.vnc/xstartup` to match your devices (see the
README's tuning table).

## 2. Start the VNC desktops

```bash
./scripts/start-vnc-desktops.sh
```

This starts two TurboVNC sessions, `:3` (TCP 5903) and `:4` (TCP 5904), each
running jwm. The xstartup also **launches a deskflow client inside each
desktop**, named `phone` and `tablet`, pointed at `127.0.0.1:24800`.

Verify (`-p` shows process names only for your own processes — Xvnc runs as
you, so `ss -tlnp` works here too; drop it if in doubt):

```bash
ss -tln | grep -E '5903|5904'    # both listening
# for startup errors, read the log path vncserver printed —
# e.g. ~/.vnc/<hostname>:3.log
```

## 3. Configure the deskflow server (GUI, one time)

```bash
deskflow
```

1. Click **Configure Server**.
2. Your computer is in the center of the grid. **Drag** a new screen from the
   top-right "drag to add" widget into the cell to its **left**; double-click
   it and name it `phone`. Same to the **right**, named `tablet`.
3. **OK**, then click **Start** in the main window.

The GUI writes its own config (`~/.config/Deskflow/`) — don't hand-edit the
screen layout; that format is internal and hand-writing legacy synergy keys
crashes deskflow 1.27.

Because the clients connect from the same machine, add a `[security]` section
to `~/.config/Deskflow/Deskflow.conf` so the CLI clients can authenticate
without a fingerprint dialog:

```ini
[security]
tlsEnabled=false
checkPeerFingerprints=false
```

(Valid keys per `/usr/share/doc/deskflow/Configuration.md` — this is the
section TLS options live in for deskflow 1.27.)

## 4. Firewall (one time)

**Trust model first** (see the README's security note): the sessions run with
`-securitytypes None`, so opening these ports grants every LAN device full
view *and* control of these desktops. Do it in this order:

1. **If you want a password** (shared/untrusted Wi-Fi): generate
   `~/.vnc/passwd` with `/opt/TurboVNC/bin/vncpasswd` *as the same user that
   launches Xvnc*, switch the `-securitytypes None` in
   `scripts/start-vnc-desktops.sh` to `-securitytypes VncAuth`, restart the
   desktops, and confirm a viewer connects with the password — **before**
   opening the ports.
2. **If you accept the trusted-LAN trade-off** (`None`): confirm the network
   is yours, then open the ports.

```bash
sudo firewall-cmd --permanent --add-port=5903-5904/tcp && sudo firewall-cmd --reload
```

Deskflow's port 24800 gets no firewall rule — but be clear about *why*:
deskflow binds **all interfaces** (`0.0.0.0`) by default, and on Fedora it
stays unreachable only because firewalld's default-deny has no rule for it.
That is an implicit dependency on your firewall, not a property of deskflow.
And since step 3 disabled TLS + fingerprint checks for the loopback clients,
anything that *can* reach 24800 could join as a screen and inject input with
no authentication. Verify it stays closed (`ss -tln | grep 24800`), and open
24800/tcp only if you add deskflow clients on *other* machines — with TLS
re-enabled first.

## 5. Connect the devices

On each Android device, install any VNC viewer (AVNC, bVNC, RealVNC Viewer…),
point it at `<laptop-LAN-IP>:5903` (phone desktop) or `:5904` (tablet
desktop), and enable fullscreen.

For a pixel-perfect 1:1 display, size the Xvnc geometry to the device's
**native panel resolution** and set fullscreen on the viewer — no
letterboxing, no scaling blur.

## 6. Use it

- Move the mouse against the **left edge** of your laptop screen → you're on
  the phone desktop. Type — it goes there.
- Move against the **right edge** → tablet. Move back past the edge to return.
- Clipboard is shared across all three screens.
- Inside a VNC desktop, right-click the background for the jwm apps menu.

## Troubleshooting

| Symptom | Cause / fix |
|---------|-------------|
| Edge crossing switches but nothing moves on the device | deskflow client "detected wayland platform" — the `XDG_SESSION_TYPE=x11` exports are missing from xstartup (gotcha #1 in the README) |
| Client log: "failed to verify server certificate fingerprint" | Missing `[security]` section in the server's Deskflow.conf (step 3) |
| App opens on your main desktop instead of the VNC desktop | Wayland-native app ignoring DISPLAY — the env strips in xstartup fix this |
| vncserver: "display is already managed" / stale lock | Confirm the session is really dead first (`ps aux | grep Xvnc`), try `/opt/TurboVNC/bin/vncserver -kill :N`; only then remove the leftovers: `rm /tmp/.XN-lock /tmp/.X11-unix/XN` and `~/.vnc/<hostname>:N.pid` if present. Or just start on a fresh display number |
| VNC window connects but the desktop is blank/gray | xstartup isn't executable (step 1) or crashed — check `~/.vnc/<hostname>:N.log` |
| Fonts tiny on the phone/tablet | Raise `Xft.dpi` (GTK fonts) and `-dpi` (WM chrome) — see README tuning table |
| Phone/tablet can't connect at all | Firewall (step 4), or the VNC viewer is pointed at the wrong IP/port |

## After a reboot

Nothing auto-starts by default:

```bash
./scripts/start-vnc-desktops.sh   # VNC + clients
deskflow                          # then Start
```

(If you wire up systemd user units for this, a PR to this repo is welcome.)
