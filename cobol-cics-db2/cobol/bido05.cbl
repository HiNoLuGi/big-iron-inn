       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO05.
      *****************************************************************
      * BIDO05: Big Iron Inn folio and check-out F05, variant D.
      * Transaction BD05, screen BI05A in mapset BIDM05.
      *
      * Shows the folio of a stay, posts one extra or payment at a
      * time and checks the guest out. Pseudo-conversational: each
      * task ends with RETURN TRANSID and the context area BIDCCOMM,
      * whose CA-INPUT keeps the screen.
      * - Enter shows the stay, the first page of eight folio lines
      *   in sequence order and the totals of BR-12, summed by charge
      *   kind over BIFOL joined with BICHG.
      * - Paging state: TS queue BIDQ plus EIBTRMID holds one item per
      *   page visited, the first sequence of that page. F8 starts
      *   after the last line shown, F7 reads the item of the page
      *   before, so every page shows current data.
      * - F6 checks a posting (BR-22) and enters the confirm state;
      *   F10 then inserts the line and bumps RSV_NEXT_SEQ.
      * - F10 outside the confirm state prices the nights still to
      *   post through BIDR01 (BR-20), shows the balance due and opens
      *   only the payment fields; F10 again posts the nights and the
      *   payment, closes the reservation and frees the room.
      * Every F10 update locks its rows, compares the counters seen
      * before (BR-28), writes an audit record to TD queue BDAU and
      * commits (BR-27); it refuses while the night audit runs
      * (BR-29). An unexpected RESP or SQLCODE rolls back and passes
      * control to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO05'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F05'.
       01  WS-SCREEN-ID                PIC X(5)  VALUE 'BI05A'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
       01  WS-PAGE-SIZE                PIC 9(2)  VALUE 8.
      * R01 is called dynamically, so a pricing change needs no relink.
       01  WS-PRICER                   PIC X(8)  VALUE 'BIDR01'.
      * TS queue of this terminal: BIDQ and the terminal identifier.
       01  WS-TS-QUEUE.
           05  WS-TS-PREFIX            PIC X(4)  VALUE 'BIDQ'.
           05  WS-TS-TERMID            PIC X(4).
       01  WS-TS-LENGTH                PIC S9(4) COMP.
       01  WS-TS-ITEM                  PIC S9(4) COMP.
      * One item per page: the folio and the first sequence of the
      * page. The owner tells this program's items from other ones.
       01  WS-TS-RECORD.
           05  TS-OWNER                PIC X(3).
           05  TS-RES-NO               PIC 9(7).
           05  TS-FIRST-SEQ            PIC 9(3).
      * The screen, kept in CA-INPUT between tasks.
       01  WS-FOLIO-INPUT.
           05  FO-FIELDS.
               10  FO-RESNO            PIC X(7).
               10  FO-PCODE            PIC X(4).
               10  FO-PAMOUNT          PIC X(10).
               10  FO-PTEXT            PIC X(28).
               10  FO-PAYMETH          PIC X(2).
               10  FO-PAYAMT           PIC X(11).
           05  FO-SHOWN.
               10  FO-ROOM             PIC X(3).
               10  FO-GNAME            PIC X(46).
               10  FO-ARRIVAL          PIC X(10).
               10  FO-DEPART           PIC X(10).
               10  FO-STATUS           PIC X(11).
               10  FO-POSTED           PIC X(2).
               10  FO-LINE             OCCURS 8 TIMES.
                   15  FL-SEQ          PIC X(3).
                   15  FL-DATE         PIC X(10).
                   15  FL-CODE         PIC X(4).
                   15  FL-DESC         PIC X(30).
                   15  FL-AMOUNT       PIC X(11).
                   15  FL-TAX          PIC X(11).
               10  FO-CHARGES          PIC X(13).
               10  FO-TAXTOT           PIC X(13).
               10  FO-PAYMENTS         PIC X(13).
               10  FO-BALANCE          PIC X(13).
      *    The folio shown, its page and whether more lines follow.
           05  FO-SHOWN-RESNO          PIC 9(7).
           05  FO-LINES-SHOWN          PIC 9(2).
           05  FO-LAST-SEQ             PIC 9(3).
           05  FO-MORE                 PIC X.
               88  FO-MORE-LINES               VALUE 'Y'.
               88  FO-NO-MORE-LINES            VALUE 'N'.
      *    The update waiting for F10 in the confirm state.
           05  FO-PENDING              PIC X.
               88  FO-PENDING-NONE             VALUE SPACE.
               88  FO-PENDING-POST             VALUE 'P'.
               88  FO-PENDING-CHECK-OUT        VALUE 'O'.
      *    The posting checked by F6.
           05  FO-P-CODE               PIC X(4).
           05  FO-P-KIND               PIC X.
           05  FO-P-DESC               PIC X(30).
           05  FO-P-AMOUNT             PIC S9(7)V99 COMP-3.
           05  FO-P-TAXRATE            PIC S9(2)V99 COMP-3.
      *    The check-out started by F10: nights to add and the due.
           05  FO-C-NIGHTS             PIC 9(2).
           05  FO-C-DUE                PIC S9(7)V99 COMP-3.
      * Slots of CA-COUNTER: the counters seen before F10.
       01  WS-SLOTS.
           05  WS-SLOT-RSV             PIC 9     VALUE 1.
           05  WS-SLOT-ROM             PIC 9     VALUE 2.
      * Status names of the functional specification.
       01  WS-STATUS-TABLE.
           05  FILLER                  PIC X(12) VALUE 'BBooked'.
           05  FILLER                  PIC X(12) VALUE 'IChecked in'.
           05  FILLER                  PIC X(12) VALUE 'OChecked out'.
           05  FILLER                  PIC X(12) VALUE 'CCanceled'.
           05  FILLER                  PIC X(12) VALUE 'NNo-show'.
       01  WS-STATUS-NAMES REDEFINES WS-STATUS-TABLE.
           05  WS-STATUS-ENTRY         OCCURS 5 TIMES
                                       INDEXED BY WS-ST-IX.
               10  WS-STATUS-CODE      PIC X.
               10  WS-STATUS-NAME      PIC X(11).
       01  WS-VALUES.
           05  WS-BUSINESS-DATE        PIC 9(8).
           05  WS-RES-NO               PIC 9(7).
           05  WS-ROOM-NO              PIC 9(3).
           05  WS-FIRST-SEQ            PIC 9(3).
           05  WS-ROW                  PIC 9(2).
           05  WS-NEXT-SEQ             PIC 9(3).
           05  WS-SEQ-EDIT             PIC 9(3).
           05  WS-ROOM-EDIT            PIC 9(3).
           05  WS-COUNT-EDIT           PIC Z9.
           05  WS-SEEN-RSV-COUNT       PIC 9(7).
           05  WS-SEEN-ROM-COUNT       PIC 9(7).
      *    Day numbers of INTEGER-OF-DATE for the BR-20 night range.
           05  WS-BUS-DAY              PIC 9(7).
           05  WS-ARRIVAL-DAY          PIC 9(7).
           05  WS-DEPART-DAY           PIC 9(7).
           05  WS-START-DAY            PIC 9(7).
           05  WS-END-DAY              PIC 9(7).
           05  WS-NIGHT-DAY            PIC 9(7).
           05  WS-NIGHT-DATE           PIC 9(8).
           05  WS-NIGHTS-ADDED         PIC 9(2).
           05  WS-ROOM-NIGHTS          PIC 9(3).
       01  WS-AMOUNTS                  USAGE PACKED-DECIMAL.
           05  WS-CHARGES              PIC S9(9)V99.
           05  WS-TAXES                PIC S9(9)V99.
           05  WS-PAYMENTS             PIC S9(9)V99.
           05  WS-BALANCE              PIC S9(9)V99.
           05  WS-NIGHTS-NET           PIC S9(7)V99.
           05  WS-NIGHTS-TAX           PIC S9(7)V99.
           05  WS-DUE                  PIC S9(9)V99.
           05  WS-PAYMENT              PIC S9(7)V99.
           05  WS-ROOM-TAXRATE         PIC S9(2)V99.
           05  WS-EDIT-IN              PIC S9(9)V99.
      * Screen editing of amounts: a minus floats before the digits.
       01  WS-EDITS.
           05  WS-LINE-EDIT            PIC ----,--9.99.
           05  WS-TOTAL-EDIT           PIC --,---,--9.99.
           05  WS-EDIT-OUT             PIC X(12).
      * A number field: text in, its value out.
       01  WS-NUMBER-CHECK.
           05  WS-NUM-TEXT             PIC X(7).
           05  WS-NUM-LENGTH           PIC 9(2).
           05  WS-NUM-VALUE            PIC 9(7).
           05  WS-NUM-FLAG             PIC X.
               88  WS-NUM-GOOD                 VALUE 'G'.
               88  WS-NUM-EMPTY                VALUE 'E'.
               88  WS-NUM-BAD                  VALUE 'B'.
       01  WS-FLAGS.
           05  WS-SEND-MODE            PIC X.
               88  WS-SEND-ERASE               VALUE 'E'.
               88  WS-SEND-DATA                VALUE 'D'.
           05  WS-ERROR-FIELD          PIC X.
               88  WS-NO-ERROR                 VALUE SPACE.
               88  WS-ERROR-RESNO              VALUE 'R'.
               88  WS-ERROR-PCODE              VALUE 'C'.
               88  WS-ERROR-PAMOUNT            VALUE 'A'.
               88  WS-ERROR-PAYMETH            VALUE 'M'.
               88  WS-ERROR-PAYAMT             VALUE 'P'.
           05  WS-RECORD-STATE         PIC X.
               88  WS-RECORD-FOUND             VALUE 'F'.
               88  WS-RECORD-GONE              VALUE 'G'.
           05  WS-QUEUE-STATE          PIC X.
               88  WS-QUEUE-FOUND              VALUE 'F'.
               88  WS-QUEUE-MISSING            VALUE 'M'.
           05  WS-NIGHT-MODE           PIC X.
               88  WS-NIGHTS-PRICE-ONLY        VALUE 'P'.
               88  WS-NIGHTS-INSERT            VALUE 'I'.
           05  WS-UPDATE-STATE         PIC X.
               88  WS-UPDATE-DONE              VALUE 'Y'.
               88  WS-UPDATE-MISSED            VALUE 'N'.
       01  WS-DATE-TEXT                PIC X(10).
       01  WS-MESSAGE                  PIC X(79).
           EXEC SQL INCLUDE SQLCA END-EXEC.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  WS-HOST.
           05  WS-OLD-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-NEW-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-BUS-ISO              PIC X(10).
           05  WS-SUM-KIND             PIC X(1).
           05  WS-SUM-AMOUNT           PIC S9(9)V9(2) USAGE COMP-3.
           05  WS-SUM-TAX              PIC S9(9)V9(2) USAGE COMP-3.
           05  WS-SUM-NIGHTS           PIC S9(5) USAGE COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
       COPY BIDCCTL.
       COPY BIDCRSV.
       COPY BIDCGST.
       COPY BIDCROM.
       COPY BIDCFOL.
       COPY BIDCCHG.
      * One page of folio lines in sequence order, from the first
      * sequence of the page on; the ninth row tells more follow.
           EXEC SQL DECLARE FOLIO_PAGE CURSOR FOR
               SELECT FOL_SEQ, FOL_DATE, FOL_CODE, FOL_DESC,
                      FOL_AMOUNT, FOL_TAX
                 FROM BIFOL
                WHERE FOL_RESNO = :FOL-RESNO
                  AND FOL_SEQ >= :FOL-SEQ
                ORDER BY FOL_SEQ
           END-EXEC.
      * BR-12: net and tax sums by charge kind, and the room nights.
           EXEC SQL DECLARE KIND_TOTALS CURSOR FOR
               SELECT C.CHG_KIND, SUM(F.FOL_AMOUNT), SUM(F.FOL_TAX),
                      SUM(CASE WHEN F.FOL_CODE = 'ROOM'
                               THEN 1 ELSE 0 END)
                 FROM BIFOL F
                INNER JOIN BICHG C ON C.CHG_CODE = F.FOL_CODE
                WHERE F.FOL_RESNO = :FOL-RESNO
                GROUP BY C.CHG_KIND
           END-EXEC.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCPRIC.
       COPY BIDCERR.
       COPY BIDM05.
      * The eight list rows of the symbolic map as one table; the
      * first filler covers the prefix and the fields of rows 1 to 7.
       01  BI05AR REDEFINES BI05AI.
           05  FILLER                  PIC X(151).
           05  MR-LINE                 OCCURS 8 TIMES.
               10  MR-SEQ-L            PIC S9(4) COMP.
               10  MR-SEQ-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-SEQ              PIC X(3).
               10  MR-DAT-L            PIC S9(4) COMP.
               10  MR-DAT-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-DAT              PIC X(10).
               10  MR-COD-L            PIC S9(4) COMP.
               10  MR-COD-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-COD              PIC X(4).
               10  MR-DSC-L            PIC S9(4) COMP.
               10  MR-DSC-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-DSC              PIC X(30).
               10  MR-AMT-L            PIC S9(4) COMP.
               10  MR-AMT-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-AMT              PIC X(11).
               10  MR-TAX-L            PIC S9(4) COMP.
               10  MR-TAX-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-TAX              PIC X(11).
           05  FILLER                  PIC X(236).
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       FOLIO-MAIN.
           EXEC CICS HANDLE ABEND PROGRAM('BIDE00') END-EXEC
           IF EIBCALEN = LENGTH OF BIDCCOMM
               MOVE DFHCOMMAREA (1:LENGTH OF BIDCCOMM) TO BIDCCOMM
           ELSE
               INITIALIZE BIDCCOMM
           END-IF
           MOVE EIBTRMID TO WS-TS-TERMID
           PERFORM READ-CONTROL
           SET WS-NO-ERROR TO TRUE
           MOVE SPACES TO WS-MESSAGE
           IF EIBCALEN = 0 OR NOT CA-VALID
              OR CA-PROGRAM NOT = WS-PROGRAM
               PERFORM START-FOLIO
           ELSE
               MOVE CA-INPUT (1:LENGTH OF WS-FOLIO-INPUT)
                 TO WS-FOLIO-INPUT
               PERFORM SET-CONTEXT
               IF CA-STATE-CONFIRM
                   EVALUATE EIBAID
                       WHEN DFHPF3
                           PERFORM RETURN-TO-MENU
                       WHEN DFHPF10
                           IF FO-PENDING-POST
                               PERFORM CONFIRM-POSTING
                           ELSE
                               PERFORM CONFIRM-CHECK-OUT
                           END-IF
                       WHEN DFHPF12
                           PERFORM LEAVE-CONFIRM
                       WHEN OTHER
                           PERFORM REJECT-KEY
                   END-EVALUATE
               ELSE
                   EVALUATE EIBAID
                       WHEN DFHENTER
                           PERFORM DISPLAY-FOLIO
                       WHEN DFHPF3
                           PERFORM RETURN-TO-MENU
                       WHEN DFHPF6
                           PERFORM CHECK-POSTING
                       WHEN DFHPF7
                           PERFORM PAGE-BACK
                       WHEN DFHPF8
                           PERFORM PAGE-FORWARD
                       WHEN DFHPF10
                           PERFORM START-CHECK-OUT
                       WHEN DFHPF12
                           PERFORM CLEAR-SCREEN
                       WHEN OTHER
                           PERFORM REJECT-KEY
                   END-EVALUATE
               END-IF
           END-IF
           EXEC CICS RETURN TRANSID('BD05')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'FOLIO-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD05' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      *---------------------------------------------------------------*
      * Session handling: first entry, context, keys and screen I/O.
      *---------------------------------------------------------------*

       START-FOLIO.
           IF EIBCALEN = 0 OR NOT CA-VALID
               INITIALIZE BIDCCOMM
               SET CA-VALID TO TRUE
           END-IF
           PERFORM SET-CONTEXT
           PERFORM CLEAR-SCREEN.

       SET-CONTEXT.
           MOVE WS-PROGRAM TO CA-PROGRAM
           MOVE WS-FUNCTION TO CA-FUNCTION
           MOVE WS-SCREEN-ID TO CA-SCREEN
           MOVE WS-BUSINESS-DATE TO CA-BUSINESS-DATE
           MOVE CTL-AUDIT-STATE TO CA-AUDIT-STATE.

      * BR-01: the business date comes from the control record only.
       READ-CONTROL.
           EXEC SQL
               SELECT CTL_BUS_DATE, CTL_AUDIT_STATE
                 INTO :CTL-BUS-DATE :CTL-BUS-DATE-NI,
                      :CTL-AUDIT-STATE
                 FROM BICTL
                WHERE CTL_KEY = 1
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'READ-CONTROL' TO ER-PARAGRAPH
               MOVE 'SELECT BICTL' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           IF CTL-BUS-DATE-NI < 0
               MOVE SPACES TO CTL-BUS-DATE
           END-IF
           MOVE CTL-BUS-DATE TO WS-DATE-TEXT WS-BUS-ISO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF NOT ED-RC-OK
               MOVE 'READ-CONTROL' TO ER-PARAGRAPH
               MOVE 'SELECT BICTL' TO ER-COMMAND
               MOVE 'CTL_BUS_DATE IS NOT A VALID BUSINESS DATE'
                 TO ER-DETAIL
               PERFORM LEAVE-FOR-ERROR-HANDLER
           END-IF
           MOVE ED-DATE TO WS-BUSINESS-DATE.

       RETURN-TO-MENU.
           PERFORM DELETE-QUEUE
           MOVE SPACES TO CA-INPUT CA-NEXT-MSG-ID
           MOVE ZERO TO CA-PAGE-NO
           SET CA-STATE-ENTRY TO TRUE
           EXEC CICS XCTL PROGRAM('BIDO00')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'RETURN-TO-MENU' TO ER-PARAGRAPH
           MOVE 'XCTL BIDO00' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      * F12 outside the confirm state: an empty screen and no pages.
       CLEAR-SCREEN.
           PERFORM DELETE-QUEUE
           INITIALIZE WS-FOLIO-INPUT
           SET FO-PENDING-NONE TO TRUE
           SET FO-NO-MORE-LINES TO TRUE
           SET CA-STATE-ENTRY TO TRUE
           MOVE ZERO TO CA-RES-NO CA-ROOM-NO CA-PAGE-NO
           INITIALIZE CA-COUNTERS
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * F12 in the confirm state: the inputs open again, unchanged.
       LEAVE-CONFIRM.
           PERFORM END-CONFIRM
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

       END-CONFIRM.
           SET CA-STATE-ENTRY TO TRUE
           SET FO-PENDING-NONE TO TRUE.

      * Clear and attention keys send no data, so the screen comes
      * back from the context area.
       REJECT-KEY.
           MOVE 'BI002E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * Inputs come back with their underscores and nulls blanked and
      * folded to upper case; none of them is a name.
       RECEIVE-SCREEN.
           EXEC CICS RECEIVE MAP('BI05A') MAPSET('BIDM05')
                INTO(BI05AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE RESNOI TO FO-RESNO
                   MOVE PCODEI TO FO-PCODE
                   MOVE PAMOUNTI TO FO-PAMOUNT
                   MOVE PTEXTI TO FO-PTEXT
                   MOVE PAYMETHI TO FO-PAYMETH
                   MOVE PAYAMTI TO FO-PAYAMT
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO FO-FIELDS
               WHEN OTHER
                   MOVE 'RECEIVE-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI05A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT FO-FIELDS REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           MOVE FUNCTION UPPER-CASE (FO-FIELDS) TO FO-FIELDS.

      * Builds BI05A from WS-FOLIO-INPUT and keeps that copy in the
      * context area.
       SEND-SCREEN.
           MOVE LOW-VALUES TO BI05AO
           MOVE WS-DATE-TEXT TO HDDATEO
           MOVE FO-RESNO TO RESNOO
           MOVE FO-ROOM TO ROOMO
           MOVE FO-GNAME TO GNAMEO
           MOVE FO-ARRIVAL TO ARRIVALO
           MOVE FO-DEPART TO DEPARTO
           MOVE FO-STATUS TO RSTATUSO
           MOVE FO-POSTED TO POSTEDO
           PERFORM VARYING WS-ROW FROM 1 BY 1
                   UNTIL WS-ROW > WS-PAGE-SIZE
               MOVE FL-SEQ (WS-ROW) TO MR-SEQ (WS-ROW)
               MOVE FL-DATE (WS-ROW) TO MR-DAT (WS-ROW)
               MOVE FL-CODE (WS-ROW) TO MR-COD (WS-ROW)
               MOVE FL-DESC (WS-ROW) TO MR-DSC (WS-ROW)
               MOVE FL-AMOUNT (WS-ROW) TO MR-AMT (WS-ROW)
               MOVE FL-TAX (WS-ROW) TO MR-TAX (WS-ROW)
      *        Every row gets its attribute on each send, since
      *        DATAONLY sends no low-value attribute and the terminal
      *        would keep a row dark from an earlier screen.
               IF WS-ROW > FO-LINES-SHOWN
                   MOVE AT-ASKIP-DRK TO MR-SEQ-A (WS-ROW)
                                        MR-DAT-A (WS-ROW)
                                        MR-COD-A (WS-ROW)
                                        MR-DSC-A (WS-ROW)
                                        MR-AMT-A (WS-ROW)
                                        MR-TAX-A (WS-ROW)
               ELSE
                   MOVE AT-ASKIP TO MR-SEQ-A (WS-ROW)
                                    MR-DAT-A (WS-ROW)
                                    MR-COD-A (WS-ROW)
                                    MR-DSC-A (WS-ROW)
                                    MR-AMT-A (WS-ROW)
                                    MR-TAX-A (WS-ROW)
               END-IF
           END-PERFORM
           MOVE FO-CHARGES TO CHARGESO
           MOVE FO-TAXTOT TO TAXTOTO
           MOVE FO-PAYMENTS TO PAYMNTSO
           MOVE FO-BALANCE TO BALANCEO
           MOVE FO-PCODE TO PCODEO
           MOVE FO-PAMOUNT TO PAMOUNTO
           MOVE FO-PTEXT TO PTEXTO
           MOVE FO-PAYMETH TO PAYMETHO
           MOVE FO-PAYAMT TO PAYAMTO
           PERFORM SET-ATTRIBUTES
           MOVE WS-MESSAGE TO MSGLINEO
           MOVE WS-FOLIO-INPUT
             TO CA-INPUT (1:LENGTH OF WS-FOLIO-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI05A') MAPSET('BIDM05')
                    FROM(BI05AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI05A') MAPSET('BIDM05')
                    FROM(BI05AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI05A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * A posting waiting for F10 protects every input; a check-out
      * waiting for F10 opens only the payment method and amount.
      * The field in error turns bright and takes the cursor;
      * otherwise the cursor rests on the first open input.
       SET-ATTRIBUTES.
           EVALUATE TRUE
               WHEN CA-STATE-CONFIRM AND FO-PENDING-CHECK-OUT
                   MOVE AT-ASKIP-FSET TO RESNOA PCODEA PAMOUNTA
                                         PTEXTA
                   MOVE AT-UNPROT-FSET TO PAYMETHA PAYAMTA
               WHEN CA-STATE-CONFIRM
                   MOVE AT-ASKIP-FSET TO RESNOA PCODEA PAMOUNTA
                                         PTEXTA PAYMETHA PAYAMTA
               WHEN OTHER
                   MOVE AT-UNPROT-FSET TO RESNOA PCODEA PAMOUNTA
                                          PTEXTA PAYMETHA PAYAMTA
           END-EVALUATE
           EVALUATE TRUE
               WHEN WS-ERROR-RESNO
                   MOVE AT-UNPROT-BRT-FSET TO RESNOA
                   MOVE AT-CURSOR-LENGTH TO RESNOL
               WHEN WS-ERROR-PCODE
                   MOVE AT-UNPROT-BRT-FSET TO PCODEA
                   MOVE AT-CURSOR-LENGTH TO PCODEL
               WHEN WS-ERROR-PAMOUNT
                   MOVE AT-UNPROT-BRT-FSET TO PAMOUNTA
                   MOVE AT-CURSOR-LENGTH TO PAMOUNTL
               WHEN WS-ERROR-PAYMETH
                   MOVE AT-UNPROT-BRT-FSET TO PAYMETHA
                   MOVE AT-CURSOR-LENGTH TO PAYMETHL
               WHEN WS-ERROR-PAYAMT
                   MOVE AT-UNPROT-BRT-FSET TO PAYAMTA
                   MOVE AT-CURSOR-LENGTH TO PAYAMTL
               WHEN CA-STATE-CONFIRM AND FO-PENDING-CHECK-OUT
                   MOVE AT-CURSOR-LENGTH TO PAYMETHL
               WHEN OTHER
                   MOVE AT-CURSOR-LENGTH TO RESNOL
           END-EVALUATE.

      *---------------------------------------------------------------*
      * Enter, F7 and F8: show the folio of a reservation.
      *---------------------------------------------------------------*

      * Enter: BI009E, BI025E, BI011E, else the first page and BI510I.
       DISPLAY-FOLIO.
           PERFORM RECEIVE-SCREEN
           MOVE ZERO TO CA-PAGE-NO
           PERFORM LOAD-FOLIO
           IF WS-NO-ERROR
               MOVE WS-BALANCE TO WS-EDIT-IN
               PERFORM EDIT-AMOUNT
               MOVE SPACES TO ED-VALUES
               MOVE WS-EDIT-OUT TO ED-VALUE (1)
               MOVE 'BI510I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE-VALUES
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * Checks the typed number and shows that reservation, its
      * totals and the page of CA-PAGE-NO; F6 and F10 start here too.
      * A number other than the one shown restarts the paging.
       LOAD-FOLIO.
           PERFORM CHECK-RESERVATION-NUMBER
           IF WS-NO-ERROR
               PERFORM READ-RESERVATION
               IF WS-RECORD-GONE
                   PERFORM CLEAR-FOLIO
                   MOVE 'BI011E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-RESNO TO TRUE
               ELSE
                   IF WS-RES-NO NOT = FO-SHOWN-RESNO
                       PERFORM DELETE-QUEUE
                       MOVE ZERO TO CA-PAGE-NO
                   END-IF
                   PERFORM MOVE-RESERVATION
                   PERFORM READ-TOTALS
                   PERFORM SHOW-SAME-PAGE
               END-IF
           END-IF.

      * BI009E, BI025E: the number is required and numeric.
       CHECK-RESERVATION-NUMBER.
           MOVE FO-RESNO TO WS-NUM-TEXT
           PERFORM PARSE-NUMBER
           EVALUATE TRUE
               WHEN WS-NUM-EMPTY
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-RESNO TO TRUE
               WHEN WS-NUM-BAD
                   MOVE 'BI025E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-RESNO TO TRUE
               WHEN OTHER
                   MOVE WS-NUM-VALUE TO WS-RES-NO
                   MOVE WS-RES-NO TO FO-RESNO
           END-EVALUATE.

      * The stay fields of the screen and the counter seen.
       MOVE-RESERVATION.
           MOVE WS-RES-NO TO FO-SHOWN-RESNO CA-RES-NO
           MOVE RSV-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT-RSV)
           MOVE 'RSV' TO CA-CNT-FILE (WS-SLOT-RSV)
           MOVE FO-RESNO TO CA-CNT-KEY (WS-SLOT-RSV)
           MOVE 1 TO CA-COUNTER-USED
           IF RSV-ROOM = ZERO
               MOVE SPACES TO FO-ROOM
               MOVE ZERO TO CA-ROOM-NO
           ELSE
               MOVE RSV-ROOM TO WS-ROOM-EDIT CA-ROOM-NO
               MOVE WS-ROOM-EDIT TO FO-ROOM
           END-IF
           MOVE SPACES TO FO-GNAME
           STRING FUNCTION TRIM (GST-LAST) DELIMITED BY SIZE
                  ', ' DELIMITED BY SIZE
                  FUNCTION TRIM (GST-FIRST) DELIMITED BY SIZE
             INTO FO-GNAME
           END-STRING
           IF RSV-ARRIVAL-NI < 0
               MOVE SPACES TO RSV-ARRIVAL
           END-IF
           IF RSV-DEPART-NI < 0
               MOVE SPACES TO RSV-DEPART
           END-IF
           IF RSV-POSTED-THRU-NI < 0
               MOVE SPACES TO RSV-POSTED-THRU
           END-IF
           MOVE RSV-ARRIVAL TO FO-ARRIVAL
           MOVE RSV-DEPART TO FO-DEPART
           SET WS-ST-IX TO 1
           SEARCH WS-STATUS-ENTRY
               AT END
                   MOVE RSV-STATUS TO FO-STATUS
               WHEN WS-STATUS-CODE (WS-ST-IX) = RSV-STATUS
                   MOVE WS-STATUS-NAME (WS-ST-IX) TO FO-STATUS
           END-SEARCH.

      * Everything below the reservation number goes blank.
       CLEAR-FOLIO.
           PERFORM DELETE-QUEUE
           INITIALIZE FO-SHOWN
           SET FO-NO-MORE-LINES TO TRUE
           MOVE ZERO TO FO-SHOWN-RESNO FO-LINES-SHOWN FO-LAST-SEQ
           MOVE ZERO TO CA-RES-NO CA-ROOM-NO CA-PAGE-NO
           INITIALIZE CA-COUNTERS.

      * BR-12 from the sums by charge kind: C and S lines are charges,
      * P and R lines payments; every line adds its tax. The ROOM
      * lines count the nights posted.
       READ-TOTALS.
           MOVE ZERO TO WS-CHARGES WS-TAXES WS-PAYMENTS
                        WS-ROOM-NIGHTS
           MOVE WS-RES-NO TO FOL-RESNO
           EXEC SQL OPEN KIND_TOTALS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'READ-TOTALS' TO ER-PARAGRAPH
               MOVE 'OPEN KIND_TOTALS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           PERFORM FETCH-KIND-TOTAL
           PERFORM UNTIL SQLCODE = +100
               EVALUATE WS-SUM-KIND
                   WHEN 'C'
                   WHEN 'S'
                       ADD WS-SUM-AMOUNT TO WS-CHARGES
                   WHEN 'P'
                   WHEN 'R'
                       ADD WS-SUM-AMOUNT TO WS-PAYMENTS
               END-EVALUATE
               ADD WS-SUM-TAX TO WS-TAXES
               ADD WS-SUM-NIGHTS TO WS-ROOM-NIGHTS
               PERFORM FETCH-KIND-TOTAL
           END-PERFORM
           EXEC SQL CLOSE KIND_TOTALS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'READ-TOTALS' TO ER-PARAGRAPH
               MOVE 'CLOSE KIND_TOTALS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           COMPUTE WS-BALANCE = WS-CHARGES + WS-TAXES + WS-PAYMENTS
           MOVE WS-CHARGES TO WS-TOTAL-EDIT
           MOVE WS-TOTAL-EDIT TO FO-CHARGES
           MOVE WS-TAXES TO WS-TOTAL-EDIT
           MOVE WS-TOTAL-EDIT TO FO-TAXTOT
           MOVE WS-PAYMENTS TO WS-TOTAL-EDIT
           MOVE WS-TOTAL-EDIT TO FO-PAYMENTS
           MOVE WS-BALANCE TO WS-TOTAL-EDIT
           MOVE WS-TOTAL-EDIT TO FO-BALANCE
           MOVE WS-ROOM-NIGHTS TO WS-COUNT-EDIT
           MOVE FUNCTION TRIM (WS-COUNT-EDIT) TO FO-POSTED.

       FETCH-KIND-TOTAL.
           EXEC SQL
               FETCH KIND_TOTALS
                INTO :WS-SUM-KIND, :WS-SUM-AMOUNT, :WS-SUM-TAX,
                     :WS-SUM-NIGHTS
           END-EXEC
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'FETCH-KIND-TOTAL' TO ER-PARAGRAPH
               MOVE 'FETCH KIND_TOTALS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * F8: BI015W on the last page, else the lines after the last
      * one shown, as a new page item.
       PAGE-FORWARD.
           PERFORM RECEIVE-SCREEN
           IF FO-SHOWN-RESNO = ZERO OR NOT FO-MORE-LINES
               MOVE 'BI015W' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               PERFORM REFRESH-STAY
               IF WS-NO-ERROR
                   PERFORM SHOW-NEXT-PAGE
               END-IF
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * F7: BI014W on the first page, else the page before, from its
      * queue item.
       PAGE-BACK.
           PERFORM RECEIVE-SCREEN
           IF FO-SHOWN-RESNO = ZERO OR CA-PAGE-NO NOT > 1
               MOVE 'BI014W' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               PERFORM REFRESH-STAY
               IF WS-NO-ERROR
                   SUBTRACT 1 FROM CA-PAGE-NO
                   PERFORM SHOW-SAME-PAGE
               END-IF
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * The folio shown, read again for current stay data and totals;
      * BI010E when another user removed it.
       REFRESH-STAY.
           MOVE FO-SHOWN-RESNO TO WS-RES-NO
           MOVE WS-RES-NO TO FO-RESNO
           PERFORM READ-RESERVATION
           IF WS-RECORD-GONE
               PERFORM CLEAR-FOLIO
               MOVE 'BI010E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-RESNO TO TRUE
           ELSE
               PERFORM MOVE-RESERVATION
               PERFORM READ-TOTALS
           END-IF.

      * Page 1 starts before the first line and is queue item 1.
       SHOW-FIRST-PAGE.
           PERFORM DELETE-QUEUE
           MOVE 1 TO CA-PAGE-NO
           MOVE ZERO TO WS-FIRST-SEQ
           PERFORM WRITE-PAGE-ITEM
           PERFORM FILL-PAGE.

      * The page of CA-PAGE-NO from its queue item; a missing item,
      * or one of another folio, falls back to the first page.
       SHOW-SAME-PAGE.
           IF CA-PAGE-NO = ZERO
               PERFORM SHOW-FIRST-PAGE
           ELSE
               PERFORM READ-PAGE-ITEM
               IF WS-QUEUE-FOUND
                   MOVE TS-FIRST-SEQ TO WS-FIRST-SEQ
                   PERFORM FILL-PAGE
               ELSE
                   PERFORM SHOW-FIRST-PAGE
               END-IF
           END-IF.

       SHOW-NEXT-PAGE.
           COMPUTE WS-FIRST-SEQ = FO-LAST-SEQ + 1
           ADD 1 TO CA-PAGE-NO
           PERFORM WRITE-PAGE-ITEM
           PERFORM FILL-PAGE.

      * After an update: pages forward until the one holding the
      * last line, so the new lines are in view.
       SHOW-LAST-PAGE.
           PERFORM SHOW-SAME-PAGE
           PERFORM UNTIL NOT FO-MORE-LINES
               PERFORM SHOW-NEXT-PAGE
           END-PERFORM.

      * Up to eight lines from WS-FIRST-SEQ on; a ninth row only
      * tells that more lines follow.
       FILL-PAGE.
           PERFORM VARYING WS-ROW FROM 1 BY 1
                   UNTIL WS-ROW > WS-PAGE-SIZE
               INITIALIZE FO-LINE (WS-ROW)
           END-PERFORM
           MOVE ZERO TO FO-LINES-SHOWN FO-LAST-SEQ
           SET FO-NO-MORE-LINES TO TRUE
           MOVE WS-RES-NO TO FOL-RESNO
           MOVE WS-FIRST-SEQ TO FOL-SEQ
           EXEC SQL OPEN FOLIO_PAGE END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'FILL-PAGE' TO ER-PARAGRAPH
               MOVE 'OPEN FOLIO_PAGE' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           PERFORM FETCH-FOLIO-LINE
           PERFORM UNTIL SQLCODE = +100 OR FO-MORE-LINES
               IF FO-LINES-SHOWN = WS-PAGE-SIZE
                   SET FO-MORE-LINES TO TRUE
               ELSE
                   ADD 1 TO FO-LINES-SHOWN
                   PERFORM MOVE-FOLIO-LINE
                   PERFORM FETCH-FOLIO-LINE
               END-IF
           END-PERFORM
           EXEC SQL CLOSE FOLIO_PAGE END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'FILL-PAGE' TO ER-PARAGRAPH
               MOVE 'CLOSE FOLIO_PAGE' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

       FETCH-FOLIO-LINE.
           EXEC SQL
               FETCH FOLIO_PAGE
                INTO :FOL-SEQ, :FOL-DATE :FOL-DATE-NI, :FOL-CODE,
                     :FOL-DESC, :FOL-AMOUNT, :FOL-TAX
           END-EXEC
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'FETCH-FOLIO-LINE' TO ER-PARAGRAPH
               MOVE 'FETCH FOLIO_PAGE' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

       MOVE-FOLIO-LINE.
           MOVE FOL-SEQ TO WS-SEQ-EDIT FO-LAST-SEQ
           MOVE WS-SEQ-EDIT TO FL-SEQ (FO-LINES-SHOWN)
           IF FOL-DATE-NI < 0
               MOVE SPACES TO FL-DATE (FO-LINES-SHOWN)
           ELSE
               MOVE FOL-DATE TO FL-DATE (FO-LINES-SHOWN)
           END-IF
           MOVE FOL-CODE TO FL-CODE (FO-LINES-SHOWN)
           MOVE FOL-DESC TO FL-DESC (FO-LINES-SHOWN)
           MOVE FOL-AMOUNT TO WS-LINE-EDIT
           MOVE WS-LINE-EDIT TO FL-AMOUNT (FO-LINES-SHOWN)
           MOVE FOL-TAX TO WS-LINE-EDIT
           MOVE WS-LINE-EDIT TO FL-TAX (FO-LINES-SHOWN).

      *---------------------------------------------------------------*
      * F6 and F10: post one line (BR-22).
      *---------------------------------------------------------------*

      * BI501E, then the code (BI009E, BI502E, BI503E), then the
      * amount (BI009E, BI008E, BI504E); BI511I enters the confirm
      * state with the line kept for F10.
       CHECK-POSTING.
           PERFORM RECEIVE-SCREEN
           PERFORM LOAD-FOLIO
           IF WS-NO-ERROR AND NOT RSV-ST-CHECKED-IN
               MOVE 'BI501E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-PCODE TO TRUE
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-CHARGE-CODE
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-POSTING-AMOUNT
           END-IF
           IF WS-NO-ERROR
               MOVE CHG-CODE TO FO-P-CODE
               MOVE CHG-KIND TO FO-P-KIND
               MOVE CHG-TAXRATE TO FO-P-TAXRATE
               IF FO-PTEXT = SPACES
                   MOVE CHG-DESC TO FO-P-DESC
               ELSE
                   MOVE FO-PTEXT TO FO-P-DESC
               END-IF
               IF CHG-KIND = 'P'
                   COMPUTE FO-P-AMOUNT = ZERO - ED-AMOUNT
               ELSE
                   MOVE ED-AMOUNT TO FO-P-AMOUNT
               END-IF
               SET FO-PENDING-POST TO TRUE
               SET CA-STATE-CONFIRM TO TRUE
               MOVE 'BI511I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * Only kinds C and P are postable online.
       CHECK-CHARGE-CODE.
           IF FO-PCODE = SPACES
               MOVE 'BI009E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-PCODE TO TRUE
           ELSE
               MOVE FO-PCODE TO CHG-CODE
               PERFORM READ-CHARGE-CODE
               EVALUATE TRUE
                   WHEN WS-RECORD-GONE
                       MOVE 'BI502E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-PCODE TO TRUE
                   WHEN CHG-KIND NOT = 'C' AND CHG-KIND NOT = 'P'
                       MOVE SPACES TO ED-VALUES
                       MOVE CHG-CODE TO ED-VALUE (1)
                       MOVE 'BI503E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE-VALUES
                       SET WS-ERROR-PCODE TO TRUE
               END-EVALUATE
           END-IF.

      * BR-22: from 0.01 to 9999.99, typed without a sign.
       CHECK-POSTING-AMOUNT.
           MOVE FO-PAMOUNT TO ED-AMOUNT-TEXT
           MOVE SPACE TO ED-SIGN
           SET ED-CHECK-AMOUNT TO TRUE
           PERFORM CALL-EDIT-SERVICES
           EVALUATE TRUE
               WHEN ED-RC-EMPTY
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-PAMOUNT TO TRUE
               WHEN NOT ED-RC-OK
                   MOVE ED-MSG-LINE TO WS-MESSAGE
                   SET WS-ERROR-PAMOUNT TO TRUE
               WHEN ED-AMOUNT < 0.01 OR ED-AMOUNT > 9999.99
                   MOVE 'BI504E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-PAMOUNT TO TRUE
           END-EVALUATE.

      * F10 for a posting: BI004E while the night audit runs, else
      * the line on current data as one unit of work.
       CONFIRM-POSTING.
           IF CA-AUDIT-RUNNING
               MOVE 'BI004E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               PERFORM APPLY-POSTING
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * BR-28: lock the reservation, recheck BR-22 and the counter,
      * then insert the line with the next sequence (BR-11 tax).
       APPLY-POSTING.
           PERFORM END-CONFIRM
           MOVE FO-SHOWN-RESNO TO WS-RES-NO
           MOVE CA-CNT-VALUE (WS-SLOT-RSV) TO WS-SEEN-RSV-COUNT
           PERFORM LOCK-RESERVATION
           EVALUATE TRUE
               WHEN WS-RECORD-GONE
                   PERFORM SHOW-REMOVED
               WHEN NOT RSV-ST-CHECKED-IN
                   PERFORM ROLL-BACK
                   PERFORM REFRESH-STAY
                   PERFORM SHOW-SAME-PAGE
                   MOVE 'BI501E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN RSV-CHANGE-COUNT NOT = WS-SEEN-RSV-COUNT
                   PERFORM SHOW-CHANGED-DATA
               WHEN OTHER
                   PERFORM POST-LINE
           END-EVALUATE.

       POST-LINE.
           MOVE RSV-NEXT-SEQ TO WS-NEXT-SEQ
           MOVE FO-P-CODE TO FOL-CODE
           MOVE FO-P-DESC TO FOL-DESC
           MOVE FO-P-AMOUNT TO FOL-AMOUNT
           COMPUTE FOL-TAX ROUNDED =
               FO-P-AMOUNT * FO-P-TAXRATE / 100
           MOVE WS-BUS-ISO TO FOL-DATE
           PERFORM INSERT-FOLIO-LINE
           MOVE RSV-NEXT-SEQ TO WS-SEQ-EDIT
           PERFORM UPDATE-NEXT-SEQ
           IF WS-UPDATE-DONE
               PERFORM PREPARE-AUDIT
               MOVE 'P' TO AU-ACTION
               PERFORM WRITE-AUDIT
               PERFORM COMMIT-UPDATE
               MOVE SPACES TO FO-PCODE FO-PAMOUNT FO-PTEXT
               PERFORM REFRESH-STAY
               PERFORM SHOW-LAST-PAGE
               MOVE WS-BALANCE TO WS-EDIT-IN
               PERFORM EDIT-AMOUNT
               MOVE SPACES TO ED-VALUES
               MOVE WS-SEQ-EDIT TO ED-VALUE (1)
               MOVE WS-EDIT-OUT TO ED-VALUE (2)
               MOVE 'BI505I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE-VALUES
           ELSE
               PERFORM SHOW-CHANGED-DATA
           END-IF.

      * The posting bumps RSV_NEXT_SEQ, so its counter changes too and
      * a check-out started meanwhile stops with BI005E.
       UPDATE-NEXT-SEQ.
           MOVE WS-SEEN-RSV-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           MOVE WS-RES-NO TO RSV-NUMBER
           MOVE WS-NEXT-SEQ TO RSV-NEXT-SEQ
           EXEC SQL
               UPDATE BIRSV SET
                      RSV_NEXT_SEQ = :RSV-NEXT-SEQ,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE RSV_NUMBER = :RSV-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           PERFORM TEST-UPDATE
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'UPDATE-NEXT-SEQ' TO ER-PARAGRAPH
               MOVE 'UPDATE BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * F10: check the guest out (BR-20).
      *---------------------------------------------------------------*

      * BI512E unless checked in; else the nights still to post, the
      * balance due after them (BI506I) and the payment fields open.
       START-CHECK-OUT.
           PERFORM RECEIVE-SCREEN
           PERFORM LOAD-FOLIO
           IF WS-NO-ERROR AND NOT RSV-ST-CHECKED-IN
               MOVE 'BI512E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-RESNO TO TRUE
           END-IF
           IF WS-NO-ERROR
               MOVE RSV-ROOM TO WS-ROOM-NO
               PERFORM READ-ROOM
               IF WS-RECORD-GONE
                   MOVE 'BI010E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-RESNO TO TRUE
               END-IF
           END-IF
           IF WS-NO-ERROR
               MOVE ROM-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT-ROM)
               MOVE 'ROM' TO CA-CNT-FILE (WS-SLOT-ROM)
               MOVE FO-ROOM TO CA-CNT-KEY (WS-SLOT-ROM)
               MOVE 2 TO CA-COUNTER-USED
               SET WS-NIGHTS-PRICE-ONLY TO TRUE
               PERFORM PRICE-REMAINING-NIGHTS
               COMPUTE WS-DUE =
                   WS-BALANCE + WS-NIGHTS-NET + WS-NIGHTS-TAX
               MOVE WS-NIGHTS-ADDED TO FO-C-NIGHTS
               MOVE WS-DUE TO FO-C-DUE
               SET FO-PENDING-CHECK-OUT TO TRUE
               SET CA-STATE-CONFIRM TO TRUE
               MOVE WS-NIGHTS-ADDED TO WS-COUNT-EDIT
               MOVE WS-DUE TO WS-EDIT-IN
               PERFORM EDIT-AMOUNT
               MOVE SPACES TO ED-VALUES
               MOVE FUNCTION TRIM (WS-COUNT-EDIT) TO ED-VALUE (1)
               MOVE WS-EDIT-OUT TO ED-VALUE (2)
               MOVE 'BI506I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE-VALUES
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * F10 in the check-out confirm state: BI004E while the night
      * audit runs; BI507E unless the due is zero, then BI008E or
      * BI508E. A refused payment keeps the confirm state.
       CONFIRM-CHECK-OUT.
           PERFORM RECEIVE-SCREEN
           MOVE FO-C-DUE TO WS-DUE
           IF FO-C-DUE NOT = ZERO
              AND FO-PAYMETH NOT = 'CA' AND FO-PAYMETH NOT = 'CC'
               MOVE 'BI507E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-PAYMETH TO TRUE
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-PAYMENT-AMOUNT
           END-IF
           IF WS-NO-ERROR
               IF CA-AUDIT-RUNNING
                   MOVE 'BI004E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               ELSE
                   PERFORM APPLY-CHECK-OUT
               END-IF
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * The amount may start with a minus for a refund; a blank one
      * counts as zero, so it passes only when nothing is due.
       CHECK-PAYMENT-AMOUNT.
           MOVE FO-PAYAMT TO ED-AMOUNT-TEXT
           SET ED-SIGN-ALLOWED TO TRUE
           SET ED-CHECK-AMOUNT TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF ED-RC-REJECTED
               MOVE ED-MSG-LINE TO WS-MESSAGE
               SET WS-ERROR-PAYAMT TO TRUE
           ELSE
               MOVE ED-AMOUNT TO WS-PAYMENT
               IF WS-PAYMENT NOT = FO-C-DUE
                   MOVE FO-C-DUE TO WS-EDIT-IN
                   PERFORM EDIT-AMOUNT
                   MOVE SPACES TO ED-VALUES
                   MOVE WS-EDIT-OUT TO ED-VALUE (1)
                   MOVE 'BI508E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
                   SET WS-ERROR-PAYAMT TO TRUE
               END-IF
           END-IF.

      * BR-28: lock the reservation and the room and compare both
      * counters; a posting or a night audit meanwhile shows BI005E
      * with the new balance.
       APPLY-CHECK-OUT.
           PERFORM END-CONFIRM
           MOVE FO-SHOWN-RESNO TO WS-RES-NO
           MOVE CA-CNT-VALUE (WS-SLOT-RSV) TO WS-SEEN-RSV-COUNT
           MOVE CA-CNT-VALUE (WS-SLOT-ROM) TO WS-SEEN-ROM-COUNT
           PERFORM LOCK-RESERVATION
           EVALUATE TRUE
               WHEN WS-RECORD-GONE
                   PERFORM SHOW-REMOVED
               WHEN NOT RSV-ST-CHECKED-IN
                   PERFORM ROLL-BACK
                   PERFORM REFRESH-STAY
                   PERFORM SHOW-SAME-PAGE
                   MOVE 'BI512E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN RSV-CHANGE-COUNT NOT = WS-SEEN-RSV-COUNT
                   PERFORM SHOW-CHANGED-DATA
               WHEN OTHER
                   MOVE RSV-ROOM TO WS-ROOM-NO
                   PERFORM LOCK-ROOM
                   IF WS-RECORD-GONE
                      OR ROM-CHANGE-COUNT NOT = WS-SEEN-ROM-COUNT
                       PERFORM SHOW-CHANGED-DATA
                   ELSE
                       PERFORM CLOSE-STAY
                   END-IF
           END-EVALUATE.

      * Posts the nights and the payment, then closes the stay and
      * frees the room; all of it commits together (BR-27).
       CLOSE-STAY.
           MOVE RSV-NEXT-SEQ TO WS-NEXT-SEQ
           SET WS-NIGHTS-INSERT TO TRUE
           PERFORM PRICE-REMAINING-NIGHTS
           PERFORM READ-TOTALS
           IF WS-BALANCE NOT = FO-C-DUE
               PERFORM SHOW-CHANGED-DATA
           ELSE
               IF FO-C-DUE NOT = ZERO
                   PERFORM POST-PAYMENT
               END-IF
               PERFORM UPDATE-RESERVATION
               IF WS-UPDATE-DONE
                   PERFORM UPDATE-ROOM
               END-IF
               IF WS-UPDATE-DONE
                   PERFORM PREPARE-AUDIT
                   MOVE 'O' TO AU-ACTION
                   PERFORM WRITE-AUDIT
                   PERFORM COMMIT-UPDATE
                   MOVE SPACES TO FO-PAYMETH FO-PAYAMT
                   PERFORM REFRESH-STAY
                   PERFORM SHOW-LAST-PAGE
                   MOVE WS-ROOM-NO TO WS-ROOM-EDIT
                   MOVE SPACES TO ED-VALUES
                   MOVE WS-ROOM-EDIT TO ED-VALUE (1)
                   MOVE 'BI509I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
               ELSE
                   PERFORM SHOW-CHANGED-DATA
               END-IF
           END-IF.

      * BR-20: the guest pays exactly the balance, so the CASH or CARD
      * line carries the negated due; a refund line is positive.
       POST-PAYMENT.
           IF FO-PAYMETH = 'CA'
               MOVE 'CASH' TO CHG-CODE
           ELSE
               MOVE 'CARD' TO CHG-CODE
           END-IF
           PERFORM READ-CHARGE-CODE
           IF WS-RECORD-GONE
               MOVE 'POST-PAYMENT' TO ER-PARAGRAPH
               MOVE 'SELECT BICHG' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           MOVE CHG-CODE TO FOL-CODE
           MOVE CHG-DESC TO FOL-DESC
           COMPUTE FOL-AMOUNT = ZERO - FO-C-DUE
           COMPUTE FOL-TAX ROUNDED = FOL-AMOUNT * CHG-TAXRATE / 100
           MOVE WS-BUS-ISO TO FOL-DATE
           PERFORM INSERT-FOLIO-LINE.

      * BR-20: end is the earlier of the business date and the
      * departure, but at least the day after arrival; every night
      * after RSV_POSTED_THRU and before end is priced by R01, and
      * inserted as a ROOM line (BR-19) when WS-NIGHTS-INSERT.
       PRICE-REMAINING-NIGHTS.
           MOVE ZERO TO WS-NIGHTS-ADDED WS-NIGHTS-NET WS-NIGHTS-TAX
           COMPUTE WS-BUS-DAY =
               FUNCTION INTEGER-OF-DATE (WS-BUSINESS-DATE)
           MOVE RSV-ARRIVAL TO ED-DATE-TEXT
           PERFORM DAY-OF-ISO-DATE
           MOVE WS-NIGHT-DAY TO WS-ARRIVAL-DAY
           MOVE RSV-DEPART TO ED-DATE-TEXT
           PERFORM DAY-OF-ISO-DATE
           MOVE WS-NIGHT-DAY TO WS-DEPART-DAY
           IF WS-BUS-DAY < WS-DEPART-DAY
               MOVE WS-BUS-DAY TO WS-END-DAY
           ELSE
               MOVE WS-DEPART-DAY TO WS-END-DAY
           END-IF
           IF WS-END-DAY NOT > WS-ARRIVAL-DAY
               COMPUTE WS-END-DAY = WS-ARRIVAL-DAY + 1
           END-IF
           IF RSV-POSTED-THRU = SPACES
               MOVE WS-ARRIVAL-DAY TO WS-START-DAY
           ELSE
               MOVE RSV-POSTED-THRU TO ED-DATE-TEXT
               PERFORM DAY-OF-ISO-DATE
               COMPUTE WS-START-DAY = WS-NIGHT-DAY + 1
           END-IF
           MOVE RSV-ROOM TO WS-ROOM-EDIT
           PERFORM READ-ROOM-TAXRATE
           PERFORM PRICE-ONE-NIGHT
               VARYING WS-NIGHT-DAY FROM WS-START-DAY BY 1
               UNTIL WS-NIGHT-DAY NOT < WS-END-DAY.

       PRICE-ONE-NIGHT.
           COMPUTE WS-NIGHT-DATE =
               FUNCTION DATE-OF-INTEGER (WS-NIGHT-DAY)
           SET PR-PRICE-NIGHT TO TRUE
           MOVE RSV-RATE TO PR-RATE
           MOVE RSV-DISC TO PR-DISC
           MOVE WS-ROOM-TAXRATE TO PR-TAXRATE
           MOVE WS-NIGHT-DATE TO PR-FROM
           MOVE ZERO TO PR-TO
           CALL WS-PRICER USING BIDCPRIC
           IF NOT PR-RC-OK
               MOVE 'PRICE-ONE-NIGHT' TO ER-PARAGRAPH
               MOVE 'CALL BIDR01' TO ER-COMMAND
               MOVE 'R01 REFUSED A NIGHT OF THE STAY' TO ER-DETAIL
               PERFORM LEAVE-FOR-ERROR-HANDLER
           END-IF
           ADD 1 TO WS-NIGHTS-ADDED
           ADD PR-NET TO WS-NIGHTS-NET
           ADD PR-TAX TO WS-NIGHTS-TAX
           IF WS-NIGHTS-INSERT
               MOVE WS-NIGHT-DATE TO ED-DATE
               SET ED-DATE-FROM-NUMBER TO TRUE
               PERFORM CALL-EDIT-SERVICES
               MOVE ED-DATE-TEXT TO FOL-DATE
               MOVE 'ROOM' TO FOL-CODE
               MOVE SPACES TO FOL-DESC
               STRING 'Room ' DELIMITED BY SIZE
                      WS-ROOM-EDIT DELIMITED BY SIZE
                      ' night ' DELIMITED BY SIZE
                      ED-DATE-TEXT DELIMITED BY SIZE
                 INTO FOL-DESC
               END-STRING
               MOVE PR-NET TO FOL-AMOUNT
               MOVE PR-TAX TO FOL-TAX
               PERFORM INSERT-FOLIO-LINE
           END-IF.

      * ED-DATE-TEXT (YYYY-MM-DD) in, its day number out.
       DAY-OF-ISO-DATE.
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF NOT ED-RC-OK
               MOVE 'DAY-OF-ISO-DATE' TO ER-PARAGRAPH
               MOVE 'SELECT BIRSV' TO ER-COMMAND
               MOVE 'A STAY DATE OF THE RESERVATION IS NOT VALID'
                 TO ER-DETAIL
               PERFORM LEAVE-FOR-ERROR-HANDLER
           END-IF
           COMPUTE WS-NIGHT-DAY = FUNCTION INTEGER-OF-DATE (ED-DATE).

      * BR-20: status O; an early check-out moves the departure to
      * end; RSV_POSTED_THRU moves to the last night posted.
       UPDATE-RESERVATION.
           MOVE WS-SEEN-RSV-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           MOVE WS-RES-NO TO RSV-NUMBER
           MOVE WS-NEXT-SEQ TO RSV-NEXT-SEQ
           MOVE ZERO TO RSV-DEPART-NI
           IF WS-END-DAY < WS-DEPART-DAY
               COMPUTE ED-DATE = FUNCTION DATE-OF-INTEGER (WS-END-DAY)
               SET ED-DATE-FROM-NUMBER TO TRUE
               PERFORM CALL-EDIT-SERVICES
               MOVE ED-DATE-TEXT TO RSV-DEPART
           END-IF
           IF WS-NIGHTS-ADDED > ZERO
               COMPUTE ED-DATE =
                   FUNCTION DATE-OF-INTEGER (WS-END-DAY - 1)
               SET ED-DATE-FROM-NUMBER TO TRUE
               PERFORM CALL-EDIT-SERVICES
               MOVE ED-DATE-TEXT TO RSV-POSTED-THRU
               MOVE ZERO TO RSV-POSTED-THRU-NI
           END-IF
           EXEC SQL
               UPDATE BIRSV SET
                      RSV_STATUS = 'O',
                      RSV_DEPART = :RSV-DEPART :RSV-DEPART-NI,
                      RSV_POSTED_THRU =
                          :RSV-POSTED-THRU :RSV-POSTED-THRU-NI,
                      RSV_NEXT_SEQ = :RSV-NEXT-SEQ,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE RSV_NUMBER = :RSV-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           PERFORM TEST-UPDATE
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'UPDATE-RESERVATION' TO ER-PARAGRAPH
               MOVE 'UPDATE BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * BR-20: the room is vacant and dirty.
       UPDATE-ROOM.
           MOVE WS-SEEN-ROM-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           MOVE WS-ROOM-NO TO ROM-NUMBER
           EXEC SQL
               UPDATE BIROM SET
                      ROM_OCCUPIED_BY = 0,
                      ROM_HKEEP = 'D',
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE ROM_NUMBER = :ROM-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           PERFORM TEST-UPDATE
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'UPDATE-ROOM' TO ER-PARAGRAPH
               MOVE 'UPDATE BIROM' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * Outcomes shared by both updates, and the unit of work.
      *---------------------------------------------------------------*

      * BI010E: the reservation was removed meanwhile.
       SHOW-REMOVED.
           PERFORM ROLL-BACK
           PERFORM CLEAR-FOLIO
           MOVE 'BI010E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-ERROR-RESNO TO TRUE.

      * BI005E with the current data; the confirm state ends.
       SHOW-CHANGED-DATA.
           PERFORM ROLL-BACK
           PERFORM END-CONFIRM
           PERFORM REFRESH-STAY
           IF WS-NO-ERROR
               PERFORM SHOW-SAME-PAGE
               MOVE 'BI005E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

       TEST-UPDATE.
           IF SQLCODE = 0
               SET WS-UPDATE-DONE TO TRUE
           ELSE
               SET WS-UPDATE-MISSED TO TRUE
           END-IF.

      * CHANGE-COUNT wraps from 9999999 to 0.
       NEXT-COUNT.
           IF WS-OLD-COUNT = 9999999
               MOVE ZERO TO WS-NEW-COUNT
           ELSE
               COMPUTE WS-NEW-COUNT = WS-OLD-COUNT + 1
           END-IF.

      * The audit record of the reservation; the caller sets the
      * action letter: P posting, O check-out.
       PREPARE-AUDIT.
           INITIALIZE BIDCAUD
           MOVE WS-BUSINESS-DATE TO AU-BUSINESS-DATE
           MOVE EIBTRNID TO AU-TRANSID
           MOVE WS-FUNCTION TO AU-FUNCTION
           MOVE 'RSV' TO AU-FILE
           MOVE WS-RES-NO TO AU-KEY
           MOVE EIBTRMID TO AU-TERMID.

      * Written inside the unit of work, so a rollback drops it too.
       WRITE-AUDIT.
           EXEC CICS WRITEQ TD QUEUE('BDAU')
                FROM(BIDCAUD)
                LENGTH(LENGTH OF BIDCAUD)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'WRITE-AUDIT' TO ER-PARAGRAPH
               MOVE 'WRITEQ TD BDAU' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * BR-27: the lines, the updates and the audit record commit
      * together.
       COMMIT-UPDATE.
           EXEC CICS SYNCPOINT
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'COMMIT-UPDATE' TO ER-PARAGRAPH
               MOVE 'SYNCPOINT' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * Drops the lines inserted so far and releases the locks.
       ROLL-BACK.
           EXEC CICS SYNCPOINT ROLLBACK
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'ROLL-BACK' TO ER-PARAGRAPH
               MOVE 'SYNCPOINT ROLLBACK' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * Db2 access.
      *---------------------------------------------------------------*

      * The reservation joined with its guest.
       READ-RESERVATION.
           MOVE WS-RES-NO TO RSV-NUMBER
           EXEC SQL
               SELECT R.RSV_ARRIVAL, R.RSV_DEPART, R.RSV_STATUS,
                      R.RSV_ROOM, R.RSV_RATE, R.RSV_DISC,
                      R.RSV_POSTED_THRU, R.RSV_NEXT_SEQ,
                      R.CHANGE_COUNT, G.GST_LAST, G.GST_FIRST
                 INTO :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                      :RSV-DEPART :RSV-DEPART-NI, :RSV-STATUS,
                      :RSV-ROOM, :RSV-RATE, :RSV-DISC,
                      :RSV-POSTED-THRU :RSV-POSTED-THRU-NI,
                      :RSV-NEXT-SEQ, :RSV-CHANGE-COUNT,
                      :GST-LAST, :GST-FIRST
                 FROM BIRSV R, BIGST G
                WHERE R.RSV_NUMBER = :RSV-NUMBER
                  AND G.GST_NUMBER = R.RSV_GUEST
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-RECORD-FOUND TO TRUE
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'READ-RESERVATION' TO ER-PARAGRAPH
                   MOVE 'SELECT BIRSV JOIN' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * F10: the same join, the row keeping its update lock until the
      * commit or rollback.
       LOCK-RESERVATION.
           MOVE WS-RES-NO TO RSV-NUMBER
           EXEC SQL
               SELECT R.RSV_ARRIVAL, R.RSV_DEPART, R.RSV_STATUS,
                      R.RSV_ROOM, R.RSV_RATE, R.RSV_DISC,
                      R.RSV_POSTED_THRU, R.RSV_NEXT_SEQ,
                      R.CHANGE_COUNT, G.GST_LAST, G.GST_FIRST
                 INTO :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                      :RSV-DEPART :RSV-DEPART-NI, :RSV-STATUS,
                      :RSV-ROOM, :RSV-RATE, :RSV-DISC,
                      :RSV-POSTED-THRU :RSV-POSTED-THRU-NI,
                      :RSV-NEXT-SEQ, :RSV-CHANGE-COUNT,
                      :GST-LAST, :GST-FIRST
                 FROM BIRSV R, BIGST G
                WHERE R.RSV_NUMBER = :RSV-NUMBER
                  AND G.GST_NUMBER = R.RSV_GUEST
                 WITH RS USE AND KEEP UPDATE LOCKS
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-RECORD-FOUND TO TRUE
                   IF RSV-POSTED-THRU-NI < 0
                       MOVE SPACES TO RSV-POSTED-THRU
                   END-IF
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'LOCK-RESERVATION' TO ER-PARAGRAPH
                   MOVE 'SELECT BIRSV FOR UPDATE' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

       READ-ROOM.
           MOVE WS-ROOM-NO TO ROM-NUMBER
           EXEC SQL
               SELECT ROM_OCCUPIED_BY, CHANGE_COUNT
                 INTO :ROM-OCCUPIED-BY, :ROM-CHANGE-COUNT
                 FROM BIROM
                WHERE ROM_NUMBER = :ROM-NUMBER
           END-EXEC
           PERFORM TEST-ROOM-READ.

      * F10: the room row keeps its update lock until the commit.
       LOCK-ROOM.
           MOVE WS-ROOM-NO TO ROM-NUMBER
           EXEC SQL
               SELECT ROM_OCCUPIED_BY, CHANGE_COUNT
                 INTO :ROM-OCCUPIED-BY, :ROM-CHANGE-COUNT
                 FROM BIROM
                WHERE ROM_NUMBER = :ROM-NUMBER
                 WITH RS USE AND KEEP UPDATE LOCKS
           END-EXEC
           PERFORM TEST-ROOM-READ.

       TEST-ROOM-READ.
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-RECORD-FOUND TO TRUE
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'READ-ROOM' TO ER-PARAGRAPH
                   MOVE 'SELECT BIROM' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * CHG-CODE in; WS-RECORD-GONE when the code does not exist.
       READ-CHARGE-CODE.
           EXEC SQL
               SELECT CHG_DESC, CHG_KIND, CHG_TAXRATE
                 INTO :CHG-DESC, :CHG-KIND, :CHG-TAXRATE
                 FROM BICHG
                WHERE CHG_CODE = :CHG-CODE
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-RECORD-FOUND TO TRUE
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'READ-CHARGE-CODE' TO ER-PARAGRAPH
                   MOVE 'SELECT BICHG' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * BR-11 and BR-13: room nights take the tax rate of ROOM in
      * force now.
       READ-ROOM-TAXRATE.
           EXEC SQL
               SELECT CHG_TAXRATE
                 INTO :CHG-TAXRATE
                 FROM BICHG
                WHERE CHG_CODE = 'ROOM'
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'READ-ROOM-TAXRATE' TO ER-PARAGRAPH
               MOVE 'SELECT BICHG ROOM' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           MOVE CHG-TAXRATE TO WS-ROOM-TAXRATE.

      * FOL-CODE, FOL-DESC, FOL-DATE, FOL-AMOUNT and FOL-TAX in; the
      * line takes the next sequence of the reservation.
       INSERT-FOLIO-LINE.
           MOVE WS-RES-NO TO FOL-RESNO
           MOVE WS-NEXT-SEQ TO FOL-SEQ
           MOVE ZERO TO FOL-DATE-NI FOL-CHANGE-COUNT
           EXEC SQL
               INSERT INTO BIFOL
                   (FOL_RESNO, FOL_SEQ, FOL_DATE, FOL_CODE, FOL_DESC,
                    FOL_AMOUNT, FOL_TAX, CHANGE_COUNT)
               VALUES
                   (:FOL-RESNO, :FOL-SEQ, :FOL-DATE :FOL-DATE-NI,
                    :FOL-CODE, :FOL-DESC, :FOL-AMOUNT, :FOL-TAX,
                    :FOL-CHANGE-COUNT)
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'INSERT-FOLIO-LINE' TO ER-PARAGRAPH
               MOVE 'INSERT BIFOL' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           ADD 1 TO WS-NEXT-SEQ.

      *---------------------------------------------------------------*
      * TS queue BIDQ plus EIBTRMID: one item per page visited.
      *---------------------------------------------------------------*

      * Item CA-PAGE-NO; found only when it belongs to this folio.
       READ-PAGE-ITEM.
           MOVE CA-PAGE-NO TO WS-TS-ITEM
           MOVE LENGTH OF WS-TS-RECORD TO WS-TS-LENGTH
           EXEC CICS READQ TS QUEUE(WS-TS-QUEUE)
                INTO(WS-TS-RECORD)
                LENGTH(WS-TS-LENGTH)
                ITEM(WS-TS-ITEM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   IF TS-OWNER = WS-FUNCTION
                      AND TS-RES-NO = WS-RES-NO
                       SET WS-QUEUE-FOUND TO TRUE
                   ELSE
                       SET WS-QUEUE-MISSING TO TRUE
                   END-IF
               WHEN DFHRESP(QIDERR)
               WHEN DFHRESP(ITEMERR)
                   SET WS-QUEUE-MISSING TO TRUE
               WHEN OTHER
                   MOVE 'READ-PAGE-ITEM' TO ER-PARAGRAPH
                   MOVE 'READQ TS BIDQ' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE.

      * Rewrites item CA-PAGE-NO, or adds it as the next item; pages
      * are visited in order, so the next item has that number.
       WRITE-PAGE-ITEM.
           MOVE CA-PAGE-NO TO WS-TS-ITEM
           MOVE WS-FUNCTION TO TS-OWNER
           MOVE WS-RES-NO TO TS-RES-NO
           MOVE WS-FIRST-SEQ TO TS-FIRST-SEQ
           EXEC CICS WRITEQ TS QUEUE(WS-TS-QUEUE)
                FROM(WS-TS-RECORD)
                LENGTH(LENGTH OF WS-TS-RECORD)
                ITEM(WS-TS-ITEM)
                REWRITE
                MAIN
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP = DFHRESP(QIDERR) OR WS-RESP = DFHRESP(ITEMERR)
               EXEC CICS WRITEQ TS QUEUE(WS-TS-QUEUE)
                    FROM(WS-TS-RECORD)
                    LENGTH(LENGTH OF WS-TS-RECORD)
                    ITEM(WS-TS-ITEM)
                    MAIN
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'WRITE-PAGE-ITEM' TO ER-PARAGRAPH
               MOVE 'WRITEQ TS BIDQ' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * A missing queue is fine: no folio was paged.
       DELETE-QUEUE.
           EXEC CICS DELETEQ TS QUEUE(WS-TS-QUEUE)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
              AND WS-RESP NOT = DFHRESP(QIDERR)
               MOVE 'DELETE-QUEUE' TO ER-PARAGRAPH
               MOVE 'DELETEQ TS BIDQ' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * Numbers, edit services, messages and failures.
      *---------------------------------------------------------------*

      * WS-NUM-TEXT in; leading and trailing spaces are ignored, and
      * the rest must be digits.
       PARSE-NUMBER.
           MOVE ZERO TO WS-NUM-VALUE
           MOVE FUNCTION TRIM (WS-NUM-TEXT) TO WS-NUM-TEXT
           PERFORM VARYING WS-NUM-LENGTH FROM LENGTH OF WS-NUM-TEXT
                   BY -1
                   UNTIL WS-NUM-LENGTH = ZERO
                      OR WS-NUM-TEXT (WS-NUM-LENGTH:1) NOT = SPACE
               CONTINUE
           END-PERFORM
           EVALUATE TRUE
               WHEN WS-NUM-LENGTH = ZERO
                   SET WS-NUM-EMPTY TO TRUE
               WHEN WS-NUM-TEXT (1:WS-NUM-LENGTH) IS NUMERIC
                   SET WS-NUM-GOOD TO TRUE
                   COMPUTE WS-NUM-VALUE =
                       FUNCTION NUMVAL (WS-NUM-TEXT (1:WS-NUM-LENGTH))
               WHEN OTHER
                   SET WS-NUM-BAD TO TRUE
           END-EVALUATE.

      * WS-EDIT-IN in, its message form out in WS-EDIT-OUT.
       EDIT-AMOUNT.
           MOVE WS-EDIT-IN TO ED-AMOUNT
           SET ED-EDIT-AMOUNT TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-AMOUNT-TEXT TO WS-EDIT-OUT.

      * ED-MSG-ID in, the formatted message line out in WS-MESSAGE.
       FORMAT-MESSAGE.
           MOVE SPACES TO ED-VALUES
           PERFORM FORMAT-MESSAGE-VALUES.

      * The same with the values the caller put in ED-VALUES.
       FORMAT-MESSAGE-VALUES.
           SET ED-FORMAT-MESSAGE TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-MSG-LINE TO WS-MESSAGE.

       CALL-EDIT-SERVICES.
           CALL 'BIDR02' USING BIDCEDIT.

       CICS-FAILURE.
           SET ER-KIND-CICS TO TRUE
           MOVE WS-RESP TO ER-RESP
           MOVE WS-RESP2 TO ER-RESP2
           PERFORM LEAVE-FOR-ERROR-HANDLER.

       SQL-FAILURE.
           SET ER-KIND-SQL TO TRUE
           MOVE SQLCODE TO ER-SQLCODE
           MOVE SQLSTATE TO ER-SQLSTATE
           MOVE SQLERRMC TO ER-DETAIL
           PERFORM LEAVE-FOR-ERROR-HANDLER.

      * Roll back first, so the handler finds no open unit of work.
       LEAVE-FOR-ERROR-HANDLER.
           MOVE WS-PROGRAM TO ER-PROGRAM
           MOVE WS-FUNCTION TO ER-FUNCTION
           MOVE EIBTRNID TO ER-TRANSID
           MOVE EIBTRMID TO ER-TERMID
           EXEC CICS SYNCPOINT ROLLBACK
                RESP(WS-RESP)
           END-EXEC
           IF WS-RESP = DFHRESP(NORMAL)
               SET ER-ROLLED-BACK TO TRUE
           END-IF
           EXEC CICS XCTL PROGRAM('BIDE00')
                COMMAREA(BIDCERR)
                LENGTH(LENGTH OF BIDCERR)
           END-EXEC.
