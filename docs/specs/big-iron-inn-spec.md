# Big Iron Inn Functional Specification

Big Iron Inn is the room reservation system of a small, invented hotel.
It is a test and demo application for mainframe tools; its name plays on "big iron", the old mainframe nickname.
This specification is the single functional source for five technology variants.
It stays technology-neutral: it names logical files, records, fields, screens and functions.
The [technical specification](big-iron-inn-technical-spec.md) maps them to each variant.

---

## Purpose
Big Iron Inn serves four aims:
- It is entirely our own work, with no code, screens or data taken from other applications.
- It is easy to understand and to demo: guests, rooms, reservations, check-in, check-out and invoices.
- It is very small, yet holds the main technical elements of a real mainframe application.
- It installs later on a real mainframe, as a seed to extend and a base for side-by-side tests.

Five source-technology sets implement this specification:
- Variant 1: Db2, CICS, COBOL and JCL.
- Variant 2: VSAM, CICS, COBOL and JCL.
- Variant 3: IDMS/DB, IDMS/DC, ADS/Online, COBOL with IDMS DML, and JCL.
- Variant 4: Db2, CICS, PL/I and JCL.
- Variant 5: IMS/DB, IMS/DC with MFS, COBOL and JCL.

Every variant shows the same screens, messages and data outcomes for the same inputs.
That equality enables side-by-side tests between variants and their conversions.
Where this document leaves a choice open, the choice must not change any screen, message, report or unloaded record.

---

## Clean-Room Rules
All specifications, screens, messages, data and code in Big Iron Inn were written from scratch as original work.

---

## Conventions
These conventions hold for every function unless a function states otherwise.

### Identifiers
Every citable item carries a stable identifier:
- `BR-nn`: business rule.
- `F00` to `F08`: online function; `BJ01` to `BJ05`: batch job; `R01`: shared routine.
- `BInnA`: screen, where `nn` is the function number and the letter tells screens of one function apart.
- `BInnnS`: message, where `nnn` is the number and `S` the severity: `I` information, `W` warning, `E` error,
  `S` severe.

- `AS-nnn`: acceptance scenario; `DS-nn`: step of the demo story.

Message numbers group by owner: `0nn` common, `1nn` to `8nn` online functions `F01` to `F08`, `9nn` batch.

### Data Types
Logical fields use four types:
- Alphanumeric `A(n)`: `n` characters, left-aligned, padded with spaces.
- Numeric `N(n)`: `n` unsigned decimal digits, right-aligned, padded with zeros.
- Amount `P(i,d)`: signed decimal with `i` integer and `d` fraction digits, stored packed where the platform allows.
- Date `D`: `N(8)` in the form `CCYYMMDD`; zeros mean no date.

All characters in stored text belong to this set: `A` to `Z`, `a` to `z`, `0` to `9`, space and `.,'-/@+()&#`.
The restriction keeps text identical across code pages.

### Dates, Amounts and Rounding
- Screens show and accept dates as `YYYY-MM-DD`; accepted dates must be valid Gregorian calendar dates.
- Screens accept amounts as up to seven integer digits, an optional point and up to two decimals.
- Amount inputs ignore leading and trailing spaces and reject commas, signs and other characters unless a field allows a sign.
- Messages show amounts without leading spaces or zeros, without thousands separators, with two decimals.
  A negative amount has a leading minus.
- Every computed amount rounds to cents half away from zero at the step where it is computed (BR-10).

### Screen Layout
Every screen is 24 rows of 80 columns:
- Row 1: screen identifier at column 2, `BIG IRON INN` at column 9, title at column 23, business date at column 71.
- Rows 3 to 22: body.
- Row 23: message line, starting at column 2.
- Row 24: active function keys.

Screens never show the wall-clock date or time, so screen captures compare across variants and runs.
Layouts below show a column ruler and row numbers that are not part of the screen.
The masks `_`, `X` and `9` mark input, alphanumeric output and numeric output; edit masks show their pattern.

### Screen Behavior
- Input fields are underlined; protected fields cannot be typed into.
- Inputs fold to upper case except names, address lines, city and email.
- Validation runs top to bottom and left to right and stops at the first error.
- The field in error is highlighted, the cursor moves to it, and the message line shows one message.
- Without an error, the cursor rests on the first input field of the screen.
- A screen keeps the user's input after an error, so nothing has to be typed again.
- Numeric output fields are blank when no record is shown.

### Function Keys
Keys mean the same on every screen where they are active:
- Enter: process the input of the screen.
- F3: return to the main menu without changes; on the main menu, end the session.
- F4: switch between the two screens of `F07`.
- F6: the function-specific action named on row 24.
- F7 and F8: page back and forward.
- F10: confirm a checked update.
- F12: leave the confirm state, or clear the screen when no update is pending.

Any other key, including Clear and the program attention keys, keeps the input and shows `BI002E`.

### Two-Step Updates
Every update follows the same two steps:
- Enter checks the input, shows the outcome, protects the input fields and enters the confirm state.
- F10 in the confirm state applies the update; F12 leaves the confirm state and unprotects the fields.

F10 outside the confirm state shows `BI019E`.
While the night audit runs, Enter still checks the input, and F10 shows `BI004E` without updating (BR-29).
Any key other than F3, F10 and F12 in the confirm state shows `BI002E`.

### Concurrent Users
Several users work at the same time, and the night audit may run while they work:
- Every updatable record carries a change counter that each update increments (BR-28).
- F10 re-reads every record it updates, compares counters with those seen at Enter, and rechecks every rule.
- A changed counter cancels the update, shows the current data and `BI005E`, and leaves the confirm state.
- A record deleted meanwhile shows `BI010E` and clears the screen below the key fields.
- A recheck that fails, such as a room booked meanwhile, shows the rule's own message and leaves the confirm state.

### Common Messages
- `BI001E` Selection must be a number from 1 to 8.
- `BI002E` That key does nothing on this screen.
- `BI003I` Session ended. Thank you for using Big Iron Inn.
- `BI004E` The night audit is running; updates are on hold until it ends.
- `BI005E` Another user changed this data meanwhile. Review it and try again.
- `BI006E` Enter a valid calendar date as YYYY-MM-DD.
- `BI007I` Nothing was changed.
- `BI008E` Enter an amount with up to 7 digits and 2 decimals, without commas.
- `BI009E` This field must not be empty.
- `BI010E` The record no longer exists; another user removed it.
- `BI011E` Reservation number not found.
- `BI012E` Guest number not found.
- `BI013E` Room type not found.
- `BI014W` This is the first page.
- `BI015W` This is the last page.
- `BI016E` Action must be A, C, D or I.
- `BI017I` Entries checked. Press F10 to save them or F12 to change them.
- `BI018W` Press F10 to delete this record or F12 to keep it.
- `BI019E` Nothing is waiting for confirmation; press Enter first.
- `BI020E` The arrival date cannot be before the business date.
- `BI021E` The departure date must be later than the arrival date.
- `BI022E` A stay may last from 1 to 14 nights.
- `BI023E` The arrival date may be at most 365 days after the business date.
- `BI024E` Enter the number of guests as a digit from 1 to 9.
- `BI025E` Enter a number in this field.

Messages may hold values written as placeholders, such as `{{res-no}}`; each value is shown in its screen format.
Reservation, guest, room and line numbers keep their leading zeros, such as `0000031` and `006`.
Counts, such as nights, pages, floors and records, show without leading zeros.
An online message, identifier and values included, always fits the 79 columns of the message line.

---

## Domain and Data Model
The application keeps seven logical files.
Each file holds one record type with one primary key.
Every record also holds `CHANGE-COUNT`, `N(7)`, which wraps from 9999999 to 0.

### Control Record
`CONTROL` holds one record with fixed key `1`.

| Field               | Type | Meaning                                                  |
| ------------------- | ---- | -------------------------------------------------------- |
| `CTL-BUS-DATE`      | D    | Business date used by every function (BR-01).            |
| `CTL-NEXT-RESNO`    | N(7) | Next reservation number to assign (BR-30).               |
| `CTL-NEXT-GUESTNO`  | N(6) | Next guest number to assign (BR-30).                     |
| `CTL-AUDIT-STATE`   | A(1) | Blank when idle, `R` while the night audit runs (BR-29). |
| `CTL-AUDIT-PHASE`   | N(1) | Night audit restart phase, zero when idle.               |
| `CTL-AUDIT-LASTKEY` | N(7) | Last reservation committed in the current audit phase.   |
| `CHANGE-COUNT`      | N(7) | Change counter.                                          |

### Room Type
`ROOMTYPE` is keyed by `RTY-CODE`.

| Field        | Type   | Meaning                                       |
| ------------ | ------ | --------------------------------------------- |
| `RTY-CODE`   | A(3)   | Room type code, three letters `A` to `Z`.     |
| `RTY-DESC`   | A(30)  | Description.                                  |
| `RTY-BEDS`   | N(1)   | Beds, 1 to 4.                                 |
| `RTY-MAXOCC` | N(1)   | Maximum occupancy, 1 to 6, at least the beds. |
| `RTY-RATE`   | P(5,2) | Nightly base rate, 1.00 to 9999.99.           |

### Room
`ROOM` is keyed by `ROM-NUMBER` and has an access path by `ROM-TYPE` and `ROM-NUMBER`.

| Field             | Type | Meaning                                                 |
| ----------------- | ---- | ------------------------------------------------------- |
| `ROM-NUMBER`      | N(3) | Room number (BR-33).                                    |
| `ROM-TYPE`        | A(3) | Room type code; refers to `ROOMTYPE`.                   |
| `ROM-FLOOR`       | N(1) | Floor, always the first digit of the room number.       |
| `ROM-STATUS`      | A(1) | `S` in service, `O` out of service.                     |
| `ROM-HKEEP`       | A(1) | Housekeeping state: `C` clean, `D` dirty.               |
| `ROM-OCCUPIED-BY` | N(7) | Reservation of the guest in the room, zero when vacant. |

A room is vacant when `ROM-OCCUPIED-BY` is zero.

### Guest
`GUEST` is keyed by `GST-NUMBER`.

| Field         | Type  | Meaning                                        |
| ------------- | ----- | ---------------------------------------------- |
| `GST-NUMBER`  | N(6)  | Guest number.                                  |
| `GST-LAST`    | A(25) | Last name.                                     |
| `GST-FIRST`   | A(20) | First name.                                    |
| `GST-ADDR1`   | A(30) | Address line 1.                                |
| `GST-ADDR2`   | A(30) | Address line 2.                                |
| `GST-CITY`    | A(20) | City.                                          |
| `GST-POSTAL`  | A(10) | Postal code.                                   |
| `GST-COUNTRY` | A(2)  | Country code, two letters.                     |
| `GST-PHONE`   | A(16) | Phone.                                         |
| `GST-EMAIL`   | A(40) | Email address.                                 |
| `GST-LOYALTY` | A(1)  | Loyalty level: `N` none, `S` silver, `G` gold. |

The display name is `GST-LAST`, a comma, a space and `GST-FIRST`, without inner padding, cut to the field length.

### Reservation
`RESERVATION` is keyed by `RSV-NUMBER`.
Its access paths run by guest, arrival date and reservation number; by arrival date and reservation number;
and by room type and arrival date.

