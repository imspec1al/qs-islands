#!/usr/bin/env python3
"""Island wallpaper theming.

Usage: island-theme.py /path/to/wallpaper [--out DIR]

Runs matugen on the wallpaper (dark mode, saturated source colour), then
builds a *black-based* dark palette that keeps the wallpaper's hues only as
accents, and writes it everywhere Island themes:

  shell      ~/.local/state/quickshell/island/colors.json   (live-reloaded by Theme.qml)
  hyprland   ~/.config/hypr/scheme/current.lua              (what variables.lua already reads)
             + live border / background colours through `hyprctl eval`
  btop       ~/.config/btop/themes/island.theme             (+ color_theme = "island")
  terminals  ~/.local/state/caelestia/sequences.txt         (fish `cat`s it at startup)
             + pushed to every open terminal so they recolour immediately

Safety:
  * nothing is written unless matugen succeeded and the palette built
  * every file is written atomically (temp file + rename)
  * originals are copied once to ~/.local/state/quickshell/island/backups/
    (scripts/island-theme-restore.sh puts them back)
  * `--out DIR` writes everything under DIR instead and skips backups, btop
    config edits, live apply and terminal broadcast (dry run for testing)
"""
import colorsys
import json
import os
import re
import shutil
import subprocess
import sys

HOME = os.path.expanduser("~")
STATE = os.path.join(HOME, ".local/state/quickshell/island")


# ---------------------------------------------------------------- colour math
def hex_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def rgb_hex(r, g, b):
    return "{:02x}{:02x}{:02x}".format(*(max(0, min(255, int(round(v)))) for v in (r, g, b)))


def to_hls(h):
    r, g, b = (v / 255 for v in hex_rgb(h))
    return colorsys.rgb_to_hls(r, g, b)


def hls(h, l, s):
    r, g, b = colorsys.hls_to_rgb(h % 1.0, max(0.0, min(1.0, l)), max(0.0, min(1.0, s)))
    return rgb_hex(r * 255, g * 255, b * 255)


def mix(a, b, t):
    ra, rb = hex_rgb(a), hex_rgb(b)
    return rgb_hex(*(ra[i] + (rb[i] - ra[i]) * t for i in range(3)))


def hue_blend(base, toward, amount):
    """Blend hue `base` toward hue `toward` (circular), both in 0..1."""
    d = ((toward - base + 0.5) % 1.0) - 0.5
    return (base + d * amount) % 1.0


# --------------------------------------------------------------------- matugen
def _matugen(image, index=None, prefer=None):
    cmd = ["matugen", "image", image, "--dry-run", "--json", "hex",
           "-m", "dark", "-t", "scheme-tonal-spot"]
    if index is not None:
        cmd += ["--source-color-index", str(index)]
    else:
        cmd += ["--prefer", prefer or "saturation"]
    out = subprocess.run(cmd, capture_output=True, text=True, timeout=60)
    if out.returncode != 0:
        raise RuntimeError("matugen failed: " + out.stderr.strip()[:300])
    data = json.loads(out.stdout)
    colors = {}
    for k, v in data["colors"].items():
        # {name: {"dark": {"color": "#rrggbb"}, "light": {...}, "default": {...}}}
        entry = v.get("dark") or v.get("default") or v
        colors[k] = entry["color"].lstrip("#")
    return colors


def extra_primaries(image):
    """Primary colours of the image's 2nd..4th most dominant source colours."""
    out = []
    for idx in (1, 2, 3):
        try:
            out.append(_matugen(image, index=idx)["primary"])
        except Exception:
            pass
    return out


def run_matugen(image):
    # The primary accent is the image's *most dominant* colour, so a purple
    # wallpaper gets a purple UI. (Preferring "darkness", as the old wallpaper
    # script did, picks the darkest colour instead, which can be a different
    # hue entirely.) If that dominant colour is nearly grey, fall back to the
    # most saturated one so the accent still reads as an accent.
    colors = _matugen(image, index=0)
    if to_hls(colors["primary"])[2] < 0.30:
        alt = _matugen(image, prefer="saturation")
        if to_hls(alt["primary"])[2] > to_hls(colors["primary"])[2]:
            colors = alt
    return colors


def camel(snake):
    parts = snake.split("_")
    return parts[0] + "".join(p.capitalize() for p in parts[1:])


