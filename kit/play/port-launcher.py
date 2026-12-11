#!/usr/bin/env python3
# port-launcher.py [--play-last] : the settings window in front of port-play.sh (from the Port kit launcher, version 2).
# What is new against port-launcher.py (kept as "Port: classic launcher"):
#  - sections (Picture / Performance / Controls / Advanced) and quick presets (Fast, Balanced, Quality, Strong PC);
#  - every picture option the kit has, incl. ray tracing (--rt), lighting quality 0-3 (--gi), output size, texture 4096;
#  - the window STAYS while the game runs: play-linux.sh runs as its own process (no terminal, so no 'Press Enter'),
#    its messages go to a log file this window shows; 'Stop the game' works; when the game ends, the window is there again
#    (the game covered it) with what happened; closing this window never stops the game;
#  - a close-game hotkey: a GNOME custom shortcut (like the F1 key sheet) that runs play-stop.sh; chosen here.
# Settings file: port-launcher.json in the kit folder (keys it does not know are kept).
import json, os, re, subprocess, sys, time
import gi
gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")   # else Gdk 4 loads first (imported before Gtk below)
from gi.repository import Gdk, Gio, GLib, Gtk

HERE = os.path.dirname(os.path.abspath(__file__))
PLAY = os.path.join(HERE, "port-play.sh")   # the portable kit (Xmem-APU)
STOP = os.path.join(HERE, "port-stop.sh")
CONF = os.path.join(os.path.dirname(HERE), "port-launcher.json")   # inside the kit folder
RUNLOG = os.path.join(os.path.dirname(HERE), "logs", "launcher-last.txt")   # play-linux.sh's messages of the last start
GAME = r"[v]ictory[-a-z0-9]*[.]exe[^ ]* run"   # the game itself (not a shell that names it)

