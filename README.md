# Reliquary

A personal archiving utility. Bundle files and directories into dated `.tar.gz` archives.

By default, Reliquary resolves its archive directory by checking in order:

1. `~/Documents/Reliquaries`
2. `~/Reliquaries`
3. `~/reliquaries`
4. create and use `~/Documents/Reliquaries` if none exist

## Install

**Symlink (recommended):**
```sh
ln -s "$(pwd)/reliq" /usr/local/bin/reliq
```

**Shell alias** — add to `~/.zshrc` or `~/.bashrc`, then reload your shell:
```sh
alias reliq='/path/to/reliquary/reliq'
```

## Usage

```
reliq [options] <file|dir>...
```

- `--` is supported as an end-of-options separator.
- Exactly one mode may be used per invocation: archive (default when targets are provided), `--restore`, `--verify`, `--yeet`, or `--list`.

## Options

| Flag | Description |
|------|-------------|
| `-d, --destination <dir>` | Override archive destination (default uses fallback: `~/Documents/Reliquaries` → `~/Reliquaries` → `~/reliquaries` → create `~/Documents/Reliquaries`) |
| `--date <YYYY-MM-DD>` | Override date prefix in archive filename (format + ranges are checked: month `01-12`, day `01-31`; impossible calendar dates like `2026-02-31` are not rejected) |
| `--label <name>` | Set a human-readable label appended to the archive name; `/` is replaced with `_` and a warning is printed |
| `-m, --move` | Delete originals after verifying archive integrity |
| `-R, --restore <archive>` | Restore an archive to logged original paths (or to destination when `-d`/positional destination is used) |
| `--verify <archive>` | Verify archive readability and print file count (+ logged size and `Hostname` field when log metadata is available) |
| `--list` | Display `.reliq.log` in a readable table |
| `-h, --help` | Print usage summary |
| `--yeet <archive>` | Delete an archive and remove its log entry |
| `--clean-log` | Remove log entries whose archive no longer exists |
| `--safe-restore` | Enforce tar path traversal checks during restore (default on) |
| `--unsafe-restore` | Disable tar path traversal checks during restore |

Archive arguments for `--restore`, `--verify`, and `--yeet` accept:

- a full path to an archive anywhere on disk
- an exact archive filename in the resolved archive directory
- a unique substring match of an archive name in the resolved archive directory

If a substring matches multiple archives, Reliquary prints an ambiguity error.

## Archive naming

Archives are named:

```
YYYY-MM-DD-HHMMSS_<label>.tar.gz
```

- `<label>` — basename of the first target, or value of `--label`

## Log

Every archive run appends a tab-separated line to `.reliq.log` inside the resolved archive directory (same default fallback: `~/Documents/Reliquaries` → `~/Reliquaries` → `~/reliquaries` → create `~/Documents/Reliquaries`):

```
<hostname>    <archive_path>    <datetime>    <size>    <sha256>    <source_paths_delimited_by_escaped_|>
```

By default, `-R`/`--restore` uses the logged `source_paths` field to restore files/directories to their original paths.
If you pass a destination using `-d` or a positional destination argument, extraction happens into that destination instead.

When restoring to original paths (no destination provided), Reliquary removes each existing destination path with `rm -rf` before copying restored content into place. This is destructive if those paths were modified after archiving.

## Commands

```sh
# Show help/usage
reliq --help

# Verify an archive is readable
reliq --verify 2026-03-12-143022_myapp.tar.gz

# Show log entries as a table
reliq --list
```

## Examples

```sh
# Archive a directory
reliq ~/projects/myapp

# Archive and delete the original after verification
reliq -m ~/projects/myapp

# Archive to a custom destination
reliq -d /tmp ~/projects/myapp

# Archive with a custom label
reliq --label mybackup ~/projects/myapp

# Restore from log (extracts to original path)
reliq -R 2026-03-12-143022_myapp.tar.gz

# Restore to a specific directory (no log needed)
reliq --restore 2026-03-12-143022_myapp.tar.gz -d ~/restored

# Delete an archive and its log entry
reliq --yeet 2026-03-12-143022_myapp.tar.gz

# Clean up stale log entries
reliq --clean-log
```
