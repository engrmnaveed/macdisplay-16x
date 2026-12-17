Made-up answers in the shape of notarytool's, for scripts/sign-release's self-test and its
rehearsal. Nothing here came from Apple. Every id is one of the made-up UUIDs that
scripts/check-identifiers.sh allows.

submit-*.json  What "notarytool submit --wait --output-format json" prints. The keys "id" and
               "status" are Verify: Apple's "Customizing the notarization workflow" shows them
               in notarytool's normal output ("id:" and "status: Accepted"), and notarytool(1)
               names the statuses Accepted, Invalid and Rejected, but no page of Apple's shows
               the JSON form. "In Progress" stands for a submission Apple had not finished when
               the wait ended. submit-unreadable.json is not JSON, as when notarytool stops
               before Apple answers.
log-*.json     What "notarytool log ID FILE" writes, in the shape of the example in Apple's
               "Customizing the notarization workflow".
