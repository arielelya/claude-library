#!/usr/bin/env python3
"""Build word-by-word subtitle states from whisper word timings + the corrected text.

usage: python3 build_subs.py <whisper_words.json> <corrected.txt> <audio16k.wav> <out_dir>
                             [--blank-before SEC] [--blank-contains WORD ...]

whisper_words.json: from  whisper-cli -m ggml-large-v3.bin -l he -f audio16k.wav -ml 1 -sow -dtw large.v3 -ojf -of whisper_words
corrected.txt: what was actually said, spelled right, one sentence per line.
   "|"      marks a preferred subtitle break (end of a clause)
   "*word"  highlights the word in Shilman orange (about one per group)
Writes <out_dir>/states.json (for render_subs) and <out_dir>/concat.txt (ffmpeg concat list -> frames/sNNNN.png),
and prints every word with its time and what whisper heard, so the alignment can be checked.

Timing rules (learned on the first reel):
  * whisper starts a word right where the previous ended, even across a pause -> words that start inside a
    measured silence are moved to the end of that silence;
  * mid-phrase starts are often early -> every other word is delayed by 0.10 s (late reads fine, early does not).
Grouping: break at "|"; a longer clause is split into balanced parts (6 -> 3+3), max 5 words, never one word alone;
two lines only when the group is long, and at least two words on each line.
"""
import argparse, difflib, json, os, re, subprocess

DELAY = 0.10


def norm(w):
    w = re.sub(r"[^֐-׿a-zA-Z0-9]", "", w)
    return w.replace("וו", "ו").replace("יי", "י")


