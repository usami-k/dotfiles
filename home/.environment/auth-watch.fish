#!/usr/bin/env fish

# Usage: auth-watch.fish ROOT_PID NOTIFIER [THRESHOLD_SECONDS] [INTERVAL_SECONDS]
#
# Runs NOTIFIER once for each sudo below ROOT_PID that is stuck on
# authentication, until ROOT_PID exits. sudo starts the command as a child only
# after authenticating, so a sudo that stays childless is waiting for the user,
# while one running a long installer is not.

set -l root_pid $argv[1]
set -l notifier $argv[2]
set -l threshold 30
set -l interval 5
set -q argv[3]; and set threshold $argv[3]
set -q argv[4]; and set interval $argv[4]

function childless_sudo_pids --argument-names root_pid
    command ps -axo pid=,ppid=,ucomm= | command awk -v root=$root_pid '
        { parent[$1] = $2; name[$1] = $3; has_child[$2] = 1 }
        END {
            for (pid in name) {
                if (name[pid] != "sudo" || has_child[pid]) continue
                for (ancestor = pid; ancestor > 1 && ancestor != root; ancestor = parent[ancestor]);
                if (ancestor == root) print pid
            }
        }'
end

set -l waiting_pids
set -l waiting_since
set -l notified_pids

while kill -0 $root_pid 2>/dev/null
    set -l now (date +%s)
    set -l still_waiting_pids
    set -l still_waiting_since
    for pid in (childless_sudo_pids $root_pid)
        set -l since $now
        if set -l index (contains --index -- $pid $waiting_pids)
            set since $waiting_since[$index]
        end
        set --append still_waiting_pids $pid
        set --append still_waiting_since $since
        if test (math $now - $since) -ge $threshold; and not contains -- $pid $notified_pids
            set --append notified_pids $pid
            $notifier </dev/null >/dev/null 2>&1 &
        end
    end
    set waiting_pids $still_waiting_pids
    set waiting_since $still_waiting_since
    sleep $interval
end
