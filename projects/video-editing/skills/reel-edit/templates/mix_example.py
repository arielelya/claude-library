"""Sound design: place sound effects on the visual moments of the final (1.1x) video,
optionally add a music bed ducked under the voice, then encode the final file.
usage: python3 mix.py <picture.mov> <out.mp4> [music_file]"""
import subprocess, sys

SFX_DIR = "/Users/avishagelya/Desktop/Video Editing/.claude/skills/media-use/audio/assets/sfx"
SPEED = 1.1
MUSIC_DB = -17
PEAK = {"impact-bass-1": 0.14, "whoosh-short": 0.16, "whoosh": 0.16, "pop": 0.12, "ping": 0.32}

# (edit-timeline time of the visual moment, effect, gain dB)
EVENTS = [
    (0.21, "impact-bass-1", -17),   # green headline slams in
    (1.70, "whoosh-short", -21),    # red X drawn
    (3.10, "whoosh-short", -23),    # flash to next clip
    (8.92, "whoosh-short", -23),    # flash to the walking shot
    *[(9.30 + k * 0.44 + 0.15, "pop", -25) for k in range(6)],   # each logo pops in
    (17.55, "whoosh", -20),         # into the pie-chart animation
    (24.50, "whoosh-short", -20),   # expectations slice breaks off
    (25.96, "whoosh-short", -22),   # back to Orpaz (blur)
    (30.53, "whoosh-short", -23),   # flash
    (35.30, "pop", -22),            # "report beat expectations" card
    (36.05, "ping", -21),           # check mark
    (37.70, "whoosh-short", -23),   # flash
    (46.00, "whoosh-short", -23),   # flash
    (48.15, "pop", -21),            # news-article card
    (49.40, "whoosh-short", -21),   # card thrown up
    (50.27, "impact-bass-1", -16),  # amber headline lands
]


def build(picture, out, music=None):
    args = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", picture]
    names = sorted({e[1] for e in EVENTS})
    for n in names:
        args += ["-i", f"{SFX_DIR}/{n}.mp3"]
    idx = {n: i + 1 for i, n in enumerate(names)}
    f = []
    # split each effect input as many times as it is used
    uses = {n: [e for e in EVENTS if e[1] == n] for n in names}
    labels = []
    for n in names:
        k = len(uses[n])
        f.append(f"[{idx[n]}:a]aformat=sample_rates=48000:channel_layouts=stereo,asplit={k}" + "".join(f"[{n}{j}]" for j in range(k)))
        for j, (t, _, g) in enumerate(uses[n]):
            start = max(0.0, t / SPEED - PEAK[n])
            ms = int(round(start * 1000))
            f.append(f"[{n}{j}]volume={g}dB,adelay={ms}|{ms}[e_{n}{j}]")
            labels.append(f"[e_{n}{j}]")
    f.append("".join(labels) + f"amix=inputs={len(labels)}:normalize=0[fx]")
    f.append("[0:a]aformat=sample_rates=48000:channel_layouts=stereo,asplit=2[voice][key]")
    beds = "[voice][fx]"
    n_in = 2
    if music:
        mi = len(names) + 1
        args += ["-stream_loop", "-1", "-i", music]
        # music bed: ducked whenever Orpaz speaks, fades in/out
        f.append(f"[{mi}:a]aformat=sample_rates=48000:channel_layouts=stereo,volume={MUSIC_DB}dB,"
                 f"afade=t=in:d=0.6,atrim=0:47.14,afade=t=out:st=45.9:d=1.2[mus]")
        f.append("[mus][key]sidechaincompress=threshold=0.03:ratio=6:attack=15:release=350[duck]")
        beds += "[duck]"
        n_in = 3
    else:
        f.append("[key]anullsink")
    f.append(f"{beds}amix=inputs={n_in}:normalize=0:duration=first,loudnorm=I=-15:TP=-1.2:LRA=11[mix]")
    args += ["-filter_complex", ";".join(f), "-map", "0:v", "-map", "[mix]", "-c:v", "copy",
             "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-movflags", "+faststart", "-tag:v", "hvc1", out]
    subprocess.run(args, check=True)


if __name__ == "__main__":
    if len(sys.argv) > 4:
        MUSIC_DB = float(sys.argv[4])
    build(sys.argv[1], sys.argv[2], sys.argv[3] if len(sys.argv) > 3 else None)
    print("mixed", sys.argv[2])
