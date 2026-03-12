# Reliquary

A personal archiving utility. Bundle files and directories into dated `.tar.gz` archives, stored in `~/Reliquaries`.

## Install

**Symlink (recommended):**
```sh
ln -s "$(pwd)/archive" /usr/local/bin/archive
```

**Shell alias** — add to `~/.zshrc` or `~/.bashrc`, then reload your shell:
```sh
alias archive='/path/to/reliquary/archive'
```

## Usage

```
archive [options] <file|dir>...
```

## Options

| Flag | Description |
|------|-------------|
| `-d, --destination <dir>` | Override archive destination (default: `~/Reliquaries`) |
| `--label <name>` | Override archive name label (skips hash suffix) |
| `-m, --move` | Delete originals after verifying archive integrity |
| `--restore <archive>` | Restore an archive to its original location |
| `--yeet <archive>` | Delete an archive from Reliquaries and remove its log entry |
| `--clean-log` | Remove log entries whose archive no longer exists |

## Archive naming

Archives are named:

```
YYYY-MM-DD_<hash>_<label>.tar.gz
```

- `<hash>` — 4-char SHA-256 of the source path, ensures uniqueness across directories with the same name
- `<label>` — basename of the first target, or value of `--label` (which skips the hash)

## Log

Every archive run appends a tab-separated line to `~/Reliquaries/.reliq.log`:

```
<source_path>    <archive_path>    <datetime>    <size>    <sha256>
```

Used by `--restore` to find the original location.

## Examples

```sh
# Archive a directory
archive ~/projects/myapp

# Archive and delete the original after verification
reliq -m ~/projects/myapp

# Archive to a custom destination
archive -d /tmp ~/projects/myapp

# Archive with a custom label (no hash suffix)
archive --label mybackup ~/projects/myapp

# Restore from log (extracts to original path)
archive --restore 2026-03-12_a3f1_myapp.tar.gz

# Restore to a specific directory (no log needed)
archive --restore 2026-03-12_a3f1_myapp.tar.gz -d ~/restored

# Delete an archive and its log entry
reliq --yeet 2026-03-12_a3f1_myapp.tar.gz

# Clean up stale log entries
reliq --clean-log
```
