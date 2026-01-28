#!/usr/bin/env python3
import argparse
import colorsys
import json
import os
import queue
import sys
import threading
import time
from dataclasses import asdict, dataclass
from typing import Optional, Tuple

import requests
from mss import mss
from PIL import Image


@dataclass
class EngineConfig:
    mode: str = "edges_lr"  # edges_lr | full
    display_index: int = 1
    fps: float = 5.0
    edge_thickness: float = 0.12
    smoothing: float = 0.25
    send_ha: bool = False
    ha_url: str = ""
    entity_id: str = ""
    transition: float = 0.0
    max_brightness: int = 200
    min_brightness: int = 5
    low_sat_threshold: float = 10.0
    min_hue_delta_deg: float = 4.0
    min_sat_delta: float = 3.0
    min_bri_delta: float = 10.0


class SharedConfig:
    def __init__(self, cfg: EngineConfig):
        self._cfg = cfg
        self._lock = threading.Lock()

    def get(self) -> EngineConfig:
        with self._lock:
            return EngineConfig(**asdict(self._cfg))

    def update(self, **kwargs) -> None:
        with self._lock:
            for k, v in kwargs.items():
                if not hasattr(self._cfg, k):
                    continue
                setattr(self._cfg, k, v)


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def hue_delta(a, b):
    d = abs(a - b) % 360.0
    return min(d, 360.0 - d)


def blend(prev, new, alpha):
    return prev * (1 - alpha) + new * alpha


def lr_edges_rgb(img: Image.Image, thickness_frac: float) -> Tuple[float, float, float]:
    w, h = img.size
    t_w = max(1, int(w * thickness_frac))
    left = img.crop((0, 0, t_w, h))
    right = img.crop((w - t_w, 0, w, h))

    small = (64, 36)
    edges = [left.resize(small), right.resize(small)]

    rs = gs = bs = 0.0
    total = 0
    for e in edges:
        for p in iter_pixels(e):
            total += 1
            rs += p[0]
            gs += p[1]
            bs += p[2]

    return rs / total, gs / total, bs / total


def full_rgb(img: Image.Image) -> Tuple[float, float, float]:
    small = (80, 45)
    down = img.resize(small)
    rs = gs = bs = 0.0
    total = 0
    for p in iter_pixels(down):
        total += 1
        rs += p[0]
        gs += p[1]
        bs += p[2]
    return rs / total, gs / total, bs / total


def iter_pixels(img: Image.Image):
    if hasattr(img, "get_flattened_data"):
        return img.get_flattened_data()
    return img.getdata()


def send_ha_update(cfg: EngineConfig, token: str, h: float, s: float, bri: float) -> None:
    if not cfg.ha_url or not cfg.entity_id:
        return

    bri = int(clamp(bri, cfg.min_brightness, cfg.max_brightness))
    payload = {
        "entity_id": cfg.entity_id,
        "hs_color": [round(h, 1), round(s, 1)],
        "brightness": bri,
        "transition": cfg.transition,
    }

    headers = {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}
    r = requests.post(
        f"{cfg.ha_url}/api/services/light/turn_on",
        headers=headers,
        json=payload,
        timeout=2,
    )
    r.raise_for_status()

def get_light_state(cfg: EngineConfig, token: str) -> Optional[dict]:
    if not cfg.ha_url or not cfg.entity_id:
        return None
    headers = {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}
    r = requests.get(
        f"{cfg.ha_url}/api/states/{cfg.entity_id}",
        headers=headers,
        timeout=2,
    )
    r.raise_for_status()
    return r.json()


def restore_light_state(cfg: EngineConfig, token: str, state: dict) -> None:
    if not cfg.ha_url or not cfg.entity_id:
        return
    headers = {"Authorization": f"Bearer {token}", "Content-Type": "application/json"}
    if state.get("state") != "on":
        requests.post(
            f"{cfg.ha_url}/api/services/light/turn_off",
            headers=headers,
            json={"entity_id": cfg.entity_id},
            timeout=2,
        )
        return

    attrs = state.get("attributes", {}) if isinstance(state, dict) else {}
    payload = {"entity_id": cfg.entity_id, "transition": 2}
    if "hs_color" in attrs:
        payload["hs_color"] = attrs["hs_color"]
    if "brightness" in attrs:
        payload["brightness"] = attrs["brightness"]
    requests.post(
        f"{cfg.ha_url}/api/services/light/turn_on",
        headers=headers,
        json=payload,
        timeout=2,
    )