| Field             | Type   | Meaning                                                                 |
| ----------------- | ------ | ----------------------------------------------------------------------- |
| `RSV-NUMBER`      | N(7)   | Reservation number.                                                     |
| `RSV-GUEST`       | N(6)   | Guest number; refers to `GUEST`.                                        |
| `RSV-TYPE`        | A(3)   | Room type code; refers to `ROOMTYPE`.                                   |
| `RSV-ARRIVAL`     | D      | Arrival date.                                                           |
| `RSV-DEPART`      | D      | Departure date.                                                         |
| `RSV-GUESTS`      | N(1)   | Number of guests.                                                       |
| `RSV-STATUS`      | A(1)   | `B` booked, `I` checked in, `O` checked out, `C` canceled, `N` no-show. |
| `RSV-ROOM`        | N(3)   | Assigned room, zero before check-in; kept after check-out.              |
| `RSV-RATE`        | P(5,2) | Base rate per night, locked at booking (BR-08).                         |
| `RSV-DISC`        | N(2)   | Loyalty discount percent, locked at booking (BR-08).                    |
| `RSV-DEPOSIT`     | P(7,2) | Deposit taken at booking (BR-14).                                       |
| `RSV-POSTED-THRU` | D      | Date of the last room night on the folio, zero when none.               |
| `RSV-BOOKED-ON`   | D      | Business date of the booking.                                           |
| `RSV-NEXT-SEQ`    | N(3)   | Next folio line sequence, starting at 1.                                |
| `RSV-INVOICED`    | A(1)   | `Y` once the invoice was printed, else `N`.                             |

Status names on screens and reports are `Booked`, `Checked in`, `Checked out`, `Canceled` and `No-show`.
A reservation is open while booked or checked in, and closed otherwise.
Its folio is open while the reservation is booked or checked in.

### Folio Line
`FOLIO` is keyed by `FOL-RESNO` and `FOL-SEQ`.
Room nights, extras, fees, deposits and payments are all folio lines.

| Field        | Type   | Meaning                                                             |
| ------------ | ------ | ------------------------------------------------------------------- |
| `FOL-RESNO`  | N(7)   | Reservation number; refers to `RESERVATION`.                        |
| `FOL-SEQ`    | N(3)   | Line sequence within the reservation.                               |
| `FOL-DATE`   | D      | Posting date: the business date, or the night date for room nights. |
| `FOL-CODE`   | A(4)   | Charge code; refers to `CHARGECODE`.                                |
| `FOL-DESC`   | A(30)  | Line description.                                                   |
| `FOL-AMOUNT` | P(7,2) | Net amount; credits are negative.                                   |
| `FOL-TAX`    | P(7,2) | Tax amount (BR-11).                                                 |

Folio lines are never changed or deleted once written.

### Charge Code
`CHARGECODE` is keyed by `CHG-CODE`.
It is maintained only by the initial load.

| Field         | Type   | Meaning                                                                                    |
| ------------- | ------ | ------------------------------------------------------------------------------------------ |
| `CHG-CODE`    | A(4)   | Charge code.                                                                               |
| `CHG-DESC`    | A(30)  | Description, the default line text.                                                        |
| `CHG-KIND`    | A(1)   | `C` charge and `P` payment, both postable online; `S` system charge and `R` system credit. |
| `CHG-TAXRATE` | P(2,2) | Tax percent applied to the net amount.                                                     |

The application requires these charge codes; the seed data defines them with these values:

| Code   | Description           | Kind | Tax   | Posted by                    |
| ------ | --------------------- | ---- | ----- | ---------------------------- |
| `ROOM` | Room night            | S    | 12.00 | Night audit and check-out.   |
| `CANX` | Late cancellation fee | S    | 0.00  | Cancellation.                |
| `NOSH` | No-show fee           | S    | 0.00  | Night audit.                 |
| `DEPO` | Deposit received      | R    | 0.00  | New reservation.             |
| `CASH` | Payment in cash       | P    | 0.00  | Check-out, or folio posting. |
| `CARD` | Payment by card       | P    | 0.00  | Check-out, or folio posting. |
| `FOOD` | Restaurant            | C    | 8.00  | Folio posting.               |
| `MINI` | Minibar               | C    | 20.00 | Folio posting.               |
| `PARK` | Parking               | C    | 20.00 | Folio posting.               |

### Rate Rules
Prices use one surcharge and one discount on a locked base rate:
- A night starting on a Friday or Saturday costs 20 percent more.
- Silver guests get 5 percent off and gold guests 10 percent off, applied after the surcharge.

Two rules suffice to exercise day-of-week date arithmetic and percent arithmetic with rounding.
They need no season or rate table, so every variant stays small and its results stay easy to check by hand.

---
## Business Rules
Tests and code cite these rules by identifier.

### Dates and Stays
- BR-01: Every function takes today from `CTL-BUS-DATE`, never from the system clock.
  The seed control record or the `BJ01` parameter sets the date, and only `BJ02` advances it.
  Tests are therefore reproducible.

- BR-02: A night belongs to the date it starts.
  A stay from arrival `A` to departure `D` has the nights `A` up to the day before `D`, and `D - A` nights.

- BR-03: A stay lasts from 1 to 14 nights (`BI022E`).
- BR-04: A new or changed arrival date is not before the business date (`BI020E`) and at most 365 days after it (`BI023E`).
- BR-05: The departure date is later than the arrival date (`BI021E`).
- BR-06: The number of guests is from 1 to the maximum occupancy of the room type (`BI205E`).

### Availability
- BR-07: A booking or change succeeds only when a room of the type is free on every night of the stay.
  For room type `T` and night `n`:
  - `capacity(T)` counts rooms of type `T` with status `S`;
  - `booked(T, n)` counts other reservations of type `T` with status `B` or `I` whose stay includes night `n`;
  - `free(T, n)` is `capacity(T) - booked(T, n)`, and the stay needs `free(T, n) >= 1` for every night.

  The reservation being changed is excluded from `booked`.
  Availability counts room types, not rooms; rooms are assigned only at check-in (BR-18).

### Prices and Amounts
- BR-08: A new reservation copies the room type rate into `RSV-RATE`.
  It copies the discount of the guest's loyalty level into `RSV-DISC`: 0 for `N`, 5 for `S`, 10 for `G`.
  Both stay locked; only a room type change copies the new type's rate (BR-15).

- BR-09: The net price of night `n` comes from the base rate in three steps:
  - `surcharged` is the base rate, raised by 20 percent and rounded when `n` is a Friday or Saturday;
  - `discount` is `surcharged` times `RSV-DISC` divided by 100, rounded;
  - the night's net price is `surcharged - discount`.

- BR-10: Every computed amount rounds to cents half away from zero at its own step.
  For example, 4.475 rounds to 4.48, and -4.475 to -4.48.

- BR-11: The tax of a folio line is its net amount times the tax percent of its charge code, divided by 100, rounded.
  The rate in force at posting time applies; credits and fees carry zero tax through their codes.

- BR-12: Folio totals are sums over all lines of the folio:
  - charges: net amounts of lines with charge code kind `C` or `S`;
  - tax: tax amounts of all lines;
  - payments: net amounts of lines with kind `P` or `R`, normally negative;
  - balance: charges plus tax plus payments.

- BR-13: The stay estimate prices every night with BR-09 and BR-11 using the tax rate of `ROOM`.
  It sums the nets and the taxes separately; the estimate total is their sum.

### Reservations
- BR-14: A new reservation may take a deposit from 0.00 up to its estimate total.
  A deposit above zero is posted at once as a `DEPO` line with the negative amount.

- BR-15: Only a booked reservation can change (`BI209E`).
  The room type, dates and guests may change, and BR-03 to BR-07 are rechecked.
  An arrival date already passed may stay unchanged; BR-04 applies only when the arrival date changes.
  A new room type copies its current rate; guest, discount and deposit never change.

- BR-16: Only a booked reservation can be canceled.
  Canceling is free while the business date is at least two days before the arrival date.
  Later, a `CANX` line charges the net price of the first night (BR-09).
  The status becomes `C`, and the deposit stays on the closed folio as a credit.

- BR-17: The night audit of business date `D` turns every booked reservation with arrival on or before `D` into a no-show.
  It posts a `NOSH` line priced like the cancellation fee of BR-16, and the status becomes `N`.

- BR-18: Check-in requires status `B` and an arrival date equal to the business date.
  The assigned room must be of the reserved type, in service (`BI405E`), vacant (`BI406E`) and clean (`BI407E`).
  The proposed room is the lowest-numbered room meeting all three conditions.
  Check-in sets status `I`, `RSV-ROOM`, and `ROM-OCCUPIED-BY`.

- BR-19: A room night is a `ROOM` line dated with the night.
  Its text is `Room nnn night YYYY-MM-DD`, its amount comes from BR-09, and its tax from BR-11.
  The night audit of business date `D` posts night `D` for every checked-in reservation with `D` before its departure.
  It skips a night on or before `RSV-POSTED-THRU`, and moves `RSV-POSTED-THRU` to `D` after posting.

- BR-20: Check-out requires status `I`, and works on any business date from the arrival date on.
  - Let `end` be the earlier of the business date and the departure date, but at least the day after arrival.
  - Check-out posts every night after `RSV-POSTED-THRU` and before `end`, so each stay pays at least one night.
  - An early check-out moves the departure date to `end`; a late one leaves it and charges no extra night.
  - The guest pays exactly the balance, recorded as a `CASH` or `CARD` line with the negated amount.
  - A negative balance is a refund, so its payment line is positive.
  - Check-out sets status `O`, clears `ROM-OCCUPIED-BY`, and sets the room dirty.

- BR-21: A closed folio accepts no further lines.
- BR-22: Online postings need status `I` and a charge code of kind `C` or `P`.
  The amount is from 0.01 to 9999.99; payment lines store it negated.

### Master Data
- BR-23: A guest with an open reservation cannot be deleted (`BI613E`).
  A guest with only closed reservations cannot be deleted either, so stay history stays complete (`BI614E`).

- BR-24: An occupied room cannot go out of service, change type, or be deleted (`BI707E`).
  A room cannot go out of service or leave its type when that would overbook it.
  The check tests `booked(T, n) <= capacity(T)` after the change, for every night `n` from the business date on.

- BR-25: A room named in any reservation as `RSV-ROOM` cannot be deleted (`BI709E`).
- BR-26: A room type with rooms or reservations cannot be deleted (`BI714E`).
  Its maximum occupancy cannot drop below the guests of a booked reservation of that type (`BI723E`).
  A rate change applies only to later bookings and type changes.

### Processing
- BR-27: All updates of one user action succeed together or not at all.
  The same holds for each commit interval of a batch job.
  The update list of every action appears with its function.

- BR-28: Every update re-reads its records and checks their change counters (see Concurrent Users).
- BR-29: While `CTL-AUDIT-STATE` is `R`, online updates are refused with `BI004E`; inquiries still work.
- BR-30: New reservation and guest numbers come from the control record.
  The number is incremented in the same unit of work, and numbers are never reused.

- BR-31: The housekeeping sweep visits every room in scope in room number order:
  - an out-of-service room stays unchanged and counts as skipped;
  - an occupied clean room becomes dirty and counts as to service;
  - a vacant dirty room becomes clean and counts as cleaned;
  - any other room stays unchanged.

- BR-32: The sweep commits after each floor; a floor processed is never processed twice in one run.