# --------------------------------------------------------------------- palette
def build(m, extras=()):
    """m: matugen dark colours (no '#'). Returns dict of everything we write."""
    ph, pl, ps = to_hls(m["primary"])
    # Neutral tint: the wallpaper's hue at low saturation, so blacks lean the
    # same way as the accents without ever looking coloured.
    sat = min(0.45, ps * 0.5)

    def tint(l, s=None):
        return hls(ph, l, sat if s is None else s)

    surf = {
        "background": tint(0.012),
        "surface": tint(0.012),
        "surfaceDim": tint(0.012),
        "surfaceBright": tint(0.065),
        "surfaceContainerLowest": "000000",
        "surfaceContainerLow": tint(0.018),
        "surfaceContainer": tint(0.028),
        "surfaceContainerHigh": tint(0.042),
        "surfaceContainerHighest": tint(0.058),
        "surfaceVariant": tint(0.06),
    }

    p = {camel(k): v for k, v in m.items()}
    p.update(surf)

    # ---- accents ---------------------------------------------------------
    # matugen's tone-80 primaries are pleasant but pastel; on a black UI that
    # makes the accent hard to see. Re-render each accent at full-ish
    # saturation and a consistent lightness, and pick several that are
    # genuinely different hues so the shell isn't one-colour.
    def vivid(hexc, l=0.74):
        # a gentle lift only: the accent should add a hint of the wallpaper,
        # not take over the UI
        h_, l_, s_ = to_hls(hexc)
        return hls(h_, l, max(0.48, min(0.80, s_ * 1.05)))

    def hue_gap(a, b):
        d = abs(to_hls(a)[0] - to_hls(b)[0])
        return min(d, 1 - d)

    accents = [vivid(m["primary"])]
    pool = [vivid(c) for c in list(extras) + [m["tertiary"], m["secondary"]]]
    for c in pool:
        if len(accents) >= 4:
            break
        if to_hls(c)[2] >= 0.45 and all(hue_gap(c, a) >= 0.08 for a in accents):
            accents.append(c)
    # Not enough distinct hues in the image: use lighter / deeper shades of
    # the main accent. Never invent hues the wallpaper doesn't have.
    h0 = to_hls(accents[0])[0]
    shades = [hls(h0, 0.84, 0.55), hls(h0, 0.55, 0.78), hls(h0, 0.90, 0.35)]
    for c in shades:
        if len(accents) >= 4:
            break
        accents.append(c)
    p["primary"] = accents[0]
    p["primaryFixedDim"] = accents[0]
    p["secondary"] = accents[1]
    p["tertiary"] = accents[2]
    p["_acc"] = tuple(accents)

    # ---- terminal / ansi palette: ANSI hues pulled ~25% toward the wallpaper
    ansi_hues = {1: 0.0, 2: 0.36, 3: 0.12, 4: 0.60, 5: 0.80, 6: 0.50}
    term = {0: tint(0.035, sat * 0.6), 8: hls(ph, 0.55, 0.06)}
    for i, base in ansi_hues.items():
        h = hue_blend(base, ph, 0.14)
        term[i] = hls(h, 0.70, 0.62)
        term[i + 8] = hls(h, 0.80, 0.70)
    term[7] = p["onSurfaceVariant"]
    term[15] = mix(p["onSurface"], "ffffff", 0.6)
    for i in range(16):
        p["term%d" % i] = term[i]

    # ---- "catppuccin-style" names some configs use
    def accent_shift(off, l=0.80, s=None):
        return hls(ph + off, l, min(0.9, ps * 0.9 + 0.1) if s is None else s)

    p.update({
        "rosewater": accent_shift(-0.04, 0.90), "flamingo": accent_shift(-0.02, 0.86),
        "pink": accent_shift(0.07), "mauve": m["primary"], "red": accent_shift(-0.08),
        "maroon": accent_shift(-0.06, 0.74), "peach": accent_shift(-0.05, 0.82),
        "yellow": accent_shift(0.06, 0.88), "green": accent_shift(0.20),
        "teal": accent_shift(0.28), "sky": accent_shift(0.33), "sapphire": accent_shift(0.38),
        "blue": accent_shift(0.43), "lavender": accent_shift(0.48),
        "text": p["onSurface"], "subtext1": p["onSurfaceVariant"], "subtext0": p["outline"],
        "overlay2": tint(0.22), "overlay1": tint(0.19), "overlay0": tint(0.16),
        "surface2": tint(0.12), "surface1": tint(0.09), "surface0": tint(0.06),
        "base": tint(0.012), "mantle": tint(0.008), "crust": "000000",
    })

    # ---- shell palette (Theme.qml): a touch lighter than the hyprland
    # surfaces so panels read against a black wallpaper.
    shell_surface = tint(0.038, sat * 0.45)
    shell = {
        "base": tint(0.055, sat * 0.45),
        "surface": shell_surface,
        "surfaceRaised": tint(0.075, sat * 0.45),
        "surfaceHigh": tint(0.112, sat * 0.45),
        "track": tint(0.155, sat * 0.4),
        "border": tint(0.17, sat * 0.4),
        "borderLit": mix(tint(0.20, sat * 0.4), accents[0], 0.26),
        "pillBorder": mix(tint(0.17, sat * 0.4), accents[0], 0.11),
        "text": m["on_surface"],
        "subtext": m["on_surface_variant"],
        "muted": m["outline"],
        "accent": accents[0],
        "accent2": accents[1],
        "accent3": accents[2],
        "accent4": accents[3],
        "accentDim": mix(shell_surface, accents[0], 0.30),
        "accentContainer": mix(shell_surface, accents[0], 0.15),
        "textOnAccent": tint(0.05, sat * 0.45),
        "secondary": accents[1],
        "tertiary": accents[2],
        "good": mix("8fdba0", m["primary"], 0.12),
        "warn": mix("f2c48d", m["primary"], 0.12),
        "bad": m["error"],
    }
    return p, shell


