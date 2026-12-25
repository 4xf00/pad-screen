# pad-screen

Use an old Android tablet as a **real second monitor** for a Hyprland / Omarchy
desktop — over Wi-Fi or a USB cable, no root, no kernel modules, no EVDI.

Tested with a Xiaomi Mi Pad 1 (`mocha`, Tegra K1, Android 7.1.2, LineageOS,
armeabi-v7a) on Omarchy (Hyprland 0.57) driving an Intel NUC.

```
   ┌──────────────┐   Hyprland headless output  ┌──────────────┐
   │  Hyprland    │───(HEADLESS-N 2048x1536)────▶│   wayvnc     │──RFB──┐
   │  (host)      │                              │  127.0.0.1   │       │
   └──────────────┘                              └──────────────┘       │
                                                                        ▼
                                        Wi-Fi 192.168.10.125:53317 ┌──────────┐
                                        USB   adb reverse 5900     │  AVNC    │
                                                                   │ (tablet) │
                                                                   └──────────┘
```

The tablet is **not** mirrored — Hyprland creates an extra virtual output, so you
can drag windows onto it and use it as extra desktop space.

## Why this stack

| Option | Linux host | Real extended display | Needs root | Verdict |
|---|---|---|---|---|
| **AVNC + wayvnc** (this) | yes | yes (Hyprland headless output) | no | ✅ works on Hyprland |
| spacedesk | no (Windows only) | — | — | ❌ |
| Weylus | yes | mirror only | no | ❌ mirror, not extend |
| UScreen / encaje / subdisplay | yes | yes (EVDI / KDE virtual) | yes (dkms) | ❌ needs KDE or a kernel module |
| Sunshine + Moonlight | yes | needs a dummy display | partial | heavier, higher latency |

`wayvnc` on a **headless output** is the only combination that gives a genuine
extra display on wlroots without a kernel driver.

## What's in here

| File | Purpose |
|---|---|
| `pad-screen` | main script: `start / stop / status / install / uninstall` plus the internal `prepare / serve / guard` used by systemd |
| `systemd/pad-screen.service` | runs `wayvnc` on the headless output, `Restart=always` |
| `systemd/pad-screen-guard.service` + `.timer` | every 60 s: re-create the output if it vanished, strip stale monitor state |
| `install-wayvnc.sh` | unpacks `wayvnc` + `neatvnc` + `aml` into `~/.local/opt/wayvnc` (no `pacman -S`, no sudo) |

## Requirements

Host (Omarchy / Arch / any wlroots compositor):

- Hyprland (uses `hyprctl output create headless` and `hl.monitor()`)
- `python3`, `curl`, `bsdtar`
- `wayvnc` — via `./install-wayvnc.sh` or `pacman -S wayvnc`
- optional: `android-tools` (`adb`) for the USB transport and for auto-opening
  the client on the tablet

Tablet:

- any Android **5.0+** device
- **AVNC** — free, open source, on F-Droid:
  <https://f-droid.org/packages/com.gaurav.avnc/>
  (pick the ABI your device needs; older tablets are `armeabi-v7a` only)

```bash
# example: install AVNC on a 32-bit tablet over adb
curl -LO https://f-droid.org/repo/com.gaurav.avnc_53.apk
adb install -r com.gaurav.avnc_53.apk
```

## Install

```bash
git clone https://github.com/4xf00/pad-screen
cd pad-screen

./install-wayvnc.sh                      # only if wayvnc is not already installed
install -Dm755 pad-screen ~/.local/bin/pad-screen
mkdir -p ~/.config/systemd/user
cp systemd/pad-screen*.service systemd/pad-screen*.timer ~/.config/systemd/user/

systemctl --user daemon-reload
systemctl --user enable --now pad-screen.service pad-screen-guard.timer
```

Then on the tablet, add a server in AVNC:

| Field | Wi-Fi mode (default) | USB mode |
|---|---|---|
| Host | `192.168.10.125` (host LAN IP) | `127.0.0.1` |
| Port | `53317` | `5900` |
| Username / Password | *(empty — no auth)* | *(empty)* |

> **Port note.** 53317 is used for Wi-Fi because it is already open in a default
> `ufw` setup (KDE Connect / Warpinator). Change `WVNC_PORT` in
> `systemd/pad-screen.service` if you prefer 5900 and have opened it.
>
> **Host field.** AVNC resolves the host string as a hostname; do **not** type
> `192.168.10.125:53317` into the Host field — it must be split into Host and
> Port, or you get `no address associated with hostname`.

## Usage

```bash
pad-screen status     # monitors, service state, listener, RFB banner, tablet URI
pad-screen stop       # stop always, remove the headless output
pad-screen start      # start again (and auto-open AVNC on the tablet if adb is up)
pad-screen uninstall  # remove the systemd units
```

Configuration is via environment variables (set them in the unit's
`Environment=` lines):

