# Changelog

All notable changes to Big Iron Inn are recorded here, newest version first.
Besides the standard areas, entries use `Variants` for application sources and `Data` for shared seed data and scenarios.

## v1.0.0 [released: 2026-12-21]
- Variants: Added the `cobol-cics-db2` variant, with Db2 for z/OS data under CICS TS.
- Variants: Added the `cobol-cics-vsam` variant, with VSAM data under CICS TS.
- Variants: Delivered online functions `F00` to `F08`, batch jobs `BJ01` to `BJ05` and routines `R01` and `R02` in both variants.
- Data: Added shared seed data, unload layouts and executable JSON acceptance scenarios in [common/](common/README.md).
- Docs: Added the [Functional Specification](docs/specs/big-iron-inn-spec.md) and [Technical Specification](docs/specs/big-iron-inn-technical-spec.md).
- Docs: Added the [tutorial](docs/tutorial/big-iron-inn-tutorial.md), which follows one guest's stay with screenshots and a glossary.
- Docs: Added the MIT [license](LICENSE.md) and [third-party notices](THIRD-PARTY-NOTICES.md).