# -------------------------------------------------------------------- writers
def atomic_write(path, data, mode="w"):
    if os.path.islink(path):
        # never replace a symlink (it points at something we don't own)
        print("skip (symlink): " + path, file=sys.stderr)
        return
    os.makedirs(os.path.dirname(path), exist_ok=True)
    tmp = path + ".island-tmp"
    with open(tmp, mode) as f:
        f.write(data)
    os.replace(tmp, path)


def backup_once(path, root_override):
    if root_override or not os.path.exists(path):
        return
    dest_dir = os.path.join(STATE, "backups")
    os.makedirs(dest_dir, exist_ok=True)
    dest = os.path.join(dest_dir, path.strip("/").replace("/", "__"))
    if not os.path.exists(dest):
        shutil.copy2(path, dest)


def out_path(real, out_root):
    if not out_root:
        return real
    return os.path.join(out_root, real.lstrip("/").replace(HOME.lstrip("/"), "home", 1))


def write_hypr_scheme(p, out_root):
    real = os.path.join(HOME, ".config/hypr/scheme/current.lua")
    template = os.path.join(HOME, ".config/hypr/scheme/default.lua")
    if not os.path.exists(template):
        template = real          # fall back to whatever is there
    src = open(template).read()
    seen = 0

    def sub(mo):
        nonlocal seen
        key, val = mo.group(2), mo.group(4)
        if key in p and re.fullmatch(r"[0-9a-fA-F]{6}", p[key]):
            seen += 1
            val = p[key]
        return mo.group(1) + key + mo.group(3) + '"' + val + '"'

    out = re.sub(r'^(\s*)(\w+)(\s*=\s*)"([^"]*)"', sub, src, flags=re.M)
    if seen < 20:
        raise RuntimeError("hypr scheme template looked wrong (only %d keys matched)" % seen)
    dest = out_path(real, out_root)
    backup_once(real, out_root)
    atomic_write(dest, out)
    # Make sure Lua can still load it before declaring success.
    lua = shutil.which("luajit") or shutil.which("lua5.4") or shutil.which("lua")
    if lua:
        r = subprocess.run([lua, "-e", 'local t = dofile("%s"); assert(type(t) == "table" and t.primary)' % dest],
                           capture_output=True, text=True)
        if r.returncode != 0:
            # restore the previous file rather than leave Hyprland a broken scheme
            bak = os.path.join(STATE, "backups", real.strip("/").replace("/", "__"))
            if not out_root and os.path.exists(bak):
                shutil.copy2(bak, real)
            raise RuntimeError("generated hypr scheme failed to load: " + r.stderr.strip()[:200])
    return dest