# key, title, section, column, [(value, button text, what it means, measured cost)]
# Costs: frames per second against the default on our Radeon 880M, from the notes named; "" = no cost; "?" = not measured.
CHOICES = [
    ("scale", "Render size", "Picture", 0, [
        ("0.5", "50 %", "Default. The picture is drawn at half size, then enlarged by the upscaler.", ""),
        ("0.58", "58 %", "A little finer.", "-7 %"),
        ("0.67", "67 %", "Finer (1280x720 drawn for 1080p).", "-15 %"),
        ("0.75", "75 %", "Finer still (runs on Series S at 1080p, 2026-12-07).", "?"),
        ("1.0", "100 %", "Full size, no enlarging. On Series S only with the current game build (older builds crash at start).", "?")]),
    ("upscaler", "Upscaler", "Picture", 0, [
        ("game", "Game's own", "Default. The game's own upscaler.", ""),
        ("fsr4", "FSR 4.1", "AMD FSR 4.1: the sharpest in our stills.", "-5 %")]),
    ("output", "Output size", "Picture", 0, [
        ("native", "Game's", "Default: the game's own size (1920x1080 here). Render size applies to it.", ""),
        ("1280x720", "720p", "Smaller output: softer.", "?"),
        ("1664x936", "936p", "Between 720p and 1080p (1664x936, the game's own 900p-class size): a little sharper than 720p, cheaper than 1080p (helps ML frame generation).", "?"),
        ("2560x1440", "1440p", "Your screen's full width (2560x1440, thin bars top and bottom), sharper. 14-17 fps here at render 50 %, ~13 fps at 67 %.", "-15 %")]),
    ("textures", "Texture detail", "Picture", 0, [
        ("auto", "Auto", "Lowers textures to 512 px when memory is tight.", ""),
        ("1024", "High", "Default. Up to 1024 px, also in long sessions.", ""),
        ("2048", "Max", "Up to 2048 px. Same speed in 15 min here.", "0 %"),
        ("4096", "Ultra", "Up to 4096 px. Needs a lot of memory: for machines with much more of it.", "?")]),
    ("lod", "Draw distance", "Picture", 0, [
        ("1.0", "Full", "Default. Everything at the game's normal distance.", ""),
        ("0.5", "Medium", "Some far detail appears later.", "+7 %"),
        ("0.35", "Short", "More pop-in.", "+10 %")]),
    ("sharpen", "Sharpening", "Picture", 0, [
        ("off", "Off", "Default. The picture as the game draws it.", ""),
        ("0.2", "Light", "A little crisper (menus and text too). Home switches it off and on.", "0 %"),
        ("0.4", "Medium", "Crisper, some grain on edges.", "0 %"),
        ("0.7", "Strong", "Very crisp, visible grain.", "0 %")]),
    ("gi", "Lighting quality", "Picture", 1, [
        ("0", "Low", "Default. The game's cheapest bounce-light level; no visible difference in our tests.", ""),
        ("1", "Medium", "The game's own level on this console profile.", "-2 %"),
        ("2", "High", "The next level up: finer bounce-light weights.", "?"),
        ("3", "Ultra (test)", "Test, not tried yet: the top level, 16 times the light probes. For much stronger machines.", "?")]),
    ("rt", "Ray tracing", "Picture", 1, [
        ("off", "Off", "Default. A stand-in paints the light the game would trace.", ""),
        ("lite", "Lite (test)", "The game's own ray-traced light in dark rooms and mirrors, with fewer ray-traced reflections (water and glass look as with ray tracing off); distant shadows traced once. About 30 % cheaper than Low.", "+5 %"),
        ("fast", "Low", "The game's own ray-traced light; distant shadows are traced once at the start (~4 ms faster than High outdoors), so they may not follow the sun or long drives. Same as Medium indoors.", "-19 %"),
        ("on", "Medium", "Ray-traced light; distant shadows traced every 2nd frame (~2 ms faster than High outdoors, same picture). Ray tracing costs ~25 % fps; kit10.7 traces on the card's own RT unit (~4-5 % faster).", "-25 %"),
        ("full", "High", "Ray-traced light; distant shadows traced every frame (the most exact; ~2 ms slower than Medium outdoors).", "-28 %")]),
    ("light", "Light in shadows", "Picture", 1, [
        ("0.6", "Darker", "Less light in shadows and rooms.", "0 %"),
        ("0.8", "Normal", "Default. The stand-in for the traced light at the kit's level.", ""),
        ("1.0", "Brighter", "Brighter shadows and rooms.", "0 %"),
        ("1.2", "Brightest", "Brighter still.", "0 %")]),
    ("flicker", "Flicker fix", "Picture", 1, [
        ("on", "On", "Default. Fewer black or grey flashes on objects.", ""),
        ("off", "Off", "Without the fix (for comparing).", "?")]),
    ("cube", "Dark-flash fix", "Picture", 1, [
        ("on", "On", "Default. Shows dim light instead of black while reflection probes load. Turn off if rooms look flat or too bright.", ""),
        ("off", "Off", "Black while reflection probes load, as before kit10.3.", "")]),
    ("display", "Screen", "Picture", 1, [
        ("full", "Full screen", "Default. Alt+Tab or the Super key leaves it for a moment.", ""),
        ("window", "Window", "A normal window with a title bar.", "")]),
    ("console", "Console profile", "Performance", 0, [
        ("auto", "This machine's", "Default. Series S on a 32 GB machine; Series X with more memory on 48 GB or more (untested on such machines). port-env.sh shows what this machine gets.", ""),
        ("s", "Series S", "The cleanest picture on a 32 GB Radeon 880M machine.", ""),
        ("x", "Series X", "On a Radeon 880M Series X wants more graphics memory than it gets: expect some texture patches (purple, orange or dark), more often while driving. Series S gives the cleanest picture.", "0 %"),
        ("xmem", "Series X, more memory", "Series X with more graphics memory for its textures: far fewer texture patches. On a 32 GB machine it uses nearly all graphics memory, so the memory guard may close the game in a heavy scene.", "0 %"),
        ("x4k", "Series X 4K", "Series X at 4K output, for much stronger machines. On a Radeon 880M: the same texture patches as Series X, and about half the frames.", "-50 %")]),
    ("fg", "Frame generation (test)", "Performance", 0, [
        ("off", "Off", "Default.", ""),
        ("on", "On", "Smoother: about 1.7x the frames shown (real frames -14 %), ~45-50 ms more input lag. Trails behind fast-moving cars at a Radeon 880M's ~15-22 real fps (AMD needs 30+). The counter shows shown + real fps.", "-14 %"),
        ("carmask", "On + car mask (test)", "On, and in a car the real picture is used around your car and on the road under and behind it, so the car leaves no trail or second bumper; the area is found each frame and follows the car in turns and side views (none while the car stands still). Off on foot. Turns on the mouse & keyboard engine (it tells the game's seat).", "-14 %")]),
    ("pacing", "Frame pacing", "Performance", 0, [
        ("normal", "Normal", "Default. With frame generation the shown frames come in uneven pairs (one short, one long).", ""),
        ("steady", "Steady 30 (FG)", "With frame generation on: the game is held at 15 real frames a second, so every shown frame is evenly spaced (30 shown a second, smoother motion), for about 11 % fewer real frames. Does nothing when frame generation is off.", "-11 %")]),
    ("panel", "Frame-rate panel", "Performance", 0, [
        ("off", "Hidden", "Default. F3 shows it during play.", ""),
        ("small", "Small", "A small panel at the top left from the start; F3 hides it.", ""),
        ("full", "Full", "Frame rate and memory at the top left; F3 hides it.", "")]),
    ("keys", "Key layout", "Controls", 0, [
        ("larp", "LARP keys", "Default. LARP's layout: Shift = A, Space = X, Ctrl = L, Tab / mouse 4 = LB, Q / mouse 5 = RB, 1-4 and arrows = d-pad. The game's button pictures show these keys.", ""),
        ("kit", "Kit keys", "The earlier kit layout: Space = A (jump, climb), Shift = L (run), as the game's own prompts name them. The button pictures show these keys.", ""),
        ("native", "GTA-PC keys", "The layer's own PC layout; some controller prompts have no key.", "")]),
    ("kbm", "Mouse & keyboard engine (test)", "Controls", 0, [
        ("off", "Off", "Default. The mouse and keys as before.", ""),
        ("direct", "On (direct mouse camera)", "Test: the mouse turns the camera 1:1; mouse on the world map (click, drag, wheel zoom); the weapon wheel follows the mouse; in a car the camera waits 1.5 s before it re-centres (F8 cycles). Driving not yet tried. Only with the in-game menu On (not with ML frame generation).", ""),
        ("stick", "On (stick-style camera)", "The same, but the mouse turns the camera as before (like a stick).", "")]),
    ("mouse", "Mouse speed", "Controls", 0, [
        ("0.5", "Slow", "Half the normal turning speed.", ""), ("0.75", "Calm", "A little slower.", ""),
        ("1.0", "Normal", "Default.", ""), ("1.5", "Fast", "1.5 times as far.", ""), ("2.0", "Fastest", "Twice as far.", "")]),
    ("invert", "Mouse up/down", "Controls", 0, [
        ("off", "Normal", "Default.", ""), ("on", "Inverted", "Up and down swapped (as in a plane).", "")]),
    ("hotkey", "Close-game key", "Controls", 0, [
        ("<Control><Alt>q", "Ctrl+Alt+Q", "Closes the game at once from inside it (like 'Port: stop'). Wait until it has saved.", ""),
        ("<Control><Alt>End", "Ctrl+Alt+End", "The same on Ctrl+Alt+End.", ""),
        ("<Control><Shift>F12", "Ctrl+Shift+F12", "The same on Ctrl+Shift+F12.", ""),
        ("", "None", "No key: use 'Stop the game' here or 'Port: stop'.", "")]),
    ("kit", "Game build", "Advanced", 0, [
        ("current", "Current", "Default. The newest tested build (kit10.7: ray tracing on the card's own RT unit with Ray tracing On/Fast, also with frame generation / FSR 4.1).", "")]),
    ("feed", "Frame feed fix", "Advanced", 0, [
        ("on", "On", "Default. The graphics card waits less between frames.", ""),
        ("off", "Off", "Without it (for comparing how the controls feel).", "-3 %")]),
    ("hangfix", "GPU hang guard", "Advanced", 0, [
        ("on", "On", "Default. Our graphics-driver workaround against rare GPU hangs.", ""),
        ("off", "Off", "The stock driver (for comparing).", "+1 %")]),
]
SECTIONS = ["Picture", "Performance", "Controls", "Advanced"]
DEFAULT = {k: opts[0][0] for k, *_, opts in CHOICES}
DEFAULT.update(scale="0.5", textures="1024", lod="1.0", light="0.8", gi="0", power="35", mouse="1.0")
# Quick presets set the picture and performance rows only (not controls or advanced).
PRESETS = {
    "Fast": dict(scale="0.5", upscaler="game", output="native", textures="1024", lod="0.5", gi="0", rt="off", console="s", power="40"),
    "Balanced": dict(scale="0.5", upscaler="game", output="native", textures="1024", lod="1.0", gi="0", rt="off", console="auto", power="35"),
    "Quality": dict(scale="0.67", upscaler="fsr4", output="native", textures="2048", lod="1.0", gi="1", rt="off", console="s", power="40"),
    "Strong PC": dict(scale="0.5", upscaler="fsr4", output="native", textures="2048", lod="1.0", gi="2", rt="on", console="x4k", power="35"),
}
PRESET_HINT = {"Fast": "Most frames per second: shorter draw distance, 40 W.", "Balanced": "The kit's default.",
               "Quality": "Finer picture: FSR 4.1, 67 %, max textures, the game's lighting level, 40 W.",
               "Strong PC": "For much stronger machines (e.g. Ryzen AI Max+ 395): Series X 4K, lighting High, ray tracing. Not tried on one."}


