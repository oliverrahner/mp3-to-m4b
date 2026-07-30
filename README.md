# mp3-to-m4b

A Bash script that combines a folder of MP3 files into a single M4B audiobook,
with chapter markers, cover art, and audiobook metadata.

## Features

- Concatenates all `.mp3` files in a directory into one `.m4b` (AAC in MP4)
- One chapter per source file, with chapter titles taken from tags or filenames
- Interactive metadata resolution when source files disagree on album / artist / etc.
- Output filename defaults to the input directory's name (`<INPUT_DIR_NAME>.m4b`,
  written next to the input directory) unless one is given explicitly
- Cover art: uses `cover.{jpg,jpeg,png}` in the input directory if present,
  otherwise artwork embedded in the first MP3, otherwise a lone image file of
  any name in the directory — attached as `attached_pic`, so it shows up in
  players like Apple Books
- `description.txt` in the input directory is embedded as the audiobook
  description, with multi-line escaping handled correctly
- Detects malformed MP3s (the ffmpeg "invalid concatenated file" warning) and
  repairs them via re-encode — to a temp dir by default, or in place with
  `--fix-inplace`
- Detects MP3s that ffmpeg misprobes as something else (an ID3v2 payload can
  out-score the MP3 probe, so the file comes back as raw video with no audio
  stream and no duration) and fixes them with a lossless `-f mp3 -c copy`
  remux, since the audio frames themselves are fine
- Falls back to measuring a file's length by decoding it when ffprobe reports
  no duration, and never emits a zero-length chapter (the ffmpeg metadata
  demuxer rejects those and the whole encode dies)

## Requirements

- `ffmpeg` and `ffprobe`
- `python3` (used for the chapter metadata generation)

```bash
# macOS
brew install ffmpeg

# Debian / Ubuntu
sudo apt install ffmpeg python3
```

## Usage

```bash
./mp3_to_m4b [OPTIONS] [INPUT_DIR] [OUTPUT_FILE]
```

| Option           | Description                                                                 |
| ---------------- | --------------------------------------------------------------------------- |
| `-h`, `--help`   | Show usage and exit                                                         |
| `-d`, `--debug`  | Verbose per-file timing and intermediate data                               |
| `--fix-inplace`  | Repair malformed MP3s by overwriting the originals (default: temp dir)      |
| `--stream-copy`  | Skip re-encoding; mux audio as-is. Only works for AAC sources, not MP3      |
| `--`             | End of options — use for paths that begin with a dash                       |
| `INPUT_DIR`      | Directory containing `.mp3` files (default: current directory)              |
| `OUTPUT_FILE`    | Path for the `.m4b` output (default: `<INPUT_DIR_NAME>.m4b` next to `INPUT_DIR`) |

### Examples

```bash
# Convert the current directory → ../<dirname>.m4b
./mp3_to_m4b

# Convert a specific audiobook directory
./mp3_to_m4b ~/Audiobooks/Harry\ Potter/Band\ 02

# Specify the output explicitly
./mp3_to_m4b ./book "My Book.m4b"

# Repair malformed source MP3s in place (destructive)
./mp3_to_m4b --fix-inplace ./book
```

## Optional input files

Drop these next to your MP3s and the script will pick them up:

- `cover.jpg` / `cover.jpeg` / `cover.png` — embedded as the audiobook cover
  (`folder`, `front` and `album` are recognised as base names too)
- `description.txt` — embedded as the `description` / `comment` tag

Cover art is resolved in this order:

1. A conventionally named image (`cover`/`folder`/`front`/`album`).
2. Artwork embedded in the first MP3.
3. Exactly one image file of any name in the directory — a lone image is
   unambiguously the cover. With two or more unconventionally named images the
   script warns and embeds none rather than guessing.

## Tests

```bash
./tests/run.sh                  # run everything
./tests/run.sh test_repair      # run tests matching a substring
```

The suite covers the happy path, metadata-mismatch resolution, MP3 repair
(both copy and in-place modes), misprobed MP3s and unmeasurable durations,
cover-art discovery and priority (including the sole-image fallback), the
`description.txt` feature, default output-filename derivation, and argument
handling (`--help`, unknown options, `--`).

Each test is capped at `TEST_TIMEOUT` seconds (default 180) so a test that
blocks fails instead of wedging the run.
