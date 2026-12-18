Made-up answers in the shape of notarytool's, for scripts/sign-release's self-test and its
rehearsal. Nothing here came from Apple. Every id is one of the made-up UUIDs that
scripts/check-identifiers.sh allows.

submit-*.json  What "notarytool submit --wait --output-format json" prints. Its keys were
               seen on the signed runs of 18 December 2026: "status" held Accepted, and "id"
               gave the submission's UUID, from which Apple's log was fetched. Apple's
               "Customizing the notarization workflow" shows them only in notarytool's normal
               output ("id:", "status: Accepted"), and notarytool(1) names the statuses
               Accepted, Invalid and Rejected. "In Progress" stands for a submission Apple had
               not finished when the wait ended. submit-unreadable.json is not JSON, as when
               notarytool stops before Apple answers.
log-*.json     What "notarytool log ID FILE" writes, in the shape of the example in Apple's
               "Customizing the notarization workflow".
