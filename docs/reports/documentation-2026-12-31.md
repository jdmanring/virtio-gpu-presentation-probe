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

The fourth job stands in for the first of the standard's four, "change one named behavior, which
means finding the file that holds it", which the first round did not ask. The substitution is why
the gap it found is a page silent about output: it asked a question the standard does not. Round
two, below, asked the standard's first job as written, and the reader found the file that holds it,
`virtio-gpu-presentation-probe.sh`, at line 57, without help.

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

## Second round, the same day, after the gaps were filled

Both tests were run again from the finished tree, each on `slot:haiku`, with a reader that had not seen the earlier pages.

Test 1, the front page, with `README.md` alone: questions 1 to 8 answered, and each answer checked at the line it cited. Question 9 asks the reader to name the places it found hardest, not to find them in the text, so a reader answering it with "it does not say" costs nothing. Its three leads were the trace-event mechanism, the KDE Plasma and SDDM default, and the failure table.

Test 2, the working reader, with `README.md`, `docs/README.md` and `AGENTS.md` and the hop allowed: all four jobs answered from pages that exist. It named `virtio-gpu-presentation-probe.sh` line 57 for the `THRESHOLD` default, `docs/settings.md` for the setting, and `README.md` 96 to 111 for the recovery. Its one complaint, that a reader cannot tell whether `THRESHOLD` is an environment variable or something edited in the source, is answered on the page it did not weigh: the table is titled Environment variables, and the Wayland example sets two of them on the command line.

What this round found, and closed:

- Two messages the program can print had no row in either failure table:
  `window-seconds must be a positive integer` and `THRESHOLD must be a number`. Both tables have one now.
- The four forms of progress line the program can write appeared on no page, so a reader meeting
  `session down; settling 10 s...` had nothing to look it up in. `docs/settings.md` now lists them
  with what each means, and says that none of them is a verdict.
- The State line said what works and which versions were tried, and never answered the other half of
  the standard's row, what does not work. A second reading of the same three pages caught it, after
  the first reader had passed that question, which is the same lesson from the other side: a reader
  that answers a question is not evidence that the row is answered. The line now says that no known
  fault is open, that other versions are untried, and that a build without trace-event logging cannot be judged.
- Nothing said what a run changes on the host until a reader met the `cannot arm trace event` row,
  which is late. The third step of the README and step 4 of `AGENTS.md` now say that a run switches
  one QEMU trace event of the guest on, and off again when it exits or is interrupted. `SECURITY.md`
  names the event and states the trust boundary, `virtio_gpu_cmd_res_flush`; the other two state the
  killed-process case in one clause and point there for the full statement.
- No page said where the defaults came from. `docs/settings.md` names
  `virtio-gpu-presentation-probe.sh` lines 53 to 59 beside them.
- `AGENTS.md` now says that Part 1 repeats the README on purpose, so an edit goes in both.

The instruments over the finished pages: `vale` reports nothing across the nine pages it reads. The `de-ai-prose` scanner finds no em-dash, no en-dash, no buzzword, no empty signposting, and none of the three rhetorical shapes it counts. Every relative link and every anchor resolves, no heading level is skipped, and every live page is reachable from `docs/README.md` or from the README, except this record, which is a dated record.

`graphify`, rebuilt for this question, found no undocumented code hub: in the filtered ranking the only real hubs are `run.sh` and `check()` in `tests/run.sh`, because the program is one linear script with no functions. Serena, whose bash language server indexes it, lists fifteen variables and no functions: the same answer from the symbol side. Reverify has nothing to read, because this repository ships no compiled program.

Three rounds of independent audit read this change, each given the tree and the standard and not what the
author believed. The first two returned findings: statements promising more than the code does, and one
entry here claiming a repair no diff shows, all closed above. The third reproduced the trace lifecycle
against the trap lines under signals, checked both failure tables against the code, and signed off. What no
audit can reproduce is the readings themselves: a reading is recorded with its answers and the lines that
hold them, which is what the next reader can check.

The line numbers in the first round of this record are those of the text as it stood then. The `THRESHOLD` row has moved three times on the day of this record: line 37 when the first reading was taken, 39 after the "writes no file" sentence was added above it, and 40 after that sentence was rewrapped, and 43 after a sentence was placed above the table. Find it by
name in the Environment variables table, not by number.
