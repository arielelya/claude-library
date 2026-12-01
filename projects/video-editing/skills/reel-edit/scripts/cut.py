#!/usr/bin/env python3
"""Cut the chosen takes out of a video and join them, re-encoding once at high quality.

usage: python3 cut.py <video> <keep.json> <out.mp4> [--pre 0.20] [--post 0.25] [--merge 0.75]

keep.json: speech islands to keep, in order: [[start, end], ...] (times in the source video).
  - each island gets --pre / --post seconds of padding so words are not clipped, but padding never
    reaches into a neighbouring island that is NOT kept (pass all islands with --all-islands to enforce that);
  - kept islands closer than --merge seconds are joined into one continuous piece (natural pause, no cut).
Keeps HDR (HLG / BT.2020, 10-bit) when the source is HDR; otherwise encodes SDR.
Audio gets 15 ms fades at each cut so there are no clicks. The original file is never changed.
"""
import argparse, json, math, subprocess


def probe(video):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                          "stream=color_transfer,r_frame_rate:format=duration", "-of", "json", video],
                         capture_output=True, text=True).stdout
    d = json.loads(out)
    st = d["streams"][0]
    num, den = st["r_frame_rate"].split("/")
    return st.get("color_transfer", ""), float(num) / float(den), float(d["format"]["duration"])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video"); ap.add_argument("keep"); ap.add_argument("out")
    ap.add_argument("--pre", type=float, default=0.20); ap.add_argument("--post", type=float, default=0.25)
    ap.add_argument("--merge", type=float, default=0.75)
    ap.add_argument("--all-islands", help="islands.json from find_takes.py, to keep padding out of dropped speech")
    a = ap.parse_args()
    keep = json.load(open(a.keep))
    trc, fps, total = probe(a.video)
    fps = 60 if fps > 31 else 30
    others = []
    if a.all_islands:
        others = [(i["start"], i["end"]) for i in json.load(open(a.all_islands))]
    segs = []
    for s, e in keep:
        if segs and s - segs[-1][1] < a.merge:
            segs[-1][1] = e
        else:
            segs.append([s, e])
    out = []
    for s, e in segs:
        prev_end = max([b for x, b in others if b <= s] or [0])
        next_start = min([x for x, b in others if x >= e] or [total])
        out.append((round(max(s - a.pre, (prev_end + s) / 2, 0), 3), round(min(e + a.post, (e + next_start) / 2, total), 3)))
    f = []
    for i, (s, e) in enumerate(out):
        d = e - s
        f.append(f"[0:v]trim=start={s}:end={e},setpts=PTS-STARTPTS,fps={fps}[v{i}]")
        f.append(f"[0:a]atrim=start={s}:end={e},asetpts=PTS-STARTPTS,afade=t=in:d=0.015,afade=t=out:st={d - 0.015:.3f}:d=0.015[a{i}]")
    f.append("".join(f"[v{i}][a{i}]" for i in range(len(out))) + f"concat=n={len(out)}:v=1:a=1[v][a]")
    hdr = trc == "arib-std-b67"
    enc = ["-c:v", "hevc_videotoolbox", "-tag:v", "hvc1", "-b:v", "45M" if hdr else "30M"]
    enc += (["-profile:v", "main10", "-pix_fmt", "p010le", "-color_primaries", "bt2020", "-color_trc", "arib-std-b67",
             "-colorspace", "bt2020nc", "-color_range", "tv"] if hdr else ["-pix_fmt", "yuv420p"])
    cmd = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-n", "-i", a.video, "-filter_complex", ";".join(f),
           "-map", "[v]", "-map", "[a]", *enc, "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-movflags", "+faststart", a.out]
    subprocess.run(cmd, check=True)
    print(f"{len(out)} pieces, {sum(e - s for s, e in out):.2f}s -> {a.out} ({'HDR' if hdr else 'SDR'})")
    for s, e in out:
        print(f"  {s:7.2f} - {e:7.2f}")


if __name__ == "__main__":
    main()
