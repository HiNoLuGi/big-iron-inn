# Big Iron Inn Common Assets

These technology-neutral files serve every Big Iron Inn variant.
The [functional specification](../docs/specs/big-iron-inn-spec.md) defines their contents.
All names, addresses and amounts are invented, following its clean-room rules.

## Directories
- `data/`: the seven seed files, one per logical file, named by the logical file code.
- `unload/`: the canonical unload layouts and the expected unload right after the initial load.
- `scenarios/`: the acceptance scenarios `AS-nnn` and the demo story `DS-nn`, one JSON file per function.

| File      | Logical file  | Record length |
| --------- | ------------- | ------------- |
| `ctl.txt` | `CONTROL`     | 30            |
| `rty.txt` | `ROOMTYPE`    | 44            |
| `rom.txt` | `ROOM`        | 16            |
| `gst.txt` | `GUEST`       | 200           |
| `rsv.txt` | `RESERVATION` | 79            |
| `fol.txt` | `FOLIO`       | 74            |
| `chg.txt` | `CHARGECODE`  | 40            |

## Seed Files
- Records are fixed-length ASCII text, one record per line, each line ending in LF.
- Fields sit at the offsets of the canonical layouts, in ascending primary key order.
- Change counters are not stored; `BJ01` sets every counter to zero.
- Mainframe installs upload each file as text into a `RECFM=FB` data set of the record length.

## Unload Files
- [layouts.json](unload/layouts.json) describes every layout: logical file, record length, key fields and field offsets.
- Field formats are `text`, `digits`, `date`, `signed-amount`, `signed-rate` and `rate`.
- `unload/after-load/` holds the expected `BJ05` unload after `BJ01`; it equals `data/` byte for byte.
- Every variant's unload, converted to ASCII, must reproduce these files byte for byte.

## Scenario Format
Each scenario file is a JSON document with these keys:
- `schema-version`: `1`.
- `function`: `F00` to `F08`, `batch` or `demo`.
- `title`: the function name.
- `scenarios`: a list of scenarios.

A scenario has these keys:
- `id`: `AS-nnn`, or `DEMO` for the demo story.
- `summary`: one sentence on what the scenario proves.
- `start`: `loaded` by default, a fresh load of the seed data; `empty` means an empty store.
- `given`: optional data changes applied after the load, before the first step.
- `steps`: the steps in order.

An online step has these keys:
- `session`: the terminal session, `A` by default; every session starts on `BI00A`.
- `screen`: the screen shown before the step.
- `input`: values typed into input fields; `NAME.n` names line `n` of a repeated field.
- `key`: `ENTER`, `F3`, `F4`, `F6`, `F7`, `F8`, `F10` or `F12`.
- `expect`: the expected outcome, described below.

A batch step has these keys:
- `job`: `BJ01` to `BJ05`.
- `parameters`: the optional parameter record, such as `COMMIT=2,STOPAFTER=2`.
- `seed-changes`: optional changes to the seed files read by `BJ01`.
- `expect`: the expected outcome, described below.

The `expect` object holds only the items a step checks:
- `screen`: the screen shown after the step, or `null` for a cleared terminal.
- `message`: the full message line text, or `""` for an empty message line.
- `cursor`: the field holding the cursor.
- `fields`: displayed field values.
- `progress`: the screen updates of a self-continuing run, each with `message`, `fields` and `changes`.
- `changes`: every record the step changes, described below.
- `return-code`, `job-log` and `report-contains`: the batch outcome.
- `unload`: `seed` when the store must equal the seed files afterwards.
- `store-empty`: `true` when the store must hold no records afterwards.

Field values follow these rules:
- Text values compare after dropping leading and trailing spaces.
- Edited numeric values compare after dropping all spaces, so `-ZZZ,ZZ9.99` showing 50 negative compares as `-50.00`.
- An empty string means a blank field.

Job logs and reports follow these rules:
- `job-log` lists messages that appear in the job log in this order; other lines may come between them.
- A bare message identifier, such as `BI902E`, matches that message with any values.
- `report-contains` lists texts that each appear within one report line.

A change is an object with `file`, `before` and `after`:
- `file` is the logical file code, such as `RSV`.
- `before` and `after` are canonical unload records; `null` marks an insert or a delete.
- The list is complete: every record not listed stays unchanged.

## How Variants Use These Files
1. Load `data/` with the variant's `BJ01` job and compare its `BJ05` unload with `unload/after-load/`.
2. Run each scenario from a fresh load, driving screens over TN3270 and running the batch jobs.
3. After each step, compare the screen and the unload difference with `expect`.