### Room Numbers
- BR-33: A room number has three digits.
  The first digit, 1 to 9, is the floor; the last two, 01 to 99, number the room on its floor.

---
## Online Functions
The online part has a main menu and eight functions.
A session starts on the main menu, and every function returns to it with F3.
Users are not identified; signing on and security belong to the platform, not to this application.

### F00 Main Menu
Purpose: select a function or end the session.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI00A  BIG IRON INN  MAIN MENU                                 Date: 9999-99-99
02
03
04          Type the number of a function and press Enter.
05
06            1  Room availability
07            2  Reservations: new, change, cancel, inquire
08            3  Reservation list
09            4  Check-in
10            5  Folio and check-out
11            6  Guest maintenance
12            7  Rooms and room types
13            8  Housekeeping sweep
14
15
16          Selection . . .  : _
17
18
19
20
21
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Select  F3=End session
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `MENU-SEL` (16,29,1, input): Function number, `1` to `8`.

Keys: Enter selects the function in `MENU-SEL`; F3 ends the session.

Processing:
- Enter with `1` to `8` shows the first screen of `F01` to `F08` with empty input fields.
- Enter with any other value shows `BI001E`.
- F3 clears the terminal and shows `BI003I` alone at row 1, column 1.

### F01 Room Availability
Purpose: show which room types are free for a date range, and start a booking from the result.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI01A  BIG IRON INN  ROOM AVAILABILITY                         Date: 9999-99-99
02
03
04  Arrival date  .  : __________         Departure date   : __________
05  Guests  . . . .  : _                  Nights  . . . .  : 99
06
07  S Type Description                    Beds Max      Rate  Free  Stay total
08  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
09  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
10  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
11  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
12  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
13  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
14  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
15  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
16  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
17  _ XXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  9    9  ZZ,ZZ9.99  ZZ9   ZZZ,ZZ9.99
18
19
20
21
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Search  F3=Menu  F6=Book selected type  F12=Clear
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `AV-ARRIVAL` (4,21,10, input): Arrival date, `YYYY-MM-DD`, required.
- `AV-DEPART` (4,59,10, input): Departure date, `YYYY-MM-DD`, required.
- `AV-GUESTS` (5,21,1, input): Optional number of guests `1` to `9`; hides room types that take fewer.
- `AV-NIGHTS` (5,59,2, output): Number of nights of the stay.
- `AV-SEL` (8-17,2,1, input): Selection: `S` picks the line for F6.
- `AV-TYPE` (8-17,4,3, output): Room type code.
- `AV-DESC` (8-17,9,30, output): Room type description.
- `AV-BEDS` (8-17,41,1, output): Beds.
- `AV-MAXOCC` (8-17,46,1, output): Maximum occupancy.
- `AV-RATE` (8-17,49,9, output): Nightly rate, edited `ZZ,ZZ9.99`.
- `AV-FREE` (8-17,60,3, output): Rooms free on every night of the stay, edited `ZZ9`.
- `AV-TOTAL` (8-17,66,10, output): Stay total including tax without loyalty discount (BR-13), edited `ZZZ,ZZ9.99`; blank when `AV-FREE` is zero.

Processing:
- Enter validates `AV-ARRIVAL` (`BI009E`, `BI006E`, BR-04), `AV-DEPART` (`BI009E`, `BI006E`, BR-05, BR-03) and `AV-GUESTS` (`BI024E`).
- It lists every room type in code order whose maximum occupancy is at least `AV-GUESTS`.
- `AV-FREE` is the lowest `free(T, n)` over the nights of the stay, never below zero (BR-07).
- `AV-TOTAL` is the BR-13 estimate total with zero discount, shown only when `AV-FREE` is above zero.
- With at least one free type, the message is `BI101I`; otherwise it is `BI102W`.
- More than ten matching room types are cut to the first ten.
- F6 needs exactly one line with `S` (`BI103E`, `BI104E`) and a free count above zero (`BI105E`).
- F6 then shows `BI02A` with action `N`, the selected type, both dates and `AV-GUESTS` filled in, and `BI106I`.
- F12 clears the screen.

Updates: none.

Messages:
- `BI101I` Free rooms for {{nights}} nights shown. Mark a type with S and press F6 to book.
- `BI102W` No room type has a free room on every night of these dates.
- `BI103E` Mark exactly one room type with S before pressing F6.
- `BI104E` Only S is allowed in the selection column.
- `BI105E` The selected room type has no free room for these dates.
- `BI106I` Enter the guest number and any deposit, then press Enter.

Rules: BR-01 to BR-05, BR-07, BR-09, BR-10, BR-13.

### F02 Reservation
Purpose: create, change, cancel or show one reservation.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI02A  BIG IRON INN  RESERVATION                               Date: 9999-99-99
02
03
04  Action  . . . .  : _   N=New  C=Change  X=Cancel  I=Inquire
05  Reservation no.  : _______
06
07  Guest number  .  : ______   XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
08  Loyalty level .  : XXXXXX
09  Room type . . .  : ___      XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
10  Arrival date  .  : __________         Departure date   : __________
11  Guests  . . . .  : _                  Nights  . . . .  : 99
12  Deposit . . . .  : __________
13
14  Status  . . . .  : XXXXXXXXXXX        Assigned room .  : 999
15  Rate per night   : ZZ,ZZ9.99          Discount  . . .  : Z9%
16  Estimated stay   : ZZZ,ZZ9.99         Of which tax  .  : ZZZ,ZZ9.99
17  Folio balance .  : -ZZZ,ZZ9.99
18
19
20
21
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Check  F3=Menu  F10=Confirm  F12=Back
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `RS-ACTION` (4,21,1, input): `N` new, `C` change, `X` cancel, `I` inquire.
- `RS-RESNO` (5,21,7, input and output): Reservation number; required for `C`, `X` and `I`, assigned for `N`.
- `RS-GUESTNO` (7,21,6, input and output): Guest number; input for `N` only.
- `RS-GNAME` (7,30,46, output): Guest name as `Last, First`.
- `RS-LOYALTY` (8,21,6, output): `None`, `Silver` or `Gold`.
- `RS-TYPE` (9,21,3, input and output): Room type code; input for `N` and `C`.
- `RS-TDESC` (9,30,30, output): Room type description.
- `RS-ARRIVAL` (10,21,10, input and output): Arrival date; input for `N` and `C`.
- `RS-DEPART` (10,59,10, input and output): Departure date; input for `N` and `C`.
- `RS-GUESTS` (11,21,1, input and output): Number of guests; input for `N` and `C`.
- `RS-NIGHTS` (11,59,2, output): Nights of the stay.
- `RS-DEPOSIT` (12,21,10, input and output): Deposit amount; input for `N` only, optional, default zero.
- `RS-STATUS` (14,21,11, output): Status name: `Booked`, `Checked in`, `Checked out`, `Canceled` or `No-show`.
- `RS-ROOM` (14,59,3, output): Assigned room, blank before check-in.
- `RS-RATE` (15,21,9, output): Locked base rate, edited `ZZ,ZZ9.99`.
- `RS-DISC` (15,59,3, output): Loyalty discount percent, edited `Z9%`.
- `RS-ESTIMATE` (16,21,10, output): Stay total including tax (R-01), edited `ZZZ,ZZ9.99`.
- `RS-ESTTAX` (16,59,10, output): Tax part of the stay total, edited `ZZZ,ZZ9.99`.
- `RS-BALANCE` (17,21,11, output): Current folio balance, edited `-ZZZ,ZZ9.99`.

Processing by action:
- Any action other than `N`, `C`, `X` and `I` shows `BI201E`.

- `I`: Enter reads `RS-RESNO` (`BI009E`, `BI011E`) and shows the reservation with `BI216I`.
  The estimate fields show the BR-13 estimate of the current stay with the locked rate and discount.

- `N`: Enter validates in screen order:
  - `RS-GUESTNO` required (`BI009E`) and on file (`BI012E`);
  - `RS-TYPE` required (`BI009E`) and on file (`BI013E`);
  - dates as in `F01`, then `RS-GUESTS` required, a digit (`BI024E`), and within occupancy (BR-06);
  - availability (BR-07, `BI206E`);
  - `RS-DEPOSIT` as an amount (`BI008E`) not above the estimate (`BI215E`).

  With no error it fills the output fields, enters the confirm state and shows `BI207I`.
  F10 rechecks, assigns the number, writes the reservation and shows `BI208I` with all fields protected.

- `C`: the first Enter reads `RS-RESNO` and requires status `B` (`BI209E`).
  It unprotects `RS-TYPE`, the dates and `RS-GUESTS`, and shows `BI217I`.
  The next Enter validates like `N`, needs at least one changed field (`BI218E`), and shows `BI210I` in the confirm state.
  F10 rechecks, writes the change and shows `BI211I`.

- `X`: Enter reads `RS-RESNO`, requires status `B` (`BI209E`) and enters the confirm state.
  It shows `BI212I` when canceling is free, else `BI213W` with the fee (BR-16).
  F10 rechecks, cancels and shows `BI214I` with the resulting folio balance.

- A changed `RS-RESNO` or `RS-ACTION` restarts the action as if typed on an empty screen.
- F12 in the confirm state unprotects the fields; otherwise F12 clears the screen.
- F12 on a screen reached from `BI03A` returns to that list page instead.

Updates:
- New: control record numbers, the reservation, and a `DEPO` folio line when the deposit is above zero.
- Change: the reservation.
- Cancel: the reservation, and a `CANX` folio line when a fee applies.

Concurrency: F10 of `N` and `C` repeats the availability check of BR-07 under the update.
A room type sold out meanwhile shows `BI206E`, and the new free count shows in `BI01A` on the next search.

Messages:
- `BI201E` Action must be N, C, X or I.
- `BI205E` Room type {{type}} takes at most {{max}} guests.
- `BI206E` No room of this type is free on every night of the stay.
- `BI207I` Booking checked. Press F10 to confirm it or F12 to change the entries.
- `BI208I` Reservation {{res-no}} is booked; estimated stay total {{amount}}.
- `BI209E` Only booked reservations change or cancel; this one is {{status}}.
- `BI210I` Change checked. Press F10 to save it or F12 to change the entries.
- `BI211I` Reservation {{res-no}} is changed.
- `BI212I` Canceling is free of charge. Press F10 to cancel the reservation.
- `BI213W` A late fee of {{amount}} applies. Press F10 to cancel anyway.
- `BI214I` Reservation {{res-no}} is canceled; the folio balance is {{amount}}.
- `BI215E` The deposit cannot exceed the estimated stay total of {{amount}}.
- `BI216I` Reservation shown.
- `BI217I` Change the room type, dates or guests, then press Enter.
- `BI218E` Nothing was changed; change a field or press F12.

Rules: BR-01 to BR-10, BR-13 to BR-16, BR-21, BR-27 to BR-30.

