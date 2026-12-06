---
name: reel-edit
description: Edit Orpaz's talking-head videos into finished Instagram/TikTok reels the way Ariel likes them - pick the best take of every sentence of her script and cut out stutters, false starts and repeats, then add word-by-word Hebrew subtitles in the agreed style (heavy Heebo, white with soft shadow, Shilman orange highlights), and on request centred close-ups with gentle zooms, brand animations, headline slams, sound effects, a different music track each video, and a speed change only when she asks. Use it whenever she asks to edit, cut, clean, trim or subtitle a video in the Video Editing folder, pastes the script she meant to say, mentions raw.mp4 / clean.mp4, or asks for כתוביות, חיתוך, עריכה, רילס, even if she does not name the skill.
---

# Reel edit

Turns a raw talking-head recording plus the script Ariel meant to say into a clean, subtitled reel.
Her taste, the colours and the tool list live in the folder's `CLAUDE.md` (Video Editing/CLAUDE.md). Read it
first; this file is the *how*, that file is the *what she likes*.

Talk to her in Hebrew, simply. Every step writes a new file; the original is never changed or deleted.

## Before starting

- **Several clips?** She joins them first, in a separate request ("תחבר את הסרטונים לפי הסדר"). If she asks:
  check they share codec/resolution, then
  `printf "file '%s'\n" 1.MOV 2.MOV ... > list.txt && ffmpeg -f concat -safe 0 -i list.txt -map 0:v:0 -map 0:a:0 -c copy -tag:v hvc1 joined.mov`
  (stream copy keeps full quality and HDR). If the first seconds are dead air she may ask to trim them.
- **Tools present?** `ffmpeg`, `whisper-cli`, `~/.cache/whisper.cpp/ggml-large-v3.bin` (+ `-turbo` for quick passes),
  `swiftc`, `~/.cache/fonts/heebo/Heebo-wght.ttf`. If a model or the font is missing, ask before downloading
  (say what, from where, how big).
- Work files go in the scratchpad; deliverables go in the video's own folder under `reels/`, named `YY.MM.DD_<topic>` (e.g. `reels/26.11.30_NVIDIA01/`).

## Step 1 - pick the best takes and cut (`clean.mp4`)

Her request usually looks like: *"בתיקייה יש סרטון בשם raw.mp4. זה הטקסט שהתכוונתי להגיד: … תתמלל, תשווה,
תשאיר את הגרסה הכי טובה של כל משפט, תוציא מה שלא בטקסט, מרווח קטן לפני ואחרי, תייצא clean.mp4"*.

1. Map every phrase:
   `python3 scripts/find_takes.py raw.mp4 <work>` → prints `start end | text` for each speech island
   (stretch of speech between silences), transcribed one by one. Per-island transcription matters: transcribing
   the whole file smooths over false starts and repeats, which are exactly what has to go.
2. Decide, sentence by sentence of her script, which islands to keep: the take said fully and cleanly; drop
   false starts ("דו…"), repeated attempts, off-script lines, and noise islands that whisper calls "תודה".
   If a word looks missing in one island, re-check a wider window before concluding it was not said.
3. Write the kept islands to `<work>/keep.json` (`[[start, end], …]`, in order) and cut:
   `python3 scripts/cut.py raw.mp4 <work>/keep.json clean.mp4 --all-islands <work>/islands.json`
   (0.20 s before / 0.25 s after each piece, padding never reaches dropped speech, close pieces are joined).
4. Check: re-transcribe `clean.mp4` and compare to the script; every sentence once, in order.
   If a cut lands half a second from a camera-clip join, move the cut onto the join (two jumps read as a glitch).
5. Tell her what was removed (false starts, alternate takes) and where speech differs slightly from her script.

## Step 2 - subtitles (the agreed style)

1. Transcribe the finished cut with word timings (large-v3, Hebrew):
   ```
   ffmpeg -i clean.mp4 -vn -ac 1 -ar 16000 <work>/a16k.wav
   whisper-cli -m ~/.cache/whisper.cpp/ggml-large-v3.bin -l he -f <work>/a16k.wav -ml 1 -sow -dtw large.v3 -ojf -of <work>/words
   ```
2. Write `<work>/corrected.txt`: what was actually said, spelled right, fixed by context against her script
   (whisper mishears Hebrew: "אנווידיה"→אינבידיה, "דוחות סי"→דוחות שיא, "בדווח"→בטווח, "המנהיה"→המניה …;
   add words it swallowed). Keep the words that were really said even when they differ from the script.
   Mark clause breaks with `|` and about one key word per group with `*` (orange highlight).
   "דוח/דוחות" with no gershayim or quotes.
3. `python3 scripts/build_subs.py <work>/words.json <work>/corrected.txt <work>/a16k.wav <work>/subs`
   - read the printed alignment: lines marked `<- heard:` are where your correction replaced whisper; sanity-check them.
   - `--blank-before SEC` / `--blank-contains WORD` remove subtitles where an opening or headline already shows the text.
4. `bash scripts/burn_subs.sh clean.mp4 <work>/subs clean_subs.mp4` (draws with Swift, overlays in one encode;
   HDR-aware). The style is in `scripts/render_subs.swift` (Heebo 900, size 90, white, soft dark shadow,
   no outline, orange `#F37021` highlights, centre at 72% height).
