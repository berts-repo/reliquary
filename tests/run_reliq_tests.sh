#!/usr/bin/env bash
set -u

# Test harness intentionally avoids `set -e` so one failing test doesn't abort the suite.
RELIQ_SCRIPT="/Users/iBert/Git/reliquary/reliq"
TEST_ROOT="/tmp/reliq_test_$$"
HOME_DIR="$TEST_ROOT/home"
WORK_DIR="$TEST_ROOT/work"
CUSTOM_DEST="$TEST_ROOT/reliq_test_dest"
RESTORE_DEST="$TEST_ROOT/restore_dest"

PASS_COUNT=0
FAIL_COUNT=0
TOTAL_COUNT=0
FAILURES=()
LAST_RUN_STDOUT=""
LAST_RUN_STDERR=""
LAST_RUN_STATUS=0

mkdir -p "$HOME_DIR" "$WORK_DIR"
# Point HOME into an isolated sandbox so tests do not touch a developer's real reliq state.
export HOME="$HOME_DIR"
cd "$WORK_DIR"

cleanup() {
  rm -rf "$TEST_ROOT"
}
# Always clean temp workspace, even when assertions fail mid-run.
trap cleanup EXIT

record_failure() {
  local msg="$1"
  FAIL_COUNT=$((FAIL_COUNT + 1))
  FAILURES+=("$msg")
}

record_pass() {
  PASS_COUNT=$((PASS_COUNT + 1))
}

run_reliq() {
  local out_file err_file
  local mapped_args=()
  local arg
  # Convert absolute paths under WORK_DIR back to relative paths to emulate real CLI usage.
  for arg in "$@"; do
    if [[ "$arg" == "$WORK_DIR/"* ]]; then
      mapped_args+=("${arg#$WORK_DIR/}")
    else
      mapped_args+=("$arg")
    fi
  done
  out_file="$TEST_ROOT/.last_stdout"
  err_file="$TEST_ROOT/.last_stderr"
  : > "$out_file"  # truncate files portably without relying on `truncate`
  : > "$err_file"
  # Run from WORK_DIR to keep archive contents/layout deterministic across tests.
  if (cd "$WORK_DIR" && bash "$RELIQ_SCRIPT" "${mapped_args[@]}") >"$out_file" 2>"$err_file"; then
    LAST_RUN_STATUS=0
  else
    LAST_RUN_STATUS=$?
  fi
  LAST_RUN_STDOUT="$(cat "$out_file")"
  LAST_RUN_STDERR="$(cat "$err_file")"
}

assert_success() {
  if [[ $LAST_RUN_STATUS -ne 0 ]]; then
    return 1
  fi
  return 0
}

assert_failure() {
  if [[ $LAST_RUN_STATUS -eq 0 ]]; then
    return 1
  fi
  return 0
}

assert_contains() {
  local haystack="$1"
  local needle="$2"
  [[ "$haystack" == *"$needle"* ]]
}

assert_file_exists() {
  [[ -f "$1" ]]
}

assert_file_not_exists() {
  [[ ! -f "$1" ]]
}

assert_dir_exists() {
  [[ -d "$1" ]]
}

create_file() {
  local path="$1"
  local content="$2"
  mkdir -p "$(dirname "$path")"
  printf '%s' "$content" > "$path"
}

make_archive_fixture() {
  local name="$1"
  local target="$WORK_DIR/$name"
  create_file "$target" "fixture-$name"
  run_reliq "$target"
  if ! assert_success; then
    return 1
  fi
  printf '%s' "$LAST_RUN_STDOUT"
}

run_test() {
  local name="$1"
  shift
  TOTAL_COUNT=$((TOTAL_COUNT + 1))
  if "$@"; then
    echo "PASS: $name"
    record_pass
  else
    local msg="${TEST_FAIL_MSG:-no details}"
    echo "FAIL: $name"
    echo "  $msg"
    record_failure "$name :: $msg"
  fi
}

fail() {
  # Tests use `assert ... || fail ... || return 1` to keep failure messages close to checks.
  TEST_FAIL_MSG="$1"
  return 1
}