def emit_status(cfg: EngineConfig, rgb: Tuple[int, int, int], h: float, s: float, v: float) -> None:
    r, g, b = rgb
    hex_color = f"#{r:02X}{g:02X}{b:02X}"
    msg = {
        "type": "status",
        "hex": hex_color,
        "rgb": [r, g, b],
        "hs": [round(h, 1), round(s, 1)],
        "v": round(v, 1),
        "config": asdict(cfg),
        "ts": time.time(),
    }
    print(json.dumps(msg), flush=True)


def parse_bool(val):
    if isinstance(val, bool):
        return val
    if isinstance(val, str):
        return val.lower() in {"1", "true", "yes", "on"}
    return False


def normalize_config_update(raw: dict) -> dict:
    out = {}
    if "mode" in raw:
        mode = raw["mode"]
        if mode in {"edges_lr", "full"}:
            out["mode"] = mode
    if "display_index" in raw:
        try:
            out["display_index"] = max(1, int(raw["display_index"]))
        except Exception:
            pass
    if "fps" in raw:
        try:
            out["fps"] = clamp(float(raw["fps"]), 1.0, 15.0)
        except Exception:
            pass
    if "edge_thickness" in raw:
        try:
            out["edge_thickness"] = clamp(float(raw["edge_thickness"]), 0.05, 0.25)
        except Exception:
            pass
    if "smoothing" in raw:
        try:
            out["smoothing"] = clamp(float(raw["smoothing"]), 0.05, 0.6)
        except Exception:
            pass
    if "send_ha" in raw:
        out["send_ha"] = parse_bool(raw["send_ha"])
    if "ha_url" in raw:
        out["ha_url"] = str(raw["ha_url"]).strip()
    if "entity_id" in raw:
        out["entity_id"] = str(raw["entity_id"]).strip()
    if "transition" in raw:
        try:
            out["transition"] = float(raw["transition"])
        except Exception:
            pass
    if "max_brightness" in raw:
        try:
            out["max_brightness"] = int(raw["max_brightness"])
        except Exception:
            pass
    if "min_brightness" in raw:
        try:
            out["min_brightness"] = int(raw["min_brightness"])
        except Exception:
            pass
    return out


def stdin_reader(stop_event: threading.Event, updates: queue.Queue):
    for line in sys.stdin:
        if stop_event.is_set():
            break
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except Exception:
            continue
        msg_type = msg.get("type")
        if msg_type == "stop":
            stop_event.set()
            break
        if msg_type == "ping":
            print(json.dumps({"type": "pong", "ts": time.time()}), flush=True)
            continue
        if msg_type == "set":
            cfg_update = normalize_config_update(msg.get("config", {}))
            if cfg_update:
                updates.put(cfg_update)


def list_displays():
    with mss() as sct:
        for idx, mon in enumerate(sct.monitors):
            if idx == 0:
                continue
            print(json.dumps({"index": idx, "width": mon["width"], "height": mon["height"]}))


