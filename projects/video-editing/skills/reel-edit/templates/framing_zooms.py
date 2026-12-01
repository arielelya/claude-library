"""Reels v4: small, slow, smooth zooms (x1.15, ~0.8 s ease-in-out), no zoom right after a clip
transition, no blur/side slide/entry zoom. Flash-dissolve between segments kept.
All times are raw_nvidia.mov seconds."""
import math

S = "/private/tmp/claude-501/-Users-avishagelya-Desktop-Video-Editing/2b4c5f5d-d255-41de-a138-ee398a1b64e4/scratchpad"
FPS = 60
ZOOM_D = 0.45     # zoom duration (s), ease-in-out (was 0.8: a bit faster, as requested)
LEAD = 0.15       # zoom starts this much before the word it lands on
STEP = 1.15       # every zoom is x1.15
PUSH = 0.003      # very slow push-in: +0.3% per second
XF_FRAMES = 9     # flash-dissolve between segments (0.15 s)
OUT_W, OUT_H = 1080, 1920

POS = {
    "desk1": (0.52, 0.44), "desk4": (0.49, 0.44), "desk5": (0.50, 0.44),
    "chair2": (0.63, 0.42), "chair6": (0.59, 0.34), "chair7": (0.61, 0.34),
    "stand": (0.50, 0.20),
}


def eye_line(z):
    """where the eyes sit in the output frame: 0.44 at x1.0 -> 0.37 at x1.75"""
    return 0.44 - (min(max(z, 1.0), 1.75) - 1.0) * (0.07 / 0.75)


M = 1.5  # base framing for desk/chair (centred medium shot)
# (start, end, pos, base_zoom, [zoom-in switch times])  -- each switch zooms in by x1.15
SEGS = [
    (2.28, 5.54, "desk1", 1.0, []),         # wide, no zoom (removed at your request)
    (17.96, 23.94, "chair2", M, [20.77]),   # "ובכל זאת..."
    (24.89, 33.79, "stand", 1.0, [28.59]),  # walk-in, small zoom once he is close
    (36.08, 49.11, "desk4", M, []),         # no zoom on "האנליסטים" (comes back from the animation)
    (60.84, 68.16, "desk5", M, [65.45]),    # "אלא האם הדוח ניצח את הציפיות"
    (70.01, 78.47, "chair6", M, []),        # no zoom on "לעומת חברה בינונית" (removed at your request)
    (79.71, 85.565, "chair7", M, []),       # no zoom on "תשאלו את עצמכם" (removed at your request)
]

FLASH = ("if(eq(PLANE,0),(A*P+B*(1-P))+(1-abs(2*P-1))*0.22*(940-(A*P+B*(1-P))),A*P+B*(1-P))")


def ease(t0):
    p = f"clip((t-{t0:.4f})/{ZOOM_D},0,1)"
    return f"(0.5-0.5*cos(PI*{p}))"


def segment_filters(i, a, b, pos, z0, switches):
    n = math.floor((b - a) * FPS)
    starts = [t - a - LEAD for t in switches]
    zooms = [z0 * STEP ** k for k in range(len(switches) + 1)]
    Z = f"{zooms[0]:.5f}" + "".join(f"+{zooms[k + 1] - zooms[k]:.5f}*{ease(s)}" for k, s in enumerate(starts))
    cx, ey = POS[pos]
    # anchor: where the face sits on screen in the segment's first frame; every zoom keeps it there,
    # so the image only grows around the face and never slides sideways or up/down
    iw0, ih0 = OUT_W * z0, OUT_H * z0
    x0 = min(max(cx * iw0 - OUT_W / 2, 0), iw0 - OUT_W)
    y0 = min(max(ey * ih0 - eye_line(z0) * OUT_H, 0), ih0 - OUT_H)
    ox, oy = cx * iw0 - x0, ey * ih0 - y0
    zt = f"({Z})*(1+{PUSH}*t)"
    v = (f"[0:v]trim=start={a}:end={b},setpts=PTS-STARTPTS,fps={FPS},trim=end_frame={n},"
         f"scale=w='trunc({OUT_W}*{zt}/2)*2':h='trunc({OUT_H}*{zt}/2)*2':eval=frame:flags=lanczos,"
         f"crop={OUT_W}:{OUT_H}:x='clip({cx}*iw-{ox:.3f},0,iw-{OUT_W})':"
         f"y='clip({ey}*ih-{oy:.3f},0,ih-{OUT_H})',setsar=1")
    if starts:
        # light motion blur while the zoom moves, like the references: frame-mixing over the
        # moving part (run on a copy -- tmix with enable= corrupts 10-bit frames) plus a soft
        # gaussian at the fastest middle part. No cut is involved, so nothing can ghost.
        mix = "+".join(f"between(t,{s + 0.15 * ZOOM_D:.4f},{s + 0.85 * ZOOM_D:.4f})" for s in starts)
        soft = "+".join(f"between(t,{s + 0.30 * ZOOM_D:.4f},{s + 0.70 * ZOOM_D:.4f})" for s in starts)
        v += (f",split[p{i}][q{i}];[q{i}]tmix=frames=3[m{i}];"
              f"[p{i}][m{i}]overlay=format=auto:enable='{mix}',gblur=sigma=1.8:enable='{soft}'")
    v += f",settb=1/{FPS * 1000}[v{i}]"
    au = f"[0:a]atrim=start={a}:end={a + n / FPS:.6f},asetpts=PTS-STARTPTS[a{i}]"
    return v, au, n


def graph():
    f, lens = [], []
    for i, seg in enumerate(SEGS):
        v, au, n = segment_filters(i, *seg)
        f += [v, au]
        lens.append(n / FPS)
    d = XF_FRAMES / FPS
    cur_v, cur_a, cur_len = "[v0]", "[a0]", lens[0]
    starts = [0.0]
    for i in range(1, len(SEGS)):
        starts.append(cur_len - d)
        f.append(f"{cur_v}[v{i}]xfade=transition=custom:duration={d:.5f}:offset={cur_len - d:.5f}:"
                 f"expr='{FLASH}'[x{i}]")
        f.append(f"{cur_a}[a{i}]acrossfade=d={d:.5f}[y{i}]")
        cur_v, cur_a, cur_len = f"[x{i}]", f"[y{i}]", cur_len + lens[i] - d
    f.append(f"{cur_v}null[vn]")
    f.append(f"{cur_a}afade=t=in:d=0.015[an]")
    print(f"expected length: {cur_len:.3f}s")
    for i, (a, b, pos, z0, sw) in enumerate(SEGS):
        for t in sw:
            print(f"zoom x{STEP} at {starts[i] + t - a - LEAD:6.2f}s for {ZOOM_D}s ({pos})")
    return ";\n".join(f)


if __name__ == "__main__":
    open(f"{S}/cut_reels7.txt", "w").write(graph())
    print("graph written")
