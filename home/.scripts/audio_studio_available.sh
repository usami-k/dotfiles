#!/bin/sh

# Match the audio UID substring used by the Studio Display switching scripts.
switch_audio=/opt/homebrew/bin/SwitchAudioSource
uid_pattern='"uid"[[:space:]]*:[[:space:]]*"[^"]*Studio Display'

if "$switch_audio" -a -t output -f json | /usr/bin/grep -Eq "$uid_pattern" &&
   "$switch_audio" -a -t input -f json | /usr/bin/grep -Eq "$uid_pattern"; then
    printf '%s' connected
else
    printf '%s' unavailable
fi
