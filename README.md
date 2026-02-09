<img src="assets/cover_photo.png" alt="AmbientMac cover" width="900">

# AmbientMac

AmbientMac samples your screen colors and drives a Home Assistant light to match. It can run in two modes:

- **Headless**: just the Python engine (best for scripting / servers / minimal setup)
- **Menu bar app**: a macOS status bar UI to start/stop and tune settings live

All contributions are welcome

## Features

- Screen sampling with edge‑only or full‑screen modes
- HSV smoothing to avoid jitter
- Live configuration updates via NDJSON stdin/stdout
- Home Assistant light updates with backoff and state restore on stop
- macOS menu bar app with sliders, display selection, and color preview
- Auto-stop in the menu bar app when the Mac is locked, sleeping, or powering off

## Choose your mode

### A) Headless (Python engine)

**Setup**

```bash
cd engine
python3 -m venv venv
./venv/bin/pip install -r requirements.txt
```

**Run (preview‑only, no Home Assistant)**

```bash
./venv/bin/python ./ambient_engine.py --mode full --fps 5 --dry-run
```

**Run with Home Assistant**

```bash
export HA_TOKEN="YOUR_LONG_LIVED_TOKEN"
./venv/bin/python ./ambient_engine.py \
  --mode edges_lr --fps 5 --send-ha \
  --ha-url http://YOUR_HA_IP:8123 \
  --entity-id light.bed_led_strip
```

macOS will prompt for **Screen Recording** permission for the app you run the engine from (Terminal, Python, etc.).

### B) Menu bar app (macOS)

<img src="assets/menu.png" alt="Menu bar app" width="320">


**Setup**

1) Create the Python venv (same as above).
2) Open `app/AmbientMac.xcodeproj` in Xcode.
3) Product → Scheme → Edit Scheme… → Run → Options → **Use custom working directory** → set to repo root.
4) Run the app.

**Configure**

- Open **Settings…** from the menu bar
- Enter Home Assistant URL + Entity ID + Token (stored in Keychain)
- Use **Test Connection** to verify

macOS will prompt for **Screen Recording** and **Local Network** permissions for the built app.

## How it works

- The Python engine reads NDJSON config updates from stdin and emits NDJSON status on stdout.
- The app launches the engine via `Process`, sends config changes, and reads status to update the UI.
- When stopped, the engine restores the original light color/brightness using a 2s transition.

## Engine protocol (NDJSON)

**Input**

```json
{"type":"set","config":{"mode":"edges_lr","fps":5,"smoothing":0.25}}
```

```json
{"type":"stop"}
```

**Output**

```json
{"type":"status","hex":"#AABBCC","rgb":[170,187,204],"config":{...},"ts":1737936000}
```

## Troubleshooting

- **All black preview**: verify Screen Recording permission and correct display index. For development mode try removing the app from recording permission list before running.
- **HA timeouts**: check Zigbee device health; reduce FPS; use IP instead of `.local` hostname.
- **Local Network errors**: enable AmbientMac in System Settings → Privacy & Security → Local Network.

## License

MIT
