#!/usr/bin/env fish

set -g auth_watch (path resolve $argv[1])
set -g eupdate (path resolve $argv[2])
set -g fish_bin (status fish-path)
set -g fixture (command mktemp -d); or exit 1
function cleanup --on-event fish_exit
    command rm -rf -- "$fixture"
end

function fail
    echo "FAIL: $argv" >&2
    exit 1
end

# A copied fish named sudo: it waits on a FIFO with no child, like sudo during
# authentication, and then runs sleep as a child, like an authenticated sudo.
command mkdir -p "$fixture/bin"; or exit 1
command cp (path resolve $fish_bin) "$fixture/bin/sudo"; or exit 1
printf '%s\n' "#!$fish_bin --no-config" \
    'set -l fifo (command mktemp -u)' \
    'command mkfifo $fifo; or exit 1' \
    'fish -c "sleep $argv[1]; echo >$fifo" &' \
    "'$fixture/bin/sudo' --no-config -c \"read -l line <\$fifo; sleep \$argv[2]\"" \
    'command rm $fifo' >"$fixture/bin/authenticate-then-run"
printf '%s\n' '#!/bin/sh' 'echo notified >>"$NOTIFICATIONS"' >"$fixture/bin/notifier"
command chmod +x $fixture/bin/*; or exit 1
fish_add_path --path --global "$fixture/bin" (path dirname $fish_bin)

# Scenarios run side by side: name, expected notifications, commands.
# The watcher is run with a 3 second threshold.
set -g scenarios \
    'waiting 1 authenticate-then-run 7 1' \
    'authenticated-long-run 0 authenticate-then-run 0 8' \
    'answered-quickly 0 authenticate-then-run 1 7' \
    'two-waits 2 authenticate-then-run 6 0; authenticate-then-run 6 0' \
    'no-sudo 0 sleep 8'
set -g watchers
for scenario in $scenarios
    set -l fields (string split --max 2 ' ' $scenario)
    "$fish_bin" --no-config -c "$fields[3]; true" &
    set -l root $last_pid
    env NOTIFICATIONS="$fixture/$fields[1]" "$fish_bin" --no-config "$auth_watch" $root "$fixture/bin/notifier" 3 1 &
    set --append watchers $last_pid
end
# A sudo outside the watched tree.
sleep 8 &
set -l unrelated_root $last_pid
authenticate-then-run 7 0 &
env NOTIFICATIONS="$fixture/unrelated" "$fish_bin" --no-config "$auth_watch" $unrelated_root "$fixture/bin/notifier" 3 1 &
set --append watchers $last_pid
wait $watchers
for watcher in $watchers
    kill -0 $watcher 2>/dev/null; and fail "a watcher outlived its root process"
end

function notifications --argument-names name
    test -f "$fixture/$name"; or begin
        echo 0
        return
    end
    count <"$fixture/$name"
end
for scenario in $scenarios 'unrelated 0 '
    set -l fields (string split --max 2 ' ' $scenario)
    set -l actual (notifications $fields[1])
    test $actual -eq $fields[2]; or fail "$fields[1]: expected $fields[2] notifications, got $actual"
end

# The eupdate wrapper starts the watcher only when a notifier is installed,
# stops it afterwards and keeps the exit status of the update.
set -g test_home "$fixture/home with spaces"
command mkdir -p "$test_home/.environment"; or exit 1
printf '%s\n' "#!$fish_bin --no-config" 'sleep 1' 'echo output' 'exit 3' >"$test_home/.environment/eupdate.fish"
printf '%s\n' "#!$fish_bin --no-config" 'echo $fish_pid $argv >$HOME/watch-started' 'sleep 60' >"$test_home/.environment/auth-watch.fish"
printf '%s\n' "#!$fish_bin --no-config" '$argv[4..] >$argv[3]' >"$fixture/bin/script"
command chmod +x $test_home/.environment/*.fish "$fixture/bin/script"; or exit 1

function run_eupdate
    command env -u XDG_STATE_HOME HOME="$test_home" "$fish_bin" --no-config "$eupdate" >/dev/null 2>"$fixture/stderr"
end

run_eupdate
test $status -eq 3; or fail "exit status was not preserved without a notifier"
test -e "$test_home/watch-started"; and fail "the watcher started without a notifier"

command mkdir -p "$test_home/.config/eupdate"; or exit 1
command cp "$fixture/bin/notifier" "$test_home/.config/eupdate/notify-auth-wait"; or exit 1
run_eupdate
test $status -eq 3; or fail "exit status was not preserved with a notifier"
test -s "$fixture/stderr"; and fail "unexpected warning: $(command cat $fixture/stderr)"
set -l started (string split --max 2 ' ' <"$test_home/watch-started"); or fail "the watcher did not start with a notifier"
test "$started[3]" = "$test_home/.config/eupdate/notify-auth-wait"; or fail "the watcher got the wrong notifier"
kill -0 $started[1] 2>/dev/null; and fail "the watcher was left running"

echo "PASS: eupdate auth watch"
