# mp3-to-m4b

A Bash script that combines a folder of MP3 files into a single M4B audiobook,
with chapter markers, cover art, and audiobook metadata.

## Features

- Concatenates all `.mp3` files in a directory into one `.m4b` (AAC in MP4)
- One chapter per source file, with chapter titles taken from tags or filenames
- Interactive metadata resolution when source files disagree on album / artist / etc.
- Output filename auto-derived from resolved metadata (`<composer> - <album>.m4b`)
  unless one is given explicitly
- Cover art: uses `cover.{jpg,jpeg,png}` in the input directory if present,
  otherwise extracts artwork embedded in the first MP3, attached as
  `attached_pic` (so it shows up in players like Apple Books)
- `description.txt` in the input directory is embedded as the audiobook
  description, with multi-line escaping handled correctly
- Detects malformed MP3s (the ffmpeg "invalid concatenated file" warning) and
  repairs them via re-mux — to a temp dir by default, or in place with
  `--fix-inplace`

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
| `-d`, `--debug`  | Verbose per-file timing and intermediate data                               |
| `--fix-inplace`  | Repair malformed MP3s by overwriting the originals (default: temp dir)      |
| `--stream-copy`  | Skip re-encoding; mux audio as-is. Only works for AAC sources, not MP3      |
| `INPUT_DIR`      | Directory containing `.mp3` files (default: current directory)              |
| `OUTPUT_FILE`    | Path for the `.m4b` output (default: auto-derived from metadata)            |

### Examples

```bash
# Convert the current directory, auto-name the output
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
- `description.txt` — embedded as the `description` / `comment` tag

## Tests

```bash
./tests/run.sh                  # run everything
./tests/run.sh test_repair      # run tests matching a substring
```

The suite covers the happy path, metadata-mismatch resolution, MP3 repair
(both copy and in-place modes), cover-art discovery and priority, the
`description.txt` feature, and default output-filename derivation.