### F03 Reservation List
Purpose: list the reservations of one guest or one arrival date, and open one of them.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI03A  BIG IRON INN  RESERVATION LIST                          Date: 9999-99-99
02
03
04  Guest number  .  : ______   XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
05  Arrival date  .  : __________         Status filter .  : _
06
07  S Res no  Guest                  Type Arrival    Departure  G Room Status
08  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
09  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
10  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
11  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
12  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
13  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
14  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
15  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
16  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
17  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
18  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
19  _ 9999999 XXXXXXXXXXXXXXXXXXXXXX XXX  9999-99-99 9999-99-99 9 999  XXXXXXXXXXX
20
21  XXXXXXXX                                                  XXXXXXXXXXXXXXXXXXXX
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=List  F3=Menu  F7=Back  F8=Forward  F12=Clear
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `RL-GUESTNO` (4,21,6, input): Guest number; enter this or `RL-ARRIVAL`.
- `RL-GNAME` (4,30,46, output): Guest name when listing by guest.
- `RL-ARRIVAL` (5,21,10, input): Arrival date; enter this or `RL-GUESTNO`.
- `RL-STATUS` (5,59,1, input): Blank for all, or `B`, `I`, `O`, `C`, `N`.
- `RL-SEL` (8-19,2,1, input): Selection: `S` shows the reservation in BI02A.
- `RL-RESNO` (8-19,4,7, output): Reservation number.
- `RL-NAME` (8-19,12,22, output): Guest name `Last, First`, cut to 22 characters.
- `RL-TYPE` (8-19,35,3, output): Room type.
- `RL-ARR` (8-19,40,10, output): Arrival date.
- `RL-DEP` (8-19,51,10, output): Departure date.
- `RL-GUESTS` (8-19,62,1, output): Guests.
- `RL-ROOM` (8-19,64,3, output): Assigned room or blank.
- `RL-STAT` (8-19,69,11, output): Status name.
- `RL-PAGE` (21,2,8, output): Page number as `Page nnn`.
- `RL-MORE` (21,60,20, output): `More: F7 F8`, `More: F7`, `More: F8` or blank.

Processing:
- Enter needs exactly one of `RL-GUESTNO` and `RL-ARRIVAL` (`BI301E`).
- `RL-GUESTNO` must be on file (`BI012E`); `RL-ARRIVAL` must be a valid date (`BI006E`).
- `RL-STATUS` must be blank or a status code (`BI302E`).
- A guest list runs by arrival date, then reservation number; a date list runs by reservation number.
- Enter shows page 1 with `BI304I`, or `BI303W` when nothing matches.
- F8 and F7 move one page of 12 lines; past the ends they show `BI015W` and `BI014W`.
- Pages read current data; a page lists the rows that follow or precede the edge keys of the page shown.
- One line marked `S` shows `BI02A` with action `I` for that reservation (`BI305E`, `BI306E`).
- A selected reservation opens with its current data, even when it no longer matches the selection.
- F12 clears the screen.

Updates: none.

Messages:
- `BI301E` Enter a guest number or an arrival date, but not both.
- `BI302E` Status filter must be blank, B, I, O, C or N.
- `BI303W` No reservation matches the selection.
- `BI304I` Page {{page}} shown. Enter S beside a line to see the reservation.
- `BI305E` Mark only one line with S.
- `BI306E` Only S is allowed in the selection column.

Rules: BR-01.

### F04 Check-In
Purpose: assign a room to a guest arriving today and mark the guest as checked in.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI04A  BIG IRON INN  CHECK-IN                                  Date: 9999-99-99
02
03
04  Reservation no.  : _______
05
06  Guest . . . . .  : XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
07  Room type . . .  : XXX      XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
08  Arrival date  .  : 9999-99-99         Departure date   : 9999-99-99
09  Guests  . . . .  : 9                  Nights  . . . .  : 99
10  Status  . . . .  : XXXXXXXXXXX
11
12  Room number . .  : ___
13
14  Clean free rooms of this type:
15  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
16
17
18
19
20
21
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Display  F3=Menu  F10=Check in  F12=Clear
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `CI-RESNO` (4,21,7, input): Reservation number, required.
- `CI-GNAME` (6,21,46, output): Guest name `Last, First`.
- `CI-TYPE` (7,21,3, output): Room type code.
- `CI-TDESC` (7,30,30, output): Room type description.
- `CI-ARRIVAL` (8,21,10, output): Arrival date.
- `CI-DEPART` (8,59,10, output): Departure date.
- `CI-GUESTS` (9,21,1, output): Guests.
- `CI-NIGHTS` (9,59,2, output): Nights.
- `CI-STATUS` (10,21,11, output): Status name.
- `CI-ROOM` (12,21,3, input and output): Room to assign; proposed by the program, may be overtyped.
- `CI-FREE` (15,2,79, output): Up to 19 room numbers in ascending order, each followed by one space; `+` at the end when more exist.

Processing:
- The first Enter reads `CI-RESNO` (`BI009E`, `BI011E`), requires status `B` (`BI401E`) and arrival today (`BI402E`).
- It lists the clean free rooms of the type in `CI-FREE` and proposes the first one in `CI-ROOM` (BR-18).
- Without such a room it shows `BI408W` and leaves `CI-ROOM` blank.
- Otherwise it enters the confirm state, with `CI-ROOM` still open for overtyping, and shows `BI409I`.

- Enter in the confirm state with a new `CI-ROOM` checks the room again.
  It runs `BI403E`, `BI404E`, `BI405E`, `BI406E` and `BI407E` in this order.

- F10 rechecks reservation and room and checks in with `BI410I`.
- A room taken meanwhile shows `BI406E` with a refreshed `CI-FREE` and a new proposal.

Updates: the reservation and the room.

Messages:
- `BI401E` Only a booked reservation can be checked in; this one is {{status}}.
- `BI402E` Check-in is possible only on the arrival date, {{date}}.
- `BI403E` Room {{room}} does not exist.
- `BI404E` Room {{room}} is not of room type {{type}}.
- `BI405E` Room {{room}} is out of service.
- `BI406E` Room {{room}} is occupied.
- `BI407E` Room {{room}} has not been cleaned yet.
- `BI408W` No clean free room of this type yet; try again after housekeeping.
- `BI409I` Check the reservation and room, then press F10 to check in.
- `BI410I` The guest is checked in to room {{room}}.

Rules: BR-01, BR-18, BR-27 to BR-29.

### F05 Folio and Check-Out
Purpose: show the folio of a stay, post extras and payments, and check the guest out.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI05A  BIG IRON INN  FOLIO AND CHECK-OUT                       Date: 9999-99-99
02
03
04  Reservation no.  : _______            Room  . . . . .  : 999
05  Guest . . . . .  : XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
06  Arrival date  .  : 9999-99-99         Departure date   : 9999-99-99
07  Status  . . . .  : XXXXXXXXXXX        Nights posted .  : 99
08
09  Seq  Date       Code  Description                         Amount         Tax
10  999  9999-99-99 XXXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  -ZZZ,ZZ9.99  -ZZZ,ZZ9.99
11  999  9999-99-99 XXXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  -ZZZ,ZZ9.99  -ZZZ,ZZ9.99
12  999  9999-99-99 XXXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  -ZZZ,ZZ9.99  -ZZZ,ZZ9.99
13  999  9999-99-99 XXXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  -ZZZ,ZZ9.99  -ZZZ,ZZ9.99
14  999  9999-99-99 XXXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  -ZZZ,ZZ9.99  -ZZZ,ZZ9.99
15  999  9999-99-99 XXXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  -ZZZ,ZZ9.99  -ZZZ,ZZ9.99
16  999  9999-99-99 XXXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  -ZZZ,ZZ9.99  -ZZZ,ZZ9.99
17  999  9999-99-99 XXXX  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  -ZZZ,ZZ9.99  -ZZZ,ZZ9.99
18  Charges . . . .  : -Z,ZZZ,ZZ9.99      Tax . . . . . .  : -Z,ZZZ,ZZ9.99
19  Payments  . . .  : -Z,ZZZ,ZZ9.99      Balance . . . .  : -Z,ZZZ,ZZ9.99
20
21  Post charge code : ____  Amount: __________  Text: ____________________________
22  Pay method  . .  : __    Amount: ___________
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Display  F3=Menu  F6=Post  F7=Back  F8=Fwd  F10=Check out  F12=Clear
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `FO-RESNO` (4,21,7, input): Reservation number, required.
- `FO-ROOM` (4,59,3, output): Assigned room.
- `FO-GNAME` (5,21,46, output): Guest name `Last, First`.
- `FO-ARRIVAL` (6,21,10, output): Arrival date.
- `FO-DEPART` (6,59,10, output): Departure date.
- `FO-STATUS` (7,21,11, output): Status name.
- `FO-POSTED` (7,59,2, output): Room nights already on the folio.
- `FO-SEQ` (10-17,2,3, output): Line sequence.
- `FO-DATE` (10-17,7,10, output): Posting date.
- `FO-CODE` (10-17,18,4, output): Charge code.
- `FO-DESC` (10-17,24,30, output): Line description.
- `FO-AMOUNT` (10-17,56,11, output): Net amount, edited `-ZZZ,ZZ9.99`.
- `FO-TAX` (10-17,69,11, output): Tax amount, edited `-ZZZ,ZZ9.99`.
- `FO-CHARGES` (18,21,13, output): Sum of net amounts of charge lines, edited `-Z,ZZZ,ZZ9.99`.
- `FO-TAXTOT` (18,59,13, output): Sum of tax amounts, same editing.
- `FO-PAYMENTS` (19,21,13, output): Sum of payment and deposit lines, shown negative, same editing.
- `FO-BALANCE` (19,59,13, output): Charges plus tax plus payments, same editing.
- `FO-PCODE` (21,21,4, input): Charge code to post with F6.
- `FO-PAMOUNT` (21,35,10, input): Amount to post with F6.
- `FO-PTEXT` (21,53,28, input): Optional line text; default is the charge code description.
- `FO-PAYMETH` (22,21,2, input): `CA` cash or `CC` card, for check-out.
- `FO-PAYAMT` (22,35,11, input): Payment amount for check-out; a leading minus marks a refund.

Processing:
- Enter reads `FO-RESNO` (`BI009E`, `BI011E`) and shows the first folio page and totals with `BI510I`.
- Any reservation status may be shown; lines appear in sequence order, eight per page, with F7 and F8.

- F6 posts one line for a checked-in guest (`BI501E`).
  It validates `FO-PCODE` (`BI009E`, `BI502E`, `BI503E`), then `FO-PAMOUNT` (`BI008E`, `BI504E`).
  It then enters the confirm state with `BI511I`, and F10 posts the line with `BI505I`.

- F10 outside the confirm state starts check-out and requires status `I` (`BI512E`).
  It shows the nights still to post and the balance due after them with `BI506I`.
  It then enters a confirm state in which only `FO-PAYMETH` and `FO-PAYAMT` are open.

- F10 in the check-out confirm state completes check-out with `BI509I`.
  It first checks the payment method, unless the balance due is zero (`BI507E`).
  It then checks that the payment amount equals the balance due exactly (`BI508E`).

- After check-out the screen shows the closed folio, including the room nights and the payment line.
- A charge posted by another user between both F10 presses changes the counter of the reservation.
  The check-out then stops with `BI005E` and shows the new balance.

Updates:
- Posting: the folio line, and the reservation for `RSV-NEXT-SEQ`.
- Check-out: the room night lines, the payment line, the reservation and the room.

