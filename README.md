# Discord 20MB video compression — the cheatsheet

Discord's free upload cap is **20MB per file**. This repo is the short version of what actually
goes wrong, the arithmetic that fixes it, and the exact `ffmpeg` commands — plus a browser option
if you do not want to install anything.

*Limits checked 2026-12. Discord changes them; verify in the app before you blame the encoder.*

| Tier | Per-file cap | Notes |
| --- | --- | --- |
| Free | **20 MB** | The number that matters for most people. |
| Nitro Basic | 50 MB | |
| Nitro (full) | 500 MB | Discord still re-encodes for playback, so viewers never see your original. |
| Mobile app | 20 MB, **checked before compression** | "It compresses automatically" does not save you: the app measures the file you picked. |

## Why a 19.8MB file still gets rejected

1. **MB vs MiB.** Discord counts 1MB = 1,000,000 bytes. Finder and Explorer also use decimal — but
   some editors and `ls -lh` report MiB (1,048,576). A "19.8MB" file in the wrong unit is 20.7MB to Discord.
2. **Audio and container are inside the budget.** A 20MB cap covers video + audio + MP4 headers.
3. **No headroom.** Aim for **19MB**, not 20MB.

## The only formula you need

```
total_kbps  = target_MB × 8 × 1000 / duration_seconds
video_kbps  = total_kbps − audio_kbps − ~2% container overhead
```

Example: 40s clip, target 19MB, 96 kbps audio → `19 × 8 × 1000 / 40 = 3800 kbps` total,
minus 96 kbps audio and ~2% overhead → **~3600 kbps video**.

## Script

```bash
./ffmpeg-for-size.sh input.mp4 19        # target 19 MB, duration read from the file
./ffmpeg-for-size.sh input.mp4 19 --run  # actually encode (two-pass, H.264 + AAC)
```

It prints the bitrate math, then a two-pass command. Two passes matter: a single pass with
`-b:v` overshoots on short clips, which is exactly how people end up at 20.1MB.

## The commands, if you prefer to copy

```bash
# 1st pass: analyse, no audio, discard output
ffmpeg -y -i in.mp4 -c:v libx264 -b:v 3600k -maxrate 4300k -bufsize 7200k \
       -pass 1 -passlogfile /tmp/ffpass -an -f mp4 /dev/null

# 2nd pass: real encode
ffmpeg -i in.mp4 -c:v libx264 -b:v 3600k -maxrate 4300k -bufsize 7200k \
       -pass 2 -passlogfile /tmp/ffpass \
       -c:a aac -b:a 96k -movflags +faststart out.mp4
```

- `-pix_fmt yuv420p` — add it if the source is 10-bit or 4:2:2, otherwise some players show a black frame.
- `-movflags +faststart` — puts the index at the front so Discord's preview does not stall.
- **Do not use HEVC/H.265** for Discord: smaller at the same quality, but playback compatibility is not
  something you control on the viewer's device.
- Quality-first alternative when size is not critical: `-crf 23` instead of `-b:v` (one pass, no target).

## Check the result in bytes, not "MB"

```bash
wc -c out.mp4    # must be < 20,000,000 for the free tier; 19,000,000 is the safe target
```

## No terminal? Run it in the browser

If the machine you are on has no ffmpeg (or you would rather not upload a private clip to a web
converter), [LocalClip](https://localclip.pixharvest.com/compress-video-for-discord-20mb) does the
same target-size encode with ffmpeg.wasm **inside the tab** — the file never leaves the device, and
there is no account.

*Disclosure: I maintain LocalClip. The math above is the same math it uses; the commands work without it.*

## License

MIT — copy the script into your own repo if it helps.
