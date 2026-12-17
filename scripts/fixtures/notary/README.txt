Made-up answers in the shape of notarytool's, for scripts/sign-release's self-test and its
rehearsal. Nothing here came from Apple. Every id is one of the made-up UUIDs that
scripts/check-identifiers.sh allows.

submit-*.json  What "notarytool submit --wait --output-format json" prints. The key "status"
               held Accepted on the first signed run (18 December 2026). The key "id" is
               Verify: Apple's "Customizing the notarization workflow" shows it only in
               notarytool's normal output ("id:"), and no page of Apple's shows the JSON form.
               notarytool(1) names the statuses Accepted, Invalid and Rejected. "In Progress" stands for a submission Apple had not finished when
               the wait ended. submit-unreadable.json is not JSON, as when notarytool stops
               before Apple answers.
log-*.json     What "notarytool log ID FILE" writes, in the shape of the example in Apple's
               "Customizing the notarization workflow".
