# Big Iron Inn: `cobol-cics-db2`
The COBOL, CICS TS and Db2 for z/OS variant of Big Iron Inn, variant code `D`.
Its physical design is in [Variant `cobol-cics-db2`](../docs/specs/big-iron-inn-technical-spec.md#variant-cobol-cics-db2).
The install order follows the [Mainframe Install Outline](../docs/specs/big-iron-inn-technical-spec.md#mainframe-install-outline).

## Members
### `bms/`
- `bms/bidm00.bms`: mapset of `F00` main menu, screen `BI00A`.
- `bms/bidm01.bms`: mapset of `F01` room availability, screen `BI01A`.
- `bms/bidm02.bms`: mapset of `F02` reservation, screen `BI02A`.
- `bms/bidm03.bms`: mapset of `F03` reservation list, screen `BI03A`.
- `bms/bidm04.bms`: mapset of `F04` check-in, screen `BI04A`.
- `bms/bidm05.bms`: mapset of `F05` folio and check-out, screen `BI05A`.
- `bms/bidm06.bms`: mapset of `F06` guest maintenance, screen `BI06A`.
- `bms/bidm07.bms`: mapset of `F07` rooms and room types, screens `BI07A` and `BI07B`.
- `bms/bidm08.bms`: mapset of `F08` housekeeping sweep, screen `BI08A`.

### `cobol/`
- `cobol/bidb01.cbl`: batch job `BJ01` initial load; checks the seven seed files, then inserts them with one commit.
- `cobol/bidb02.cbl`: batch job `BJ02` night audit; `FOR UPDATE OF` cursors, interval commits, control-row restart.
- `cobol/bidb03.cbl`: batch job `BJ03` arrivals and occupancy report; `SORT` with input and output procedures.
- `cobol/bidb04.cbl`: batch job `BJ04` guest invoice print; marks each printed reservation invoiced.
- `cobol/bidb05.cbl`: batch job `BJ05` canonical unload; one cursor per table in key order, then control totals.
- `cobol/bide00.cbl`: error handler, reached by `XCTL` with `BIDCERR` or as the `HANDLE ABEND PROGRAM` exit.
- `cobol/bido00.cbl`: `F00` main menu, transaction `BD00`.
- `cobol/bido01.cbl`: `F01` room availability, transaction `BD01`.
- `cobol/bido02.cbl`: `F02` reservation, transaction `BD02`.
- `cobol/bido03.cbl`: `F03` reservation list, transaction `BD03`; forward and backward cursors.
- `cobol/bido04.cbl`: `F04` check-in, transaction `BD04`.
- `cobol/bido05.cbl`: `F05` folio and check-out, transaction `BD05`.
- `cobol/bido06.cbl`: `F06` guest maintenance, transaction `BD06`.
- `cobol/bido07.cbl`: `F07` rooms and room types, transaction `BD07`.
- `cobol/bido08.cbl`: `F08` housekeeping sweep, transaction `BD08`; a `WITH HOLD` cursor and one `SYNCPOINT` per floor.
- `cobol/bidr01.cbl`: stay pricing routine `R01`, called dynamically by online and batch programs.
- `cobol/bidr02.cbl`: edit services routine `R02` for dates, amounts and messages, called statically.
- `cobol/bids00.cbl`: audit writer, started by trigger level 1 on TD queue `BDAU`; copies records to `BDAL`.

### `copybook/`
- `copybook/bidcattr.cpy`: 3270 attribute, color and highlight constants `BIDCATTR`.
- `copybook/bidccomm.cpy`: the context area `BIDCCOMM` and the 80-byte audit record `BIDCAUD`.
- `copybook/bidcctl.cpy`: DCLGEN-style host structure of table `BICTL`.
- `copybook/bidcrty.cpy`: DCLGEN-style host structure of table `BIRTY`.
- `copybook/bidcrom.cpy`: DCLGEN-style host structure of table `BIROM`.
- `copybook/bidcgst.cpy`: DCLGEN-style host structure of table `BIGST`.
- `copybook/bidcrsv.cpy`: DCLGEN-style host structure of table `BIRSV`.
- `copybook/bidcfol.cpy`: DCLGEN-style host structure of table `BIFOL`.
- `copybook/bidcchg.cpy`: DCLGEN-style host structure of table `BICHG`.
- `copybook/bidcedit.cpy`: the `R02` interface area `BIDCEDIT`.
- `copybook/bidcerr.cpy`: the error block `BIDCERR` passed to `BIDE00`.
- `copybook/bidcmsgs.cpy`: the message table `BIDCMSGS`, searched by `R02` with `SEARCH ALL`.
- `copybook/bidcpric.cpy`: the `R01` interface area `BIDCPRIC`.
- `copybook/bidcseq.cpy`: the seven canonical sequential layouts of the seed and unload files.

### Other Directories
- `csd/bidcsd.txt`: `DFHCSDUP` input for group `BIDGRP`: programs, mapsets, transactions, TD queues, `DB2ENTRY`.
- `ddl/bidddl.sql`: database `BIDDB`, seven table spaces, tables, indexes and foreign keys in schema `BID`.
- `idcams/bidgdg.txt`: GDG bases for the seven unload files, the `BJ03` report and the `BJ04` invoices.

### `jcl/`
- `jcl/bidjgdg.jcl`: fills in the high-level qualifier of `idcams/bidgdg.txt` with DFSORT, then runs IDCAMS.
- `jcl/bidjddl.jcl`: runs `ddl/bidddl.sql` through `DSNTIAD` under `IKJEFT01`.
- `jcl/bidjmaps.jcl`: assembles each mapset into a physical map and a symbolic map copybook.
- `jcl/bidjcomp.jcl`: compiles and links every program through `BIDPCOB`, with the stubs each one needs.
- `jcl/bidjbind.jcl`: binds one package per Db2 program into `BIDCOLL`, then plan `BIDPLAN`.
- `jcl/bidjcsdu.jcl`: runs `csd/bidcsd.txt` through `DFHCSDUP`, then lists group `BIDGRP`.
- `jcl/bidjb01.jcl`: job of `BJ01` initial load, reading the seven seed data sets.
- `jcl/bidjb02.jcl`: job of `BJ02` night audit.
- `jcl/bidjb03.jcl`: job of `BJ03`, writing a new report generation with `RECFM=FBA`, `LRECL=81`.
- `jcl/bidjb04.jcl`: job of `BJ04`, writing a new invoice generation with `RECFM=FBA`, `LRECL=81`.
- `jcl/bidjb05.jcl`: job of `BJ05`, writing a new generation of each unload file.
- Each `BJnn` job runs its program through `BIDPRUN` and prints its job log under `IF`.
- `jcl/bidpcob.prc`: compile and link procedure with the Db2 coprocessor; symbolics `HLQ`, `PROG`, `PRMS`, `SYSOUT`.
- `jcl/bidprun.prc`: run procedure, `IKJEFT01` with `DSN RUN`; the same symbolics; `PRMS` feeds DD `BIPARM`.

## Build Notes
- Compile `BIDR01` and `BIDR02` as plain COBOL subprograms; they use no CICS or SQL statements.
- Both compile with `cobc -std=ibm` off the mainframe.
- The online programs copy the symbolic maps `BIDM00` to `BIDM08`, which only the mapset assembly creates.
- Site names sit in the job and procedure comments: Db2 subsystem `DB2P`, libraries `DSND10`, `DFH610`, `IGY.V6R4M0`.

## Install
> **Warning:** These steps have not been verified on a real z/OS system yet.
> Expect to adjust job cards, library names and product levels for your site.

Replace `BIDEMO` in each `SET HLQ=` statement and in the procedure defaults with the site high-level qualifier.
Run the steps in this order:
1. Allocate one library `{{hlq}}.BID.{{directory}}` per directory, such as `{{hlq}}.BID.COBOL`, plus `LOADLIB`,
   `PROCLIB`, `JCLLIB` and `DBRMLIB`; then upload each file as text into its library, named by its member name.
   Copy both procedures to `PROCLIB` and the jobs to `JCLLIB`.
2. Upload the seven `common/data/` files as text to `{{hlq}}.BI.SEED.CTL` to `{{hlq}}.BI.SEED.CHG`, `RECFM=FB`,
   with the record lengths of [common/README.md](../common/README.md).
3. Submit `BIDJGDG` to define the GDG bases. A rerun ends with return code 12 for each existing base.
4. Submit `BIDJDDL` to create the database, table spaces, tables, indexes and foreign keys.
5. Submit `BIDJMAPS` to assemble the nine mapsets into `LOADLIB` and the symbolic maps into `COPYBOOK`.
6. Submit `BIDJCOMP` to compile and link every program into `LOADLIB` and write the DBRMs to `DBRMLIB`.
7. Submit `BIDJBIND` to bind the packages and the plan, then grant `EXECUTE` on `BIDPLAN` to the run user IDs.
8. Submit `BIDJCSDU` to add group `BIDGRP` to the CSD. Before a rerun, delete the group first.
9. Add a `DB2CONN` and the extrapartition DD `BIDAUDL` for queue `BDAL` to the CICS region.
   Then install the group with `CEDA INSTALL GROUP(BIDGRP)`, or add it to the start list.
10. Submit `BIDJB01` to load the seed data, then `BIDJB05`, and compare each unload generation with `common/data/`.

- `BIDJMAPS` runs before `BIDJCOMP`, although the outline lists the mapsets after the compile.
  The online programs copy the symbolic maps, so the compile fails without them.
- The GDG names are `{{hlq}}.BID.UNLOAD.{{file-code}}`, `{{hlq}}.BID.BJ03.REPORT` and `{{hlq}}.BID.BJ04.INVOICE`.