5. Check frames at several moments: text matches speech, no single word alone, no word appears before it is said.

## Step 3 - key-moment pop-ups (הדגשות)

When she asks for highlights / הדגשות (her standard wording: *"תעבור על מה שנאמר ותבחר 2 עד 4 רגעים חשובים:
מספר, מילה או רעיון מרכזי. בכל רגע כזה תקפיץ על המסך את המילה או המספר בדיוק כשהם נאמרים. הגרפיקות לא
מסתירות את הכתוביות ואת הפנים"*):

1. Read the corrected transcript and pick **2-4** moments that carry the message: a number ("פי 2", "30%"),
   a key word, or the central idea. Fewer, stronger moments beat many; say in one line why each was picked.
2. Time each pop-up to the word's measured start in `aligned.json` (from build_subs) - it lands as the word is said.
3. Place it where it hides neither the subtitles (bottom band, ~72% height) nor the face: usually the top band
   above the head, or the side away from the face. Check the framing of that exact moment before placing.
4. Style: same design as everything else - Heebo 900, white or Shilman orange (HDR-converted), soft dark shadow,
   no black outline; a quick pop (scale up and settle, ~0.3 s), a short hold, a quick exit. `templates/slam.swift`
   (headline-slam timings) and `templates/beat.swift` (small card) are good starting points.
5. Don't double the text: if the pop-up shows the same words as the subtitle at that moment, it is fine to keep
   both only when the pop-up is a single word or number; otherwise blank that subtitle group.
6. Preview a frame at each moment (pop-up visible, subtitles and face clear) before the full render.

## Step 4+ - only when she asks

All graphics share one look: **no black outlines anywhere** (text, headlines, the red X), only a soft dark shadow.

Build these one at a time, preview key frames, then render everything in **one** pass from the source so the
picture is encoded once. Working examples from the first reel are in `templates/` - adapt them, do not start over:

| She asks for | Start from | Notes |
|---|---|---|
| speaker centred / close-up / reels-style zooms | `templates/framing_zooms.py` | per-segment crop, x1.15 zooms over 0.45 s, anchored on the face, light motion blur, flash dissolve between clips; no zoom right after a clip change |
| dramatic opening headline + red X | `templates/opening.swift` | headline slams in at once, no black outline |
| company logos | `templates/logos.swift` | Simple Icons paths, white in dark chips, slow pops across the sentence |
| explainer animation (pie chart etc.) | `templates/pie.swift` | full screen, Shilman navy/orange/white, "להמחשה בלבד" for illustrative numbers; return to camera with a blur, no zoom |
| small top card ("the report beat expectations") | `templates/beat.swift` | card pops above the head |
| closing lesson headline / news-article card | `templates/slam.swift` | HyperFrames `headline-slam` timings; article card is generic, never a real outlet |
| sound effects / music | `templates/mix_example.py` | bundled SFX from `.claude/skills/media-use/audio/assets/sfx`; music from HeyGen via media-use (needs HeyGen sign-in + `heygen` CLI), low and ducked under the voice. Music changes every video: offer 2-3 fresh tracks (short previews mixed under the voice), never one listed as used in CLAUDE.md, and add the chosen one to that list |
| speed | add `setpts=PTS/1.1` + `atempo=1.1` at the end | only when she asks; default is normal speed |

Things that went wrong before and how they were solved:
- FFmpeg here has no `drawtext`/`libass`: draw text with Swift (CoreText handles Hebrew RTL), overlay PNG frames.
- In zsh, write `${VAR}[label]`, not `$VAR[label]` (zsh treats it as an array index), and `${VAR}:s` not `$VAR:s`.
- `tmix` with `enable=` corrupts 10-bit frames (green frames): run `tmix` on a split copy and `overlay` it with `enable=`.
- Brand colours on HLG video must be converted (`hlgColor()` in the templates), or orange shows as red.
- Never ship without scanning every frame for broken colour (`signalstats` UAVG ≈166 = broken) and decoding the
  whole file with `ffmpeg -v error -f null -`.

## Finishing

- Name outputs by version (`…_v2.mp4`) while iterating; she renames the final one into the video's folder.
- Report briefly in Hebrew: what changed, what was checked, what was not (she watches on her phone).
- Offer to move superseded versions to the Trash only after she approves the final.
- **Deliver the approved reel** (only after she says it is final): move it to
  `/Users/avishagelya/Desktop/shilman finance/Branding/Marketing Team Shilman Finance/Finished Content/`,
  into the folder of the week it is posted. Week folders are named by the Sunday that starts the week
  (`2026-12-06/`); inside, each piece has its own folder named `reel-<topic>-<day>-<d-m>` (e.g. `reel-budget-mon-7-12/`),
  usually already created by the marketing team with the script and caption in it.
  Find the matching folder by topic and posting date (the script file in the video folder, e.g.
  `reel-budget-script-and-caption.txt`, names the day); name the video `<topic>_reel.mp4` (like `nvidia_reel.mp4`).
  If no matching folder exists, create it with the same naming, and say so. If the match is unclear, ask before moving.
  Never overwrite a file already there; tell her the final path.
