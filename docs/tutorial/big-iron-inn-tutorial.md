# Big Iron Inn Tutorial

This tutorial walks through one guest's stay at Big Iron Inn, from the first search to the housekeeping sweep.
It follows the demo story `DS-01` to `DS-06` in [demo-story.json](../../common/scenarios/demo-story.json).
Every screenshot shows the `cobol-cics-vsam` [variant](#glossary) after loading the [seed data](#glossary) from [common/data/](../../common/data/).
The `cobol-cics-db2` variant is built to show the same screens, messages and data.

---

## Before You Start
- Install one variant: see the [cobol-cics-db2 README](../../cobol-cics-db2/README.md) or the
  [cobol-cics-vsam README](../../cobol-cics-vsam/README.md).  
  > These install steps have not been verified on a real z/OS system yet.
- Connect a [3270 terminal emulator](#glossary) to the [CICS region](#glossary), such as `c3270` or IBM Host On-Demand.
- Start the main menu [transaction](#glossary): `BV00` for `cobol-cics-vsam`, or `BD00` for `cobol-cics-db2`.

The seed data fixes the [business date](#glossary) at `2027-04-15`, so your screens match the ones below.
Every screen uses the same keys:
- `Enter` checks the input, and shows the next step in the message line.
- `F10` confirms an update that `Enter` has checked.
- `F12` goes back to change the input.
- `F3` returns to the main menu.

---

## Open the Main Menu
The main menu lists the eight online functions.
Type a number in `Selection` and press `Enter`.

![Main menu](images/01-main-menu.png)

## Find a Free Room
Choose `1` for room availability.
Type the arrival date `2027-04-15`, the departure date `2027-04-17` and `2` guests, then press `Enter`.

The screen lists each room type with its free rooms and the total price of the stay.
The totals include tax, before any loyalty discount.

![Room availability for two nights](images/02-room-availability.png)

Press `F3` to return to the menu.

## Add the Guest
Choose `6` for guest maintenance.
Type action `A`, then the guest's details:
- Last name `Quill`, first name `Marta`.
- Address `3 Lantern Yard`, city `Fenwold`, postal code `FW1 2AX`, country `GB`.
- Phone `+44 1632 960555` and [loyalty level](#glossary) `S` for Silver.

Press `Enter` to check the entries, then `F10` to save them.
The system assigns guest number `000016`.

![Guest 000016 is added](images/03-guest-added.png)

## Book the Room
Choose `2` for reservations.
Type action `N` for a new booking, guest `000016` and room type `STD`.
Then type the same dates, `2` guests and a [deposit](#glossary) of `50.00`.

Press `Enter` to check the booking, then `F10` to confirm it.
Reservation `0000031` is booked.
The Silver loyalty level takes 5% off the room rate.

![Reservation 0000031 is booked](images/04-reservation-booked.png)

## Check the Guest In
Choose `4` for check-in.
Type reservation number `0000031` and press `Enter`.
The system proposes a clean, free room of the booked type.

Press `F10` to check the guest in to room `103`.

![The guest is checked in to room 103](images/05-check-in.png)

## Post a Charge to the Folio
Choose `5` for the [folio](#glossary) and check-out.
Type reservation number `0000031` and press `Enter`.
The folio shows the deposit as a payment of `-50.00`.

Type charge code `FOOD` and amount `24.50` for a restaurant bill.
Press `F6` to check the posting, then `F10` to post it.
The system adds the tax, and the balance becomes `-23.54`.

![The folio after the restaurant charge](images/06-folio.png)

When the guest leaves, type pay method `CA` (cash) or `CC` (card) and the amount, then press `F10` to check out.

## Run the Housekeeping Sweep
Choose `8` for the [housekeeping sweep](#glossary).
Type scope `A` for all floors and press `Enter`.

The sweep updates the room states floor by floor and shows its progress.
Vacant dirty rooms become clean, and occupied clean rooms are [set for service](#glossary).

![The housekeeping sweep is done](images/07-housekeeping-sweep.png)

---

## Next Steps
- Read the [Functional Specification](../specs/big-iron-inn-spec.md) for every screen, message and business rule.
- Run the [night audit](#glossary) and the other [batch jobs](#glossary), `BJ01` to `BJ05`, described there.
- Try the acceptance scenarios in [common/scenarios/](../../common/scenarios/) to explore error messages.

---

## Glossary
- **Batch Job:** A program started from JCL that runs without a user, such as the night audit.
- **Business Date:** The hotel's "today", used instead of the system clock; only the night audit advances it.
- **CICS Region:** A running IBM CICS transaction server, which hosts the online screens.
- **Deposit:** Money paid when booking, shown on the folio as a negative amount.
- **Folio:** The guest's running bill for one stay: room nights, extras, deposits and payments.
- **Housekeeping Sweep:** The end of a cleaning round, recorded floor by floor.
- **Loyalty Level:** The guest's status, which sets a room-rate discount: none (0%), Silver (5%) or Gold (10%).
- **Night Audit:** Batch job `BJ02`, which posts room nights, marks no-shows and advances the business date.
- **Seed Data:** The starting records of every file, written by the initial load `BJ01`.
- **Set for Service:** Marked dirty, so housekeeping cleans an occupied room on the next round.
- **Terminal Emulator (3270):** A program that shows 24-by-80 mainframe screens, like IBM 3270 terminals.
- **Transaction:** A four-character CICS code that starts a program, such as `BV00` for the main menu.
- **Variant:** One implementation of Big Iron Inn in a given technology set, such as COBOL with CICS and VSAM.