def silences(wav, noise_db=-42, min_dur=0.18):
    out = subprocess.run(["ffmpeg", "-hide_banner", "-i", wav, "-af", f"silencedetect=noise={noise_db}dB:d={min_dur}",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    v = [float(x) for x in re.findall(r"silence_(?:start|end): ([0-9.]+)", out)]
    return list(zip(v[0::2], v[1::2]))


def tokens(text):
    toks = []
    for line in text.strip().splitlines():
        for clause in line.split("|"):
            ws = clause.split()
            for j, w in enumerate(ws):
                toks.append({"w": w.lstrip("*"), "em": w.startswith("*"), "brk": j == len(ws) - 1})
    return toks


def align(toks, whisper_json):
    hw = [{"w": s["text"].strip(), "s": s["offsets"]["from"] / 1000, "e": s["offsets"]["to"] / 1000}
          for s in json.load(open(whisper_json))["transcription"] if s["text"].strip()]
    sm = difflib.SequenceMatcher(a=[norm(t["w"]) for t in toks], b=[norm(h["w"]) for h in hw], autojunk=False)
    for tag, i1, i2, j1, j2 in sm.get_opcodes():
        if tag == "equal" or (tag == "replace" and i2 - i1 == j2 - j1):
            for k in range(i2 - i1):
                toks[i1 + k].update(s=hw[j1 + k]["s"], e=hw[j1 + k]["e"], heard=hw[j1 + k]["w"])
        elif tag == "replace":
            s0, e0, n = hw[j1]["s"], hw[j2 - 1]["e"], i2 - i1
            for k in range(n):
                toks[i1 + k].update(s=s0 + (e0 - s0) * k / n, e=s0 + (e0 - s0) * (k + 1) / n,
                                    heard=" ".join(h["w"] for h in hw[j1:j2]))
    for i, t in enumerate(toks):          # words whisper missed: between their neighbours
        if "s" not in t:
            pe = next((toks[k]["e"] for k in range(i - 1, -1, -1) if "e" in toks[k]), 0)
            ns = next((toks[k]["s"] for k in range(i + 1, len(toks)) if "s" in toks[k]), pe + 0.3)
            t.update(s=pe, e=max(pe + 0.05, ns), heard="(missing)")
    return toks


def fix_timing(toks, sil):
    for i, t in enumerate(toks):
        moved = False
        for a, b in sil:
            if a - 0.02 <= t["s"] < b:
                t["s"], moved = b, True
            if a < t["e"] <= b + 0.02 and t["e"] > t["s"]:
                t["e"] = max(a, t["s"] + 0.1)
        if not moved and i > 0:
            t["s"] += DELAY
    for p, t in zip(toks, toks[1:]):
        if t["s"] < p["s"] + 0.12:
            t["s"] = p["s"] + 0.12
        t["e"] = max(t["e"], t["s"] + 0.1)


def chunks(toks, max_words=5):
    clauses, cur = [], []
    for t in toks:
        cur.append(t)
        if t["brk"]:
            clauses.append(cur); cur = []
    if cur:
        clauses.append(cur)
    out = []
    for c in clauses:
        parts = -(-len(c) // max_words); size = -(-len(c) // parts)
        out += [c[k:k + size] for k in range(0, len(c), size)]
    merged = []
    for c in out:
        if len(c) == 1 and merged and len(merged[-1]) < max_words:
            merged[-1] = merged[-1] + c
        else:
            merged.append(c)
    return merged


def lines(words, one_line_chars=19):
    s = " ".join(words)
    if len(s) <= one_line_chars or len(words) < 4:
        return s
    k = min(range(2, len(words) - 1), key=lambda k: abs(len(" ".join(words[:k])) - len(" ".join(words[k:]))))
    return " ".join(words[:k]) + "\n" + " ".join(words[k:])


def display(w):
    return w.rstrip(".,:")


def states(toks, total, hold=0.45, gap_clear=0.7):
    st = []
    cs = chunks(toks)
    for ci, c in enumerate(cs):
        nxt = cs[ci + 1][0]["s"] if ci + 1 < len(cs) else total
        text = lines([display(x["w"]) for x in c])
        em = ",".join(str(j) for j, x in enumerate(c) if x["em"])
        for k, t in enumerate(c):
            e = c[k + 1]["s"] if k + 1 < len(c) else (nxt if nxt - c[-1]["e"] < gap_clear else c[-1]["e"] + hold)
            st.append((t["s"], e, text, k + 1, em))
    out, t = [], 0.0
    for s, e, txt, vis, em in st:
        s = max(s, t)
        if s > t + 1e-3:
            out.append((t, s, "", 0, ""))
        if e > s + 1e-3:
            out.append((s, e, txt, vis, em)); t = e
    if total > t:
        out.append((t, total, "", 0, ""))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("words"); ap.add_argument("text"); ap.add_argument("wav"); ap.add_argument("out")
    ap.add_argument("--blank-before", type=float, default=0, help="no subtitles before this time (e.g. an animated opening)")
    ap.add_argument("--blank-contains", nargs="*", default=[], help="drop groups containing these words (shown by a headline)")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    total = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", a.wav],
                                 capture_output=True, text=True).stdout)
    toks = align(tokens(open(a.text).read()), a.words)
    fix_timing(toks, silences(a.wav))
    for t in toks:
        mark = "" if norm(t["w"]) == norm(t.get("heard", "")) else f"   <- heard: {t.get('heard')}"
        print(f"{t['s']:6.2f} {t['w']}{mark}")
    st = states(toks, total)
    js, cat, start = [], [], 0.0
    for i, (s, e, txt, vis, em) in enumerate(st):
        if s < a.blank_before or any(w in txt for w in a.blank_contains):
            txt, vis, em = "", 0, ""
        js.append({"file": f"s{i:04d}.png", "text": txt, "visible": str(vis), "em": em})
        cat.append(f"file 'frames/s{i:04d}.png'\nduration {e - s:.4f}")
    json.dump(js, open(os.path.join(a.out, "states.json"), "w"), ensure_ascii=False)
    open(os.path.join(a.out, "concat.txt"), "w").write("\n".join(cat) + f"\nfile 'frames/s{len(st) - 1:04d}.png'\n")
    json.dump(toks, open(os.path.join(a.out, "aligned.json"), "w"), ensure_ascii=False, indent=0)
    print(f"{len(st)} subtitle states -> {a.out}")


if __name__ == "__main__":
    main()
