This is a Blood workspace (`workspace.blood` lists member packages).
Run `blood guide` for syntax/laws, `blood guide std` for typed stdlib signatures, and `blood guide list` for all topics.
Run `blood check` after edits, and `sh scripts/test.sh` for the tests: those of `aorta.orm` and `aorta.events` need the database it starts.
Run `sh refusals/check.sh` after changing a deriver: `refusals/` holds programs that must not compile.

Use the words in `GLOSSARY.md`. Read `docs/adr/` before changing the design.
Blood has no formatter, so lay code out by hand: 100 columns for code and comments, one statement on a line, and a blank line between the steps of a function. A block shares a line only when it holds one short expression. Break long calls and lists after the opening bracket, with one item on each line and a trailing comma. When a signature doesn't fit, give `needs`, `fails` and the opening brace a line each. Text, SQL and JSON literals may run longer, because splitting one changes it.