test_basic_archive_single_file() {
  local f="$WORK_DIR/single.txt"
  local rel="${HOME}/Documents/Reliquaries"
  create_file "$f" "hello"
  run_reliq "$f"
  assert_success || fail "archive command failed: $LAST_RUN_STDERR" || return 1
  local archive="$LAST_RUN_STDOUT"
  assert_file_exists "$archive" || fail "archive not created: $archive" || return 1
  assert_contains "$archive" "$rel" || fail "archive path not under ~/Documents/Reliquaries: $archive" || return 1
  local log="$HOME/Documents/Reliquaries/.reliq.log"
  assert_file_exists "$log" || fail "log file missing: $log" || return 1
  assert_contains "$(cat "$log")" "$archive" || fail "log does not include archive path" || return 1
}

test_basic_archive_multiple_files() {
  local f1="$WORK_DIR/multi1.txt"
  local f2="$WORK_DIR/multi2.txt"
  create_file "$f1" "a"
  create_file "$f2" "b"
  run_reliq "$f1" "$f2"
  assert_success || fail "archive command failed: $LAST_RUN_STDERR" || return 1
  local archive="$LAST_RUN_STDOUT"
  assert_file_exists "$archive" || fail "archive not created" || return 1
  local list
  list="$(tar -tzf "$archive")"
  assert_contains "$list" "multi1.txt" || fail "archive missing multi1.txt" || return 1
  assert_contains "$list" "multi2.txt" || fail "archive missing multi2.txt" || return 1
}

test_basic_archive_directory() {
  local d="$WORK_DIR/dir1"
  mkdir -p "$d/sub"
  create_file "$d/sub/file.txt" "dir"
  run_reliq "$d"
  assert_success || fail "archive directory failed: $LAST_RUN_STDERR" || return 1
  assert_file_exists "$LAST_RUN_STDOUT" || fail "directory archive missing" || return 1
}

test_basic_archive_label() {
  local f="$WORK_DIR/labeled.txt"
  create_file "$f" "label"
  run_reliq --label mylabel "$f"
  assert_success || fail "archive with label failed: $LAST_RUN_STDERR" || return 1
  assert_contains "$LAST_RUN_STDOUT" "_mylabel.tar.gz" || fail "archive filename missing label: $LAST_RUN_STDOUT" || return 1
}

test_basic_archive_date() {
  local f="$WORK_DIR/dateok.txt"
  create_file "$f" "date"
  run_reliq --date 2026-03-12 "$f"
  assert_success || fail "archive with --date failed: $LAST_RUN_STDERR" || return 1
  assert_contains "$(basename "$LAST_RUN_STDOUT")" "2026-03-12-" || fail "archive filename missing date prefix" || return 1
}

test_basic_archive_custom_destination() {
  local f="$WORK_DIR/customdest.txt"
  create_file "$f" "dest"
  mkdir -p "$CUSTOM_DEST"
  run_reliq -d "$CUSTOM_DEST" "$f"
  assert_success || fail "archive with custom destination failed: $LAST_RUN_STDERR" || return 1
  assert_contains "$LAST_RUN_STDOUT" "$CUSTOM_DEST/" || fail "archive path not under custom destination: $LAST_RUN_STDOUT" || return 1
  assert_file_exists "$LAST_RUN_STDOUT" || fail "archive missing at custom destination" || return 1
}

test_date_validation_valid() {
  local f="$WORK_DIR/date_valid.txt"
  create_file "$f" "ok"
  run_reliq --date 2026-03-12 "$f"
  assert_success || fail "valid date rejected: $LAST_RUN_STDERR" || return 1
}

test_date_validation_notadate() {
  local f="$WORK_DIR/date_bad1.txt"
  create_file "$f" "bad"
  local before after
  # Count archives before/after to assert validation fails before writing any artifact.
  before="$(find "$HOME" -name '*.tar.gz' 2>/dev/null | wc -l | tr -d ' ')"
  run_reliq --date notadate "$f"
  assert_failure || fail "invalid date was accepted" || return 1
  assert_contains "$LAST_RUN_STDERR" "--date" || fail "expected --date error, got: $LAST_RUN_STDERR" || return 1
  after="$(find "$HOME" -name '*.tar.gz' 2>/dev/null | wc -l | tr -d ' ')"
  [[ "$before" == "$after" ]] || fail "archive count changed on invalid date (before=$before after=$after)" || return 1
}

test_date_validation_invalid_month() {
  local f="$WORK_DIR/date_bad_month.txt"
  create_file "$f" "bad"
  run_reliq --date 2026-13-01 "$f"
  assert_failure || fail "invalid month was accepted" || return 1
}