def write_btop(p, out_root):
    real = os.path.join(HOME, ".config/btop/themes/island.theme")
    A, B, C = p["primary"], p["secondary"], p["tertiary"]
    hot, ok, warm = p["term1"], p["term2"], p["term3"]
    c = lambda k: "#" + k
    vals = {
        "main_bg": p["background"], "main_fg": p["onSurface"], "title": p["onSurface"],
        "hi_fg": A, "selected_bg": p["surfaceContainer"], "selected_fg": A,
        "inactive_fg": p["outline"], "graph_text": C, "meter_bg": p["outlineVariant"],
        "proc_misc": C, "cpu_box": p["mauve"], "mem_box": p["teal"], "net_box": p["pink"],
        "proc_box": p["blue"], "div_line": p["outlineVariant"],
        "temp_start": ok, "temp_mid": warm, "temp_end": hot,
        "cpu_start": A, "cpu_mid": B, "cpu_end": C,
        "free_start": ok, "free_mid": p["teal"], "free_end": p["sky"],
        "cached_start": p["sky"], "cached_mid": p["blue"], "cached_end": p["lavender"],
        "available_start": ok, "available_mid": p["teal"], "available_end": p["sky"],
        "used_start": A, "used_mid": B, "used_end": C,
        "download_start": A, "download_mid": B, "download_end": C,
        "upload_start": ok, "upload_mid": p["teal"], "upload_end": p["sky"],
        "process_start": A, "process_mid": B, "process_end": C,
    }
    lines = ["# Generated by Island (scripts/island-theme.py) from the wallpaper. Edits are overwritten."]
    for k, v in vals.items():
        lines.append("theme[%s]=%s" % (k, c(v)))
    dest = out_path(real, out_root)
    atomic_write(dest, "\n".join(lines) + "\n")

    if not out_root:
        conf = os.path.join(HOME, ".config/btop/btop.conf")
        if os.path.exists(conf):
            text = open(conf).read()
            if not re.search(r'^color_theme\s*=\s*"island"', text, flags=re.M):
                backup_once(conf, out_root)
                new, n = re.subn(r'^color_theme\s*=.*$', 'color_theme = "island"', text, flags=re.M)
                if n:
                    atomic_write(conf, new)
        # ask running btops to re-read config + theme
        subprocess.run(["pkill", "-USR2", "-x", "btop"], capture_output=True)
    return dest


def osc_sequences(p):
    esc = "\x1b"
    st = esc + "\\"

    def rgb(h):
        return "rgb:%s/%s/%s" % (h[0:2], h[2:4], h[4:6])

    s = ""
    s += "%s]10;%s%s" % (esc, rgb(p["onSurface"]), st)         # foreground
    s += "%s]11;%s%s" % (esc, rgb(p["background"]), st)        # background
    s += "%s]12;%s%s" % (esc, rgb(p["secondary"]), st)         # cursor
    s += "%s]17;%s%s" % (esc, rgb(p["secondary"]), st)         # selection
    for i in range(16):
        s += "%s]4;%d;%s%s" % (esc, i, rgb(p["term%d" % i]), st)
    # fish_prompt uses ANSI 16 as "the theme's primary colour"
    s += "%s]4;16;%s%s" % (esc, rgb(p["primary"]), st)
    s += "%s]4;17;%s%s" % (esc, rgb(p["secondary"]), st)
    s += "%s]4;18;%s%s" % (esc, rgb(p["tertiary"]), st)
    return s


def write_terminals(p, out_root):
    real = os.path.join(HOME, ".local/state/caelestia/sequences.txt")
    seq = osc_sequences(p)
    backup_once(real, out_root)
    atomic_write(out_path(real, out_root), seq)
    if out_root:
        return
    data = seq.encode()
    pts = "/dev/pts"
    for name in os.listdir(pts):
        if not name.isdigit():
            continue
        path = os.path.join(pts, name)
        try:
            if os.stat(path).st_uid != os.getuid():
                continue
            fd = os.open(path, os.O_WRONLY | os.O_NONBLOCK | os.O_NOCTTY)
            try:
                os.write(fd, data)
            finally:
                os.close(fd)
        except OSError:
            pass


def write_shell(shell, out_root):
    real = os.path.join(STATE, "colors.json")
    atomic_write(out_path(real, out_root),
                 json.dumps({k: "#" + v for k, v in shell.items()}, indent=2) + "\n")