def load():
    try:
        with open(CONF) as f:
            data = json.load(f)
    except (OSError, ValueError):
        data = {}
    data.setdefault("presets", {})
    last = data.get("last", {})
    if last.get("keys") == "pad":   # E156: the old default ('Controller keys') is now LARP keys
        last["keys"] = "larp"
    if isinstance(last.get("flicker"), bool):   # the classic launcher stores a bool
        last["flicker"] = "on" if last["flicker"] else "off"
    data["last"] = {**DEFAULT, **last}
    return data


def save(data):
    os.makedirs(os.path.dirname(CONF), exist_ok=True)
    out = json.loads(json.dumps(data))
    for s in [out["last"], *out["presets"].values()]:   # the classic launcher reads 'flicker' as a bool
        if isinstance(s.get("flicker"), str):
            s["flicker"] = s["flicker"] == "on"
    with open(CONF + ".tmp", "w") as f:
        json.dump(out, f, indent=1)
    os.replace(CONF + ".tmp", CONF)


def flags(s):
    """play-linux.sh's flags for settings s."""
    f = [f"--scale={s['scale']}", f"--lod={s['lod']}", f"--textures={s['textures']}", f"--sharpen={s['sharpen']}",
         f"--power={s['power']}", f"--light={s['light']}", f"--output={s['output']}", f"--panel={s['panel']}",
         f"--mouse={s['mouse']}", f"--gi={s['gi']}"]
    f += ["--flickerfix" if s["flicker"] == "on" else "--no-flickerfix"]
    f += ["--windowed"] if s["display"] == "window" else []
    f += ["--invert-y"] if s["invert"] == "on" else []
    f += {"native": ["--native"], "kit": ["--keys=kit"]}.get(s["keys"], [])   # E156: larp = play-linux default
    f += {"fsr": ["--fsr"], "fsr4": ["--fsr4"]}.get(s["upscaler"], [])
    f += {"s": ["--seriess"], "x": ["--seriesx"], "x4k": ["--seriesx4k"], "xmem": ["--seriesx-mem"]}.get(s["console"], [])   # auto: port-env's default
    f += {"lite": ["--rt-lite"], "fast": ["--rt-fast"], "on": ["--rt"], "full": ["--rt-full"]}.get(s["rt"], [])
    f += {"kit106": ["--kit106"], "kit105": ["--kit105"], "kit104": ["--kit104"], "kit101": ["--kit101"], "classic": ["--classic"]}.get(s["kit"], [])
    f += ["--no-cube-fix"] if s["cube"] == "off" else []
    f += {"on": ["--fg"], "carmask": ["--fg-carmask"], "ml": ["--fg-ml"]}.get(s["fg"], [])
    f += ["--steady"] if s["pacing"] == "steady" and s["fg"] != "off" else []   # 15 real fps on fixed ticks = even generated/real frames   # play-linux.sh: implies --fsr4, its own frame-generation exe (--fg-ml: 1080p unless Output is set)
    f += ["--no-feed"] if s["feed"] == "off" else []
    f += ["--no-hangfix"] if s["hangfix"] == "off" else []
    f += ["--no-menu"] if s.get("menu") == "off" else []   # E158: F10 menu + F7 first person (play-linux default on)
    f += {"direct": ["--kbm", "--mouse-camera=direct"], "stick": ["--kbm", "--mouse-camera=stick"]}.get(s["kbm"], [])   # E160 (test): upstream xmem's KB/M engine (E161: all four menu exes)
    return f