test_date_validation_flag_as_value() {
  local f="$WORK_DIR/date_flag_value.txt"
  create_file "$f" "x"
  run_reliq --date --label foo "$f"
  assert_failure || fail "--date accepted flag as value" || return 1
  assert_contains "$LAST_RUN_STDERR" "requires a value" || fail "missing require_value error: $LAST_RUN_STDERR" || return 1
}

test_label_normal() {
  local f="$WORK_DIR/label_normal.txt"
  create_file "$f" "l"
  run_reliq --label my-label "$f"
  assert_success || fail "--label my-label failed: $LAST_RUN_STDERR" || return 1
  assert_contains "$LAST_RUN_STDOUT" "_my-label.tar.gz" || fail "archive missing my-label in filename" || return 1
}

test_label_flag_as_value() {
  local f="$WORK_DIR/label_bad.txt"
  create_file "$f" "l"
  run_reliq --label --date 2026-03-12 "$f"
  assert_failure || fail "--label accepted flag as value" || return 1
  assert_contains "$LAST_RUN_STDERR" "requires a value" || fail "missing require_value error for --label" || return 1
}

test_list_after_archive() {
  local archive
  archive="$(make_archive_fixture list_fixture.txt)" || fail "failed to create fixture archive" || return 1
  run_reliq --list
  assert_success || fail "--list failed: $LAST_RUN_STDERR" || return 1
  assert_contains "$LAST_RUN_STDOUT" "$(basename "$archive")" || fail "--list missing archive entry" || return 1
}

test_list_empty_log() {
  rm -rf "$HOME/Documents/Reliquaries"
  run_reliq --list
  assert_success || fail "--list failed on empty log: $LAST_RUN_STDERR" || return 1
  if ! assert_contains "$LAST_RUN_STDOUT" "No log file found" && ! assert_contains "$LAST_RUN_STDOUT" "host" && ! assert_contains "$LAST_RUN_STDOUT" "no archives"; then
    fail "unexpected --list empty output: $LAST_RUN_STDOUT" || return 1
  fi
}

test_verify_good_archive() {
  local archive
  archive="$(make_archive_fixture verify_ok.txt)" || fail "fixture archive failed" || return 1
  run_reliq --verify "$archive"
  assert_success || fail "--verify failed on valid archive: $LAST_RUN_STDERR" || return 1
  assert_contains "$LAST_RUN_STDOUT" "Archive OK" || fail "verify output missing 'Archive OK'" || return 1
}

test_verify_corrupted_archive() {
  local archive bad
  archive="$(make_archive_fixture verify_bad.txt)" || fail "fixture archive failed" || return 1
  bad="$WORK_DIR/corrupted.tar.gz"
  printf 'not-a-tar' > "$bad"
  run_reliq --verify "$bad"
  assert_failure || fail "--verify succeeded on corrupted archive" || return 1
  if [[ -z "$LAST_RUN_STDERR" ]]; then
    fail "expected error output for corrupted archive" || return 1
  fi
}

test_verify_list_mutual_exclusion() {
  run_reliq --verify foo --list
  assert_failure || fail "--verify --list unexpectedly succeeded" || return 1
  assert_contains "$LAST_RUN_STDERR" "choose only one mode" || fail "missing mutual-exclusion error: $LAST_RUN_STDERR" || return 1
}

test_restore_to_original_path() {
  local orig="$WORK_DIR/orig/restore_me.txt"
  create_file "$orig" "restore-original"
  run_reliq "$orig"
  assert_success || fail "archive before restore failed" || return 1
  local archive="$LAST_RUN_STDOUT"
  rm -f "$orig"
  run_reliq --restore "$archive"
  assert_success || fail "restore to original path failed: $LAST_RUN_STDERR" || return 1
  assert_file_exists "$orig" || fail "original file not restored to original path" || return 1
}

test_restore_to_destination() {
  local orig="$WORK_DIR/orig2/restore_to_dest.txt"
  create_file "$orig" "restore-dest"
  run_reliq "$orig"
  assert_success || fail "archive before restore failed" || return 1
  local archive="$LAST_RUN_STDOUT"
  rm -f "$orig"
  mkdir -p "$RESTORE_DEST"
  run_reliq --restore "$archive" -d "$RESTORE_DEST"
  assert_success || fail "restore to destination failed: $LAST_RUN_STDERR" || return 1
  assert_file_exists "$RESTORE_DEST/$(basename "$orig")" || fail "file missing in destination restore path" || return 1
}

