#!/usr/bin/env fish

set -g eupdate (path resolve $argv[1])
set -g fish_bin (status fish-path)
set -g fixture (command mktemp -d); or exit 1
function cleanup --on-event fish_exit
    command rm -rf -- "$fixture"
end

set -g test_home "$fixture/home with spaces"
set -g log_dir "$test_home/Documents/workplace/logs/eupdate"
set -g work_dir "$test_home/.local/state/eupdate/logs"
command mkdir -p "$test_home/.environment" "$fixture/bin" "$fixture/failing-perl"; or exit 1

# A recording with two Homebrew redraw frames in the current layout (ESC[K
# after the text), one in the older layout (ESC[K before the spinner), and
# output that must survive: finished-download lines, another tool's spinner,
# a prompt and ordinary step output. Entries use printf %b escapes. A blue
# spinner in front of an unknown kind of item is kept, and text written on the
# same row right after a frame's cursor controls is kept. So are a wrapper that
# also reports a finished download, one that holds no progress at all, and one
# cut short by an interrupt.
set -g spinner_frames \
    '\r\e[34m⠋\e[0m Cask example (1.0)          ##      Downloading   1.4MB/ 28.0MB\e[K\n' \
    '\r\e[34m⠙\e[0m Bottle Manifest tool (2.0)                  Downloading   8.2KB/-------\e[K' \
    '\e[K\e[34m⠹\e[0m JSON API packages.arm64_tahoe.jws.json      Downloading  15.2MB/-------\r\n'
# A redraw in its synchronized-update wrapper goes away as a whole.
set -g wrapped_redraw '\e[?2026h\r\e[34m⠋\e[0m Cask one (1.0)  Downloading   1.4MB/ 28.0MB\e[K\r\n\r\e[34m⠋\e[0m Cask two (2.0)  Downloading   1.0MB/  2.0MB\e[K\e[1F\e[?2026l'
set -g kept_lines \
    '\r\e[32m✔︎\e[0m Cask example (1.0)          Downloaded  28.0MB/ 28.0MB\e[K\n' \
    '\e[1F\e[?2026lsame-row output after a frame\n' \
    '\r\e[31m✘\e[0m Bottle broken (3.0)\e[K\n' \
    '\r\e[34m⠋\e[0m Unknown item (1.0)  Downloading   1.0MB/  2.0MB\e[K\n' \
    '\e[1G\e[0K⠋ other-tool spinner\n' \
    'Password:\n' \
    '### STEP END homebrew success\n' \
    '\e[?2026h\r\e[32m✔︎\e[0m Cask one (1.0)  Downloaded  28.0MB/ 28.0MB\e[K\r\n\e[K' \
    '\e[0G\e[?2026l' \
    '\e[?2026h\e[0G\e[?2026l' \
    '\e[?2026h' \
    '^C\e[?2026l\n'
printf '%s\n' "#!$fish_bin --no-config" \
    'printf "%b" $argv' \
    'exit 3' >"$test_home/.environment/eupdate.fish"
command chmod +x "$test_home/.environment/eupdate.fish"; or exit 1

# script(1) needs a terminal; this stand-in records only the child's output.
printf '%s\n' "#!$fish_bin --no-config" \
    'set -l log $argv[3]' \
    '$argv[4..] (cat $TEST_RECORDING) >$log' >"$fixture/bin/script"
printf '%s\n' '#!/bin/sh' 'exit 1' >"$fixture/failing-perl/perl"
command chmod +x "$fixture/bin/script" "$fixture/failing-perl/perl"; or exit 1
printf '%s\n' $spinner_frames[1] $kept_lines[1] $spinner_frames[2] $kept_lines[2] $spinner_frames[3] $kept_lines[3..7] \
    $wrapped_redraw $wrapped_redraw $kept_lines[8] $spinner_frames[2] $kept_lines[9..11] $spinner_frames[2] $kept_lines[12] >"$fixture/recording"

function fail
    echo "FAIL: $argv" >&2
    exit 1
end

function run_eupdate --argument-names extra_path
    command rm -rf -- "$log_dir" "$test_home/.local"
    command env -u XDG_STATE_HOME HOME="$test_home" TEST_RECORDING="$fixture/recording" \
        PATH="$extra_path$fixture/bin:/usr/bin:/bin" "$fish_bin" --no-config "$eupdate" >"$fixture/stdout" 2>"$fixture/stderr"
end

function expected_recording
    printf '%b' (command cat "$fixture/recording")
end

# Normal run: progress redraws are dropped, everything else is byte-identical,
# and the recording is kept compressed.
run_eupdate ''
test $status -eq 3; or fail "exit status of the update was not preserved"
set -l logs $log_dir/*.raw.log.gz
test (count $logs) -eq 1; or fail "expected one compressed raw log"
set -l raw $logs[1]
set -l log (string replace .raw.log.gz .log $raw)
test -f "$log"; or fail "archived log is missing"
test (command cat "$log_dir/latest") = "$log"; or fail "latest does not point at the archived log"
test -z "$(command ls -A $work_dir)"; or fail "work log was not removed"
command gzip -dc "$raw" | cmp -s - (expected_recording | psub); or fail "compressed raw log differs from the recording"
for line in $kept_lines
    set -l text (printf '%b' $line | string collect)
    command perl -C0 -0777 -e 'open my $f, "<", $ARGV[0] or die; local $/; my $d = <$f>; exit(index($d, $ARGV[1]) < 0)' "$log" "$text"
    or fail "lost output that is not a progress frame: $(string escape -- $text)"
end
# The older layout puts ESC[K before the spinner, so that one stays.
printf '%b' $kept_lines[1..2] '\e[K' $kept_lines[3..] | cmp -s - "$log"
or fail "archived log has changes beyond the progress frames"
test -s "$fixture/stderr"; and fail "unexpected warning: $(command cat $fixture/stderr)"

# If stripping fails, the recording is archived as it is, as before.
run_eupdate "$fixture/failing-perl:"
test $status -eq 3; or fail "exit status was not preserved when stripping failed"
test (count $log_dir/*.raw.log.gz) -eq 0; or fail "a partial compressed log was left behind"
set -l logs $log_dir/2*.log
test (count $logs) -eq 1; or fail "expected one archived log after the fallback"
expected_recording | cmp -s - $logs[1]; or fail "fallback did not archive the recording verbatim"
string match -q '*could not strip download progress*' -- (command cat "$fixture/stderr"); or fail "fallback was silent"
test -z "$(command ls -A $work_dir)"; or fail "work log was not removed after the fallback"

echo "PASS: eupdate log archive"