Messages:
- `BI501E` Lines can be posted only while the guest is checked in.
- `BI502E` Charge code not found.
- `BI503E` Charge code {{code}} is posted by the system only.
- `BI504E` The amount must be from 0.01 to 9999.99.
- `BI505I` Line {{seq}} is posted; the balance is now {{amount}}.
- `BI506I` Adds {{nights}} nights; due {{amount}}. Enter the payment and press F10.
- `BI507E` Payment method must be CA for cash or CC for card.
- `BI508E` The payment must equal the balance due of {{amount}}.
- `BI509I` The guest left room {{room}}; the folio is closed with a zero balance.
- `BI510I` Folio shown; the balance is {{amount}}.
- `BI511I` Posting checked. Press F10 to post it or F12 to change it.
- `BI512E` Only a checked-in guest can be checked out.

Rules: BR-09 to BR-12, BR-19 to BR-22, BR-27 to BR-29.

### F06 Guest Maintenance
Purpose: add, change, delete or show a guest.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI06A  BIG IRON INN  GUEST MAINTENANCE                         Date: 9999-99-99
02
03
04  Action  . . . .  : _   A=Add  C=Change  D=Delete  I=Inquire
05  Guest number  .  : ______
06
07  Last name . . .  : _________________________
08  First name  . .  : ____________________
09  Address line 1   : ______________________________
10  Address line 2   : ______________________________
11  City  . . . . .  : ____________________    Postal code . .  : __________
12  Country . . . .  : __
13  Phone . . . . .  : ________________
14  Email . . . . .  : ________________________________________
15  Loyalty level .  : _   N=None  S=Silver  G=Gold
16
17  Open bookings .  : ZZ9                Total bookings   : ZZ9
18
19
20
21
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Check  F3=Menu  F10=Confirm  F12=Back
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `GM-ACTION` (4,21,1, input): `A` add, `C` change, `D` delete, `I` inquire.
- `GM-GUESTNO` (5,21,6, input and output): Guest number; required for `C`, `D` and `I`, assigned for `A`.
- `GM-LAST` (7,21,25, input and output): Required; first character a letter.
- `GM-FIRST` (8,21,20, input and output): Required.
- `GM-ADDR1` (9,21,30, input and output): Required.
- `GM-ADDR2` (10,21,30, input and output): Optional.
- `GM-CITY` (11,21,20, input and output): Required.
- `GM-POSTAL` (11,64,10, input and output): Required.
- `GM-COUNTRY` (12,21,2, input and output): Required; two letters `A` to `Z`.
- `GM-PHONE` (13,21,16, input and output): Optional; digits, spaces and `+ - ( )`.
- `GM-EMAIL` (14,21,40, input and output): Optional; `name@domain.tld` form.
- `GM-LOYALTY` (15,21,1, input and output): `N`, `S` or `G`; default `N`.
- `GM-OPEN` (17,21,3, output): Reservations booked or checked in, edited `ZZ9`.
- `GM-TOTAL` (17,59,3, output): All reservations of the guest, edited `ZZ9`.

Processing:
- Actions other than `A`, `C`, `D` and `I` show `BI016E`.
- `I`, `C` and `D` read `GM-GUESTNO` (`BI009E`, `BI012E`) and show the guest with `BI615I`.
- `C` then unprotects the guest fields; the next Enter validates them.
- `A` validates the guest fields at once and protects `GM-GUESTNO`.

- Validation in screen order:
  - names, address line 1, city and postal code are required (`BI009E`);
  - the last name starts with a letter (`BI603E`);
  - the country has two letters (`BI604E`);
  - the phone uses allowed characters only (`BI605E`);
  - the email has one `@`, a point after it, no spaces, and no point at either end of the domain (`BI606E`);
  - the loyalty level is `N`, `S` or `G`, and blank means `N` (`BI607E`).

- A valid `A` or `C` enters the confirm state with `BI017I`; F10 saves with `BI609I` or `BI610I`.
- `D` checks BR-23 (`BI613E`, `BI614E`), then enters the confirm state with `BI018W`; F10 deletes with `BI612I`.
- A loyalty change affects only later bookings (BR-08).

Updates: the guest; for `A` also the control record.

Messages:
- `BI603E` The last name must start with a letter.
- `BI604E` Country must be a two-letter code such as US or NL.
- `BI605E` Phone may hold only digits, spaces and the characters + - ( ).
- `BI606E` Email must look like name@domain.tld, without spaces.
- `BI607E` Loyalty level must be N, S or G.
- `BI609I` Guest {{guest-no}} is added.
- `BI610I` Guest {{guest-no}} is changed.
- `BI612I` Guest {{guest-no}} is deleted.
- `BI613E` The guest has open reservations and cannot be deleted.
- `BI614E` The guest has stay history and cannot be deleted.
- `BI615I` Guest shown.

Rules: BR-08, BR-23, BR-27 to BR-30.

### F07 Rooms and Room Types
Purpose: maintain rooms on `BI07A` and room types on `BI07B`; F4 switches between both screens.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI07A  BIG IRON INN  ROOM MAINTENANCE                          Date: 9999-99-99
02
03
04  Action  . . . .  : _   A=Add  C=Change  D=Delete  I=Inquire
05  Room number . .  : ___
06
07  Room type . . .  : ___      XXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
08  Floor . . . . .  : 9
09  Status  . . . .  : _   S=In service  O=Out of service
10  Housekeeping  .  : _   C=Clean  D=Dirty
11  Occupied by . .  : 9999999
12
13
14
15
16
17
18
19
20
21
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Check  F3=Menu  F4=Room types  F10=Confirm  F12=Back
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `RM-ACTION` (4,21,1, input): `A` add, `C` change, `D` delete, `I` inquire.
- `RM-ROOMNO` (5,21,3, input): Room number, required.
- `RM-TYPE` (7,21,3, input and output): Room type code; required for `A`.
- `RM-TDESC` (7,30,30, output): Room type description.
- `RM-FLOOR` (8,21,1, output): Floor, the first digit of the room number.
- `RM-STATUS` (9,21,1, input and output): `S` in service or `O` out of service; default `S`.
- `RM-HKEEP` (10,21,1, input and output): `C` clean or `D` dirty; default `C`.
- `RM-OCCUP` (11,21,7, output): Reservation number of the guest in the room, or blank.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI07B  BIG IRON INN  ROOM TYPE MAINTENANCE                     Date: 9999-99-99
02
03
04  Action  . . . .  : _   A=Add  C=Change  D=Delete  I=Inquire
05  Room type . . .  : ___
06
07  Description . .  : ______________________________
08  Beds  . . . . .  : _
09  Max occupancy .  : _
10  Nightly rate  .  : _________
11
12  Rooms . . . . .  : ZZ9                In service  . .  : ZZ9
13
14
15
16
17
18
19
20
21
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Check  F3=Menu  F4=Rooms  F10=Confirm  F12=Back
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `RT-ACTION` (4,21,1, input): `A` add, `C` change, `D` delete, `I` inquire.
- `RT-CODE` (5,21,3, input): Room type code, required.
- `RT-DESC` (7,21,30, input and output): Required.
- `RT-BEDS` (8,21,1, input and output): `1` to `4`.
- `RT-MAXOCC` (9,21,1, input and output): `1` to `6`, not less than beds.
- `RT-RATE` (10,21,9, input and output): `1.00` to `9999.99`.
- `RT-ROOMS` (12,21,3, output): Rooms of this type, edited `ZZ9`.
- `RT-INSERV` (12,59,3, output): Rooms of this type in service, edited `ZZ9`.

Processing on `BI07A`:
- Actions other than `A`, `C`, `D` and `I` show `BI016E`.
- `RM-ROOMNO` follows BR-33 (`BI009E`, `BI702E`); it must exist (`BI704E`), except for `A` (`BI703E`).
- `RM-TYPE` must be on file (`BI013E`); `RM-STATUS` is `S` or `O` (`BI705E`); `RM-HKEEP` is `C` or `D` (`BI706E`).
- `RM-FLOOR` is always derived from the room number.
- `C` reads the room and checks the typed changes in the same Enter; blank input fields keep their values.
- `C` checks BR-24 when the status turns to `O` or the type changes (`BI707E`, `BI708E`).
- `D` checks BR-24 and BR-25 (`BI707E`, `BI709E`).
- Valid input enters the confirm state with `BI017I` or `BI018W`; F10 saves with `BI715I`, `BI716I` or `BI717I`.

Processing on `BI07B`:
- `RT-CODE` has three letters (`BI710E`); it must exist (`BI013E`), except for `A` (`BI711E`).
- `RT-DESC` is required (`BI009E`); `RT-BEDS` and `RT-MAXOCC` are digits in range (`BI025E`, `BI712E`).
- `RT-RATE` is an amount in range (`BI008E`, `BI713E`).
- `C` works like `C` on `BI07A`, reading the room type and checking the typed changes in one Enter.
- `C` checks BR-26 for a lower maximum occupancy (`BI723E`); `D` checks BR-26 (`BI714E`).
- Valid input enters the confirm state; F10 saves with `BI718I`, `BI719I` or `BI720I`.

Updates: the room, or the room type.

Messages:
- `BI702E` Room number needs 3 digits: floor 1 to 9, then room 01 to 99.
- `BI703E` Room {{room}} already exists.
- `BI704E` Room not found.
- `BI705E` Status must be S for in service or O for out of service.
- `BI706E` Housekeeping state must be C for clean or D for dirty.
- `BI707E` Room {{room}} is occupied; no service change, retype or delete now.
- `BI708E` This change would overbook room type {{type}} on {{date}}.
- `BI709E` Room {{room}} appears in reservations and cannot be deleted.
- `BI710E` Room type code must be three letters from A to Z.
- `BI711E` Room type {{type}} already exists.
- `BI712E` Beds must be from 1 to 4, and maximum occupancy from the beds up to 6.
- `BI713E` Nightly rate must be from 1.00 to 9999.99.
- `BI714E` Room type {{type}} has rooms or reservations; it cannot be deleted.
- `BI715I` Room {{room}} is added.
- `BI716I` Room {{room}} is changed.
- `BI717I` Room {{room}} is deleted.
- `BI718I` Room type {{type}} is added.
- `BI719I` Room type {{type}} is changed; a new rate applies to later bookings.
- `BI720I` Room type {{type}} is deleted.
- `BI723E` A booked reservation of this type has more guests than the new maximum.

`BI708E` names the first overbooked night.

Rules: BR-07, BR-24 to BR-29, BR-33.

### F08 Housekeeping Sweep
Purpose: record the end of a housekeeping round, floor by floor, with visible progress.
It is the long-running online function of the application.

```text
            1         2         3         4         5         6         7         8
   12345678901234567890123456789012345678901234567890123456789012345678901234567890
01  BI08A  BIG IRON INN  HOUSEKEEPING SWEEP                        Date: 9999-99-99
02
03
04  Scope . . . . .  : _   A=All floors  1-9=One floor
05
06  Floor  Rooms  Cleaned  To service  Out of service  State
07    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
08    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
09    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
10    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
11    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
12    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
13    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
14    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
15    9     ZZ9     ZZ9        ZZ9           ZZ9           XXXXXXXXXXX
16
17  Total   ZZ9     ZZ9        ZZ9           ZZ9
18
19  Progress  . . .  : XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX  ZZ9%
20
21
22
23  XXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXXX
24  Enter=Start  F3=Menu
```

