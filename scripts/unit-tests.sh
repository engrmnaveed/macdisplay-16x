#!/bin/bash
# Runs the unit tests (`swift test`, with any arguments given here), and makes a stalled run
# explain itself. If the run has not ended after STALL_SECONDS (300 by default; a whole green
# step takes about 80 seconds on the runner), it prints the tests that started and never
# ended, then the thread stacks of every test process, then stops the run and fails.
#
# On 30 November 2026 a run held its step for ten minutes and left no trace of what its
# threads were doing. The CI step's own limit stays the outer limit.
set -u

limit="${STALL_SECONDS:-300}"
log="$(mktemp -t display16x-unit-tests)"

# Under a pseudo-terminal, so the output arrives line by line: piped, SwiftPM holds it back,
# and a stopped run would lose the lines that say where it stopped.
( script -q /dev/null swift test "$@" < /dev/null; echo $? > "$log.status" ) 2>&1 | tee "$log" &
pipeline=$!
started=$(date +%s)

# Every process under this script's own, children first found first.
descendants() {
    local found=($$) i=0 child
    while [ $i -lt ${#found[@]} ]; do
        for child in $(pgrep -P "${found[$i]}"); do found+=("$child"); done
        i=$((i + 1))
    done
    printf '%s\n' "${found[@]:1}"
}

while kill -0 "$pipeline" 2>/dev/null; do
    sleep 5
    if [ $(( $(date +%s) - started )) -lt "$limit" ]; then continue; fi

    echo
    echo "== The unit tests have not ended after ${limit} seconds."
    echo "== Tests that started and have not ended:"
    # A test's own line, not one of its argument cases: "◇ Test "name" started." against a
    # line that ends it, which names it the same way.
    tr -d '\r' < "$log" > "$log.lines"
    grep -E '◇ Test ".*" started\.$' "$log.lines" | grep -v ' argument ' | sed -E 's/.*◇ Test "(.*)" started\.$/\1/' | sort > "$log.started"
    grep -E '(✔|✘) Test ".*" (with [0-9]+ test cases? )?(passed|failed) after' "$log.lines" | sed -E 's/.*(✔|✘) Test "(.*)" (with [0-9]+ test cases? )?(passed|failed) after.*/\2/' | sort > "$log.ended"
    comm -23 "$log.started" "$log.ended" | sed 's/^/   /'

    for pid in $(descendants); do
        command=$(ps -o command= -p "$pid" 2>/dev/null) || continue
        case "$command" in
            *.xctest*|*swiftpm-testing-helper*|*PackageTests*) ;;
            *) continue ;;
        esac
        echo
        echo "== Thread stacks of process $pid: $command"
        sample "$pid" 3 -mayDie -file "$log.$pid.sample" >/dev/null 2>&1
        # The call graph, without the list of loaded images that follows it.
        sed -n '/^Call graph:/,/^Binary Images:/p' "$log.$pid.sample" | sed '$d'
    done

    echo
    echo "== Stopping the unit tests."
    for pid in $(descendants); do kill -KILL "$pid" 2>/dev/null; done
    exit 1
done

wait "$pipeline"
exit "$(cat "$log.status" 2>/dev/null || echo 1)"
