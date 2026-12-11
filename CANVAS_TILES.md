# Canvas tiles — one desktop sprawled across multiple devices (experimental)

Status: **staged, not yet deployed** — designed and provisioned 2026-12-11,
shelved for field testing. Read this as a build sheet: everything below is
ready to light up in five minutes once the one-time `dnf install` step runs.

The classic mode of this repo (independent Xvnc desktops + deskflow edge
crossing — see [README](README.md) / [SETUP_GUIDE](SETUP_GUIDE.md)) switches
*input* between screens. Canvas tiles go further: they stitch multiple
devices into **one single desktop**, where windows can sprawl across
physical screens and there is only one cursor over the whole canvas.

## Architecture

One large TurboVNC **canvas** X server per logical surface, sliced into
tiles by `x11vnc -clip` — each tile is served to a device's VNC viewer as
its own port. Input comes from anywhere: the laptop's fullscreen viewer,
or touch on any device, all driving the same shared cursor.

```
CANVAS A  (:8, 5840x1200)            CANVAS B  (:9, 1440x1280)
monitor + tablet, one desktop        two J7 phones side by side
┌───────────────┬─────────────┐      ┌───────┬───────┐
│ 3840x1200+0+0 │ 2000x1200   │      │ 720-  │ 720-  │
│   → :5907     │ +3840+0      │      │ wide  │ wide  │
│  (laptop's    │   → :5911    │      │ →5905 │ →5906 │
│   viewer,     │  (tablet)    │      │ J7 #1 │ J7 #2 │
│   fullscreen) │              │      └───────┴───────┘
└───────────────┴─────────────┘
```

A window dragged past the laptop monitor's right edge continues onto the
physical tablet. A J7 app spans both phones. The canvases bind loopback
only (`-localhost`); only the x11vnc tiles face the LAN.

### Two ways to live in it

- **Replace mode (A):** the laptop's main monitor *is* the canvas — run
  `vncviewer -FullScreen 127.0.0.1:5907` and the physical screen shows
  canvas tile A-left instead of the native session.
- **Add mode (B):** keep the native desktop (Wayland/Plasma, your browser,
  Slack...) and pop into the canvas fullscreen only when you want the
  sprawl. **F8 toggles** — the modes are the same plumbing; which mode you
  live in is a habit, not a config.

The tablet is its own A/B switch: viewer on `:5911` joins the canvas;
viewer on `:5904` reverts to its independent Xvnc desktop (which keeps
running, deskflow client and all).

## One-time prerequisites

```bash
sudo dnf install -y x11vnc
sudo firewall-cmd --permanent --add-port=5905-5907/tcp --add-port=5911/tcp \
  && sudo firewall-cmd --reload
```

(5903/5904 are the classic-mode ports already opened by SETUP_GUIDE. All
tile servers run `-nopw` under the same trust model as the rest of this
rig — trusted LAN only, see the README security note.)

## Field deployment (no router)

The whole rig assumes the devices reach the laptop's LAN IP via a router.
Somewhere without one (a cabin in the hills, say), the laptop *becomes* the
network:

```bash
# Wi-Fi hotspot (devices associate directly; dnsmasq hands out IP addresses)
# replace wlp0s20f3 with YOUR Wi-Fi interface — find it with: ip link | grep wl
nmcli device wifi hotspot ssid "<name>" password "<passphrase>" ifname wlp0s20f3
ip addr show wlp0s20f3        # the laptop's new AP-side address
```

Watch for three renormalization effects:

1. **Re-point every viewer** at the laptop's hotspot address (it will no
   longer be the home-router address). Canvas tiles on loopback and the
   deskflow loopback clients are unaffected — only device viewers care.
2. **Firewalld zone**: NetworkManager puts hotspots in a share zone
   (`nm-shared`), not your home zone — the VNC ports opened per-zone must
   be re-opened in that zone:
   `sudo firewall-cmd --zone=nm-shared --add-port=5903-5907/tcp --add-port=5911/tcp`
   (and persist with `--permanent` + reload).
3. **The `-nopw` trust model narrows in a good way**: the hotspot subnet
   contains only your devices — but anyone who guesses or gets the SSID
   passphrase is on it, so pick a real passphrase for the hotspot.

## Operations

```bash
# canvases (loopback-only; DPI tuned per canvas in ~/.vnc/xstartup)
/opt/TurboVNC/bin/vncserver :8 -geometry 5840x1200 -dpi 96 \
    -securitytypes None -localhost -xstartup ~/.vnc/xstartup
/opt/TurboVNC/bin/vncserver :9 -geometry 1440x1280 -dpi 128 \
    -securitytypes None -localhost -xstartup ~/.vnc/xstartup

# tiles — one templated systemd unit (checked in at configs/vnc-clip@.service;
# install to ~/.config/systemd/user/) handles all four regions:
systemctl --user enable --now vnc-clip@mt-left vnc-clip@mt-right \
                             vnc-clip@j7-left vnc-clip@j7-right
```

**Port reservation:** tile ports `5905`, `5906`, `5907` and `5911` are the
`5900+N` ports of displays `:5`, `:6`, `:7` and `:11` — never start a classic
VNC desktop on those display numbers or it will collide with a tile server.

The template unit (`vnc-clip@<tile>.service`, staged with this change)
maps instance names to regions:

| Instance | Canvas | Clip region | Port | Viewed by |
|----------|--------|-------------|------|-----------|
| `mt-left` | `:8` | `3840x1200+0+0` | 5907 | laptop (fullscreen viewer) |
| `mt-right` | `:8` | `2000x1200+3840+0` | 5911 | tablet (canvas mode) |
| `j7-left` | `:9` | `720x1280+0+0` | 5905 | J7 #1 |
| `j7-right` | `:9` | `720x1280+720+0` | 5906 | J7 #2 |

## Known trade-offs (why this is experimental)

- **The canvas WM is not Plasma.** Fedora's Plasma 6 ships no X11 session,
  so canvas tiles run jwm — same as the classic-mode desktops. If your
  main monitor becomes a tile, you lose the native session while in it
  (that's most of what mode B exists to soften).
- **Everything renders through VNC.** Loopback + Tight encoding is fast on
  a LAN, but video playback and compositing-heavy apps are non-native.
- **Mixed pixel densities.** The monitor tile is a real monitor (96 DPI);
  the tablet and J7 tiles are hi-PPI panels showing 1:1 pixels with no
  per-tile DPI scaling — canvas fonts use one compromise `Xft.dpi` per
  canvas. Expect some "small text on the tablet" until tuned.
- **No deskflow on canvases by design.** Tiles are viewer-driven; giving
  a canvas a deskflow client too would create two input injectors driving
  the same pointer. The phone (`:3`) remains a classic deskflow screen.

## Compared to classic mode

| | Classic (deskflow) | Canvas tiles |
|--|--------------------|--------------|
| Screens | independent desktops | one shared desktop |
| Switch | edge-crossing (deskflow) | just move the mouse; no switching |
| Windows across devices | no | **yes** |
| Touch on device controls | only its own desktop | the shared cursor from any device |
| Main monitor keeps native session | yes | yes in mode B; no in mode A |
| Per-device DPI tuning | yes | no (one DPI per canvas) |

Both modes can run simultaneously; devices choose mode per viewer port.