def main():
    parser = argparse.ArgumentParser(description="Ambient color engine")
    parser.add_argument("--display", type=int, default=1)
    parser.add_argument("--fps", type=float, default=5.0)
    parser.add_argument("--mode", type=str, default="edges_lr")
    parser.add_argument("--edge", type=float, default=0.12)
    parser.add_argument("--smoothing", type=float, default=0.25)
    parser.add_argument("--send-ha", action="store_true")
    parser.add_argument("--ha-url", type=str, default="")
    parser.add_argument("--entity-id", type=str, default="")
    parser.add_argument("--transition", type=float, default=0.0)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--list-displays", action="store_true")
    args = parser.parse_args()

    if args.list_displays:
        list_displays()
        return

    cfg = EngineConfig(
        mode=args.mode if args.mode in {"edges_lr", "full"} else "edges_lr",
        display_index=max(1, args.display),
        fps=clamp(args.fps, 1.0, 15.0),
        edge_thickness=clamp(args.edge, 0.05, 0.25),
        smoothing=clamp(args.smoothing, 0.05, 0.6),
        send_ha=bool(args.send_ha),
        ha_url=args.ha_url.strip(),
        entity_id=args.entity_id.strip(),
        transition=args.transition,
    )

    token = os.environ.get("HA_TOKEN", "")
    if args.dry_run:
        cfg.send_ha = False

    shared = SharedConfig(cfg)
    updates = queue.Queue()
    stop_event = threading.Event()

    t = threading.Thread(target=stdin_reader, args=(stop_event, updates), daemon=True)
    t.start()

    filt: Optional[Tuple[float, float, float]] = None
    last_sent: Optional[Tuple[float, float, float]] = None
    last_status = 0.0

    initial_state = None
    if cfg.send_ha and token:
        try:
            initial_state = get_light_state(cfg, token)
        except Exception as e:
            print(json.dumps({"type": "warn", "message": f"HA state fetch failed: {e}"}), flush=True)

    backoff = 0.0
    next_ha_time = 0.0

    with mss() as sct:
        while not stop_event.is_set():
            t0 = time.time()

            while True:
                try:
                    update = updates.get_nowait()
                except queue.Empty:
                    break
                shared.update(**update)

            cfg = shared.get()
            monitors = sct.monitors
            mon_idx = clamp(cfg.display_index, 1, len(monitors) - 1)
            mon = monitors[int(mon_idx)]

            shot = sct.grab(mon)
            img = Image.frombytes("RGB", shot.size, shot.rgb)

            if cfg.mode == "full":
                r, g, b = full_rgb(img)
            else:
                r, g, b = lr_edges_rgb(img, cfg.edge_thickness)

            h, s, v = colorsys.rgb_to_hsv(r / 255.0, g / 255.0, b / 255.0)
            h, s, v = h * 360.0, s * 100.0, v * 255.0

            if filt is None:
                filt = (h, s, v)
            else:
                fh, fs, fv = filt
                h_use = fh if s < cfg.low_sat_threshold else h
                fh2 = blend(fh, h_use, cfg.smoothing) % 360.0
                fs2 = blend(fs, s, cfg.smoothing)
                fv2 = blend(fv, v, cfg.smoothing)
                filt = (
                    fh2,
                    clamp(fs2, 0.0, 100.0),
                    clamp(fv2, 0.0, 255.0),
                )

            fh, fs, fv = filt

            do_send = False
            if last_sent is None:
                do_send = True
            else:
                lh, ls, lv = last_sent
                if (
                    hue_delta(fh, lh) >= cfg.min_hue_delta_deg
                    or abs(fs - ls) >= cfg.min_sat_delta
                    or abs(fv - lv) >= cfg.min_bri_delta
                ):
                    do_send = True

            if cfg.send_ha and token:
                now = time.time()
                if do_send and now >= next_ha_time:
                    try:
                        send_ha_update(cfg, token, fh, fs, fv)
                        last_sent = (fh, fs, fv)
                        backoff = 0.0
                    except Exception as e:
                        print(json.dumps({"type": "warn", "message": f"HA update failed: {e}"}), flush=True)
                        backoff = 1.0 if backoff == 0.0 else min(backoff * 2.0, 30.0)
                        next_ha_time = now + backoff
            else:
                if do_send:
                    last_sent = (fh, fs, fv)

            now = time.time()
            if now - last_status >= 0.2:
                emit_status(cfg, (int(r), int(g), int(b)), fh, fs, fv)
                last_status = now

            interval = 1.0 / cfg.fps
            elapsed = time.time() - t0
            sleep_for = interval - elapsed
            if sleep_for > 0:
                time.sleep(sleep_for)

    if cfg.send_ha and token and initial_state is not None:
        try:
            restore_light_state(cfg, token, initial_state)
        except Exception as e:
            print(json.dumps({"type": "warn", "message": f"HA restore failed: {e}"}), flush=True)

    print(json.dumps({"type": "stopped", "ts": time.time()}), flush=True)


if __name__ == "__main__":
    try:
        main()
    except KeyboardInterrupt:
        print(json.dumps({"type": "stopped", "ts": time.time()}), flush=True)