def game_running():
    return subprocess.run(["pgrep", "-f", GAME], stdout=subprocess.DEVNULL).returncode == 0


HOTKEY_BASE = "org.gnome.settings-daemon.plugins.media-keys"
HOTKEY_PATH = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/xmem-apu-close/"


def _key(b):
    """A GNOME accelerator in one spelling: '<Ctrl><Alt>Q' and '<Control><Alt>q' are the same key."""
    import re
    mods = sorted({{"ctrl": "control", "primary": "control"}.get(m.lower(), m.lower()) for m in re.findall(r"<([^>]+)>", b)})
    return "".join(f"<{m}>" for m in mods) + re.sub(r"<[^>]+>", "", b).lower()


def set_hotkey(binding):
    """The close-game key as a GNOME custom shortcut; '' removes it. Only our own entry (HOTKEY_PATH) is ever written or
    removed; a key another custom shortcut already has is not taken. Returns a line for the user (or '')."""
    import ast
    try:
        cur = subprocess.run(["gsettings", "get", HOTKEY_BASE, "custom-keybindings"], capture_output=True, text=True, check=True).stdout.strip()
        paths = [] if cur.startswith("@as") or not cur else list(ast.literal_eval(cur))
        one = f"{HOTKEY_BASE}.custom-keybinding:{HOTKEY_PATH}"
        if binding:
            for p in paths:
                if p == HOTKEY_PATH:
                    continue
                other = subprocess.run(["gsettings", "get", f"{HOTKEY_BASE}.custom-keybinding:{p}", "binding"], capture_output=True, text=True).stdout.strip().strip("'")
                if other and _key(other) == _key(binding):
                    name = subprocess.run(["gsettings", "get", f"{HOTKEY_BASE}.custom-keybinding:{p}", "name"], capture_output=True, text=True).stdout.strip().strip("'")
                    return f"close-game key NOT set: {binding} is already your shortcut '{name}' (pick another key)"
            subprocess.run(["gsettings", "set", one, "name", "Xmem-APU close game"], check=True)
            subprocess.run(["gsettings", "set", one, "command", STOP], check=True)
            subprocess.run(["gsettings", "set", one, "binding", binding], check=True)
            if HOTKEY_PATH not in paths:
                subprocess.run(["gsettings", "set", HOTKEY_BASE, "custom-keybindings", str(paths + [HOTKEY_PATH])], check=True)
            return ""
        if HOTKEY_PATH in paths:
            subprocess.run(["gsettings", "set", HOTKEY_BASE, "custom-keybindings", str([p for p in paths if p != HOTKEY_PATH])], check=True)
        subprocess.run(["gsettings", "reset-recursively", one])
        return ""
    except (OSError, ValueError, SyntaxError, subprocess.CalledProcessError) as e:
        print("close-game key not set:", e, file=sys.stderr)
        return f"close-game key not set: {e}"


