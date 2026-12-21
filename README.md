# Big Iron Inn

Big Iron Inn is an invented hotel front-desk application written in mainframe technology variants.  
It gives mainframe tools a clean, self-contained workload for parsing, analysis, conversion, and side-by-side
execution.

All specifications, screens, messages, data, and code were written from scratch as original work.

## Variants
| Variant slug      | Code | Data         | Transactions | Languages                       | Status              |
| ----------------- | ---- | ------------ | ------------ | ------------------------------- | ------------------- |
| `cobol-cics-db2`  | `D`  | Db2 for z/OS | CICS TS      | COBOL                           | implemented         |
| `cobol-cics-vsam` | `V`  | VSAM         | CICS TS      | COBOL                           | implemented         |
| `cobol-ims`       | `I`  | IMS/DB       | IMS/DC       | COBOL                           | planned             |
| `ads-idms`        | `A`  | IDMS/DB      | IDMS/DC      | ADS/Online, COBOL with IDMS DML | planned             |
| `pli-cics-db2`    | `P`  | Db2 for z/OS | CICS TS      | PL/I                            | planned             |

Every implemented variant provides the same online functions (`F00` to `F08`), batch jobs (`BJ01` to `BJ05`),
and shared routines (`R01`, `R02`), backed by shared seed data and acceptance scenarios in [common/](common/README.md).

## Tutorial
The [Big Iron Inn Tutorial](docs/tutorial/big-iron-inn-tutorial.md) walks through one guest's stay, with screenshots:
search, guest, booking, check-in, folio, and housekeeping.

![Big Iron Inn room availability screen](docs/tutorial/images/02-room-availability.png)

## Specifications
- [Functional Specification](docs/specs/big-iron-inn-spec.md): screens, messages, business rules, batch jobs, and seed data.
- [Technical Specification](docs/specs/big-iron-inn-technical-spec.md): physical mapping per variant and an install outline,
  not yet verified on a real z/OS system.

## Trademarks and License
IBM, z/OS, CICS and Db2 are registered trademarks of International Business Machines Corporation.  
Big Iron Inn is licensed under the [MIT License](LICENSE.md); see [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