Fields, as row, column and length; `_` marks input, `X` and `9` mark output:
- `HS-SCOPE` (4,21,1, input): `A` all floors, or a floor digit `1` to `9`.
- `HS-FLOOR` (7-15,4,1, output): Floor digit; one line per floor that has rooms.
- `HS-ROOMS` (7-15,10,3, output): Rooms on the floor, edited `ZZ9`.
- `HS-CLEANED` (7-15,18,3, output): Rooms set from dirty to clean, edited `ZZ9`.
- `HS-SERVICE` (7-15,29,3, output): Occupied rooms set to dirty, edited `ZZ9`.
- `HS-SKIPPED` (7-15,43,3, output): Out-of-service rooms left unchanged, edited `ZZ9`.
- `HS-STATE` (7-15,57,11, output): `Waiting`, `In progress` or `Done`.
- `HS-TROOMS` (17,10,3, output): Total rooms in scope.
- `HS-TCLEANED` (17,18,3, output): Total cleaned.
- `HS-TSERVICE` (17,29,3, output): Total set to dirty.
- `HS-TSKIPPED` (17,43,3, output): Total out of service.
- `HS-BAR` (19,21,50, output): One `#` per 2 percent of rooms processed, the rest `.`.
- `HS-PCT` (19,73,4, output): Percent of rooms processed, edited `ZZ9%`.

Processing:
- Enter validates `HS-SCOPE` (`BI009E`, `BI801E`), and a single floor must have rooms (`BI802E`).
- It shows one line per floor in scope, in floor order, each in state `Waiting`, and starts the run.
- The run processes one floor per step and applies BR-31 to its rooms.
- Before a step, its floor shows `In progress`; after the step it shows `Done` with its counts.
- Each step updates the totals, the progress bar and percent, and shows `BI803I`.
- After the last floor, the screen shows `BI804I`, and the keys are active again.

- The run continues by itself from step to step, without any key press.
  Each step is a separate unit of work and a separate screen update (BR-32).

- Keys pressed during the run are ignored.
- The sweep needs no lock, because BR-31 gives the same result when repeated.
- Each room is re-read when processed, so a check-in or check-out made meanwhile is respected.

Updates: the rooms of one floor per step.

Messages:
- `BI801E` Scope must be A for all floors or a floor digit from 1 to 9.
- `BI802E` Floor {{floor}} has no rooms.
- `BI803I` Sweep running: floor {{floor}} done, {{done}} of {{floors}} floors.
- `BI804I` Sweep done: {{rooms}} rooms, {{cleaned}} cleaned, {{service}} set for service.

Rules: BR-27 to BR-29, BR-31, BR-32.

---
## Batch Functions
Five batch jobs and one shared routine complete the application.
Batch jobs take the business date from the control record, like the online functions (BR-01).

### Job Conventions
- Each job reads at most one parameter record of `KEYWORD=value` items separated by commas, without spaces.
- An unknown keyword or a bad value stops the job with `BI909E` and return code 12, before any update.
- Return codes: 0 success, 4 warning, 8 data error, 12 parameter or environment error, 16 forced or failed stop.
- Jobs write their messages to a job log, one per line, as identifier and text.
- Reports have 80 print positions and 60 lines per page; the platform supplies carriage control.
- Report headings show the business date and the page number, never the wall-clock date or time.
- Values shown in report layouts are illustrative.
- Every online update rule also applies to batch updates; batch jobs do not check change counters.

### Sequential Files
Seed files and unload files share one canonical layout per logical file.
Records are fixed-length text, one record per line on platforms that use lines.
Fields hold only the characters of the data type rules, so a code page conversion maps them one to one.
Formats used in the layouts:
- Text: left-aligned, padded with spaces.
- Digits: right-aligned, padded with zeros.
- Date: eight digits `CCYYMMDD`, or zeros.
- Signed amount: a `+` or `-`, seven digits, a point and two digits, such as `+0000089.50`.
- Signed rate: a `+` or `-`, five digits, a point and two digits.
- Rate: two digits, a point and two digits, such as `12.00`.

Every file is in ascending primary key order.
Change counters are not part of any sequential file.

#### Control File
| Field               | Start | Length | Format | Content                                                                 |
| ------------------- | ----- | ------ | ------ | ----------------------------------------------------------------------- |
| `CTL-BUS-DATE`      | 1     | 8      | Date   | Business date.                                                          |
| `CTL-NEXT-RESNO`    | 9     | 7      | Digits | Next reservation number to assign.                                      |
| `CTL-NEXT-GUESTNO`  | 16    | 6      | Digits | Next guest number to assign.                                            |
| `CTL-AUDIT-STATE`   | 22    | 1      | Text   | Blank when idle, `R` while a night audit runs.                          |
| `CTL-AUDIT-PHASE`   | 23    | 1      | Digits | Restart phase `1` to `3`, `0` when idle.                                |
| `CTL-AUDIT-LASTKEY` | 24    | 7      | Digits | Last reservation number committed in the phase, zeros at a phase start. |

Record length: 30 characters.

#### Room Type File
| Field        | Start | Length | Format                  | Content            |
| ------------ | ----- | ------ | ----------------------- | ------------------ |
| `RTY-CODE`   | 1     | 3      | Text                    | Room type code.    |
| `RTY-DESC`   | 4     | 30     | Text                    | Description.       |
| `RTY-BEDS`   | 34    | 1      | Digits                  | Beds.              |
| `RTY-MAXOCC` | 35    | 1      | Digits                  | Maximum occupancy. |
| `RTY-RATE`   | 36    | 9      | Signed rate `+99999.99` | Nightly rate.      |

Record length: 44 characters.

#### Room File
| Field             | Start | Length | Format | Content                                                         |
| ----------------- | ----- | ------ | ------ | --------------------------------------------------------------- |
| `ROM-NUMBER`      | 1     | 3      | Digits | Room number.                                                    |
| `ROM-TYPE`        | 4     | 3      | Text   | Room type code.                                                 |
| `ROM-FLOOR`       | 7     | 1      | Digits | Floor.                                                          |
| `ROM-STATUS`      | 8     | 1      | Text   | `S` or `O`.                                                     |
| `ROM-HKEEP`       | 9     | 1      | Text   | `C` or `D`.                                                     |
| `ROM-OCCUPIED-BY` | 10    | 7      | Digits | Reservation number of the guest in the room, zeros when vacant. |

Record length: 16 characters.

#### Guest File
| Field         | Start | Length | Format | Content          |
| ------------- | ----- | ------ | ------ | ---------------- |
| `GST-NUMBER`  | 1     | 6      | Digits | Guest number.    |
| `GST-LAST`    | 7     | 25     | Text   | Last name.       |
| `GST-FIRST`   | 32    | 20     | Text   | First name.      |
| `GST-ADDR1`   | 52    | 30     | Text   | Address line 1.  |
| `GST-ADDR2`   | 82    | 30     | Text   | Address line 2.  |
| `GST-CITY`    | 112   | 20     | Text   | City.            |
| `GST-POSTAL`  | 132   | 10     | Text   | Postal code.     |
| `GST-COUNTRY` | 142   | 2      | Text   | Country code.    |
| `GST-PHONE`   | 144   | 16     | Text   | Phone.           |
| `GST-EMAIL`   | 160   | 40     | Text   | Email.           |
| `GST-LOYALTY` | 200   | 1      | Text   | `N`, `S` or `G`. |

Record length: 200 characters.

#### Reservation File
| Field             | Start | Length | Format                      | Content                                     |
| ----------------- | ----- | ------ | --------------------------- | ------------------------------------------- |
| `RSV-NUMBER`      | 1     | 7      | Digits                      | Reservation number.                         |
| `RSV-GUEST`       | 8     | 6      | Digits                      | Guest number.                               |
| `RSV-TYPE`        | 14    | 3      | Text                        | Room type code.                             |
| `RSV-ARRIVAL`     | 17    | 8      | Date                        | Arrival date.                               |
| `RSV-DEPART`      | 25    | 8      | Date                        | Departure date.                             |
| `RSV-GUESTS`      | 33    | 1      | Digits                      | Number of guests.                           |
| `RSV-STATUS`      | 34    | 1      | Text                        | `B`, `I`, `O`, `C` or `N`.                  |
| `RSV-ROOM`        | 35    | 3      | Digits                      | Assigned room, zeros before check-in.       |
| `RSV-RATE`        | 38    | 9      | Signed rate `+99999.99`     | Locked base rate per night.                 |
| `RSV-DISC`        | 47    | 2      | Digits                      | Loyalty discount percent.                   |
| `RSV-DEPOSIT`     | 49    | 11     | Signed amount `+9999999.99` | Deposit taken at booking.                   |
| `RSV-POSTED-THRU` | 60    | 8      | Date                        | Last room night posted, zeros when none.    |
| `RSV-BOOKED-ON`   | 68    | 8      | Date                        | Business date of the booking.               |
| `RSV-NEXT-SEQ`    | 76    | 3      | Digits                      | Next folio line sequence.                   |
| `RSV-INVOICED`    | 79    | 1      | Text                        | `Y` when the invoice was printed, else `N`. |

Record length: 79 characters.

#### Folio File
| Field        | Start | Length | Format                      | Content                           |
| ------------ | ----- | ------ | --------------------------- | --------------------------------- |
| `FOL-RESNO`  | 1     | 7      | Digits                      | Reservation number.               |
| `FOL-SEQ`    | 8     | 3      | Digits                      | Line sequence.                    |
| `FOL-DATE`   | 11    | 8      | Date                        | Posting date.                     |
| `FOL-CODE`   | 19    | 4      | Text                        | Charge code.                      |
| `FOL-DESC`   | 23    | 30     | Text                        | Line description.                 |
| `FOL-AMOUNT` | 53    | 11     | Signed amount `+9999999.99` | Net amount; credits are negative. |
| `FOL-TAX`    | 64    | 11     | Signed amount `+9999999.99` | Tax amount.                       |

Record length: 74 characters.

#### Charge Code File
| Field         | Start | Length | Format       | Content               |
| ------------- | ----- | ------ | ------------ | --------------------- |
| `CHG-CODE`    | 1     | 4      | Text         | Charge code.          |
| `CHG-DESC`    | 5     | 30     | Text         | Description.          |
| `CHG-KIND`    | 35    | 1      | Text         | `C`, `P`, `S` or `R`. |
| `CHG-TAXRATE` | 36    | 5      | Rate `99.99` | Tax percent.          |

Record length: 40 characters.

### BJ01 Initial Load
Purpose: load all seven logical files from the seed files into an empty application store.

Inputs: the seven seed files and an optional parameter `BUSDATE=CCYYMMDD`, which overrides `CTL-BUS-DATE`.
Outputs: the loaded store, with every change counter set to zero, and a load report in the job log.

Processing:
- The job stops with `BI903S` and return code 12 when any target file already holds a record.
- A first pass reads all seed files and validates every record:
  - field formats and code values match the data model;
  - keys are unique and in ascending order;
  - every reference points to an existing record;
  - every checked-in reservation's room names it in `ROM-OCCUPIED-BY`, and every occupied room has such a reservation;
  - the control numbers are higher than every existing reservation and guest number.

- Each invalid record yields one `BI902E` line; the job then loads nothing and ends with return code 8.
- With no error, a second pass loads all records, commits, writes one `BI901I` line per file and ends with return code 0.

Messages:
- `BI901I` Loaded {{count}} records into {{file}}.
- `BI902E` Record {{number}} of {{file}} rejected: {{reason}}.
- `BI903S` The application store is not empty; the load is stopped.
- `BI909E` Invalid parameter: {{text}}.

