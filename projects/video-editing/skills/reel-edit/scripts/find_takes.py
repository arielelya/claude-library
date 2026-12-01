#!/usr/bin/env python3
"""Map every spoken phrase ("speech island" between silences) in a video, with its text.
Use the table to choose the best take of each sentence of the script.

usage: python3 find_takes.py <video> <work_dir> [--model ~/.cache/whisper.cpp/ggml-large-v3-turbo.bin]

Writes <work_dir>/audio16k.wav, <work_dir>/islands.json and prints:
    start   end    | text
Tiny islands that whisper turns into "תודה"/"תודה רבה" are almost always noise (a known whisper habit).
"""
import argparse, json, os, re, subprocess, wave


def silences(wav, noise_db=-45, min_dur=0.2):
    out = subprocess.run(["ffmpeg", "-hide_banner", "-i", wav, "-af", f"silencedetect=noise={noise_db}dB:d={min_dur}",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    vals = [float(v) for v in re.findall(r"silence_(?:start|end): ([0-9.]+)", out)]
    return list(zip(vals[0::2], vals[1::2]))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("video"); ap.add_argument("work")
    ap.add_argument("--model", default=os.path.expanduser("~/.cache/whisper.cpp/ggml-large-v3-turbo.bin"))
    a = ap.parse_args()
    os.makedirs(a.work, exist_ok=True)
    wav = os.path.join(a.work, "audio16k.wav")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", a.video, "-vn", "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le", wav], check=True)
    w = wave.open(wav); sr = w.getframerate(); n = w.getnframes(); data = w.readframes(n); dur = n / sr
    isl, prev = [], 0.0
    for s, e in silences(wav):
        if s - prev > 0.05:
            isl.append([prev, s])
        prev = e
    if dur - prev > 0.05:
        isl.append([prev, dur])
    # one clip per island (+50 ms each side), transcribed in a single whisper run
    clips = []
    for i, (s, e) in enumerate(isl):
        p = os.path.join(a.work, f"island_{i:03d}.wav")
        lo, hi = max(0, int((s - 0.05) * sr)), min(n, int((e + 0.05) * sr))
        o = wave.open(p, "wb"); o.setnchannels(1); o.setsampwidth(2); o.setframerate(sr)
        o.writeframes(data[lo * 2:hi * 2]); o.close()
        clips.append(p)
    args = ["whisper-cli", "-m", a.model, "-l", "he", "-nt", "-np", "-otxt"]
    for p in clips:
        args += ["-f", p]
    subprocess.run(args, capture_output=True)
    out = []
    for (s, e), p in zip(isl, clips):
        try:
            txt = open(p + ".txt").read().strip().replace("\n", " ")
        except FileNotFoundError:
            txt = ""
        out.append({"start": round(s, 2), "end": round(e, 2), "text": txt})
        print(f"{s:7.2f} {e:7.2f} | {txt}")
    json.dump(out, open(os.path.join(a.work, "islands.json"), "w"), ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
