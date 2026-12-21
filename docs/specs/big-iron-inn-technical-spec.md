# Big Iron Inn Technical Specification

This specification maps the [functional specification](big-iron-inn-spec.md) to five technology variants.
It fixes platform levels, layout, names, the technical-element coverage and each variant's physical design.
It also outlines the mainframe install, not yet verified on z/OS, and a side-by-side comparison run.
The variant sources follow this document; it decides what they contain.

---

## Scope and Rules
- The functional specification stays the single source of screens, messages, rules, reports and data.
- This document decides only physical design; it never changes a functional outcome.
- The [Clean-Room Rules](big-iron-inn-spec.md#clean-room-rules) of the functional specification apply unchanged.
- Each variant's physical design is decided only in its section under [Per-Variant Mapping](#per-variant-mapping).
- Any deviation a variant needs is recorded as a change to this document, with its reason.

---

## Variants
| Variant slug      | Code | Data         | Transactions        | Languages                       | Batch |
| ----------------- | ---- | ------------ | ------------------- | ------------------------------- | ----- |
| `cobol-cics-db2`  | `D`  | Db2 for z/OS | CICS TS             | COBOL                           | JCL   |
| `cobol-cics-vsam` | `V`  | VSAM         | CICS TS             | COBOL                           | JCL   |
| `ads-idms`        | `A`  | IDMS/DB      | IDMS/DC             | ADS/Online, COBOL with IDMS DML | JCL   |
| `pli-cics-db2`    | `P`  | Db2 for z/OS | CICS TS             | PL/I                            | JCL   |
| `cobol-ims`       | `I`  | IMS/DB       | IMS/DC (TM and MFS) | COBOL                           | JCL   |

The proposed slugs stay unchanged.
Each names its language first, then its transaction manager or database, and reads well as a directory name.

Each variant gets a one-letter code, used in every eight-character name.
`I` marks IMS because its sources are the most numerous; `A` marks the ADS/IDMS variant.

---

## Target Platform Levels
The sources target these product levels; no variant has run on z/OS yet.
They aim to use only features these levels document.

| Product                       | Level              | Used by                |
| ----------------------------- | ------------------ | ---------------------- |
| z/OS                          | 2.5 or later       | all variants           |
| IBM Enterprise COBOL for z/OS | 6.4                | `D`, `V`, `A`, `I`     |
| IBM Enterprise PL/I for z/OS  | 6.1                | `P`                    |
| IBM CICS Transaction Server   | 6.1                | `D`, `V`, `P`          |
| IBM Db2 for z/OS              | 13                 | `D`, `P`               |
| DFSMS VSAM and IDCAMS         | as shipped by z/OS | `V`, and IMS data sets |
| IBM IMS                       | 15                 | `I`                    |
| Broadcom IDMS, ADS/Online     | 19.0               | `A`                    |
| DFSORT                        | as shipped by z/OS | all variants           |

Sources avoid features newer than these levels need (no COBOL `JSON` or `XML` statements, no CICS channels
and containers, no Db2 temporal or JSON features).
The sources must install on older systems and stay readable by off-mainframe parsers.

### Dialect Limits for Off-Mainframe Compilers
These limits hold for every COBOL source, so GnuCOBOL can compile the same text as the mainframe:
- Fixed format: columns 1 to 6 blank, code in columns 8 to 72, nothing after column 72.
- Upper-case code; literals keep the case the functional specification prints.
- `cobc -std=ibm` accepts every statement; no compiler-directing statement beyond `COPY` and `CBL` options.
- Intrinsic functions limited to `CURRENT-DATE`, `INTEGER-OF-DATE`, `DATE-OF-INTEGER`, `TEST-DATE-YYYYMMDD`,
  `MOD`, `UPPER-CASE`, `NUMVAL`, `LENGTH` and `TRIM`.
- Numeric fields `PACKED-DECIMAL` (`COMP-3`) or zoned `DISPLAY`; binary `COMP` only where a product requires it.
  Why: the Db2 LUW precompiler reads binary host variables in native byte order.
- Db2 host structures sit inside `BEGIN DECLARE SECTION` and `END DECLARE SECTION`.
  Db2 for z/OS accepts the sections, and Db2 LUW requires them.
- Every sort key and ordered key holds only digits or upper-case letters.
  Both collate in the same order in EBCDIC and ASCII, so reports and lists match across platforms.

PL/I sources follow the same column discipline: code in columns 2 to 72, `%INCLUDE` only, upper-case code.

---

## Repository Layout
Each variant lives in its own directory at the repository root:

```text
big-iron-inn/
  README.md                 overview and links to both specifications
  docs/specs/               functional and technical specifications
  docs/tutorial/            walkthrough of the demo story, with screenshots
  common/                   technology-neutral files
    data/                   the seven seed files in the canonical layout
    scenarios/              acceptance scenarios AS-nnn and the demo story DS-nn
    unload/                 canonical unload layouts and the expected unload after the initial load
  {{variant-slug}}/
    README.md               build, install and run notes of the variant
    cobol/  or  pli/        programs, one member per file, `.cbl` or `.pli`
    copybook/  or  include/ copybooks or PL/I includes, `.cpy` or `.inc`
    bms/                    BMS mapsets, `.bms` (CICS variants)
    mfs/                    MFS formats, `.mfs` (`I`)
    ads/                    ADS dialog and process sources, `.ads` (`A`)
    map/                    IDMS OLM map sources, `.map` (`A`)
    schema/                 IDMS schema, subschema, DMCL and DC sources, `.txt` (`A`)
    ddl/                    Db2 DDL, `.sql` (`D`, `P`)
    idcams/                 IDCAMS statements, `.txt`: GDG bases, and the data sets of `V` and `I`
    dbd/  psb/              IMS DBD and PSB sources, `.dbd` and `.psb` (`I`)
    sysgen/                 IMS stage 1 system definition fragment, `.txt` (`I`)
    csd/                    CICS CSD definitions as DFHCSDUP input, `.txt` (CICS variants)
    jcl/                    jobs, `.jcl`, and procedures, `.prc`
```

- File names are the eight-character member names in lower case, such as `cobol/bido02.cbl`.
- Every file is ASCII with LF line ends and a final newline, without tabs or trailing spaces.
- Members other than COBOL and PL/I keep code within column 72 and lines within 80 columns.
  Columns 73 to 80 hold at most a sequence field of digits and upper-case letters.
- A variant holds only the directories it uses.
- Seed data stays in `common/data/` only; no variant copies it.
  One copy guarantees every variant loads the same bytes.

---

## Naming Conventions
Every member, program, map, transaction, file, table, segment, record and job name fits eight characters.

### Name Pattern
Names follow `BI` + variant code + kind letter + qualifier:

| Kind                          | Pattern    | Example (variant `D`) | Notes                                         |
| ----------------------------- | ---------- | --------------------- | --------------------------------------------- |
| Online program                | `BIvOnn`   | `BIDO02`              | `nn` is the function number `00` to `08`.     |
| Batch program                 | `BIvBnn`   | `BIDB02`              | `nn` is the batch job number `01` to `05`.    |
| Routine                       | `BIvRnn`   | `BIDR01`              | `R01` pricing, `R02` edit services.           |
| Error handler                 | `BIvE00`   | `BIDE00`              | One per variant.                              |
| Audit writer                  | `BIvS00`   | `BIDS00`              | Started task or audit transaction program.    |
| Mapset, format or map group   | `BIvMnn`   | `BIDM07`              | Holds the screens of function `nn`.           |
| Screen (map, MFS device page) | `BInnA`    | `BI07B`               | The screen identifier of the functional spec. |
| Copybook or include           | `BIvC` + 4 | `BIDCRSV`, `BIDCCOMM` | Record layouts use the logical file code.     |
| Job                           | `BIvJ` + 4 | `BIDJB02`, `BIDJDDL`  | `Bnn` runs batch job `BJnn`.                  |
| JCL procedure                 | `BIvP` + 4 | `BIDPCOB`             |                                               |
| CICS transaction              | `Bvnn`     | `BD02`                | Four characters; `BvAU` for the audit task.   |
| IMS transaction code          | `BIInn`    | `BII02`               | `BIIAUD` for the audit transaction.           |
| IDMS task code                | `BIAnn`    | `BIA02`               | `BIAAUD` for the audit task.                  |

- Function `F07` keeps both screens in one mapset, format or map group, so `BIDM07` holds `BI07A` and `BI07B`.
- The function number stays in the same place in every name.
  `BIDO05`, `BIVO05`, `BIAO05`, `BIPO05` and `BIIO05` all read as "function `F05`" at a glance.

### Logical File Codes
Data objects use the three-letter field prefix of the functional data model:

| Logical file  | Code  | Data object name |
| ------------- | ----- | ---------------- |
| `CONTROL`     | `CTL` | `BICTL`          |
| `ROOMTYPE`    | `RTY` | `BIRTY`          |
| `ROOM`        | `ROM` | `BIROM`          |
| `GUEST`       | `GST` | `BIGST`          |
| `RESERVATION` | `RSV` | `BIRSV`          |
| `FOLIO`       | `FOL` | `BIFOL`          |
| `CHARGECODE`  | `CHG` | `BICHG`          |

- Tables, CICS files, IMS segments and IDMS records take the data object name.
- Access paths add a suffix: `X0` for a primary index, `X1` to `X3` for others, `P1` to `P3` for VSAM paths.
- Data objects carry no variant code: each variant owns its own database, data sets or schema qualifier.
- Column, field and element names keep the functional names, with `_` for `-` in SQL, such as `RSV_NUMBER`.
- Data set names start with a site high-level qualifier `{{hlq}}`, then `BI` + variant code, such as `{{hlq}}.BIV.RSV.KSDS`.

### Shared Copybooks
Every variant has these copybooks or includes, named with its own code:

| Member     | Content                                                                 |
| ---------- | ----------------------------------------------------------------------- |
| `BIvCcode` | One record layout per logical file in the variant's physical form.      |
| `BIvCSEQ`  | The seven canonical sequential layouts of the functional specification. |
| `BIvCCOMM` | The context area: COMMAREA, SPA, queue record or ADS work record.       |
| `BIvCPRIC` | The `R01` interface of the functional specification.                    |
| `BIvCEDIT` | The `R02` interface: date and amount check, edit and parse requests.    |
| `BIvCMSGS` | The message table: identifier and text of every message.                |
| `BIvCERR`  | The error block passed to `BIvE00`.                                     |
| `BIvCATTR` | Screen attribute and color constants (CICS and IDMS variants).          |

One message table copybook holds every message text.
The texts must match byte for byte across variants, and one table per variant is easy to diff.

### Message Table Layout
`BIvCMSGS` holds one entry per message of the functional specification, in identifier order.
Each entry is 90 bytes: a 6-byte identifier and an 84-byte text, so the table redefines as an array.

- The identifier is a literal of its own, such as `'BI001E'`, in a field of 6 bytes.
- The text follows as one or more literals of at most 50 characters, each in a field of exactly its length.
  Breaks fall after a space, so each literal fits one source line.
- A last field pads the text to 84 bytes: `VALUE SPACES` in COBOL, `INIT('')` in PL/I.
- The member holds no other literal; comments may say anything.
- Texts with values keep their `{{placeholder}}` names; `R02` replaces them at run time.

The test joins the literals after each identifier and compares the result with the functional text.
One layout lets the same check read COBOL and PL/I tables, and a split never changes the text.

```cobol
       01  BIDCMSGS.
           05  FILLER.
               10  FILLER          PIC X(6)  VALUE 'BI001E'.
               10  FILLER          PIC X(39) VALUE
                   'Selection must be a number from 1 to 8.'.
               10  FILLER          PIC X(45) VALUE SPACES.
      *    ... one group per message ...
       01  BIDCMSGS-R REDEFINES BIDCMSGS.
           05  BIDCMSGS-E OCCURS 122 TIMES.
               10  BIDCMSGS-ID   PIC X(6).
               10  BIDCMSGS-TEXT PIC X(84).
```

```pli
 DCL 1 BIPCMSGS STATIC,
       2 BIPCMSGS_001E,
         3 * CHAR(6) INIT('BI001E'),
         3 * CHAR(39) INIT(
               'Selection must be a number from 1 to 8.'),
         3 * CHAR(45) INIT(''),
 /* ... one structure per message, the last ending with a semicolon ... */
```

---

## Design Decisions Common to All Variants
### Program Structure
- One online program serves one function, and `F07` serves both its screens.
- `R01` prices nights and stays exactly as the functional specification defines; it reads no files.
- `R02` checks and edits dates and amounts: `YYYY-MM-DD` input, amount input, and message formatting.
- `R01` and `R02` are plain COBOL or PL/I subprograms, so online and batch programs share them unchanged.
- Every program calls `R01` dynamically, through a data name, and `R02` statically.
  The matrix needs one dynamic call per variant, and pricing changes then need no relink.

### Screen Handling
- Terminal upper-case translation is off; programs fold the fields the functional specification folds.
  Why: names, address lines, city and email keep their case.

- Every input field is sent with the modified-data tag set, so unchanged input returns with the next key.
- The context area keeps the last input of the screen.
  Clear and attention keys send no data, so the program rebuilds the screen from that copy and shows `BI002E`.

- The field in error gets the bright attribute, and the cursor moves to it through symbolic cursor positioning.
- Protect-on-confirm sets every input field protected; leaving the confirm state restores the input attributes.
- Unused list rows are sent dark and protected.

### Units of Work and Concurrency
- Every user action that updates data is one unit of work, ended by the platform's commit (BR-27).
- F10 re-reads each record with an update lock and compares `CHANGE-COUNT` with the context area (BR-28).
- The control record is read with an update lock whenever a number is assigned (BR-30).
- An unexpected response rolls the unit of work back explicitly, then hands control to `BIvE00`.
- `BIvE00` shows the program, command, response codes and transaction on a technical screen, then ends the session.
  This screen appears only on environment failures, so acceptance scenarios never compare it.

### Audit Trail
- Every committed online update writes one 80-byte audit record through the platform's queue facility.
  It exercises transient data or message switching, which the functional specification has no other use for.

- The record holds the business date, transaction, function, action letter, primary key and terminal.
- The audit record is written inside the update's unit of work, so a rollback drops it too.
- The audit log is technical: it never appears in an unload, a report or an acceptance comparison.

### Batch Structure
- `BJ01` and `BJ05` use the canonical layouts of `BIvCSEQ`, so seed and unload files are identical everywhere.
- `BJ02` keeps its restart state in the control record, so restart works the same way in every variant.
- `BJ03` sorts arrivals with `SORT ... INPUT PROCEDURE ... OUTPUT PROCEDURE`; the output procedure prints the control breaks.
- `BJ04` prints with carriage control in column 1 (`RECFM=FBA`, `LRECL=81`); `BJ03` does the same.
- `BJ05` writes each unload file as a new generation of a generation data group.
- Every job runs through one cataloged procedure with symbolic parameters `HLQ`, `PROG`, `PRMS` and `SYSOUT`.
- No symbolic matches an `EXEC` keyword such as `PGM`, `PARM`, `COND`, `REGION` or `TIME`.
  Why: JCL reads `EXEC BIvPRUN,PGM=...` as the `EXEC` keyword, so the procedure never expands.
- Every job using `SYMBOLS=` data, its own or its procedure's, codes `// EXPORT SYMLIST=*` before any `SET`.
  Why: the JCL Reference substitutes only exported symbols there, so `&PROG` would stay unresolved.
- Every run job ends with a job log print step, run through `IF` when the program step ends below 16.

### Physical Data Types
| Logical type   | Db2 column                | VSAM, IDMS and IMS field | PL/I declaration   |
| -------------- | ------------------------- | ------------------------ | ------------------ |
| `A(n)`         | `CHAR(n) NOT NULL`        | `PIC X(n)`               | `CHAR(n)`          |
| `N(n)`         | `DECIMAL(n,0) NOT NULL`   | `PIC 9(n)`               | `FIXED DEC(n,0)`   |
| `P(i,d)`       | `DECIMAL(i+d,d) NOT NULL` | `PIC S9(i)V9(d) COMP-3`  | `FIXED DEC(i+d,d)` |
| `D`            | `DATE`, null for no date  | `PIC 9(8)`               | `PIC'(8)9'`        |
| `CHANGE-COUNT` | `DECIMAL(7,0) NOT NULL`   | `PIC 9(7) COMP-3`        | `FIXED DEC(7,0)`   |

Db2 stores dates as `DATE` columns, and the zero date as null.
It needs null indicators and date arithmetic in SQL, which a realistic Db2 application shows.
Date host variables are 10 characters in ISO form `YYYY-MM-DD`; programs convert them to and from `CCYYMMDD`.

---

## Technical-Element Coverage Matrix
Each cell names the member that shows the element, or "n/a" with its reason.
Program names follow the [name pattern](#name-pattern); `nn` lists mean each of those functions.
A `same` cell repeats the `cobol-cics-db2` entry, with the variant's own names.

### Online Structure
| Element                     | `cobol-cics-db2`                                                       | `cobol-cics-vsam`       | `ads-idms`                                                                                                         | `pli-cics-db2`                                                 | `cobol-ims`                                                                                  |
| --------------------------- | ---------------------------------------------------------------------- | ----------------------- | ------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| Pseudo-conversational cycle | `BIDO00`-`BIDO07`: `RETURN TRANSID COMMAREA`, `EIBCALEN` first entry   | `BIVO00`-`BIVO07`, same | `BIAO02`, `BIAO04`, `BIAO05`: `DC RETURN NEXT TASK CODE`; dialogs `BIAD00`, `BIAD01`, `BIAD03`, `BIAD06`, `BIAD07` | `BIPO00`-`BIPO07`: `BASED` COMMAREA, `ALLOCATE` on first entry | `BIIO00`-`BIIO07`: conversational transactions with SPA, `GU` SPA then `GN` input            |
| Context area                | `BIDCCOMM` COMMAREA                                                    | `BIVCCOMM` COMMAREA     | `BIACCOMM` in terminal queue, `PUT QUEUE`/`GET QUEUE`; menu in scratch area                                        | `BIPCCOMM`                                                     | `BIICCOMM` SPA of 400 bytes                                                                  |
| One conversational function | `BIDO08`: `SEND MAP` loop with `SYNCPOINT` per floor                   | `BIVO08`, same          | `BIAO08`: `MAP OUT ... WAIT` loop with `COMMIT TASK` per floor                                                     | `BIPO08`, same as `D`                                          | `BIIO08`: one floor per run, express alternate PCB to the terminal, program switch to itself |
| Transfer to another program | `BIDO00`: `XCTL` from a program table; `BIDO01` to `BIDO02`            | `BIVO00`, `BIVO01`      | `TRANSFER CONTROL ... XCTL` in `BIAO02`; ADS `TRANSFER TO`, `LINK TO DIALOG` in `BIAD00`, `BIAD03`                 | `BIPO00`, `BIPO01`                                             | `BIIO00`, `BIIO01`: `CHNG` on modifiable ALT PCB plus `ISRT` SPA (immediate program switch)  |
| Call and return             | `EXEC CICS LINK` to `BIDR02` in every online program                   | same with `BIVR02`      | `TRANSFER CONTROL ... LINK` to `BIAR02`; ADS `LINK PROGRAM` to `BIAR01`                                            | `LINK` to `BIPR02`                                             | static `CALL` of `BIIR02`                                                                    |
| Dynamic call                | `CALL WS-PRICER` of `BIDR01` in `BIDO01`, `BIDO02`, `BIDO05`, `BIDB02` | same                    | `CALL WS-PRICER` in `BIAO02`, `BIAO05`, `BIAB02`; ADS `LINK PROGRAM` in `BIAD01`                                   | `FETCH` and `CALL` of `BIPR01`                                 | `CALL WS-PRICER` in `BIIO01`, `BIIO02`, `BIIO05`, `BIIB02`                                   |
| End of session              | `BIDO00`: `SEND TEXT ERASE`, bare `RETURN`                             | `BIVO00`                | `BIAD00`: `LEAVE ADS`; `WRITE TERMINAL` in `BIAO00` path                                                           | `BIPO00`                                                       | `BIIO00`: `ISRT` SPA with blank transaction code, ends the conversation                      |

### Screens
| Element                      | `cobol-cics-db2`                                                                      | `cobol-cics-vsam` | `ads-idms`                                                 | `pli-cics-db2`                | `cobol-ims`                                                   |
| ---------------------------- | ------------------------------------------------------------------------------------- | ----------------- | ---------------------------------------------------------- | ----------------------------- | ------------------------------------------------------------- |
| Screen definitions           | `BIDM00`-`BIDM08` BMS, `LANG=COBOL`                                                   | `BIVM00`-`BIVM08` | OLM maps `BIAM00A`-`BIAM08A`, `BIAM07B`                    | `BIPM00`-`BIPM08`, `LANG=PLI` | MFS `BI00A`-`BI08A`, `BI07B` with MID/MOD `BIInnAI`/`BIInnAO` |
| Attributes and color         | `ATTRB` `PROT`/`UNPROT`/`ASKIP`/`BRT`/`DRK`/`FSET`, `COLOR`; run-time from `BIDCATTR` | same              | `MODIFY MAP ... ATTRIBUTES`, `INCORRECT FIELDS ATTRIBUTES` | same as `D`                   | `ATTR=` and `EATTR=`, dynamic through `ATTR=YES` fields       |
| Cursor placement             | length `-1` and `SEND MAP ... CURSOR`                                                 | same              | `MODIFY MAP ... CURSOR AT DFLD`                            | same as `D`                   | `DPAGE CURSOR=` plus cursor `MFLD` in the output message      |
| Modified-data handling       | `FSET` inputs, `DATAONLY` resend, `INSPECT` of underscores                            | same              | `MAP IN ... INPUT DATA IS YES`, map edit                   | same as `D`                   | `ATTR=(...,MOD)` on input `DFLD`s                             |
| Function keys                | `EIBAID` against `DFHAID`                                                             | same              | `INQUIRE MAP ... MOVE AID`, ADS `CONTROL KEY` responses    | `EIBAID`, `%INCLUDE DFHAID`   | `DEV PFK=` into a key field of the input message              |
| Multi-row entry with confirm | `BIDO01` selection column, `BIDO05` posting                                           | same              | `BIAD01`                                                   | same as `D`                   | `BIIO01`, `BIIO05`                                            |
| Two screens of one function  | `BIDO07` with `BI07A` and `BI07B` in `BIDM07`                                         | same              | `BIAD07` with two maps                                     | same as `D`                   | `BIIO07` with two device pages                                |

### Paging, Queues and Error Handling
| Element                           | `cobol-cics-db2`                                                                                          | `cobol-cics-vsam`                              | `ads-idms`                                                                                   | `pli-cics-db2`                   | `cobol-ims`                                                                          |
| --------------------------------- | --------------------------------------------------------------------------------------------------------- | ---------------------------------------------- | -------------------------------------------------------------------------------------------- | -------------------------------- | ------------------------------------------------------------------------------------ |
| Browse with paging state          | `BIDO03`, `BIDO05`: page edge keys in TS queue `BIDQ` + `EIBTRMID`                                        | `BIVO03`, `BIVO05`: TS queue `BIVQ` + terminal | `BIAD03` pageable map, page keys in the dialog work record; `BIAO05` queue `BIAQ` + terminal | `BIPO03`, `BIPO05`               | `BIIO03`, `BIIO05`: page edge keys in the SPA                                        |
| Transient data or started task    | `WRITEQ TD` to intrapartition `BDAU`, trigger level 1 starts `BIDS00`, which writes extrapartition `BDAL` | same with `BVAU`, `BIVS00`                     | `PUT QUEUE ID 'BIAAUDIT'`; batch job `BIAJAUDP` prints it                                    | same with `BPAU`, `BIPS00`       | `ISRT` on ALT PCB to non-conversational `BIIAUD`; MPP `BIIS00` stores audit segments |
| Response code checks              | `RESP`/`RESP2` after every command, `SQLCODE` after every statement                                       | `RESP` with `NOTFND`, `DUPREC`, `ENDFILE`      | `ERROR-STATUS` 88-levels; ADS `AUTOSTATUS`                                                   | `RESP`, `SQLCODE` with `^=`      | PCB status codes blank, `GE`, `GB`, `II`                                             |
| Error handler program             | `BIDE00` via `XCTL`, plus `HANDLE ABEND PROGRAM`                                                          | `BIVE00`                                       | `BIAE00` via `TRANSFER CONTROL`                                                              | `BIPE00`; `ON ERROR` in `BIPR01` | `BIIE00` called after `ROLB`                                                         |
| Rollback of a failed unit of work | `SYNCPOINT ROLLBACK` before `XCTL BIDE00`                                                                 | `SYNCPOINT ROLLBACK`; files recoverable        | `ROLLBACK`; ADS `ROLLBACK TASK`                                                              | `SYNCPOINT ROLLBACK`             | `ROLB` call                                                                          |
| Explicit abend                    | `BIDE00`: `ABEND ABCODE('BIER')` when the error screen fails                                              | `BIVE00`                                       | `BIAE00`: `ABEND CODE`                                                                       | `BIPE00`                         | `BIIE00`: `CALL 'CEE3ABD'`                                                           |

### Data Access
| Element                         | `cobol-cics-db2`                                                | `cobol-cics-vsam`                                           | `ads-idms`                                                                  | `pli-cics-db2`                 | `cobol-ims`                                               |
| ------------------------------- | --------------------------------------------------------------- | ----------------------------------------------------------- | --------------------------------------------------------------------------- | ------------------------------ | --------------------------------------------------------- |
| Record locking for update       | `SELECT ... WITH RS USE AND KEEP UPDATE LOCKS` at F10           | `READ ... UPDATE`, `REWRITE`                                | `OBTAIN` with update usage area, `KEEP EXCLUSIVE`                           | same as `D`                    | `GHU` and `GHN`, then `REPL`                              |
| Detection of concurrent changes | `UPDATE ... WHERE CHANGE_COUNT = :old`, `+100` means changed    | counter compare after `READ UPDATE`                         | counter compare after `OBTAIN`                                              | same as `D`                    | counter compare after `GHU`                               |
| Cursor browse                   | `BIDO03`: two cursors with `ORDER BY`, `>` and `<` edge keys    | n/a: VSAM uses `STARTBR`                                    | n/a: IDMS uses set walks                                                    | `BIPO03`                       | n/a: DL/I uses `GN` walks                                 |
| Join                            | `BIDO03`: reservation join guest; `BIDB03`: join room type      | n/a: VSAM has no joins; `BIVO03` reads the guest by key     | n/a: owner navigation `OBTAIN OWNER`                                        | `BIPO03`, `BIPB03`             | n/a: path call `GU` with command code `D` in `BIIO03`     |
| Null indicators                 | `BIDCRSV`: `RSV_POSTED_THRU` and dates of no date               | n/a: no nulls in VSAM                                       | n/a: no nulls in IDMS records                                               | `BIPCRSV`                      | n/a: no nulls in DL/I segments                            |
| Host structures                 | `BIDCcode` DCLGEN-style, in declare sections                    | n/a: VSAM records are plain copybooks                       | n/a: IDMS uses `COPY IDMS` records                                          | `BIPCcode`                     | n/a: DL/I uses segment I/O areas                          |
| Aggregates                      | `COUNT(*)` for BR-07 in `BIDO01`, `SUM` for BR-12 in `BIDO05`   | n/a: loops over browses                                     | n/a: loops over set walks                                                   | `BIPO01`, `BIPO05`             | n/a: loops over `GNP`                                     |
| Positioned update               | `BIDB02`: `FOR UPDATE OF` cursor, `UPDATE ... WHERE CURRENT OF` | n/a: VSAM uses `READ UPDATE` and `REWRITE`                  | n/a: IDMS uses `MODIFY` on currency                                         | `BIPB02`                       | n/a: DL/I uses `GHN` and `REPL`                           |
| Keyed browse                    | n/a: cursors                                                    | `STARTBR GTEQ`, `READNEXT`, `READPREV`, `ENDBR` in `BIVO03` | `OBTAIN NEXT WITHIN` sorted sets                                            | n/a: Db2 uses cursors          | `GN` with qualified SSAs                                  |
| Alternate index                 | n/a: Db2 indexes                                                | `BIRSVP1`-`BIRSVP3`, `BIROMP1` paths                        | n/a: sorted sets and indexes                                                | n/a: Db2 indexes               | n/a: secondary indexes `BIRSVX1`-`BIRSVX3`, `BIROMX1`     |
| PCBs and SSAs                   | n/a: Db2 variant                                                | n/a: VSAM variant                                           | n/a: IDMS variant                                                           | n/a: Db2 variant               | `BIICPCB` masks, `BIICSSA` qualified and unqualified SSAs |
| Parent-child navigation         | n/a: relational; joins instead                                  | n/a: flat files; keyed reads instead                        | sets `BIGSTRSV`, `BIRSVFOL`                                                 | n/a: relational; joins instead | `GNP` folio under reservation, reservation under guest    |
| IDMS records, sets, area sweep  | n/a: Db2 variant                                                | n/a: VSAM variant                                           | `BIAB01`: `OBTAIN FIRST WITHIN area` empty check; `BIAB03`: room area sweep | n/a: Db2 variant               | n/a: IMS variant                                          |
| Insert of a new record          | `INSERT`                                                        | `WRITE`, `DUPREC`                                           | `STORE`, `CONNECT` at check-in                                              | `INSERT`                       | `ISRT` with segment SSA                                   |
| Delete                          | searched `DELETE`                                               | `DELETE` after `READ UPDATE`                                | `ERASE`                                                                     | searched `DELETE`              | `DLET` after `GHU`                                        |

### Language Elements
| Element                           | `cobol-cics-db2`                                                   | `cobol-cics-vsam`                       | `ads-idms`                                             | `pli-cics-db2`                                                     | `cobol-ims`                             |     |     |
| --------------------------------- | ------------------------------------------------------------------ | --------------------------------------- | ------------------------------------------------------ | ------------------------------------------------------------------ | --------------------------------------- | --- | --- |
| Copybooks or includes             | `COPY BIDCcode`                                                    | `COPY BIVCcode`                         | `COPY IDMS` and `COPY BIACcode`; ADS `INCLUDE`         | `%INCLUDE BIPCcode`                                                | `COPY BIICcode`                         |     |     |
| Packed decimal                    | amounts in `BIDR01`, `BIDCSEQ` conversions                         | records `BIVCcode`                      | records `BIACcode`                                     | `FIXED DEC` in `BIPR01`                                            | segments `BIICcode`                     |     |     |
| Dates through intrinsic functions | `BIDR01`, `BIDR02`: `INTEGER-OF-DATE`, `TEST-DATE-YYYYMMDD`        | `BIVR01`, `BIVR02`                      | `BIAR01`, `BIAR02`                                     | `DAYS`, `DAYSTODATE`, `WEEKDAY`, `VALIDDATE` in `BIPR01`, `BIPR02` | `BIIR01`, `BIIR02`                      |     |     |
| 88-level conditions               | status codes in `BIDCRSV`, keys in `BIDCCOMM`                      | same                                    | same, plus ADS condition records                       | n/a: PL/I has no 88-levels; named constants in `BIPCRSV`           | same as `D`                             |     |     |
| `REDEFINES`                       | `BIDCSEQ` signed amount over its text; `BIDCMSGS` table            | same                                    | same                                                   | `DEFINED` overlays in `BIPCSEQ`                                    | same as `D`                             |     |     |
| `OCCURS` and `SEARCH`             | `BIDCMSGS` with `SEARCH ALL`; `BIDO00` program table with `SEARCH` | same                                    | same                                                   | arrays and `DO` loops in `BIPCMSGS`                                | same as `D`                             |     |     |
| `STRING` and `UNSTRING`           | `BIDR02` message values; `BIDB0n` parameter parsing                | same                                    | same                                                   | concatenation, `SUBSTR` and `INDEX` in `BIPR02`                    | same as `D`                             |     |     |
| Rounding half away from zero      | `COMPUTE ... ROUNDED` in `BIDR01`                                  | same                                    | same                                                   | `ROUND` in `BIPR01`                                                | same                                    |     |     |
| Internal procedures               | n/a: COBOL uses paragraphs and sections                            | n/a: COBOL uses paragraphs and sections | n/a: COBOL paragraphs; ADS `DEFINE SUBROUTINE` instead | `name: PROC;` throughout                                           | n/a: COBOL uses paragraphs and sections |     |     |
| Exception handling                | n/a: COBOL uses status checks                                      | n/a: COBOL uses status checks           | n/a: COBOL uses status checks                          | `ON ERROR`, `ON ENDFILE` in `BIPB0n`                               | n/a: COBOL uses status checks           |     |     |

### Batch
| Element                                 | `cobol-cics-db2`                                     | `cobol-cics-vsam`                                                                               | `ads-idms`                                    | `pli-cics-db2`                | `cobol-ims`                                                                  |
| --------------------------------------- | ---------------------------------------------------- | ----------------------------------------------------------------------------------------------- | --------------------------------------------- | ----------------------------- | ---------------------------------------------------------------------------- |
| Batch attachment                        | `IKJEFT01` with `DSN RUN`                            | plain `EXEC PGM=`                                                                               | local mode with `SYSIDMS`, or central version | `IKJEFT01` with `DSN RUN`     | `DFSRRC00` as BMP (`BJ02`, `BJ04`) and DLI (`BJ01`, `BJ03`, `BJ05`)          |
| `SORT` with input and output procedures | `BIDB03`                                             | `BIVB03`                                                                                        | `BIAB03`                                      | `BIPB03` (`PLISRTD`)          | `BIIB03`                                                                     |
| Control-break report                    | `BIDB03` date and type breaks; `BIDB04` invoices     | same                                                                                            | same                                          | same                          | same                                                                         |
| Checkpoint and restart                  | `BIDB02` commit intervals and control-record restart | `BIVB02`: control-record restart, idempotent repeat of an interval                              | `BIAB02`: `COMMIT` intervals                  | `BIPB02`                      | `BIIB02`: symbolic `CHKP` and `XRST`, control-segment restart                |
| Sequential files                        | `BIDB01`, `BIDB05` canonical files                   | same                                                                                            | same                                          | same                          | same, plus GSAM for `BIIB05` output                                          |
| Generation data groups                  | `BIDJB05` unload, `BIDJB04` invoices                 | same                                                                                            | same                                          | same                          | same                                                                         |
| JCL procedures with symbolics           | `BIDPRUN`, `BIDPCOB`                                 | `BIVPRUN`, `BIVPCOB`                                                                            | `BIAPRUN`, `BIAPCOB`                          | `BIPPRUN`, `BIPPPLI`          | `BIIPRUN`, `BIIPCOB`                                                         |
| Conditional steps                       | `IF` and `COND` in `BIDJB0n`                         | same                                                                                            | same                                          | same                          | same                                                                         |
| Indexed file load and unload            | n/a: Db2 `INSERT` and cursors                        | `BIVB01` `ACCESS SEQUENTIAL` load; `BIVB03` reads by `ALTERNATE RECORD KEY ... WITH DUPLICATES` | n/a: IDMS `STORE` and set walks               | n/a: Db2 `INSERT` and cursors | n/a: DL/I `ISRT` load                                                        |
| Utility load                            | `BIDJB01` runs `BIDB01`; `DSNTIAD` for DDL           | `BIVJDEF` IDCAMS `DEFINE`, `BLDINDEX`                                                           | `BIAJINIT` area format                        | `BIPJLOAD`                    | `BIIJB01`: `BIIB01` loads with `ISRT`, which maintains the secondary indexes |

### Data Definition
| Element                   | `cobol-cics-db2`                                                        | `cobol-cics-vsam`                                    | `ads-idms`                                                        | `pli-cics-db2`                  | `cobol-ims`                                             |
| ------------------------- | ----------------------------------------------------------------------- | ---------------------------------------------------- | ----------------------------------------------------------------- | ------------------------------- | ------------------------------------------------------- |
| Db2 DDL                   | `ddl/bidddl.sql`: database, table spaces, tables, indexes, foreign keys | n/a: VSAM variant                                    | n/a: IDMS variant                                                 | `ddl/bipddl.sql`, schema `BIP`  | n/a: IMS variant                                        |
| IDCAMS definitions        | `idcams/bidgdg.txt` GDG bases                                           | `idcams/bivdef.txt`: clusters, AIX, paths, GDG bases | `idcams/biagdg.txt` GDG bases                                     | `idcams/bipgdg.txt`             | `idcams/biidef.txt`: OSAM and VSAM data sets, GDG bases |
| DBDs and PSBs             | n/a: Db2 variant                                                        | n/a: VSAM variant                                    | n/a: IDMS variant                                                 | n/a: Db2 variant                | `dbd/` 13 DBDs, `psb/` one PSB per program              |
| IDMS schema and subschema | n/a: Db2 variant                                                        | n/a: VSAM variant                                    | `schema/biaschem.txt`, `schema/biass01.txt`, `schema/biadmcl.txt` | n/a: Db2 variant                | n/a: IMS variant                                        |
| CICS CSD definitions      | `csd/bidcsd.txt` group `BIDGRP`                                         | `csd/bivcsd.txt` group `BIVGRP`                      | n/a: IDMS/DC                                                      | `csd/bipcsd.txt` group `BIPGRP` | n/a: IMS/DC                                             |
| IMS system definition     | n/a: CICS variant                                                       | n/a: CICS variant                                    | n/a: IDMS/DC variant                                              | n/a: CICS variant               | `sysgen/biisysg.txt`: `APPLCTN` and `TRANSACT` macros   |
| IDMS DC definitions       | n/a: CICS variant                                                       | n/a: CICS variant                                    | `schema/biasysg.txt`: `TASK` and `PROGRAM` statements             | n/a: CICS variant               | n/a: IMS/DC variant                                     |

---

## Program Inventory
Every variant has the same programs; only the variant letter changes.
`v` stands for the variant code.

| Function or job               | Program  | Screens or files   | `A` implementation                     |
| ----------------------------- | -------- | ------------------ | -------------------------------------- |
| `F00` Main menu               | `BIvO00` | `BI00A`            | ADS dialog `BIAD00`                    |
| `F01` Room availability       | `BIvO01` | `BI01A`            | ADS dialog `BIAD01`                    |
| `F02` Reservation             | `BIvO02` | `BI02A`            | COBOL `BIAO02`                         |
| `F03` Reservation list        | `BIvO03` | `BI03A`            | ADS dialog `BIAD03`                    |
| `F04` Check-in                | `BIvO04` | `BI04A`            | COBOL `BIAO04`                         |
| `F05` Folio and check-out     | `BIvO05` | `BI05A`            | COBOL `BIAO05`                         |
| `F06` Guest maintenance       | `BIvO06` | `BI06A`            | ADS dialog `BIAD06`                    |
| `F07` Rooms and room types    | `BIvO07` | `BI07A`, `BI07B`   | ADS dialog `BIAD07`                    |
| `F08` Housekeeping sweep      | `BIvO08` | `BI08A`            | COBOL `BIAO08`                         |
| `BJ01` Initial load           | `BIvB01` | seven seed files   | COBOL                                  |
| `BJ02` Night audit            | `BIvB02` | audit report       | COBOL                                  |
| `BJ03` Arrivals and occupancy | `BIvB03` | report             | COBOL                                  |
| `BJ04` Guest invoice print    | `BIvB04` | invoices           | COBOL                                  |
| `BJ05` Canonical unload       | `BIvB05` | seven unload files | COBOL                                  |
| `R01` Stay pricing            | `BIvR01` | none               | COBOL                                  |
| `R02` Edit services           | `BIvR02` | none               | COBOL                                  |
| Error handler                 | `BIvE00` | technical screen   | COBOL                                  |
| Audit writer                  | `BIvS00` | audit log          | n/a: IDMS queue, printed by `BIAJAUDP` |

The `ads-idms` variant writes five functions as ADS dialogs and the rest in COBOL with IDMS DML.
The dialogs show menus, list paging and maintenance; COBOL keeps the pricing and update-heavy functions.
ADS dialog names use `D` in place of `O`: `BIADnn`, with processes `BIADnnPM` (premap) and `BIADnnRx` (responses).

---

## Per-Variant Mapping
Each subsection decides the physical design of one variant.
Logical entities, functions and jobs not listed map one to one as in the [program inventory](#program-inventory).

### Variant `cobol-cics-db2`
#### Entities
All tables live in database `BIDDB`, schema `BID`, one segmented table space per table (`BIDTS` + code).

| Logical file  | Table   | Primary key                       | Other indexes                                                            | Foreign keys            |
| ------------- | ------- | --------------------------------- | ------------------------------------------------------------------------ | ----------------------- |
| `CONTROL`     | `BICTL` | `BICTLX0`: `CTL_KEY`              | none                                                                     | none                    |
| `ROOMTYPE`    | `BIRTY` | `BIRTYX0`: `RTY_CODE`             | none                                                                     | none                    |
| `ROOM`        | `BIROM` | `BIROMX0`: `ROM_NUMBER`           | `BIROMX1`: `ROM_TYPE`, `ROM_NUMBER`                                      | `ROM_TYPE` to `BIRTY`   |
| `GUEST`       | `BIGST` | `BIGSTX0`: `GST_NUMBER`           | none                                                                     | none                    |
| `RESERVATION` | `BIRSV` | `BIRSVX0`: `RSV_NUMBER`           | `X1`: guest, arrival, number; `X2`: arrival, number; `X3`: type, arrival | `RSV_GUEST`, `RSV_TYPE` |
| `FOLIO`       | `BIFOL` | `BIFOLX0`: `FOL_RESNO`, `FOL_SEQ` | none                                                                     | `FOL_RESNO`, `FOL_CODE` |
| `CHARGECODE`  | `BICHG` | `BICHGX0`: `CHG_CODE`             | none                                                                     | none                    |

- `BICTL` adds `CTL_KEY DECIMAL(1,0)` with the fixed value `1`.
- Foreign keys use `ON DELETE RESTRICT`; programs still check BR-23 to BR-26 first, so the constraint never fires.
- Programs use unqualified table names; the bind option `QUALIFIER(BID)` resolves them.
- Packages bind into collection `BIDCOLL`; plan `BIDPLAN` lists `BIDCOLL.*`.
- `ISOLATION(CS)` and `CURRENTDATA(NO)` for online packages; `BIDB02` binds with `ISOLATION(CS)` and commits by interval.

#### Online Functions
| Function | Transaction | Mapset   | Data access                                                                        |
| -------- | ----------- | -------- | ---------------------------------------------------------------------------------- |
| `F00`    | `BD00`      | `BIDM00` | `BICTL` business date                                                              |
| `F01`    | `BD01`      | `BIDM01` | `BIRTY` cursor; `COUNT(*)` of overlapping `BIRSV` rows per night through `BIRSVX3` |
| `F02`    | `BD02`      | `BIDM02` | `BIRSV` with guest and room type join; `BICTL` with update lock; `BIFOL` insert    |
| `F03`    | `BD03`      | `BIDM03` | forward and backward cursors over `BIRSVX1` or `BIRSVX2`, joined with `BIGST`      |
| `F04`    | `BD04`      | `BIDM04` | `BIROM` cursor over `BIROMX1`; update of `BIRSV` and `BIROM`                       |
| `F05`    | `BD05`      | `BIDM05` | `BIFOL` cursor by sequence; `SUM` by charge kind with join to `BICHG`              |
| `F06`    | `BD06`      | `BIDM06` | `BIGST`; `COUNT(*)` of `BIRSV` by status for BR-23                                 |
| `F07`    | `BD07`      | `BIDM07` | `BIROM`, `BIRTY`; BR-24 night loop with `COUNT(*)`                                 |
| `F08`    | `BD08`      | `BIDM08` | `BIROM` cursor `WITH HOLD` by number; `SYNCPOINT` per floor                        |
| audit    | `BDAU`      | none     | TD queues `BDAU` and `BDAL`                                                        |

#### Batch Jobs
| Job    | Job name  | Program  | Data access                                                                   |
| ------ | --------- | -------- | ----------------------------------------------------------------------------- |
| `BJ01` | `BIDJB01` | `BIDB01` | reads seed files, `INSERT` into all seven tables, one commit                  |
| `BJ02` | `BIDJB02` | `BIDB02` | `FOR UPDATE OF` cursors on `BIRSV`, positioned updates, `INSERT` into `BIFOL` |
| `BJ03` | `BIDJB03` | `BIDB03` | cursor joining `BIRSV`, `BIGST`, `BIRTY`; `SORT`                              |
| `BJ04` | `BIDJB04` | `BIDB04` | cursors on `BIRSV` and `BIFOL`; searched `UPDATE` of `RSV_INVOICED`           |
| `BJ05` | `BIDJB05` | `BIDB05` | one cursor per table in key order                                             |

- The utility load of the matrix is `BIDJB01`, as in this job table, not a separate load job.
  Every `BJnn` job then follows the `BIvJBnn` pattern, and no second name exists for one job.
- `BIDPRUN` runs the program under `IKJEFT01` with `DSN RUN` and passes `&&JOBLOG` to the print step.
- The program reads the parameter record from DD `BIPARM`, which holds `&PRMS` with `SYMBOLS=JCLONLY`.
  The program drops apostrophes around the whole record, since JCL keeps those of a quoted value.
- `BIDJDDL` runs `ddl/bidddl.sql` through `DSNTIAD`; it is a utility job, so it uses no procedure.

### Variant `cobol-cics-vsam`
#### Entities
Every file is a KSDS with fixed-length records, defined recoverable (`LOG(UNDO)`) in the CSD.

| Logical file  | CICS file | Cluster                | Key (offset, length)           | Record length | Paths                                                                                                               |
| ------------- | --------- | ---------------------- | ------------------------------ | ------------- | ------------------------------------------------------------------------------------------------------------------- |
| `CONTROL`     | `BICTL`   | `{{hlq}}.BIV.CTL.KSDS` | `CTL-KEY` (0, 1)               | 40            | none                                                                                                                |
| `ROOMTYPE`    | `BIRTY`   | `{{hlq}}.BIV.RTY.KSDS` | `RTY-CODE` (0, 3)              | 48            | none                                                                                                                |
| `ROOM`        | `BIROM`   | `{{hlq}}.BIV.ROM.KSDS` | `ROM-NUMBER` (0, 3)            | 24            | `BIROMP1`: type and number, unique                                                                                  |
| `GUEST`       | `BIGST`   | `{{hlq}}.BIV.GST.KSDS` | `GST-NUMBER` (0, 6)            | 208           | none                                                                                                                |
| `RESERVATION` | `BIRSV`   | `{{hlq}}.BIV.RSV.KSDS` | `RSV-NUMBER` (0, 7)            | 96            | `BIRSVP1` guest, arrival, number (unique); `BIRSVP2` arrival, number (unique); `BIRSVP3` type, arrival (non-unique) |
| `FOLIO`       | `BIFOL`   | `{{hlq}}.BIV.FOL.KSDS` | `FOL-RESNO`, `FOL-SEQ` (0, 10) | 80            | none                                                                                                                |
| `CHARGECODE`  | `BICHG`   | `{{hlq}}.BIV.CHG.KSDS` | `CHG-CODE` (0, 4)              | 48            | none                                                                                                                |

- Record lengths include `CHANGE-COUNT` and filler for growth; `BIVCcode` fixes the exact layout.
- Alternate indexes use `UPGRADE`, so CICS writes keep every path current.
- `SHAREOPTIONS(2 3)` allows one updating region and any number of reading regions.
- Updating batch jobs (`BJ02`, `BJ04`) first switch the CICS files to read-only, through `BIVJCLOS`, and
  `BIVJOPEN` restores update access after the job using JCL `COMMAND` statements with `CEMT SET FILE`.
  VSAM without record-level sharing allows only one updating region at a time.
- Online update commands that fail with `NOTAUTH`, `INVREQ` or `DISABLED` during that window show `BI004E`.
  Inquiries keep working, as BR-29 requires, though they may see buffers up to one interval old.
- `BJ01` runs before the files are installed in CICS, so it needs no switch.

#### Online Functions
| Function | Transaction | Mapset   | Data access                                                                       |
| -------- | ----------- | -------- | --------------------------------------------------------------------------------- |
| `F00`    | `BV00`      | `BIVM00` | `READ BICTL`; `INQUIRE FILE` to check that the files are open                     |
| `F01`    | `BV01`      | `BIVM01` | browse `BIRTY`; browse `BIRSVP3` from type and arrival minus 14 days for BR-07    |
| `F02`    | `BV02`      | `BIVM02` | `READ` `BIRSV`, `BIGST`, `BIRTY`; `READ UPDATE BICTL`; `WRITE BIFOL`              |
| `F03`    | `BV03`      | `BIVM03` | `STARTBR`, `READNEXT`, `READPREV` on `BIRSVP1` or `BIRSVP2`; `READ BIGST` per row |
| `F04`    | `BV04`      | `BIVM04` | browse `BIROMP1` with a generic type key; `READ UPDATE` `BIRSV` and `BIROM`       |
| `F05`    | `BV05`      | `BIVM05` | browse `BIFOL` with a generic reservation key; totals by looping                  |
| `F06`    | `BV06`      | `BIVM06` | `BIGST`; browse `BIRSVP1` for BR-23                                               |
| `F07`    | `BV07`      | `BIVM07` | `BIROM`, `BIRTY`; `BIRSVP3` browse for BR-24 and BR-26                            |
| `F08`    | `BV08`      | `BIVM08` | browse `BIROM` by number; `READ UPDATE`, `REWRITE`, `SYNCPOINT` per floor         |
| audit    | `BVAU`      | none     | TD queues `BVAU` and `BVAL`                                                       |

#### Batch Jobs
| Job    | Job name  | Program  | Data access                                                              |
| ------ | --------- | -------- | ------------------------------------------------------------------------ |
| `BJ01` | `BIVJB01` | `BIVB01` | `OPEN OUTPUT` of each cluster, sequential `WRITE`; `BLDINDEX` step after |
| `BJ02` | `BIVJB02` | `BIVB02` | `ACCESS DYNAMIC` on `BIRSV`, `BIFOL`, `BICTL`; restart from `BICTL`      |
| `BJ03` | `BIVJB03` | `BIVB03` | reads `BIRSV` through its `BIRSVP2` alternate key; `SORT`                |
| `BJ04` | `BIVJB04` | `BIVB04` | `BIRSV` sequential, `BIFOL` by generic key, `REWRITE`                    |
| `BJ05` | `BIVJB05` | `BIVB05` | each cluster `ACCESS SEQUENTIAL` in key order                            |

- `BIVB02` marks an interval committed by rewriting the control record after its updates; a failure
  inside an interval leaves its earlier updates in place and restart repeats the interval.
  Plain VSAM batch has no rollback, and the functional restart is idempotent by design (BR-17 and BR-19).

### Variant `ads-idms`
#### Entities
Schema `BISCHEMA`, version 1; subschema `BIASS01` with every record, set and area.

| Logical file  | Record  | Location mode          | Area      | Sets as owner          | Sets as member                                             |
| ------------- | ------- | ---------------------- | --------- | ---------------------- | ---------------------------------------------------------- |
| `CONTROL`     | `BICTL` | `CALC` on `CTL-KEY`    | `BIREFAR` | none                   | none                                                       |
| `ROOMTYPE`    | `BIRTY` | `CALC` on `RTY-CODE`   | `BIREFAR` | `BIRTYROM`, `BIRTYRSV` | `BIRTYNDX`                                                 |
| `ROOM`        | `BIROM` | `CALC` on `ROM-NUMBER` | `BIREFAR` | `BIROMRSV`             | `BIRTYROM`, `BIROMNDX`                                     |
| `GUEST`       | `BIGST` | `CALC` on `GST-NUMBER` | `BIGSTAR` | `BIGSTRSV`             | `BIGSTNDX`                                                 |
| `RESERVATION` | `BIRSV` | `CALC` on `RSV-NUMBER` | `BIRSVAR` | `BIRSVFOL`             | `BIGSTRSV`, `BIRTYRSV`, `BIROMRSV`, `BIRSVNDX`, `BIRSVARR` |
| `FOLIO`       | `BIFOL` | `VIA BIRSVFOL`         | `BIRSVAR` | none                   | `BIRSVFOL`                                                 |
| `CHARGECODE`  | `BICHG` | `CALC` on `CHG-CODE`   | `BIREFAR` | none                   | `BICHGNDX`                                                 |

| Set        | Owner   | Member  | Order and key                                  | Membership            |
| ---------- | ------- | ------- | ---------------------------------------------- | --------------------- |
| `BIRTYROM` | `BIRTY` | `BIROM` | sorted by `ROM-NUMBER`                         | `MANDATORY MANUAL`    |
| `BIRTYRSV` | `BIRTY` | `BIRSV` | sorted by `RSV-ARRIVAL`, duplicates last       | `MANDATORY MANUAL`    |
| `BIGSTRSV` | `BIGST` | `BIRSV` | sorted by `RSV-ARRIVAL`, `RSV-NUMBER`          | `MANDATORY AUTOMATIC` |
| `BIROMRSV` | `BIROM` | `BIRSV` | `ORDER IS NEXT`                                | `OPTIONAL MANUAL`     |
| `BIRSVFOL` | `BIRSV` | `BIFOL` | sorted by `FOL-SEQ`                            | `MANDATORY AUTOMATIC` |
| `BIxxxNDX` | system  | record  | indexed, sorted by the primary key             | `MANDATORY AUTOMATIC` |
| `BIRSVARR` | system  | `BIRSV` | indexed, sorted by `RSV-ARRIVAL`, `RSV-NUMBER` | `MANDATORY AUTOMATIC` |

- Check-in `CONNECT`s the reservation to `BIROMRSV`; BR-25 tests `IF BIROMRSV EMPTY`.
- `BIRTYROM` and `BIRTYRSV` are `MANDATORY MANUAL`, and programs `CONNECT` a new member in the same unit
  of work as its `STORE`.
  A room type change of a room or reservation (BR-15) moves the member with `DISCONNECT` and `CONNECT`.
- Areas `BIREFAR`, `BIGSTAR`, `BIRSVAR` map to files `BIREFFL`, `BIGSTFL`, `BIRSVFL` in DMCL `BIADMCL`; database name `BIADB`.

#### Online Functions
| Function | Task code | Map                  | Implementation and data access                                                                |
| -------- | --------- | -------------------- | --------------------------------------------------------------------------------------------- |
| `F00`    | `BIA00`   | `BIAM00A`            | mainline dialog `BIAD00`; `OBTAIN CALC BICTL`; `TRANSFER TO` dialog or program                |
| `F01`    | `BIA01`   | `BIAM01A`            | dialog `BIAD01`; walk `BIRTYNDX`, then `BIRTYRSV` per type for BR-07; `LINK PROGRAM 'BIAR01'` |
| `F02`    | `BIA02`   | `BIAM02A`            | COBOL `BIAO02`; `OBTAIN CALC`; `STORE BIRSV`, `STORE BIFOL`                                   |
| `F03`    | `BIA03`   | `BIAM03A` pageable   | dialog `BIAD03`; walk `BIGSTRSV` or `BIRSVARR`; `OBTAIN OWNER` in `BIGSTRSV` for names        |
| `F04`    | `BIA04`   | `BIAM04A`            | COBOL `BIAO04`; walk `BIRTYROM`; `CONNECT` to `BIROMRSV`                                      |
| `F05`    | `BIA05`   | `BIAM05A`            | COBOL `BIAO05`; walk `BIRSVFOL`; paging keys in queue `BIAQ` + terminal                       |
| `F06`    | `BIA06`   | `BIAM06A`            | dialog `BIAD06`; `IF BIGSTRSV EMPTY` and a walk for BR-23                                     |
| `F07`    | `BIA07`   | `BIAM07A`, `BIAM07B` | dialog `BIAD07` with two maps; `ERASE` of an empty room or type                               |
| `F08`    | `BIA08`   | `BIAM08A`            | COBOL `BIAO08`; walk `BIROMNDX`; `COMMIT TASK` and `MAP OUT ... WAIT` per floor               |
| audit    | `BIAAUD`  | none                 | `PUT QUEUE ID 'BIAAUDIT'` in every updating program                                           |

- `BIAD03` uses its pageable map without IDMS automatic paging messages.
  Response processes on F7 and F8 rebuild the page, so `BI014W`, `BI015W` and `RL-MORE` appear as specified.

#### Batch Jobs
| Job    | Job name  | Program  | Data access                                                               |
| ------ | --------- | -------- | ------------------------------------------------------------------------- |
| `BJ01` | `BIAJB01` | `BIAB01` | area sweeps for the empty check; `STORE` in key order; one `COMMIT`       |
| `BJ02` | `BIAJB02` | `BIAB02` | walk `BIRSVNDX`; `MODIFY BIRSV`, `STORE BIFOL`; `COMMIT` per interval     |
| `BJ03` | `BIAJB03` | `BIAB03` | walk `BIRSVARR`; area sweep of `BIROM` for capacity; `SORT`               |
| `BJ04` | `BIAJB04` | `BIAB04` | walk `BIRSVNDX`, `BIRSVFOL`; `MODIFY BIRSV`                               |
| `BJ05` | `BIAJB05` | `BIAB05` | walk each `BIxxxNDX` set, folio through `BIRSVFOL` under each reservation |

- Batch jobs run in local mode only for `BJ01` and `BJ05`; the others run under central version.
  Local mode gives no concurrency with online users, and `BJ02` must run while users work.

### Variant `pli-cics-db2`
- The physical design equals [`cobol-cics-db2`](#variant-cobol-cics-db2), with code `P` in every variant-owned name.
- Tables live in database `BIPDB`, schema `BIP`; packages bind into collection `BIPCOLL` and plan `BIPPLAN`.
- The seven logical files map to the same tables `BICTL` to `BICHG`, with the same keys, indexes and foreign keys.
- Function `F00` to `F08` runs as transaction `BP00` to `BP08`, program `BIPO00` to `BIPO08`, mapset `BIPM00` to `BIPM08`.
- Batch job `BJ01` to `BJ05` runs as job `BIPJB01` to `BIPJB05`, program `BIPB01` to `BIPB05`, with the `D` data access.
- The audit task is `BPAU`; mapsets use `LANG=PLI`.
- Each Db2 variant owns its schema.
  Both variants can run side by side on one Db2 subsystem without sharing rows.
- `BIPR01` is compiled with `OPTIONS(FETCHABLE)`; callers run `FETCH BIPR01` before `CALL BIPR01`.
- `BIPB03` sorts with `PLISRTD`, whose input and output procedures play the role of the COBOL `SORT` procedures.
- `BIPCcode` includes are DCLGEN output with `LANGUAGE(PLI)` style, inside declare sections.

### Variant `cobol-ims`
#### Entities
| Logical file  | Segment | Database (organization) | Parent  | Sequence field                       | Secondary indexes                                                    |
| ------------- | ------- | ----------------------- | ------- | ------------------------------------ | -------------------------------------------------------------------- |
| `CONTROL`     | `BICTL` | `BICTLDB` (HDAM, OSAM)  | root    | `CTL-KEY`, unique                    | none                                                                 |
| `ROOMTYPE`    | `BIRTY` | `BIRTYDB` (HIDAM, OSAM) | root    | `RTY-CODE`, unique                   | none                                                                 |
| `ROOM`        | `BIROM` | `BIRTYDB`               | `BIRTY` | `ROM-NUMBER`, unique                 | `BIROMX1` on `ROM-NUMBER`                                            |
| `GUEST`       | `BIGST` | `BIGSTDB` (HIDAM, OSAM) | root    | `GST-NUMBER`, unique                 | none                                                                 |
| `RESERVATION` | `BIRSV` | `BIGSTDB`               | `BIGST` | `RSV-ARRIVAL` + `RSV-NUMBER`, unique | `BIRSVX1` number; `BIRSVX2` arrival, number; `BIRSVX3` type, arrival |
| `FOLIO`       | `BIFOL` | `BIGSTDB`               | `BIRSV` | `FOL-SEQ`, unique                    | none                                                                 |
| `CHARGECODE`  | `BICHG` | `BICHGDB` (HIDAM, OSAM) | root    | `CHG-CODE`, unique                   | none                                                                 |

- Primary index DBDs: `BIRTYPX`, `BIGSTPX`, `BICHGPX`, `BIAUDPX` (`ACCESS=(INDEX,VSAM,PROT)`).
- Secondary index DBDs: `BIROMX1`, `BIRSVX1`, `BIRSVX2`, `BIRSVX3` (`ACCESS=INDEX`), with `XDFLD` in the target DBDs.
- Audit database `BIAUDDB` (HIDAM, OSAM) with root segment `BIAUD`, keyed by date and sequence, and index `BIAUDPX`.
- That makes 13 DBDs: four databases, one audit database, four primary and four secondary indexes.
- PSB names equal program names. Online PSBs hold an alternate modifiable PCB and DB PCBs with `PROCOPT=A` or `G`.
- PCBs that read reservations by number use `PROCSEQ=BIRSVX1`; by arrival `BIRSVX2`; by type `BIRSVX3`.
- A room type change of a room deletes the `BIROM` segment and inserts it under the new parent.
  DL/I cannot move a segment; delete and insert in one unit of work keeps BR-27.
- The reservation arrival date belongs to the sequence field, so a date change (BR-15) also deletes and reinserts it.
  The folio children move with it: the program reinserts them, which keeps the folio unchanged.

#### Online Functions
| Function | Transaction | MFS format       | Data access                                                                         |
| -------- | ----------- | ---------------- | ----------------------------------------------------------------------------------- |
| `F00`    | `BII00`     | `BI00A`          | `GU BICTL`; program switch through `CHNG` and `ISRT` SPA                            |
| `F01`    | `BII01`     | `BI01A`          | `GN` over `BIRTY` roots; `GN` through `BIRSVX3` from type and arrival minus 14 days |
| `F02`    | `BII02`     | `BI02A`          | `GU` by `BIRSVX1`; path call to `BIGST`; `ISRT` `BIRSV` and `BIFOL`; `GHU BICTL`    |
| `F03`    | `BII03`     | `BI03A`          | `GN` and `GNP` under `BIGST`, or through `BIRSVX2`                                  |
| `F04`    | `BII04`     | `BI04A`          | `GNP` of `BIROM` under the type; `GHU`, `REPL` of `BIRSV` and `BIROM`               |
| `F05`    | `BII05`     | `BI05A`          | `GNP` of `BIFOL` under the reservation; `ISRT BIFOL`                                |
| `F06`    | `BII06`     | `BI06A`          | `GU BIGST`; `GNP` of `BIRSV` children for BR-23; `DLET BIGST`                       |
| `F07`    | `BII07`     | `BI07A`, `BI07B` | `BIROMX1` access; `DLET` and `ISRT` for a type change                               |
| `F08`    | `BII08`     | `BI08A`          | one floor per run through `BIROMX1`; express ALT PCB, switch to `BII08`             |
| audit    | `BIIAUD`    | none             | non-conversational MPP `BIIS00`, `ISRT BIAUD`                                       |

- Every online transaction is conversational: `SPA=(400,)`, `MODE=SNGL`, `MSGTYPE=(SNGLSEG,RESPONSE,1)`.
- `BIIO08` sends progress through an express alternate PCB addressed to the terminal's logical terminal,
  running each floor as its own transaction instance after an immediate program switch to `BII08` (still to verify on
  a real IMS system, since no free IMS exists).
  IMS replies once per input message, so switching per floor gives one unit of work and one screen update per
  floor.
- Under MFS, Clear and PA1 to PA3 never reach the program; only PF keys do, through `DEV PFK=`.
  IMS 15.3 Application Programming, device-dependent input information
  (`https://www.ibm.com/docs/en/SSEPH2_15.3.0/com.ibm.ims153.doc.apr/ims_devdepinputinfo.htm`), specifies: "Program
  access key information is not available to application programs."
- These keys keep their IMS defaults, from the 3270 feature definitions and paging action topics
  (`https://www.ibm.com/docs/en/SSEPH2_15.3.0/com.ibm.ims153.doc.apr/ims_3270featuredefs.htm`, `https://www.ibm.com/docs/en/SSEPH2_15.3.0/com.ibm.ims153.doc.apr/ims_pagingaction.htm`):
  - PA1 is `NEXTPP`, PA2 is `NEXTMSG`, and PA3 is `NEXTMSGP` when not used for copy;
  - Clear unprotects the screen, and IMS basic edit handles the next input.
- The variant therefore accepts two deviations, listed under [Comparison Rules](#comparison-rules).
- 3270 terminals carry `OPTIONS=NOCOPY`, set in the [install outline](#cobol-ims).
  IMS uses PF12 to request the copy function, so F12 would otherwise never reach the program.

#### Batch Jobs
| Job    | Job name  | Program  | Region | Data access                                                                         |
| ------ | --------- | -------- | ------ | ----------------------------------------------------------------------------------- |
| `BJ01` | `BIIJB01` | `BIIB01` | DLI    | `GN` empty checks, `ISRT` roots and children in key order                           |
| `BJ02` | `BIIJB02` | `BIIB02` | BMP    | `GHN` through `BIRSVX1`, `REPL`, `ISRT BIFOL`; `CHKP` per interval, `XRST` at start |
| `BJ03` | `BIIJB03` | `BIIB03` | DLI    | `GN` through `BIRSVX2`; `GNP` of `BIROM` for capacity; `SORT`                       |
| `BJ04` | `BIIJB04` | `BIIB04` | BMP    | `GHN` through `BIRSVX1`, `GNP BIFOL`, `REPL`; `CHKP` per invoice                    |
| `BJ05` | `BIIJB05` | `BIIB05` | DLI    | `GN` per database in key order; `BIRSV` through `BIRSVX1`                           |

---

## Mainframe Install Outline
> **Warning:** These instructions have not been verified on a real z/OS system yet.
> They follow the product manuals, but no variant has been installed on a mainframe so far.

The variant JCL follows these steps in this order.
Every variant first uploads its sources as text into partitioned data sets named after its directories.

### Common Steps
1. Allocate one source library `{{hlq}}.BIv.{{directory}}` per directory, plus `LOADLIB`, `PROCLIB` and `JCLLIB`.
2. Upload the `common/data/` files as text to `{{hlq}}.BI.SEED.CTL` and six more, one per file code, `RECFM=FB`.
3. Define generation data group bases for unload files, reports and invoices with IDCAMS `DEFINE GDG`.
4. Compile and link `R01`, `R02`, the batch programs and `BIvE00` with the variant's compile procedure.

### `cobol-cics-db2` and `pli-cics-db2`
1. Run `ddl/bidddl.sql` or `ddl/bipddl.sql` through `DSNTIAD`: database, table spaces, tables, indexes and foreign keys.
2. Precompile or coprocess, compile and link every program; `DBRM`s go to `{{hlq}}.BIv.DBRMLIB`.
3. Bind packages into `BIvCOLL` with `QUALIFIER(BIv)`, then bind plan `BIvPLAN`.
4. Assemble mapsets `BIvM00` to `BIvM08` into physical maps and symbolic copybooks.
5. Run `DFHCSDUP` with `csd/`: group `BIvGRP` with programs, mapsets, transactions, TD queues and a `DB2ENTRY`.
6. Add the TD extrapartition DD `BIvAUDL` to the CICS region, then install the group with `CEDA INSTALL`.
7. Run `BIvJB01` to load the seed data, then `BIvJB05` and compare the unload with the seed files.

- Step 4 runs before step 2; `cobol-cics-db2` runs `BIDJMAPS` before `BIDJCOMP`.
  The online programs copy the symbolic maps, so their compile fails without them.

### `cobol-cics-vsam`
1. Run `BIVJDEF`: IDCAMS `DEFINE CLUSTER` for seven files, `DEFINE ALTERNATEINDEX` and `DEFINE PATH` for four paths.
2. Compile and link every program with the CICS translator option.
3. Assemble mapsets `BIVM00` to `BIVM08`.
4. Run `DFHCSDUP` with `csd/`: group `BIVGRP` with files, paths, programs, mapsets, transactions and TD queues.
5. Run `BIVJB01` to load, then `BLDINDEX` for the four alternate indexes; then install `BIVGRP` in CICS.
6. Run `BIVJB05` and compare the unload with the seed files.

### `ads-idms`
1. Compile the schema `BISCHEMA` and the subschema `BIASS01` with `IDMSCHEM` and `IDMSUBSC`, then generate `BIADMCL`.
2. Allocate and format the area files `BIREFFL`, `BIGSTFL`, `BIRSVFL` with `IDMSBCF FORMAT`.
3. Compile the OLM maps with `RHDCMAP1` and link them with `RHDCMPUT` after the map generation.
4. Compile and link the COBOL programs with the IDMS DML precompiler `IDMSDMLC`.
5. Generate the ADS dialogs `BIAD00`, `BIAD01`, `BIAD03`, `BIAD06`, `BIAD07` with `ADSOBCOM`.
6. Add `TASK` and `PROGRAM` definitions for every task code and program to the DC system with `RHDCSGEN`.
7. Define the audit queue `BIAAUDIT` and run `BIAJB01` in local mode, then `BIAJB05`.

### `cobol-ims`
1. Assemble the 13 DBDs and the PSBs with `DBDGEN` and `PSBGEN`, then build the ACB library with `ACBGEN`.
2. Define the OSAM and VSAM data sets of the databases and indexes with `BIIJDEF`.
3. Run the MFS language utility on `mfs/` and add the formats to the format library.
4. Compile and link the programs with `IGYCRCTL` and the IMS language interface `DFSLI000`.
5. Add the `APPLCTN` and `TRANSACT` macros of `sysgen/` through online change or a system definition.
   Define local 3270 and SLU type 2 terminals with `OPTIONS=NOCOPY`, so PF12 reaches the program as F12.
6. Run `BIIJB01` as a DLI batch job; its `ISRT` calls load the databases and their secondary indexes.
7. Start the transactions with `/START TRAN`, then run `BIIJB05` and compare the unload with the seed files.

The names `IDMSCHEM`, `IDMSUBSC`, `IDMSBCF`, `RHDCMAP1`, `RHDCMPUT`, `IDMSDMLC`, `ADSOBCOM` and `RHDCSGEN`
follow the IDMS utility names; each is still to verify against the IDMS 19.0 manuals.

---

## Side-by-Side Run Outline
A variant and its conversion run the same steps, so their results compare one to one.

### Run Steps
1. Install the variant on z/OS, or build it off the mainframe against an equivalent store.
2. Run `BJ01` to load the seed data.
3. Drive the acceptance scenarios of `common/scenarios/` over TN3270, capturing every screen as 24 rows of 80 columns.
4. Run `BJ02` to `BJ05` and keep the reports, the job log and the unload files.
5. Run the converted application the same way, and compare.

### Comparison Rules
- Screens compare row by row; the business date keeps them stable, since no screen shows wall-clock time.
- Unload files from `BJ05` compare byte for byte after code page conversion to ASCII.
- Reports compare line by line; carriage control compares as page breaks.
- The mainframe run, when available, is the ground truth; every other run compares against it.

Accepted deviations of the `cobol-ims` variant, since MFS keeps Clear and PA keys from the program:
- Clear resets: Clear unprotects the screen as IMS defines, instead of keeping the input and showing `BI002E`.
- PA keys ignored: PA1 to PA3 run their IMS paging defaults, instead of keeping the input and showing `BI002E`.
- Scenarios that press Clear or a PA key skip their `BI002E` check for this variant only.

---

## Acceptance Check
| Criterion                                                              | Result                                                                                                                |
| ---------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| Every functional entity maps to a physical form in every variant.      | The seven logical files map in each variant's entity table; `P` reuses the `D` tables under its own schema.           |
| Every function and batch job maps in every variant.                    | `F00` to `F08`, `BJ01` to `BJ05`, `R01` map through the program inventory and each variant's function and job tables. |
| Every matrix row names a member per variant, or "n/a" with its reason. | Every cell of the coverage matrix names a member or gives "n/a" with a reason.                                        |