| Var | Default | Meaning |
|---|---|---|
| `PAD_MODE` | `wifi` | `wifi` (bind `0.0.0.0:53317`) or `usb` (`127.0.0.1:5900` + `adb reverse`) |
| `PAD_GEOM` | `2048x1536@60` | headless output mode — match the tablet's panel |
| `PAD_SCALE` | `1` | output scale |
| `PAD_FPS` | `60` | wayvnc frame-rate cap (drop to `30` if the tablet's CPU decoder struggles) |
| `WVNC_PORT` | `53317` / `5900` | listen port |

## The disconnect bug (read this before filing issues)

On Omarchy the first version of this worked, then dropped the session every few
minutes with `Disconnected` on the tablet. The cause was **host-side** and worth
documenting because it is not obvious.

**Symptom chain**

```
host  wayvnc : Selected output HEADLESS-3 went away
host  wayvnc : Failed to capture cursor. The source probably went away   → process exits
tablet AVNC : NativeVnc: VNC server closed connection
tablet AVNC : java.io.IOException: Connection closed by server
```

The tablet is only reacting; the server closed first.

**Root cause.** Omarchy's monitor panel saves resolution/scale for *every*
output it sees — including Hyprland's `HEADLESS-*` virtual outputs — into
`~/.local/state/omarchy/monitors/settings`, with its own computed scale:

```
	0x1728	1.6		HEADLESS-2
	0x1728	3.2		HEADLESS-4     ← we set scale 1
3840x2160@144	0x0	1.25		HKC OVERSEAS LIMITED ANT27VU
```

Any `hyprctl reload` (panel save, hotplug, clamshell logic) re-applies that
saved value, Hyprland rebuilds the headless output at 1920×1080/scale 2, and the
`wl_output` wayvnc was capturing is destroyed. wayvnc treats a vanishing output
as fatal.

**Fix (three parts, all in this repo)**

1. **Strip stale state** — `pad-screen` deletes `HEADLESS` lines from
   `monitors/settings` and `monitors/workspaces` (backing them up as
   `*.bak.padscreen`). Runs in `prepare` and every `guard` tick.
2. **Pin the geometry in config** — a marked block in
   `~/.config/hypr/monitors.lua`, rewritten by `pad-screen` with the current
   output name on every `prepare`:

   ```lua
   -- pad-screen:begin
   hl.monitor({ output = "HEADLESS-4", mode = "2048x1536@60", position = "auto", scale = 1 })
   -- pad-screen:end
   ```

   A reload now re-applies *our* mode instead of the panel's stale one.
   Note: the Lua wrapper does **not** accept a regex for `output`, hence the
   exact name and the rewrite-on-create.
3. **Never re-apply a monitor rule to a live output** — doing so itself makes
   Hyprland rebuild the output and kills the running wayvnc. `ensure()` only
   applies geometry when it has just *created* the output.

Verified: two consecutive `hyprctl reload`s leave `HEADLESS-4` at 2048×1536/1
with an unchanged wayvnc PID, and zero `source went away` events afterwards
(previously 4 in 20 minutes).

**Also worth knowing:** the tablet's own screen timeout looks exactly like a
disconnect (AVNC keeps the session but the screen is off / lock screen is on
top). For a permanent second screen:

```bash
adb shell svc power stayon true    # keep awake while charging
```

## Known limitations

- **No multi-touch or stylus pressure** — AVNC is a plain VNC client. Touch
  arrives as a single pointer, so it behaves like a mouse.
- **Frame rate** — the tablet decodes in software. 60 fps is fine for static
  work; big scrolls can smear on a Tegra K1. Use `PAD_FPS=30` if so.
- **Wi-Fi bandwidth** — an 802.11n tablet tops out around 100 Mbit/s, which is
  plenty for desktop use but limits full-screen video. USB (`PAD_MODE=usb`) has
  lower latency and no AP dependency.
- **No auth on the VNC server.** In `wifi` mode it binds `0.0.0.0`, so anyone on
  the LAN can connect. If that matters, use `PAD_MODE=usb`, or bind a specific
  address with `PAD_BIND`.
- **Hyprland-specific** — relies on `hyprctl output create headless` and the
  Omarchy Lua config wrapper. Porting to Sway/KDE would need a different
  virtual-output mechanism (and probably root for EVDI).

## Troubleshooting

| Symptom | Check |
|---|---|
| `no address associated with hostname` on the tablet | Host field contains `ip:port`; split it |
| `Connection refused` | `pad-screen status` — is the listener up? wrong port? |
| Connects then drops every few minutes | `journalctl --user -u pad-screen.service \| grep 'went away'` — stale Omarchy monitor state; see above |
| Black screen, no cursor | tablet screen asleep/locked: `adb shell svc power stayon true` |
| Empty desktop, no windows | the headless output has its own workspace — drag a window over |
| `wayvnc missing` | run `./install-wayvnc.sh` |
| Output name keeps changing (`HEADLESS-3` → `-4`) | normal after a recreate; `pad-screen` rewrites the pinned block automatically |

Diagnostics:

```bash
pad-screen status
journalctl --user -u pad-screen.service -f
hyprctl monitors -j | jq -r '.[] | "\(.name) \(.width)x\(.height) scale=\(.scale)"'
```

## License

MIT