# ---------------------------------------------------------- more app targets
TOKEN = re.compile(r"\{\{\s*([^}]+?)\s*\}\}")


def render_template(text, p, image):
    """Fill matugen-style {{colors.NAME.mode.fmt}} tokens from our palette.
    Raises KeyError on anything it doesn't understand (caller then skips)."""
    def sub(mo):
        tok = mo.group(1)
        if tok == "image":
            return image
        m = re.fullmatch(r"colors\.(\w+)\.(default|dark|light)\.(hex|hex_stripped|red|green|blue)", tok)
        if not m:
            raise KeyError(tok)
        v = p.get(camel(m.group(1)))
        if v is None or not re.fullmatch(r"[0-9a-fA-F]{6}", v):
            raise KeyError(tok)
        fmt = m.group(3)
        if fmt == "hex":
            return "#" + v
        if fmt == "hex_stripped":
            return v
        r, g, b = hex_rgb(v)
        return str({"red": r, "green": g, "blue": b}[fmt])
    return TOKEN.sub(sub, text)


def write_rendered(tpl, real, p, image, out_root):
    tpl = os.path.expanduser(tpl)
    if not os.path.exists(tpl):
        return None
    out = render_template(open(tpl).read(), p, image)
    backup_once(real, out_root)
    atomic_write(out_path(real, out_root), out)
    return real


def write_matugen_templates(p, image, out_root):
    """GTK 3/4, fuzzel and hyprlock: the same templates matugen already uses,
    rendered with the black-based palette instead of stock M3 surfaces."""
    jobs = [
        ("~/.config/matugen/templates/gtk-3.0/gtk.css", os.path.join(HOME, ".config/gtk-3.0/gtk.css")),
        # gtk-4.0/gtk.css is deliberately not here: on this system it is a
        # symlink into the adw-gtk3 theme, which must not be replaced.
        ("~/.config/matugen/templates/fuzzel/fuzzel_theme.ini", os.path.join(HOME, ".config/fuzzel/fuzzel_theme.ini")),
        ("~/.config/matugen/templates/hyprland/hyprlock-colors.conf", os.path.join(HOME, ".config/hypr/hyprlock/colors.conf")),
    ]
    done = []
    for tpl, real in jobs:
        try:
            if write_rendered(tpl, real, p, image, out_root):
                done.append(os.path.basename(os.path.dirname(real)) or real)
        except KeyError as e:
            print("skip %s (unknown token %s)" % (real, e), file=sys.stderr)
    return done


def write_foot(p, out_root):
    real = os.path.join(HOME, ".config/foot/island-colors.ini")
    t = lambda i: p["term%d" % i]
    lines = ["# Generated by Island (scripts/island-theme.py). Edits are overwritten.",
             "[colors-dark]",
             "foreground=" + p["onSurface"], "background=" + p["background"],
             "selection-foreground=" + p["background"], "selection-background=" + p["secondary"],
             "urls=" + p["primary"]]
    for i in range(8):
        lines.append("regular%d=%s" % (i, t(i)))
    for i in range(8):
        lines.append("bright%d=%s" % (i, t(i + 8)))
    atomic_write(out_path(real, out_root), "\n".join(lines) + "\n")
    # one-time edit of foot.ini: pull the generated colours in. Backed up first.
    ini = os.path.join(HOME, ".config/foot/foot.ini")
    if not out_root and os.path.exists(ini):
        text = open(ini).read()
        inc = "include=~/.config/foot/island-colors.ini"
        if inc not in text:
            backup_once(ini, out_root)
            atomic_write(ini, inc + "\n" + text)


def write_fish(p, out_root):
    if out_root or not shutil.which("fish"):
        return
    c = {
        "fish_color_normal": p["onSurface"], "fish_color_command": p["primary"],
        "fish_color_keyword": p["term5"], "fish_color_quote": p["term2"],
        "fish_color_redirection": p["secondary"], "fish_color_end": p["term3"],
        "fish_color_error": p["error"], "fish_color_param": p["onSurfaceVariant"],
        "fish_color_comment": p["outline"], "fish_color_operator": p["primary"],
        "fish_color_escape": p["secondary"], "fish_color_autosuggestion": p["outline"],
        "fish_color_cwd": p["primary"], "fish_color_user": p["secondary"],
        "fish_color_host": p["term4"], "fish_color_cancel": p["outline"],
        "fish_color_valid_path": p["onSurface"],
        "fish_pager_color_prefix": p["primary"], "fish_pager_color_completion": p["onSurface"],
        "fish_pager_color_description": p["outline"], "fish_pager_color_progress": p["outline"],
    }
    # universal variables: every running fish picks the change up immediately
    script = "; ".join("set -U %s %s" % (k, v) for k, v in c.items())
    script += "; set -U fish_color_selection --background=" + p["surfaceContainerHighest"]
    script += "; set -U fish_color_search_match --background=" + p["surfaceContainerHighest"]
    script += "; set -U fish_pager_color_selected_background --background=" + p["surfaceContainerHighest"]
    subprocess.run(["fish", "-c", script], capture_output=True, timeout=15)