### BJ02 Night Audit
Purpose: close business date `D` by marking no-shows, posting room nights and advancing the date.

Inputs: the application store and optional parameters:
- `COMMIT=nnn`: reservations per commit interval, 1 to 999, default 5.
- `STOPAFTER=nnn`: a test aid that stops the job with return code 16 after `nnn` commits.

Outputs: updated reservations and folios, the advanced business date and the audit report.

Processing:
- At start, `CTL-AUDIT-STATE` blank begins a new run: the job sets state `R`, phase 1 and last key zero, and commits.
- At start, state `R` resumes a failed run after the saved phase and last key, with `BI905I`.
- Phase 1 turns booked reservations arriving on or before `D` into no-shows (BR-17), in reservation order.
- Phase 2 posts night `D` for checked-in reservations (BR-19), in reservation order.
  It lists checked-in reservations whose departure is on or before `D` as overdue, without updates.

- Each commit covers up to `COMMIT` processed reservations together with the new phase and last key.
- A processed reservation is one the phase updates; an overdue listing is not processed.
- The last commit of a phase keeps that phase and its last key; the next phase's first commit sets the new phase.
- `STOPAFTER` counts these interval commits, not the commit that starts the run.
- Phase 3 sets `CTL-BUS-DATE` to `D` plus one day, clears the audit fields, commits and writes `BI907I`.
- A failure between commits loses only the open interval; the next run resumes after the last commit.
- Restart is idempotent: BR-19 skips posted nights, and a no-show is no longer booked.
- A resumed run reports only its own actions, so its report differs from an uninterrupted run; the data does not.

Report layout:

```text
BJ02  BIG IRON INN  NIGHT AUDIT                 Business date 2027-04-15  Page   1

Action      Res no  Guest                     Room Code        Amount         Tax
No-show     0000025 Example, Name                  NOSH         89.50        0.00
Room night  0000014 Example, Name              104 ROOM         89.50       10.74
Overdue     0000016 Example, Name              201 Departure 2027-04-15

No-shows   2   Room nights   6   Overdue   1   Net     612.30   Tax      70.11
New business date 2027-04-16
```

Messages:
- `BI904I` Night audit started for business date {{date}}.
- `BI905I` Night audit resumed in phase {{phase}} after reservation {{res-no}}.
- `BI907I` Night audit finished; the business date is now {{date}}.
- `BI908S` Stopped after {{count}} commits as requested by STOPAFTER.

### BJ03 Arrivals and Occupancy Report
Purpose: list arrivals and show occupancy per date and room type for a period.

Inputs: the store and optional parameters `FROM=CCYYMMDD` and `TO=CCYYMMDD`.
Defaults are the business date and six days after `FROM`.
`FROM` before the business date or `TO` before `FROM` ends the job with `BI913E` and return code 8.

Processing:
- Arrivals are reservations with status `B`, `I` or `N` and an arrival date in the period.
- The job sorts them by arrival date, room type and reservation number.
- Each date starts a new page and has a type group for every room type, even without arrivals.
- A type group lists its arrivals, then a type total: arrivals, guests, occupied rooms, capacity and occupancy.
- Occupied rooms are `booked(T, D)` of BR-07 for the night of the date; capacity is `capacity(T)`.
- Occupancy is occupied divided by capacity, in percent, rounded half away from zero to one decimal; zero capacity shows `0.0`.
- A date total sums the type totals; the period total sums the date totals and divides occupied by capacity again.
- A date continued on a new page repeats the headings and adds `(continued)` to the date line.
- The last line is `*** End of report ***`.

Report layout:

```text
BJ03  BIG IRON INN  ARRIVALS AND OCCUPANCY      Business date 2027-04-15  Page   1
Period 2027-04-15 to 2027-04-21

Date 2027-04-15
Type Res no  Guest                          Nights Guests Status
STD  0000026 Example, Name                       2      2 Booked
     Type STD     Arrivals   1 Guests   2 Occupied   4 of   7 Occupancy  57.1%
TWN  0000027 Example, Name                       3      2 Booked
     Type TWN     Arrivals   1 Guests   2 Occupied   3 of   6 Occupancy  50.0%
     Date total   Arrivals   2 Guests   4 Occupied   7 of  13 Occupancy  53.8%
```

Messages:
- `BI913E` The period must start on or after the business date and end on or after its start.

### BJ04 Guest Invoice Print
Purpose: print the invoice of every checked-out stay not yet invoiced.

Inputs: the store and the optional parameter `REPRINT=nnnnnnn`.
Outputs: the invoices, one or more pages each, and updated `RSV-INVOICED` flags.

Processing:
- Without `REPRINT`, the job prints every reservation with status `O` and `RSV-INVOICED` `N`, in reservation order.
- It sets `RSV-INVOICED` to `Y` and commits after each invoice.
- With `REPRINT`, it prints that one reservation and changes nothing; status other than `O` ends with `BI911E` and return code 8.
- The invoice number is the reservation number, and the invoice date is the business date.
- An invoice lists all folio lines; more than 30 lines continue on a new page with repeated headings.
- No invoice to print ends with `BI910I` and return code 4; otherwise `BI910I` and return code 0.

Invoice layout:

```text
BIG IRON INN                                                    INVOICE  0000031
1 Mainframe Way, Port Iron                                   Date     2027-04-17
                                                             Page              1
Name Example
Address line 1
Address line 2
Postal-code City
Country XX

Stay 2027-04-15 to 2027-04-17, 2 nights, room 103, guest 000016

Seq  Date       Code  Description                         Amount         Tax
001  2027-04-15 DEPO  Deposit received                    -50.00        0.00

                                         Charges          211.55
                                         Tax               24.40
                                         Payments        -235.95
                                         Balance            0.00

Thank you for staying at Big Iron Inn.
```

The guest name on the invoice is `GST-FIRST`, a space and `GST-LAST`; blank lines of the address are left out.

Messages:
- `BI910I` Invoices printed: {{count}}.
- `BI911E` Reservation {{res-no}} is not checked out; no invoice is printed.

### BJ05 Canonical Unload
Purpose: write every logical file to its sequential file, identical across variants, for side-by-side comparison.

Inputs: the store. Outputs: the seven unload files and control totals in the job log.

Processing:
- The job writes every record of every file in primary key order, in the canonical layout.
- It writes one `BI912I` line per file, then `BI914I` with the sums of `FOL-AMOUNT`, `FOL-TAX` and `RSV-DEPOSIT`.
- It reads without updates and ends with return code 0.
- Loading the seed files and unloading at once reproduces the seed files byte for byte.

Messages:
- `BI912I` Unloaded {{count}} records from {{file}}.
- `BI914I` Control totals: folio net {{amount}}, folio tax {{amount}}, deposits {{amount}}.

### R01 Stay Pricing Routine
Purpose: price nights and stays the same way in every online and batch program.
`F01`, `F02`, `F05`, `BJ02` and the cancellation fee of `F02` call it; no program prices a night by itself.

Interface:
- Input `PR-FUNCTION`, `A(1)`: `N` prices one night, `S` prices a stay.
- Input `PR-RATE`, `P(5,2)`: base rate per night.
- Input `PR-DISC`, `N(2)`: discount percent.
- Input `PR-TAXRATE`, `P(2,2)`: tax percent of `ROOM`.
- Input `PR-FROM`, `D`: the night for `N`, the arrival date for `S`.
- Input `PR-TO`, `D`: the departure date for `S`, ignored for `N`.
- Output `PR-NIGHTS`, `N(2)`: nights priced.
- Output `PR-NET`, `P(7,2)`: sum of night nets (BR-09).
- Output `PR-TAX`, `P(7,2)`: sum of night taxes (BR-11).
- Output `PR-TOTAL`, `P(7,2)`: net plus tax.
- Output `PR-FIRST-NET`, `P(7,2)`: net price of the first night.
- Output `PR-RC`, `N(2)`: 0 for success, 8 for a bad date or a stay outside BR-03.

The routine finds the day of the week from the Gregorian date itself; for reference, 2027-04-15 is a Thursday.
It never reads files, so it gives the same results online and in batch.

Worked examples with the `ROOM` tax rate of 12.00:

| Base   | Discount | Night      | Day      | Surcharged | Discount amount | Net    | Tax   |
| ------ | -------- | ---------- | -------- | ---------- | --------------- | ------ | ----- |
| 89.50  | 0        | 2027-04-15 | Thursday | 89.50      | 0.00            | 89.50  | 10.74 |
| 89.50  | 0        | 2027-04-16 | Friday   | 107.40     | 0.00            | 107.40 | 12.89 |
| 89.50  | 5        | 2027-04-15 | Thursday | 89.50      | 4.48            | 85.02  | 10.20 |
| 89.50  | 5        | 2027-04-16 | Friday   | 107.40     | 5.37            | 102.03 | 12.24 |
| 189.00 | 10       | 2027-04-17 | Saturday | 226.80     | 22.68           | 204.12 | 24.49 |

The discount amount 4.48 shows the half-away-from-zero rule: 89.50 times 5 percent is 4.475.
A stay at 89.50 without discount from 2027-04-15 to 2027-04-18 has net 304.30, tax 36.52 and total 340.82.

---
## Seed Data
The seed data is invented and centers on business date 2027-04-15, a Thursday.
This outline fixes what scenarios depend on.
The files live in `common/data/`, described in its `README.md`.

### Control and Reference Data
- Control record: business date 20270415, next reservation 0000031, next guest 000016, audit idle.
- Charge codes: the nine codes of the charge code table.

- Room types:
  - `STD` Standard double room, 1 bed, maximum 2, rate 89.50.
  - `TWN` Twin room, 2 beds, maximum 2, rate 94.00.
  - `FAM` Family room, 3 beds, maximum 4, rate 129.00.
  - `STE` Suite, 1 bed, maximum 3, rate 189.00.

### Rooms
Twenty rooms on four floors:

| Room | Type  | Status | Housekeeping | Occupied |
| ---- | ----- | ------ | ------------ | -------- |
| 101  | `STD` | S      | C            | Yes      |
| 102  | `STD` | S      | D            | No       |
| 103  | `STD` | S      | C            | No       |
| 104  | `STD` | S      | D            | Yes      |
| 105  | `STD` | S      | C            | No       |
| 201  | `STD` | S      | C            | No       |
| 202  | `STD` | S      | D            | No       |
| 203  | `STD` | O      | D            | No       |
| 204  | `TWN` | S      | C            | Yes      |
| 205  | `TWN` | S      | C            | No       |
| 301  | `TWN` | S      | D            | Yes      |
| 302  | `TWN` | S      | C            | No       |
| 303  | `TWN` | S      | C            | No       |
| 304  | `TWN` | S      | D            | No       |
| 305  | `FAM` | S      | C            | Yes      |
| 401  | `FAM` | S      | C            | No       |
| 402  | `FAM` | S      | C            | No       |
| 403  | `FAM` | O      | C            | No       |
| 404  | `STE` | S      | D            | Yes      |
| 405  | `STE` | S      | C            | No       |

### Guests
Fifteen guests, numbered 000001 to 000015:
- Loyalty levels: nine none, four silver, two gold.
- Countries: at least five different codes.
- Every optional field is blank for at least one guest and filled for another.
- Guest 000015 has no reservations, so it can be deleted.
- Names and addresses are invented, with no resemblance to real people or places intended.

