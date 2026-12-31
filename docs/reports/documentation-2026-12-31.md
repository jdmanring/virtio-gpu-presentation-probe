# Documentation reading test, 2026-12-31

Test 2 of the reading tests in `docs/DOCUMENTATION.md` of `studio-manager`, the working
reader. An agent on `slot:haiku` was given `README.md`, `docs/README.md` and `AGENTS.md`,
and could follow links from those pages.

This project's documentation folder is `docs/`, so the record sits here rather than in a
`doc/` folder.

## What was asked

Four jobs, naming the page and the step it would follow:

1. Run the tests, and say what a passing run looks like.
2. Explain one setting, with its default.
3. Recover from one failure the project can have.
4. Say what file the program writes.

## Score

3 of 4. The reader claimed 4 and counted the fourth point itself, which is wrong, and the
record keeps the answers rather than the number.

## What it answered, and where each answer traces

| Job | Answer | Line |
|---|---|---|
| Run the tests | `shellcheck` then `tests/run.sh`, both silent of error, no virtual machine needed | `AGENTS.md` 84 to 89 |
| A setting with its default | `THRESHOLD`, default `100`, counted per window and not per second | `docs/settings.md` 39, and line 37 in the version read |
| Recover from a failure | `FLUSHES=0` on a guest whose desktop moves: check `info trace-events` shows `state 1` while it runs and that the log grows | `README.md` 96 to 111 |

The `THRESHOLD` row moved from line 37 to line 39 after this read, when the sentence below was
added above it in the same page.

## The one it did not answer

Asked what file the program writes, the reader answered "it does not say", and that was true
of the three pages it held. The pages were incomplete and the reader was wrong to score
itself a point for the silence.

The reader's complaint was checked at the program before anything was changed, and the answer
is that there is nothing to answer: the program's output is one line on standard output, its
progress and errors are on standard error, and it writes no file on the host or in the guest.
The QEMU log it reads is written by QEMU, which writes it whether the probe is running or not.

`docs/settings.md` now says so where the result is described, so the next reader has the
answer instead of silence.

## Two notes for the next reading

- A score of 4 has to be read as four answers, each opened at the line it cites. Two of the
  three projects read on this day claimed four and both had a false part.
- "It does not say" is a refusal, never an answer. A reader that counts it over-reports by one.