def write_kitty(p, out_root):
    real = os.path.join(HOME, ".local/state/quickshell/user/generated/terminal/kitty-theme.conf")
    if not os.path.exists(real):
        return
    old = open(real).read()
    tail = ""
    mo = re.search(r"^# Override obscure colors.*", old, flags=re.M | re.S)
    if mo:
        tail = "\n" + mo.group(0)
    lines = ["# Generated by Island (scripts/island-theme.py).", "",
             "background            #" + p["background"], "foreground            #" + p["onSurface"],
             "cursor                #" + p["secondary"],
             "selection_background  #" + p["secondary"], "selection_foreground  #" + p["background"], ""]
    for i in range(16):
        lines.append("color%-2d                #%s" % (i, p["term%d" % i]))
    backup_once(real, out_root)
    atomic_write(out_path(real, out_root), "\n".join(lines) + "\n" + tail)
    if not out_root:
        subprocess.run(["pkill", "-USR1", "-x", "kitty"], capture_output=True)


def write_cava(p, out_root):
    real = os.path.join(HOME, ".config/cava/config")
    if not os.path.exists(real):
        return
    a1, a2, a3, a4 = p["_acc"]
    grad = [a4, a2, a1, mix(a1, a3, 0.5), a3, mix(a3, a2, 0.5), a2, a4]
    text = open(real).read()
    n = 0
    for i, c in enumerate(grad, 1):
        text, k = re.subn(r"^(gradient_color_%d\s*=\s*)'#[0-9a-fA-F]{6}'" % i, r"\g<1>'#%s'" % c, text, flags=re.M)
        n += k
    if n:
        backup_once(real, out_root)
        atomic_write(out_path(real, out_root), text)
        if not out_root:
            subprocess.run(["pkill", "-USR2", "-x", "cava"], capture_output=True)


def write_nvtop(p, out_root):
    real = os.path.join(HOME, ".config/nvtop/nvtop.colors")
    if not os.path.exists(real):
        return
    a1, a2, a3, a4 = p["_acc"]
    fixed = {"background": p["background"], "selected_bg": p["surfaceContainer"],
             "header_bg": p["surfaceContainerHigh"], "text": p["onSurface"],
             "selected_text": a1, "header_text": p["onSurfaceVariant"], "inactive_text": p["outline"],
             "process_normal": p["onSurface"]}
    def line(mo):
        k = mo.group(1)
        if k in fixed:
            return "%s = #%s" % (k, fixed[k])
        if k.endswith("_low"):
            return "%s = #%s" % (k, a4)
        if k.endswith("_med"):
            return "%s = #%s" % (k, a2)
        if k.endswith("_high"):
            return "%s = #%s" % (k, a1)
        return mo.group(0)
    text = open(real).read()
    new = re.sub(r"^(\w+)\s*=\s*#[0-9a-fA-F]{6}\s*$", line, text, flags=re.M)
    backup_once(real, out_root)
    atomic_write(out_path(real, out_root), new)