### Reservations
Thirty reservations, numbered 0000001 to 0000030, cover every status:

| Group | Count | Status | Dates                                      | Notes                                                                           |
| ----- | ----- | ------ | ------------------------------------------ | ------------------------------------------------------------------------------- |
| A     | 6     | O      | Departed between 2027-03-20 and 2027-04-14 | Four invoiced, two not yet invoiced.                                            |
| B     | 6     | I      | Arrived 2027-04-11 to 2027-04-15           | Occupy rooms 101, 104, 204, 301, 305 and 404; nights posted through 2027-04-14. |
| C     | 3     | B      | Arrive 2027-04-15                          | One each of `STD`, `TWN` and `FAM`.                                             |
| D     | 9     | B      | Arrive 2027-04-16 to 2027-05-31            | Include weekend nights and deposits.                                            |
| E     | 3     | C      | Canceled before 2027-04-15                 | One with a `CANX` line.                                                         |
| F     | 3     | N      | Arrival dates before 2027-04-15            | Each with a `NOSH` line.                                                        |

The seed data must also meet these conditions:
- Group B has one guest departing on 2027-04-15, so the night audit reports an overdue departure.
- Group B guests arriving on 2027-04-15 have no room night posted yet.
- `STD` keeps at least two free rooms on the nights of 2027-04-15 to 2027-04-17.
- `STE` is fully booked on the night of 2027-04-23, a Friday, and has two bookings on no earlier night.
- `STE` has exactly one free room on the night of 2027-04-24.
- Group D holds one booking arriving 2027-04-16, for the late cancellation fee.
- At least one guest has more than 12 reservations in total, so the guest list pages.
- Folio lines exist for groups A, B, E and F, consistent with every rule above.

The seed files make these further choices:
- Guest 000004, a gold guest, holds 13 reservations, so the guest list has two pages.
- Guest 000007 has only one closed reservation, for `BI614E`.
- Folio lines other than room nights carry the charge code description as their text.
- A deposit line is dated with the booking date and is always line 001.

---

## Acceptance Scenarios
Each scenario starts from a fresh load of the seed data.
Expected results name screens, messages and data.
`common/scenarios/` holds them as executable JSON, one file per function.
Its `README.md` documents the format; each data change is a pair of canonical unload records.

- Scenarios are JSON documents.
  Most languages and test tools read JSON without extra dependencies.

### Menu and Availability
- AS-001: Menu selection `9` shows `BI001E`; selection `1` shows `BI01A` with empty fields.
- AS-002: F3 on the menu shows `BI003I`.
- AS-003: `BI01A` with arrival 2027-04-14 shows `BI020E` with the arrival field highlighted.
- AS-004: `BI01A` with arrival 2027-04-15 and departure 2027-04-30 shows `BI022E`.
- AS-005: `BI01A` from 2027-04-15 to 2027-04-18 shows `STD` with `AV-TOTAL` 340.82 and `BI101I`.
- AS-006: `BI01A` for 2027-04-23 to 2027-04-24 shows `STE` with zero free rooms and a blank total.
- AS-007: `BI01A` with guests 4 lists `FAM` only.
- AS-008: F6 with `S` beside `STD` shows `BI02A` prefilled, with action `N` and `BI106I`.

### Reservations
- AS-010: A new booking for 3 guests in `STD` shows `BI205E`.
- AS-011: A new booking in `STE` for 2027-04-23 to 2027-04-24 shows `BI206E`.
- AS-012: A deposit above the estimate shows `BI215E` with the estimate total.
- AS-013: A valid new booking shows `BI207I`; F12 unprotects the fields and nothing is written.
- AS-014: F10 after AS-013 shows `BI208I` with reservation 0000031, and `CTL-NEXT-RESNO` becomes 0000032.
- AS-015: Changing a group D booking to a sold-out type and dates shows `BI206E`.
- AS-016: Changing a group B reservation shows `BI209E` with status `Checked in`.
- AS-017: Canceling a group D booking arriving after 2027-04-16 shows `BI212I`; F10 shows `BI214I`, no `CANX` line.
- AS-018: Canceling the group D booking arriving 2027-04-16 shows `BI213W` with the first night net; F10 posts `CANX`.
- AS-019: Two sessions change the same booking; the second F10 shows `BI005E` and the current data.
- AS-020: Two sessions book the last free `STE` room for 2027-04-24; the second F10 shows `BI206E`.

### Reservation List
- AS-030: Entering both a guest number and a date shows `BI301E`.
- AS-031: Listing the guest with more than 12 reservations shows page 1, `BI304I` and `More: F8`.
- AS-032: F8 then F8 again shows `BI015W` on the last page; F7 back on page 1 shows `BI014W`.
- AS-033: Listing arrivals of 2027-04-15 with filter `B` shows the three group C bookings.
- AS-034: `S` on a line shows `BI02A` in action `I`; F12 returns to the same list page.

### Check-In
- AS-040: Checking in a group D booking shows `BI402E` with its arrival date.
- AS-041: Checking in the group C `STD` booking proposes room 103 and lists `103 105 201` as clean free rooms.
- AS-042: Overtyping room 102 shows `BI407E`; room 203 shows `BI405E`; room 101 shows `BI406E`.
- AS-043: F10 with room 103 shows `BI410I`; the room is occupied by the reservation, and the status is `I`.
- AS-044: Two sessions check in two guests to room 103; the second F10 shows `BI406E` and proposes room 105.
- AS-045: An online update while `CTL-AUDIT-STATE` is `R` shows `BI004E`.

### Folio and Check-Out
- AS-050: Posting `ROOM` shows `BI503E`; posting `FOOD` 0.00 shows `BI504E`.
- AS-051: Posting `FOOD` 24.50 shows tax 1.96 and `BI505I` with the new balance.
- AS-052: F10 on a group B reservation shows `BI506I` with the nights to add and the balance due.
- AS-053: A payment one cent short shows `BI508E`; the exact amount with method `CC` shows `BI509I`.
- AS-054: After AS-053 the room is vacant and dirty, the status is `O`, and the balance is zero.
- AS-055: Posting on a checked-out stay shows `BI501E`.

### Guests
- AS-060: Adding a guest without a last name shows `BI009E`; email `a@b` shows `BI606E`.
- AS-061: Adding a valid guest shows `BI017I`, then `BI609I` with guest 000016.
- AS-062: Deleting a group B guest shows `BI613E`; deleting a guest with only closed reservations shows `BI614E`.
- AS-063: Deleting guest 000015 shows `BI018W`, then `BI612I`.

### Rooms and Room Types
- AS-070: Adding room 110 with type `STD` shows `BI715I`; adding room 100 shows `BI702E`.
- AS-071: Setting occupied room 101 out of service shows `BI707E`.
- AS-072: Setting room 405 out of service shows `BI708E` with 2027-04-23.
- AS-073: Deleting room type `STE` shows `BI714E`; lowering `FAM` maximum below a booking shows `BI723E`.
- AS-074: Changing the `STD` rate shows `BI719I`; existing reservations keep their rate.

### Housekeeping Sweep
- AS-080: Scope `5` shows `BI802E`.
- AS-081: Scope `A` shows four floor lines that turn `Done` in order, each step with `BI803I`.
- AS-082: The sweep ends with `BI804I`; vacant dirty in-service rooms are clean, occupied clean rooms are dirty.
- AS-083: Room 203 stays out of service and dirty, and counts as out of service.

### Batch
- AS-090: `BJ01` on a loaded store ends with `BI903S` and return code 12.
- AS-091: `BJ01` with one seed record referring to a missing room type ends with `BI902E`, return code 8, and an empty store.
- AS-092: `BJ01` followed by `BJ05` reproduces the seed files byte for byte.
- AS-093: `BJ02` marks the group C bookings not checked in as no-shows and posts `NOSH` lines.
- AS-094: `BJ02` posts night 2027-04-15 for every group B guest staying on, and reports the overdue departure.
- AS-095 checks return code 16 and committed changes after `BJ02` stops with `COMMIT=2,STOPAFTER=2`.
  The audit writes `BI908S` to its log, and JCL skips `LOGPRT` at return code 16.
  The resumed run prints `BI905I` and `BI907I`. The final `BJ05` checks the uninterrupted run's record counts and control totals.

- AS-096: `BJ03` with defaults prints seven dates, each with four type groups, and ends with `*** End of report ***`.
- AS-097: `BJ03` with `FROM=20270414` ends with `BI913E` and return code 8.
- AS-098: `BJ04` prints the two uninvoiced group A stays and sets their flags; a second run ends with return code 4.
- AS-099: `BJ04` with `REPRINT` of a group C booking ends with `BI911E` and return code 8.

### Demo Story
The demo story runs from booking to invoice and doubles as the demo script.
It starts from a fresh load of the seed data on business date 2027-04-15.
- DS-01: `F01` from 2027-04-15 to 2027-04-17 for 2 guests shows the free room types.
- DS-02: `F06` adds guest 000016, `Quill, Marta`, with loyalty level `S`.
- DS-03: `F02` books `STD` from 2027-04-15 to 2027-04-17 for 2 guests with deposit 50.00.
  The estimate is net 187.05, tax 22.44 and total 209.49; F10 assigns reservation 0000031.

- DS-04: `F04` checks reservation 0000031 in; the proposed room is 103.
- DS-05: `F05` posts `FOOD` 24.50 with tax 1.96.
- DS-06: `F08` sweeps all floors.
- DS-07: `BJ02` closes 2027-04-15 and posts night 2027-04-15: net 85.02, tax 10.20.
- DS-08: `BJ02` closes 2027-04-16 and posts night 2027-04-16: net 102.03, tax 12.24.
- DS-09: `F05` on 2027-04-17 shows charges 211.55, tax 24.40, payments -50.00 and balance 185.95.
- DS-10: F10 shows zero nights to add and balance due 185.95; F10 with `CC` and 185.95 closes the folio.
- DS-11: `BJ04` prints the invoice of reservation 0000031 with five lines and a zero balance.
- DS-12: `BJ05` unloads the store for comparison with the other variants.

The folio of reservation 0000031 ends with these lines:

| Seq | Date       | Code   | Description               | Amount  | Tax   |
| --- | ---------- | ------ | ------------------------- | ------- | ----- |
| 001 | 2027-04-15 | `DEPO` | Deposit received          | -50.00  | 0.00  |
| 002 | 2027-04-15 | `FOOD` | Restaurant                | 24.50   | 1.96  |
| 003 | 2027-04-15 | `ROOM` | Room 103 night 2027-04-15 | 85.02   | 10.20 |
| 004 | 2027-04-16 | `ROOM` | Room 103 night 2027-04-16 | 102.03  | 12.24 |
| 005 | 2027-04-17 | `CARD` | Payment by card           | -185.95 | 0.00  |

---

## Size Budget
Big Iron Inn stays small so that five variants remain affordable.
Each COBOL variant holds 18 programs:
- Nine online programs: the main menu and the eight functions.
- Five batch programs: `BJ01` to `BJ05`.
- Two shared routines: `R01` and `R02`.
- Two technical programs: the error handler `BIvE00` and the audit writer `BIvS00`.

The two implemented variants each hold about 16,000 to 17,000 lines of COBOL, comments included.
