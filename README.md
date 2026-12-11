# vnc-deskflow — One Keyboard & Mouse Across Laptop, Phone, and Tablet

Run your Android phone and tablet as **full Linux desktop displays** driven by a
single keyboard and mouse on your main computer — with Synergy-style edge
crossing, on modern Wayland.

```
                        ┌────────────────────┐
                        │   MAIN LAPTOP      │  ← your only keyboard & mouse
                        │   Wayland session  │  ← deskflow SERVER (port 24800)
                        └─────┬──────┬───────┘
                  drag ←      │      │      → drag
             ┌────────────────┘      └────────────────┐
             ▼                                        ▼
   ┌──────────────────┐                    ┌──────────────────┐
   │  "phone" :3      │                    │  "tablet" :4     │
   │  TurboVNC Xvnc   │                    │  TurboVNC Xvnc   │
   │  jwm + deskflow  │                    │  jwm + deskflow  │
   │  VNC :5903       │                    │  VNC :5904       │
   └────────▲─────────┘                    └────────▲─────────┘
            │ VNC viewer                            │ VNC viewer
   ┌────────┴─────────┐                    ┌────────┴─────────┐
   │  Android phone   │                    │  Android tablet  │
   │  (display only)  │                    │  (display only)  │
   └──────────────────┘                    └──────────────────┘
```

(Each Xvnc also runs a *deskflow client* from its xstartup, connecting to
`127.0.0.1:24800` on the laptop — that's what makes the edge crossing work.
The `:5903`/`:5904` labels above are the VNC server ports.)

The desktops **live on the laptop**. The phone and tablet are dumb displays:
they run any generic VNC viewer app (no deskflow client, no VNC *server*
component — nothing special to install on the device) and just show the
screen. Every keystroke and mouse movement comes from the laptop, flows
through [Deskflow](https://github.com/deskflow/deskflow)
(the maintained Synergy/Barrier fork), and is injected into the matching VNC
desktop. Slide the cursor off the laptop's screen edge and it appears on the
phone; slide back and you're home.

## Why this stack

The classic hacks all break somewhere:

| Approach | Problem |
|----------|---------|
| Synergy / Barrier | No Wayland support |
| Synergy + local VNC viewer windows (the old "drag across the VNC windows" trick) | Dies with Wayland, wastes screen space on the host |
| Deskflow to Android | No Android deskflow client exists |
| scrcpy | Needs a window on the PC, no edge crossing |
| Commercial KVM apps (TwinDesk etc.) | Mouse/keyboard control is paywalled |

This stack is **free**, **Wayland-native**, uses **zero screen real estate** on
the laptop, and feels exactly like Synergy did: edge crossing in both
directions, shared clipboard, one keyboard.

## Quick start

> **Also see [CANVAS_TILES.md](CANVAS_TILES.md)** — the experimental mode
> that stitches multiple devices into *one* sprawling desktop (windows span
> across monitor, tablet, and phone screens) instead of switching between
> independent desktops.

See [SETUP_GUIDE.md](SETUP_GUIDE.md) for the full walk-through. TL;DR:

```bash
# 1. VNC desktops (config files from this repo)
cp configs/xstartup ~/.vnc/xstartup && chmod +x ~/.vnc/xstartup   # required!
./scripts/start-vnc-desktops.sh          # starts :3 and :4 with jwm + deskflow clients

# 2. Deskflow server on your main desktop (GUI)
deskflow                                 # Configure Server → drag "phone" left, "tablet" right → Start

# 3. On each Android device: install any VNC viewer, connect to
#    <laptop-ip>:5903 (phone) and <laptop-ip>:5904 (tablet), fullscreen.
```

Open the ports once — **but read the trust model first**. The start script
launches the Xvnc sessions with `-securitytypes None` (no VNC password), so
once the ports are open, **any device that can reach the laptop on the LAN can
view *and drive* these desktops**, including your keyboard/mouse stream and
clipboard. That is only acceptable on a trusted home network:

```bash
sudo firewall-cmd --permanent --add-port=5903-5904/tcp && sudo firewall-cmd --reload
```

On a shared or untrusted network, switch to password auth: start the servers
with `-securitytypes VncAuth` (after generating `~/.vnc/passwd` with
`/opt/TurboVNC/bin/vncpasswd`) and enter the same password in each VNC
viewer. Deskflow's own port 24800 stays closed to the network — its clients
run on loopback — so it needs no firewall rule unless you later add remote
deskflow screens.

## Tuned display parameters

Size each Xvnc desktop to the **native resolution** of the device that views
it — the viewer then maps 1:1 with no letterboxing. Hi-PPI panels need two
DPI knobs or everything looks ant-sized:

| Knob | What it scales | Example |
|------|----------------|---------|
| `-dpi <N>` (vncserver) | X server DPI: WM fonts, jwm chrome | 240 for a phone panel |
| `Xft.dpi` (X resource) | GTK app fonts (terminator etc.) | 288 for the same phone |

Model configs in `configs/` are sized for a Galaxy S25 Ultra in portrait
(`1440x3120 @ 240/288`) and a generic 2000x1200 tablet in landscape
(`@ 192/230`). Adjust per device.

## Gotchas (all of these were hit the hard way)

1. **deskflow clients inside Xvnc must see an X11 environment.** The VNC
   session inherits `XDG_SESSION_TYPE=wayland` from your main desktop; the
   client then "detects wayland platform" and **input injection silently
   fails** — edge crossing switches screens but nothing moves. The xstartup
   in `configs/` exports `XDG_SESSION_TYPE=x11` + `GDK_BACKEND=x11` and
   unsets `WAYLAND_DISPLAY`/`WAYLAND_SOCKET`. This also keeps Wayland-native
   apps (terminator, GTK4) from escaping to display :0.
2. **GTK fonts scale off `Xft.dpi`, not the server `-dpi`.** Applied per
   display with `xrdb -merge` in xstartup; takes effect for newly opened
   windows only.
3. **Deskflow 1.27 config format**: TLS lives in `[security]` — set
   `tlsEnabled=false` + `checkPeerFingerprints=false` for localhost CLI
   clients (fingerprint-approval dialogs can't appear without a GUI). The
   client key is `remoteHost`, **not** `serverAddress`. Never hand-write
   legacy synergy `screens\N\name` keys into `Deskflow.conf` — **deskflow
   segfaults**. Use the GUI's Configure Server drag-grid; it writes valid
   config itself.
4. **TurboVNC ignores `~/.vnc/xstartup` unless you pass `-xstartup`** on the
   command line.
5. **Stale WM registration** (`JWM: error: display is already managed`) after
   killing a session — start on a fresh display number instead of fighting it.
6. **jwm panel autohide direction**: `autohide="bottom"` slides the panel
   down and pops it when the mouse hits the bottom edge. `autohide="top"`
   makes the *top* of the screen trigger it (usually not what you want).
7. Clipboard flows across screens automatically (deskflow), including
   between your laptop and the phone/tablet desktops.

## Related

- [FlossWare/Samsung-Galaxy-J7](https://github.com/FlossWare/Samsung-Galaxy-J7) —
  turning Android phones into Linux fleet worker nodes via Termux: the
  companion "device as computer" project in this family.

## License

GPL-3.0 — see [LICENSE](LICENSE).