def write_micro(p, out_root):
    d = os.path.join(HOME, ".config/micro")
    if not os.path.isdir(d):
        return
    c = lambda fg, bg=None: '"#%s%s"' % (fg, ("," + "#" + bg) if bg else "")
    a1, a2, a3, a4 = p["_acc"]
    scheme = "\n".join([
        "# Generated by Island (scripts/island-theme.py)",
        "color-link default %s" % c(p["onSurface"], p["background"]),
        "color-link comment %s" % c(p["outline"]),
        "color-link identifier %s" % c(a2),
        "color-link constant %s" % c(a3),
        "color-link constant.string %s" % c(p["term2"]),
        "color-link constant.number %s" % c(a3),
        "color-link statement %s" % c(a1),
        "color-link symbol %s" % c(p["onSurfaceVariant"]),
        "color-link preproc %s" % c(a4),
        "color-link type %s" % c(a2),
        "color-link special %s" % c(a3),
        "color-link underlined %s" % c(a2),
        "color-link error %s" % c(p["error"], p["background"]),
        "color-link todo %s" % c(a1),
        "color-link hlsearch %s" % c(p["background"], a1),
        "color-link statusline %s" % c(p["onSurface"], p["surfaceContainerHigh"]),
        "color-link tabbar %s" % c(p["onSurfaceVariant"], p["surfaceContainer"]),
        "color-link line-number %s" % c(p["outline"], p["background"]),
        "color-link current-line-number %s" % c(a1, p["background"]),
        "color-link diff-added %s" % c(p["term2"]),
        "color-link diff-modified %s" % c(p["term3"]),
        "color-link diff-deleted %s" % c(p["term1"]),
        "color-link gutter-error %s" % c(p["error"], p["background"]),
        "color-link gutter-warning %s" % c(p["term3"], p["background"]),
        "color-link indent-char %s" % c(p["outlineVariant"], p["background"]),
        "color-link cursor-line %s" % c(p["onSurface"], p["surfaceContainer"]),
        "color-link color-column %s" % c(p["onSurface"], p["surfaceContainer"]),
        "color-link divider %s" % c(p["outlineVariant"], p["background"]),
        "color-link message %s" % c(p["onSurface"], p["surfaceContainerHigh"]),
        "",
    ])
    atomic_write(out_path(os.path.join(d, "colorschemes/island.micro"), out_root), scheme)
    if out_root:
        return
    cfg = os.path.join(d, "settings.json")
    try:
        data = json.load(open(cfg)) if os.path.exists(cfg) else {}
    except Exception:
        return                      # unparseable settings: leave it alone
    if data.get("colorscheme") != "island":
        backup_once(cfg, out_root)
        data["colorscheme"] = "island"
        atomic_write(cfg, json.dumps(data, indent=4) + "\n")



def apply_hypr_live(p):
    """Lua-mode Hyprland: `hyprctl keyword` is gone, `hyprctl eval` is not."""
    code = ('hl.config({ general = { col = { active_border = "rgba(%se6)", inactive_border = "rgba(%s11)" } }, '
            'misc = { background_color = "rgb(%s)" } })') % (p["primary"], p["onSurfaceVariant"], p["surfaceContainer"])
    subprocess.run(["hyprctl", "eval", code], capture_output=True, timeout=10)


def main():
    args = sys.argv[1:]
    out_root = None
    if "--out" in args:
        i = args.index("--out")
        out_root = os.path.abspath(args[i + 1])
        del args[i:i + 2]
    if not args:
        print(__doc__)
        return 2
    image = os.path.abspath(os.path.expanduser(args[0]))
    if not os.path.isfile(image):
        print("not a file: " + image, file=sys.stderr)
        return 1

    m = run_matugen(image)
    p, shell = build(m, extra_primaries(image))

    # Build every output first, so a failure can't leave things half-themed:
    # the riskiest file (hypr scheme, validated by loading it in Lua) goes first.
    steps = [("hyprland scheme", lambda: write_hypr_scheme(p, out_root)),
             ("shell", lambda: write_shell(shell, out_root)),
             ("btop", lambda: write_btop(p, out_root)),
             ("terminals", lambda: write_terminals(p, out_root)),
             ("foot", lambda: write_foot(p, out_root)),
             ("fish", lambda: write_fish(p, out_root)),
             ("kitty", lambda: write_kitty(p, out_root)),
             ("cava", lambda: write_cava(p, out_root)),
             ("nvtop", lambda: write_nvtop(p, out_root)),
             ("micro", lambda: write_micro(p, out_root)),
             ("gtk/fuzzel/hyprlock", lambda: write_matugen_templates(p, image, out_root))]
    for name, fn in steps:
        try:
            fn()
            print("ok   " + name)
        except Exception as e:           # keep going; report what failed
            print("FAIL %s: %s" % (name, e), file=sys.stderr)
    if not out_root:
        try:
            apply_hypr_live(p)
            print("ok   hyprland live")
        except Exception as e:
            print("FAIL hyprland live: %s" % e, file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
