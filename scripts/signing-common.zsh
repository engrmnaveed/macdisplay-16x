# Shared by scripts/sign-release and scripts/check-signed-archive. Sourced, never run.
#
# What these scripts print is their own fixed text: headings, yes or no answers, and one
# fixed sentence when something stops them. Nothing a tool says is printed, because codesign,
# security and notarytool name the team and the person who owns the certificate. Everything a
# tool says goes to a log that only its owner can read. The scripts print the log's path,
# with ~ for the home folder, and never a line from it.

SIGNING_LOG=""
SIGNING_NOES=0

# Code signed by a Developer ID Application certificate that Apple issued, as Apple's TN3127
# ("Inside Code Signing: Requirements") writes it: Apple's anchor; the leaf's issuer, certificate
# 1, carrying 1.2.840.113635.100.6.2.6, the Developer ID Certification Authority's mark; and the
# leaf carrying 1.2.840.113635.100.6.1.13, the Developer ID Application mark (an Installer
# certificate carries .6.1.14 instead). codesign tests it and prints nothing about the
# certificate. The OIDs only mean this under "anchor apple generic".
DEVELOPER_ID_REQUIREMENT='anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[field.1.2.840.113635.100.6.1.13]'

# Opens the log for this run: the one in DISPLAY16X_SIGNING_LOG when a calling script made
# it, else a new file under ~/Library/Logs, or under the runner's temporary folder on CI.
signing_open_log() {
    if [[ -n "${DISPLAY16X_SIGNING_LOG:-}" ]]; then
        SIGNING_LOG="$DISPLAY16X_SIGNING_LOG"
        return
    fi
    local folder
    if [[ -n "${RUNNER_TEMP:-}" ]]; then
        folder="$RUNNER_TEMP/display16x-signing-logs"
    else
        folder="$HOME/Library/Logs/Display 16X signing"
    fi
    mkdir -p "$folder"
    chmod 700 "$folder"
    SIGNING_LOG="$folder/$1-$(date -u +%Y%m%d-%H%M%S)-$$.log"
    : > "$SIGNING_LOG"
    chmod 600 "$SIGNING_LOG"
    export DISPLAY16X_SIGNING_LOG="$SIGNING_LOG"
}

# The log's path as the scripts print it: the home folder as ~, so no user name shows.
signing_shown_log() {
    print -r -- "${SIGNING_LOG/#$HOME/~}"
}

# Runs a command with no standard input. What it says goes to the log, after the command
# line. The status is the command's.
quiet() {
    { print -r -- ""; print -r -- "\$ ${(j: :)${(q-)@}}"; "$@"; } >> "$SIGNING_LOG" 2>&1 < /dev/null
}

# Writes a line of the script's own to the log, never to the terminal.
note() {
    print -r -- "# $*" >> "$SIGNING_LOG"
}

# Prints one answer. The second argument is 0 for yes, skip for a check this run cannot make
# (the third argument says why, in a few fixed words), and anything else for no.
answer() {
    if [[ "$2" == skip ]]; then
        print -r -- "$1: not checked (${3:-not in this run})"
    elif [[ "$2" == 0 ]]; then
        print -r -- "$1: yes"
    else
        print -r -- "$1: no"
        SIGNING_NOES=$(( SIGNING_NOES + 1 ))
    fi
}

# Asks a yes or no question on the terminal. Anything but y or yes is no.
ask() {
    local reply
    if [[ ! -r /dev/tty ]]; then
        return 1
    fi
    print -rn -- "$1 [y/N] " > /dev/tty
    read -r reply < /dev/tty || return 1
    [[ "$reply" == [yY] || "$reply" == [yY][eE][sS] ]]
}