CSS = b"""
.title { font-size: 20pt; font-weight: bold; }
.head { font-weight: bold; }
.hint { color: #9aa4ad; font-size: 9.5pt; }
.cost-up { color: #6cc070; font-weight: bold; }
.cost-down { color: #f0a640; font-weight: bold; }
.cost-none { color: #7d8590; }
.status { font-size: 11pt; }
.running { color: #6cc070; font-weight: bold; }
.warn { color: #f0a640; }
.cmd { color: #7d8590; font-family: monospace; font-size: 8.5pt; }
.play { font-size: 16pt; font-weight: bold; padding: 6px 48px; }
.preset { padding: 4px 18px; }
"""


class Launcher:
    def __init__(self):
        self.data = load()
        self.s = dict(self.data["last"])
        self.buttons, self.hints, self.costs = {}, {}, {}
        self.loading = False
        self.child = None   # our play-linux.sh
        self.started = 0
        self.win = None

    # ---------- window ----------
    def build(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12, margin=20)
        top = Gtk.Box(spacing=12)
        t = Gtk.Label(label="Port: play", xalign=0)
        t.get_style_context().add_class("title")
        top.pack_start(t, False, False, 0)
        self.state = Gtk.Label(xalign=1)
        self.state.get_style_context().add_class("status")
        top.pack_end(self.state, False, False, 0)
        box.pack_start(top, False, False, 0)

        # quick presets + my settings
        pre = Gtk.Box(spacing=6)
        lab = Gtk.Label(label="Quick:", xalign=0)
        lab.get_style_context().add_class("head")
        pre.pack_start(lab, False, False, 0)
        self.quick = {}
        for name in PRESETS:
            b = Gtk.Button(label=name)
            b.get_style_context().add_class("preset")
            b.set_tooltip_text(PRESET_HINT[name])
            b.connect("clicked", self.on_quick, name)
            self.quick[name] = b
            pre.pack_start(b, False, False, 0)
        pre.pack_start(Gtk.Separator(orientation=Gtk.Orientation.VERTICAL), False, False, 8)
        pre.pack_start(Gtk.Label(label="My settings:"), False, False, 0)
        self.presets = Gtk.ComboBoxText()
        self.presets.connect("changed", self.on_preset)
        pre.pack_start(self.presets, True, True, 0)
        for text, cb in (("Save as…", self.on_save), ("Delete", self.on_delete)):
            b = Gtk.Button(label=text)
            b.connect("clicked", cb)
            pre.pack_start(b, False, False, 0)
        box.pack_start(pre, False, False, 0)
        self.quick_hint = Gtk.Label(xalign=0)
        self.quick_hint.get_style_context().add_class("hint")
        box.pack_start(self.quick_hint, False, False, 0)

        # sections
        nb = Gtk.Notebook()
        grids = {}
        for sec in SECTIONS:
            g = Gtk.Grid(column_spacing=14, row_spacing=2, margin=14)
            grids[sec] = (g, [0, 0])
            nb.append_page(g, Gtk.Label(label=f"  {sec}  "))
        for key, title, sec, col, options in CHOICES:
            g, rows = grids[sec]
            r = rows[col]
            c = 3 * col
            h = Gtk.Label(label=title, xalign=0, valign=Gtk.Align.CENTER)
            h.get_style_context().add_class("head")
            g.attach(h, c, r, 1, 1)
            seg = Gtk.Box(spacing=0, halign=Gtk.Align.START)
            seg.get_style_context().add_class("linked")
            group = None
            for value, text, *_ in options:
                b = Gtk.RadioButton.new_with_label_from_widget(group, text)
                b.set_mode(False)
                group = group or b
                b.connect("toggled", self.on_choice, key, value)
                self.buttons[(key, value)] = b
                seg.pack_start(b, False, False, 0)
            g.attach(seg, c + 1, r, 1, 1)
            cost = Gtk.Label(xalign=0, width_chars=8)
            self.costs[key] = cost
            g.attach(cost, c + 2, r, 1, 1)
            hint = Gtk.Label(xalign=0, wrap=True, max_width_chars=58, margin_bottom=8)
            hint.get_style_context().add_class("hint")
            self.hints[key] = hint
            g.attach(hint, c + 1, r + 1, 2, 1)
            rows[col] = r + 2
            if col:
                h.set_margin_start(24)   # a gap between the two columns
        foot = Gtk.Label(xalign=0, wrap=True, label="Frames per second against the default, measured on a Radeon 880M (Radeon 880M); "
                         "'?' = not measured here. Each option's cost is on its own; together they add up roughly.")
        foot.get_style_context().add_class("hint")
        box.pack_start(nb, True, True, 0)
        box.pack_start(foot, False, False, 0)

        self.cmd = Gtk.Label(xalign=0, selectable=True, wrap=True)
        self.cmd.get_style_context().add_class("cmd")
        box.pack_start(self.cmd, False, False, 0)

        # status of the game + buttons
        end = Gtk.Box(spacing=10)
        self.stop = Gtk.Button(label="Stop the game")
        self.stop.connect("clicked", self.on_stop)
        end.pack_start(self.stop, False, False, 0)
        self.msg = Gtk.Label(xalign=0, wrap=True, max_width_chars=90, selectable=True)
        end.pack_start(self.msg, True, True, 0)
        self.play = Gtk.Button(label="Play")
        self.play.get_style_context().add_class("suggested-action")
        self.play.get_style_context().add_class("play")
        self.play.connect("clicked", self.on_play)
        end.pack_end(self.play, False, False, 0)
        box.pack_end(end, False, False, 0)

        self.fill_presets()
        self.show(self.s)
        self.tick()
        return box

    # settings -> widgets
    def show(self, s):
        self.loading = True
        self.s = {**DEFAULT, **s}
        for key, _, _, _, options in CHOICES:
            values = [o[0] for o in options]
            self.buttons[(key, self.s[key] if self.s[key] in values else values[0])].set_active(True)
        self.loading = False
        self.refresh()

    def limit_render(self):
        """Series S crashes at start above a 1440x810 render (E123 2026-12-07: 1715x965 and 1920x1080 crash, 1440x810 runs) unless
        the build has the render heap fix (kit10.5, VICTORY_PORT_RENDER_HEAP=1 = 'Current'): for older builds grey out those render
        sizes and step a too-large choice down. Returns a note when it stepped down, else ''."""
        def ok(scale):
            if self.s["console"] != "s" or self.s["kit"] in ("current", "kit106", "kit105"):   # builds with the render heap fix; FG forces Current
                return True
            w, h = (1920, 1080) if self.s["output"] == "native" else map(int, self.s["output"].split("x"))
            return w * h * float(scale) ** 2 <= 1440 * 810 * 1.001
        values = [o[0] for o in next(c for c in CHOICES if c[0] == "scale")[4]]
        for v in values:
            self.buttons[("scale", v)].set_sensitive(ok(v))
        if ok(self.s["scale"]):
            return ""
        was = self.s["scale"]
        self.s["scale"] = max((v for v in values if ok(v)), key=float)
        self.loading = True
        self.buttons[("scale", self.s["scale"])].set_active(True)
        self.loading = False
        return f" Set to {round(float(self.s['scale']) * 100)} %: {round(float(was) * 100)} % is too large for Series S with this game build (it crashes at start; the current build, kit10.6 and kit10.5 have the fix)."

    def lock_fg(self):
        """Frame generation runs only on its own FSR 4.1 exe: Upscaler fixed to FSR 4.1, Game build to Current, both greyed."""
        on = self.s["fg"] != "off"
        self.loading = True
        for key, forced in (("upscaler", "fsr4"), ("kit", "current")):
            if on:
                self.s[key] = forced
                self.buttons[(key, forced)].set_active(True)
            for (k, _), b in self.buttons.items():
                if k == key:
                    b.set_sensitive(not on)
        self.loading = False
        return on

    def refresh(self):
        fg = self.lock_fg()
        note = self.limit_render()
        for key, _, _, _, options in CHOICES:
            _, _, hint, cost = next(o for o in options if o[0] == self.s[key])
            self.hints[key].set_text(hint)
            c = self.costs[key]
            text = {"": "", "?": "? fps"}.get(cost, f"{cost} fps")
            c.set_text(text)
            for cl in ("cost-up", "cost-down", "cost-none"):
                c.get_style_context().remove_class(cl)
            c.get_style_context().add_class("cost-up" if cost.startswith("+") else "cost-down" if cost.startswith("-") else "cost-none")
        if note:
            self.hints["scale"].set_text(self.hints["scale"].get_text() + note)
        if fg:
            for key in ("upscaler", "kit"):
                self.hints[key].set_text(self.hints[key].get_text() + " Fixed while frame generation is on.")
        match = [n for n, p in PRESETS.items() if all(self.s[k] == v for k, v in p.items())]
        self.quick_hint.set_text(f"{match[0]}: {PRESET_HINT[match[0]]}" if match else "Your own mix (pick a quick preset or save it under a name).")
        self.cmd.set_text("port-play.sh " + " ".join(flags(self.s)))

    def fill_presets(self):
        self.loading = True
        self.presets.remove_all()
        for name in sorted(self.data["presets"]):
            self.presets.append(name, name)
        self.loading = False

    # widgets -> settings
    def on_choice(self, button, key, value):
        if button.get_active() and not self.loading:
            self.s[key] = value
            self.presets.set_active(-1)
            if key == "hotkey":
                said = set_hotkey(value)
                if said:
                    self.msg.set_text(said)
            self.refresh()

    def on_quick(self, _b, name):
        self.show({**self.s, **PRESETS[name]})
        self.presets.set_active(-1)

    def on_preset(self, combo):
        name = combo.get_active_id()
        if name and not self.loading:
            p = dict(self.data["presets"][name])
            if isinstance(p.get("flicker"), bool):
                p["flicker"] = "on" if p["flicker"] else "off"
            self.show(p)
            self.loading = True
            combo.set_active_id(name)
            self.loading = False

    def on_save(self, *_):
        d = Gtk.Dialog(title="Save these settings", transient_for=self.win, modal=True)
        d.add_buttons("Cancel", Gtk.ResponseType.CANCEL, "Save", Gtk.ResponseType.OK)
        e = Gtk.Entry(activates_default=True, placeholder_text="a name, e.g. Driving")
        d.set_default_response(Gtk.ResponseType.OK)
        d.get_content_area().pack_start(e, True, True, 12)
        d.show_all()
        name = e.get_text().strip() if d.run() == Gtk.ResponseType.OK else ""
        d.destroy()
        if name:
            self.data["presets"][name] = dict(self.s)
            save(self.data)
            self.fill_presets()
            self.loading = True
            self.presets.set_active_id(name)
            self.loading = False

    def on_delete(self, *_):
        name = self.presets.get_active_id()
        if name:
            del self.data["presets"][name]
            save(self.data)
            self.fill_presets()

    # ---------- the game ----------
    def on_play(self, *_):
        if self.child or game_running():
            return
        self.data["last"] = dict(self.s)
        save(self.data)
        os.makedirs(os.path.dirname(RUNLOG), exist_ok=True)
        with open(RUNLOG, "w") as log:   # no terminal: play-linux.sh skips its 'Press Enter' (it asks only on a terminal)
            self.child = subprocess.Popen([PLAY] + flags(self.s), stdin=subprocess.DEVNULL, stdout=log,
                                          stderr=subprocess.STDOUT, start_new_session=True)
        self.started = time.time()
        self.msg.set_text("starting…")
        self.tick()

    def on_stop(self, *_):
        self.msg.set_text("stopping the game…")
        subprocess.Popen([STOP], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

    def lines(self):
        try:
            with open(RUNLOG, errors="replace") as f:
                return [l.strip() for l in f if l.startswith(("==", "!!"))]
        except OSError:
            return []

    def tick(self):
        """Every 2 s: is the game running (ours or not), what did play-linux.sh say, did it end?"""
        running = game_running()
        ours = self.child is not None and self.child.poll() is None
        if self.child is not None and not ours:   # our start has ended: back to the settings, with what happened
            said = self.lines()
            keep = [l for l in said if l.startswith("!!") or re.search(r"CRASHED|HUNG|HEAT GUARD|GPU reset|could not", l)]
            last = [l for l in said if "game ended" in l]
            self.msg.set_text("\n".join(l[3:] for l in keep + (last or said[-1:])) or "ended")
            self.msg.get_style_context().add_class("warn") if keep else self.msg.get_style_context().remove_class("warn")
            self.child = None
            if self.win:
                self.win.present()
        elif ours:
            said = self.lines()
            if said:
                self.msg.set_text(said[-1][3:])
        busy = running or ours
        mins = int((time.time() - self.started) / 60) if ours else 0
        self.state.set_text(("Game running" + (f" · {mins} min" if ours else "")) if running else ("Starting…" if ours else "Ready"))
        sc = self.state.get_style_context()
        sc.add_class("running") if busy else sc.remove_class("running")
        self.stop.set_sensitive(busy)
        self.play.set_sensitive(not busy)
        self.play.set_label("Running" if busy else "Play")
        return True


def style():
    Gtk.Settings.get_default().set_property("gtk-application-prefer-dark-theme", True)
    css = Gtk.CssProvider()
    css.load_from_data(CSS)
    Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(), css, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)


def main():
    app = Gtk.Application(application_id="local.xmemapu.launcher", flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE)
    ui = Launcher()

    def on_cmd(a, cmdline):
        first = ui.win is None
        if first:
            style()
            ui.win = Gtk.ApplicationWindow(application=a, title="Port: play")
            ui.win.add(ui.build())
            ui.win.show_all()
            GLib.timeout_add_seconds(2, ui.tick)
            if ui.data["last"].get("hotkey"):
                said = set_hotkey(ui.data["last"]["hotkey"])   # keep the shortcut as chosen (e.g. after the classic launcher)
                if said:
                    ui.msg.set_text(said)
        ui.win.present()
        if "--play-last" in cmdline.get_arguments()[1:]:
            ui.on_play()
        return 0

    app.connect("command-line", on_cmd)
    sys.exit(app.run(sys.argv))


if __name__ == "__main__":
    main()
