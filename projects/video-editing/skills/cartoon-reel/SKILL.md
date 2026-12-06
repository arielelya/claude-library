---
name: cartoon-reel
description: Make and edit Shilman Finance animated explainer reels (9:16, graphs and text only, no person on camera) from Orpaz's voice recording - scene design, brand colours, mood and flow, text and source lines, syncing scenes to the voice, transcription, audio clean-up, speed, background music and final delivery. Use it whenever she asks for a cartoon / animated / graph reel, a "סרטון מונפש", or edits one in the Video Editing/Cartoon folder (colours, timing, text, music, speed, subtitles), even if she does not name the skill.
---

# Cartoon reel (animated explainer, no person on camera)

First reel built this way: `shilman_cash_cushion` (Dec 2026, "למה עכשיו בונים כרית מזומן"). Its source is in
`Cartoon/26.12.06_all_down/source/` - copy it as a starting point instead of building from zero.
Talking-head videos are a different skill (`reel-edit`). Brand, tone and compliance: `Video Editing/CLAUDE.md` and the Shilman brand skill.
Talk to her in Hebrew, simply. Never change or delete her originals; every step writes a new file.

## Order of work (she approves between stages)
1. Script and on-screen text first. Nothing is produced before Orpaz approves the script.
2. Send a short scene breakdown (what appears, when, which numbers and sources) and wait for approval before generating visuals.
3. She records the voice from the approved narration text. Then re-time the scenes to the recording.
4. Fix audio, set speed, add music, deliver. Last: caption, narration table, copy to the week folder (only after approval).

## Look and mood
- Format 1080x1920, 30 fps, light-gray background, navy `#0E354F` for text and the main series, orange `#F37021` only for emphasis (the key number, the arrow, the thing that is happening), white for cards.
- Heebo, heavy weights for headlines. Right-aligned, RTL. Isolate digits and Latin text (bidi) so numbers do not flip.
- No black outlines. Soft dark shadow only. No stock "finance" imagery, no photos of public figures, no person on screen.
- Mood: calm and confident, not alarmist. Words like "מחזור", "תחתית", "קריסה" are never stated as fact. No long dashes in text.
- One idea per scene. Big shapes (columns, ribbons, arrows) that move with meaning, not decoration.
  Example that worked: assets as columns that fall together; money-rotation shown as flow ribbons between columns (orange ribbon = money moving to another asset, dashed gray with a cross = not moving, orange up-arrows + an "exit" pill = money leaving to cash). Avoid dot wheels.
- Every number has a source line under it (name + date). Never invent a number; verify it first.
- Opinions are always framed as "לדעתי" and are not shown in a separate "דעה" pill (she rejected the pill). Orpaz is an analyst, not an investment adviser, so no recommendations to buy or sell.
- Text on screen follows the voice: a word or line appears when it is said, not before. Do not duplicate: one line on screen per sentence, short.
- Keep sub-lines clear of the source line (sub-text sits lower, around y=1500-1710 depending on the scene).

## Flow (structure that worked)
Hook question (0-3 s) -> the event with dates and per-asset falls -> what usually happens (rotation) -> what is happening now (everything falls, money exits) -> supporting fact(s) with sources -> "last year" contrast -> "now the market corrects" -> "מה המסקנות?" -> conclusion 1 -> conclusion 2 -> opinion line ("לדעתי... זו דעה שלי. לא המלצה.") -> end card.
End card (5 s, navy): logo, closing line "הפער לא נסגר מעצמו. מתחילים היום.", button "הירשמו לליווי בנושא השקעות", "השאירו פרטים - הקישור בביו", and the verbatim disclaimer:
"האמור אינו מהווה ייעוץ השקעות או תחליף לייעוץ המתחשב בנתונים ובצרכים האישיים של כל אדם."
The disclaimer appears whenever markets or investments are discussed. Publish before an event the content depends on (e.g. a Fed meeting).