test_restore_safe_clean_archive() {
  local orig="$WORK_DIR/safe/clean.txt"
  create_file "$orig" "safe-clean"
  run_reliq "$orig"
  assert_success || fail "archive failed" || return 1
  local archive="$LAST_RUN_STDOUT"
  rm -f "$orig"
  run_reliq --restore "$archive" --safe-restore
  assert_success || fail "safe restore failed on clean archive: $LAST_RUN_STDERR" || return 1
  assert_file_exists "$orig" || fail "safe restore did not restore file" || return 1
}

test_restore_safe_traversal_blocked() {
  local evil_parent="$WORK_DIR/traversal"
  local make_dir="$evil_parent/maker"
  mkdir -p "$make_dir"
  create_file "$evil_parent/evil" "evil"
  local bad_archive="$WORK_DIR/evil.tar.gz"
  # Archive includes ../evil to simulate a path-traversal payload.
  (cd "$make_dir" && tar -czf "$bad_archive" ../evil)
  run_reliq --restore "$bad_archive" --safe-restore -d "$RESTORE_DEST"
  assert_failure || fail "safe restore allowed traversal archive" || return 1
  assert_contains "$LAST_RUN_STDERR" "unsafe archive entry" || fail "missing traversal error message: $LAST_RUN_STDERR" || return 1
}

test_restore_safe_allows_file_dotdotbak() {
  local weird_dir="$WORK_DIR/weird"
  mkdir -p "$weird_dir"
  create_file "$weird_dir/file..bak" "ok"
  local weird_archive="$WORK_DIR/weird.tar.gz"
  (cd "$weird_dir" && tar -czf "$weird_archive" file..bak)
  local out_dir="$WORK_DIR/weird_restore"
  run_reliq --restore "$weird_archive" --safe-restore -d "$out_dir"
  assert_success || fail "safe restore falsely blocked file..bak: $LAST_RUN_STDERR" || return 1
  assert_file_exists "$out_dir/file..bak" || fail "file..bak not restored" || return 1
}

test_yeet_archive_and_log_removal() {
  local archive
  archive="$(make_archive_fixture yeet_me.txt)" || fail "fixture archive failed" || return 1
  local log="$HOME/Documents/Reliquaries/.reliq.log"
  run_reliq --yeet "$archive"
  assert_success || fail "--yeet failed: $LAST_RUN_STDERR" || return 1
  assert_file_not_exists "$archive" || fail "archive still exists after yeet" || return 1
  if [[ -f "$log" ]] && grep -Fq "$archive" "$log"; then
    fail "log entry still present after yeet" || return 1
  fi
}

test_yeet_nonexistent_archive() {
  local missing="$HOME/Documents/Reliquaries/does-not-exist.tar.gz"
  run_reliq --yeet "$missing"
  assert_failure || fail "--yeet succeeded on nonexistent archive" || return 1
  assert_contains "$LAST_RUN_STDERR" "archive file not found" || fail "missing not-found error for yeet" || return 1
}

test_move_deletes_originals() {
  local f1="$WORK_DIR/move1.txt"
  local f2="$WORK_DIR/move2.txt"
  create_file "$f1" "mv1"
  create_file "$f2" "mv2"
  run_reliq --move "$f1" "$f2"
  assert_success || fail "--move archive failed: $LAST_RUN_STDERR" || return 1
  local archive="$LAST_RUN_STDOUT"
  assert_file_exists "$archive" || fail "archive missing after --move" || return 1
  [[ ! -e "$f1" && ! -e "$f2" ]] || fail "original files still exist after --move" || return 1
}

test_move_archive_integrity() {
  local f="$WORK_DIR/move_integrity.txt"
  create_file "$f" "integrity"
  run_reliq --move "$f"
  assert_success || fail "--move failed: $LAST_RUN_STDERR" || return 1
  local archive="$LAST_RUN_STDOUT"
  tar -tzf "$archive" >/dev/null 2>&1 || fail "archive failed integrity check after --move" || return 1
}

test_mutual_exclusion_verify_list() {
  run_reliq --verify abc --list
  assert_failure || fail "--verify --list succeeded" || return 1
}

