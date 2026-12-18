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
    local typed
    if [[ ! -r /dev/tty ]]; then
        return 1
    fi
    print -rn -- "$1 [y/N] " > /dev/tty
    read -r typed < /dev/tty || return 1
    [[ "$typed" == [yY] || "$typed" == [yY][eE][sS] ]]
}

# --- Stops the scripts do not report themselves ----------------------------------------------
#
# zsh ends a script at once on an error of the script's own, such as a read-only or unset
# parameter, or a command that fails under set -e inside a function, and then runs neither an
# EXIT trap nor an always block (measured with zsh 5.9). So each script runs its body in a
# child shell, and the parent prints one fixed FAILED line when the child ends with a failure
# it did not report. The child writes what the parent needs to a private state file: that it
# reported its stop, and what had been sent to Apple by then.
#
# The child must not stand on the left of || or &&: zsh ignores errexit in everything run
# there, the child shell and every function it calls included, so a failed command in the
# middle of the body would not stop it (measured with zsh 5.9: "( body ) || code=$?" ran on
# past a failed cp in a function the body called, and returned 0). So the parent turns
# errexit off only around the child, runs it as a plain command, and the child turns errexit
# back on when the caller had it on, and only then: it keeps the caller's setting.
#
# A name zsh already has, such as status, path or commands, must never be a variable of these
# scripts: scripts/test-signing checks the names they set.

SIGNING_STATE=""

# --- Disk images -------------------------------------------------------------------------------
#
# Only scripts/check-signed-archive mounts a disk image: its own copy, read-only, hidden from
# the Finder (-nobrowse), with no window (-noautoopen), at a mount point of that run only,
# inside its own work folder. The mount point is recorded for the parent before the image is
# attached, and the parent detaches whatever is still attached there when the child ends, in
# every way it can end: the child cannot do it itself after an error of its own, since zsh then
# runs no EXIT trap. Detaching goes by this run's own mount point, so a mount that another run
# left is never touched.

# The device of the image whose volume is mounted at exactly MOUNT_POINT, from hdiutil info: the
# first device listed for that image. Nothing when none is.
signing_image_device() {
    hdiutil info 2>/dev/null | awk -F '\t' -v want="$1" '
        /^=+$/ { first = ""; next }
        /^\/dev\// { if (first == "") first = $1; if ($3 == want) { print first; exit } }
    '
}

# Attaches IMAGE read-only and hidden at MOUNT_POINT, an empty folder of this run's, given as
# a full path with no link in it, the way hdiutil info prints it. Recorded first.
signing_attach() {
    signing_record "mount: $2"
    quiet hdiutil attach -readonly -nobrowse -noautoopen -noverify -mountpoint "$2" "$1"
}

# Detaches the image mounted at MOUNT_POINT, if one still is. 1 when it could not be detached.
signing_detach() {
    local device
    device="$(signing_image_device "$1")"
    [[ -n "$device" ]] || return 0
    hdiutil detach -quiet "$device" >> "${SIGNING_LOG:-/dev/null}" 2>&1 ||
        hdiutil detach -quiet -force "$device" >> "${SIGNING_LOG:-/dev/null}" 2>&1
}

# Records, for the parent, that the child reported its stop ("reported"), or what had been sent
# to Apple ("apple: SENTENCE", one of the script's own fixed sentences).
signing_record() {
    if [[ -n "$SIGNING_STATE" ]]; then
        print -r -- "$1" >> "$SIGNING_STATE"
    fi
    return 0
}

# Runs COMMAND..., the script's body, in a child shell and returns its status. SUBJECT names
# the script in the FAILED line. APPLE is the sentence about Apple to give when the body
# recorded none, or empty for a script that sends nothing.
signing_guarded() {
    local subject="$1" apple="$2" code recorded shown="" errexit=""
    shift 2
    [[ -o err_exit ]] && errexit=yes
    setopt local_options no_err_exit
    SIGNING_STATE="$(mktemp "${TMPDIR:-/tmp}/display16x-signing-state.XXXXXX")"
    # The parent waits through an interruption; the child stops and the parent reports it.
    trap ':' INT TERM HUP
    (
        if [[ -n "$errexit" ]]; then
            setopt err_exit
        fi
        trap 'exit 130' INT; trap 'exit 143' TERM; trap 'exit 129' HUP
        "$@"
    )
    code=$?
    # Every disk image the child mounted, detached again however the child ended.
    local mounted
    for mounted in "${(@f)$(sed -n 's/^mount: //p' "$SIGNING_STATE")}"; do
        [[ -n "$mounted" ]] || continue
        if ! signing_detach "$mounted"; then
            print -r -- "Not detached: the disk image at ${mounted/#$HOME/~} is still attached. Detach it with hdiutil detach."
            (( code != 0 )) || code=1
        fi
    done
    if (( code != 0 )) && ! grep -qx reported "$SIGNING_STATE"; then
        recorded="$(sed -n 's/^apple: //p' "$SIGNING_STATE" | tail -n 1)"
        [[ -n "$recorded" ]] && apple="$recorded"
        [[ -n "$SIGNING_LOG" ]] && shown=" Tool output: $(signing_shown_log)"
        if (( code == 129 || code == 130 || code == 143 )); then
            print -r -- "FAILED: $subject was interrupted.${apple:+ $apple}$shown"
        else
            print -r -- "FAILED: $subject stopped on an error of its own, not on one of its answers.${apple:+ $apple}$shown"
        fi
    fi
    rm -f "$SIGNING_STATE"
    SIGNING_STATE=""
    return "$code"
}