## Build pipeline
- One HTML page: DOM for text, Canvas for graphics, a deterministic `window.seek(t)`. Playwright takes JPEG screenshots frame by frame and pipes them into ffmpeg (libx264 crf 18, veryfast, yuv420p, 30 fps) -> `scenes/<name>.mp4`.
- Look at stills of the busiest moments before a full render (`render_*.py stills t1 t2 ...`). A full render takes about 3.5 minutes, so aim for one.
- Concat demuxer with the end-card clip, then overlay the logo (`overlay=36:54`). Do not re-encode twice.
- Fit scenes to the voice with a piecewise-linear time map (`BP`, new time -> old authored time, `toOld(t)` inside `seek`). Change timing by editing the map, not the scenes.

## Transcription and timing
- Transcribe on her Mac: `whisper-cli` with `ggml-large-v3.bin`, Hebrew, word timestamps. The cloud sandbox has no whisper. Terminal is click-only for Claude, so give her the command to run.
- Whisper word starts come out early after pauses. Take real speech starts from `silencedetect` islands and use whisper only for the words. Accuracy is a few tenths of a second.
- Check the transcript against the approved text: she often records several takes of a line; keep the clean one.

## Audio
- Recording chain that worked: `aformat=fltp`, mute clipped bursts, `adeclip`, -6 dB, `highpass 70`, `afftdn nr=20:nf=-50`, `agate`, cut bad takes with `atrim`, join pieces with a 0.3 s silence, `loudnorm -16`, AAC 192k.
- Static/"clipped" pops: find them (energy spikes, hard clipping at word onsets), then mute those few milliseconds with ~4 ms ramps. Denoise, gate and duck did not fix it; muting did, and she approved. If she says the noise is still there, cut and listen again until it is gone.
- You cannot hear the audio. Verify with measurements (volumedetect, astats, spectrograms) around the reported second and say plainly what was and was not checked.

## Speed
Normal speed unless she asks. v16 was 1.1x, v17 1.21x (video `setpts=PTS/1.1,fps=30`, audio `atempo=1.1`). Apply speed before mixing music so the music keeps its tempo.

## Music
- Rhythmic, upbeat, low under the voice. A different track for every video; never reuse one already used (list in `Video Editing/CLAUDE.md`). Offer 2-3 new options each time as finished previews and let her choose.
- Licensed sources only: HeyGen library through the `media-use` skill (the sandbox cannot reach HeyGen, so she runs the resolve command on her Mac and the files land in `Cartoon/.media/audio/bgm/`), YouTube audio library, or Instagram music at upload. Never download songs from YouTube.
- Mix (`source/mixmusic.py <video_with_voice.mp4> <track.wav> <out.mp4>`): loop with 1 s acrossfades, -16 dB, 0.6 s fade in, 1.5 s fade out, `sidechaincompress` keyed by the voice (threshold 0.03, ratio 6, attack 15, release 350), `amix`, `loudnorm I=-15`. Short tracks (15 s) loop many times; mention it.
- Used so far: HeyGen bgm_003, upbeat lo-fi hip hop (`shilman_cash_cushion`, Dec 2026). Add new ones to the list in CLAUDE.md once she agrees.

## Delivery
- Name files `<topic>_reel_vN.mp4`, keep only the latest version in the outputs, one folder per video under `Video Editing/Cartoon/`, named `YY.MM.DD_<topic>` (creation date). The skill itself lives in `Video Editing/cartoon-reel/`, not inside the reel folders.
- Folder contents: final video, `narration_final.txt`, `instagram_caption.txt` (right-aligned with RLM, disclaimer included), and `source/`.
- Caption: hook line, 2-3 short lines, opinion line framed as opinion, disclaimer, 6-8 hashtags (Hebrew + English).
- Copy to the "תוכן מוכן" week folder only after approval.
- Flag before publishing: legal check for the CTA and for "כסף להזדמנויות"; any opinion about layoffs; facts like the dollar index level and "רוב הנכסים עלו ביחד" re-checked against sources.