test_mutual_exclusion_verify_yeet() {
  run_reliq --verify abc --yeet def
  assert_failure || fail "--verify --yeet succeeded" || return 1
  assert_contains "$LAST_RUN_STDERR" "choose only one mode" || fail "missing mutual exclusion message" || return 1
}

test_mutual_exclusion_restore_list() {
  run_reliq --restore abc --list
  assert_failure || fail "--restore --list succeeded" || return 1
  assert_contains "$LAST_RUN_STDERR" "choose only one mode" || fail "missing mutual exclusion message" || return 1
}

test_lock_path_contains_user() {
  # Static check protects against regressions where lock name stops being user-scoped.
  local expected="LOCKDIR=\"/tmp/reliq.\${USER}.lockdir\""
  if ! grep -Fq "$expected" "$RELIQ_SCRIPT"; then
    fail "lock path pattern not found in script" || return 1
  fi
}

test_log_escaping_pipe_in_path() {
  local pipedir="$WORK_DIR/pipe|name"
  mkdir -p "$pipedir"
  local f="$pipedir/file.txt"
  create_file "$f" "pipe"
  run_reliq "$f"
  assert_success || fail "archive with pipe path failed: $LAST_RUN_STDERR" || return 1
  local archive_basename
  archive_basename="$(basename "$LAST_RUN_STDOUT")"
  run_reliq --list
  assert_success || fail "--list failed after pipe-path archive" || return 1
  # If escaping/parsing breaks, this path is typically split into two fake columns.
  assert_contains "$LAST_RUN_STDOUT" "$archive_basename" || fail "list missing archive for pipe-path file" || return 1
  assert_contains "$LAST_RUN_STDOUT" "pipe|name" || fail "list output lost pipe character in path" || return 1
}

run_test "Basic archive: single file" test_basic_archive_single_file
run_test "Basic archive: multiple files" test_basic_archive_multiple_files
run_test "Basic archive: directory" test_basic_archive_directory
run_test "Basic archive: --label" test_basic_archive_label
run_test "Basic archive: --date" test_basic_archive_date
run_test "Basic archive: custom -d destination" test_basic_archive_custom_destination

run_test "--date validation: valid date" test_date_validation_valid
run_test "--date validation: notadate fails" test_date_validation_notadate
run_test "--date validation: invalid month fails" test_date_validation_invalid_month
run_test "--date validation: flag as value fails" test_date_validation_flag_as_value

run_test "--label: my-label in name" test_label_normal
run_test "--label: flag as value fails" test_label_flag_as_value

run_test "--list: entry appears" test_list_after_archive
run_test "--list: empty log is graceful" test_list_empty_log

run_test "--verify: good archive passes" test_verify_good_archive
run_test "--verify: corrupted archive fails" test_verify_corrupted_archive
run_test "--verify + --list mutual exclusion" test_verify_list_mutual_exclusion

run_test "--restore: restore to original path" test_restore_to_original_path
run_test "--restore: restore to custom destination" test_restore_to_destination
run_test "--restore --safe-restore clean archive" test_restore_safe_clean_archive
run_test "--restore --safe-restore blocks ../evil" test_restore_safe_traversal_blocked
run_test "--restore --safe-restore allows file..bak" test_restore_safe_allows_file_dotdotbak

run_test "--yeet: deletes archive and log entry" test_yeet_archive_and_log_removal
run_test "--yeet: nonexistent archive fails" test_yeet_nonexistent_archive

run_test "--move: creates archive and deletes originals" test_move_deletes_originals
run_test "--move: archive integrity remains valid" test_move_archive_integrity

run_test "Mutual exclusion: --verify --list" test_mutual_exclusion_verify_list
run_test "Mutual exclusion: --verify --yeet" test_mutual_exclusion_verify_yeet
run_test "Mutual exclusion: --restore --list" test_mutual_exclusion_restore_list

run_test "Lock behavior: lock path includes username" test_lock_path_contains_user
run_test "Log escaping: path with |" test_log_escaping_pipe_in_path

echo
echo "Summary:"
echo "  Total PASS: $PASS_COUNT"
echo "  Total FAIL: $FAIL_COUNT"
if [[ $FAIL_COUNT -gt 0 ]]; then
  echo "  Failures:"
  for f in "${FAILURES[@]}"; do
    echo "    - $f"
  done
fi

if [[ $FAIL_COUNT -gt 0 ]]; then
  exit 1
fi
exit 0
