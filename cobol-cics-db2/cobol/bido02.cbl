       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO02.
      *****************************************************************
      * BIDO02: Big Iron Inn reservation F02, variant D.
      * Transaction BD02, screen BI02A in mapset BIDM02.
      *
      * Creates, changes, cancels or shows one reservation, chosen by
      * the action letter N, C, X or I. Pseudo-conversational: each
      * task ends with RETURN TRANSID and the context area BIDCCOMM.
      * CA-INPUT keeps the screen, the mode of its fields and the
      * values checked at Enter, so F10 applies exactly what the
      * user saw (two-step update).
      * - First entry: EIBCALEN zero or another owner in CA-PROGRAM.
      *   F01 hands over action N with a room type and a stay in
      *   CA-LINK; F03 hands over action I with CA-RES-NO and sets
      *   CA-RETURN-FUNCTION, so F12 goes back to its list page.
      * - N: Enter checks guest, room type, stay, guests, free rooms
      *   (BR-07) and deposit (BR-14); F10 takes the next number from
      *   BICTL under an update lock (BR-30), inserts the reservation
      *   and, for a deposit, a DEPO folio line.
      * - C: the first Enter shows a booked reservation and opens room
      *   type, dates and guests; the next Enter checks them (BR-15);
      *   F10 updates the reservation.
      * - X: Enter shows the late fee, if any (BR-16); F10 cancels
      *   and inserts a CANX folio line for a fee.
      * - I: Enter shows the reservation, its estimate and balance.
      * Every F10 locks the control row first, which serializes the
      * bookings and changes that recount free rooms, and refuses
      * updates while the night audit runs (BR-29). It re-reads each
      * record and compares CHANGE-COUNT with the context area
      * (BR-28), rechecks every rule, writes one audit record to TD
      * queue BDAU and commits with SYNCPOINT (BR-27).
      * An unexpected RESP or SQLCODE rolls back and passes control
      * to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO02'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F02'.
       01  WS-SCREEN-ID                PIC X(5)  VALUE 'BI02A'.
      * The pricing routine is called dynamically through this name.
       01  WS-PRICER                   PIC X(8)  VALUE 'BIDR01'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
       01  WS-LIMITS.
           05  WS-MAX-NIGHTS           PIC 9(2)  VALUE 14.
           05  WS-MAX-LEAD-DAYS        PIC 9(3)  VALUE 365.
      *    BR-16: canceling is free this many days before arrival.
           05  WS-FREE-CANCEL-DAYS     PIC 9     VALUE 2.
      * The screen, kept in CA-INPUT between tasks.
       01  WS-RES-INPUT.
      *    The input fields as typed or as last shown.
           05  RI-FIELDS.
               10  RI-ACTION           PIC X.
               10  RI-RESNO            PIC X(7).
               10  RI-GUESTNO          PIC X(6).
               10  RI-TYPE             PIC X(3).
               10  RI-ARRIVAL          PIC X(10).
               10  RI-DEPART           PIC X(10).
               10  RI-GUESTS           PIC X.
               10  RI-DEPOSIT          PIC X(10).
      *    The output fields; the flags tell which groups show.
           05  RI-SHOWN.
               10  RI-GNAME            PIC X(46).
               10  RI-LOYALTY          PIC X(6).
               10  RI-TDESC            PIC X(30).
               10  RI-STATUS           PIC X(11).
               10  RI-ROOM             PIC 9(3).
               10  RI-NIGHTS           PIC 9(2).
               10  RI-RATE             PIC S9(5)V99 COMP-3.
               10  RI-DISC             PIC 9(2).
               10  RI-ESTIMATE         PIC S9(7)V99 COMP-3.
               10  RI-ESTTAX           PIC S9(7)V99 COMP-3.
               10  RI-BALANCE          PIC S9(7)V99 COMP-3.
               10  RI-STAY-FLAG        PIC X.
                   88  RI-STAY-SHOWN           VALUE 'Y'.
                   88  RI-STAY-HIDDEN          VALUE 'N'.
               10  RI-RECORD-FLAG      PIC X.
                   88  RI-RECORD-SHOWN         VALUE 'Y'.
                   88  RI-RECORD-HIDDEN        VALUE 'N'.
      *    Which fields take input outside the confirm state.
           05  RI-MODE                 PIC X.
      *        Every field open: a fresh screen or action N.
               88  RI-MODE-OPEN                VALUE SPACE.
      *        A reservation shown: only action and number open.
               88  RI-MODE-SHOWN               VALUE 'S'.
      *        C after the first Enter: type, dates and guests open.
               88  RI-MODE-CHANGE              VALUE 'C'.
      *        N booked: every field protected until F12 or F3.
               88  RI-MODE-DONE                VALUE 'D'.
      *    Action and number of the last Enter; a change restarts.
           05  RI-LAST-ACTION          PIC X.
           05  RI-LAST-RESNO           PIC X(7).
      *    The values checked at Enter, applied by F10.
           05  RI-CHECKED.
               10  RC-GUEST            PIC 9(6).
               10  RC-TYPE             PIC X(3).
               10  RC-ARRIVAL          PIC 9(8).
               10  RC-DEPART           PIC 9(8).
               10  RC-GUESTS           PIC 9.
               10  RC-DEPOSIT          PIC S9(7)V99 COMP-3.
               10  RC-RATE             PIC S9(5)V99 COMP-3.
               10  RC-DISC             PIC 9(2).
               10  RC-ESTIMATE         PIC S9(7)V99 COMP-3.
               10  RC-FEE              PIC S9(7)V99 COMP-3.
      *    The reservation as read by the first Enter of C.
           05  RI-ORIGINAL.
               10  RO-TYPE             PIC X(3).
               10  RO-ARRIVAL          PIC 9(8).
               10  RO-DEPART           PIC 9(8).
               10  RO-GUESTS           PIC 9.
               10  RO-RATE             PIC S9(5)V99 COMP-3.
               10  RO-DISC             PIC 9(2).
      * Slots of CA-COUNTER: the counters seen at Enter.
       01  WS-SLOTS.
           05  WS-SLOT-RSV             PIC 9     VALUE 1.
           05  WS-SLOT-RTY             PIC 9     VALUE 2.
           05  WS-SLOT-GST             PIC 9     VALUE 3.
      * The stay as checked: dates CCYYMMDD and day numbers.
       01  WS-STAY.
           05  WS-BUSINESS-DATE        PIC 9(8).
           05  WS-BUSINESS-DAY         PIC 9(7).
           05  WS-ARRIVAL-DATE         PIC 9(8).
           05  WS-ARRIVAL-DAY          PIC 9(7).
           05  WS-DEPART-DATE          PIC 9(8).
           05  WS-DEPART-DAY           PIC 9(7).
           05  WS-NIGHTS               PIC 9(3).
           05  WS-GUESTS               PIC 9.
           05  WS-NIGHT-DAY            PIC 9(7).
           05  WS-NIGHT-DATE           PIC 9(8).
           05  WS-LEAD-DAYS            PIC S9(7).
       01  WS-VALUES.
           05  WS-RES-NO               PIC 9(7).
           05  WS-GUEST-NO             PIC 9(6).
           05  WS-RATE                 PIC S9(5)V99 COMP-3.
           05  WS-DISC                 PIC 9(2).
           05  WS-MAXOCC               PIC 9.
           05  WS-DEPOSIT              PIC S9(7)V99 COMP-3.
           05  WS-ESTIMATE             PIC S9(7)V99 COMP-3.
           05  WS-ESTTAX               PIC S9(7)V99 COMP-3.
           05  WS-FEE                  PIC S9(7)V99 COMP-3.
           05  WS-ROOM-TAXRATE         PIC S9(2)V99 COMP-3.
           05  WS-FREE                 PIC S9(5).
           05  WS-FREE-LOWEST          PIC S9(5).
      *    Counters seen at Enter, kept while F10 re-reads records.
           05  WS-SEEN-GST-COUNT       PIC 9(7).
           05  WS-SEEN-RTY-COUNT       PIC 9(7).
      * A number field: trimmed text in, its value out.
       01  WS-NUMBER-CHECK.
           05  WS-NUM-TEXT             PIC X(7).
           05  WS-NUM-DIGITS           PIC 9(2).
           05  WS-NUM-SPACES           PIC 9(2).
           05  WS-NUM-VALUE            PIC 9(7).
           05  WS-NUM-FLAG             PIC X.
               88  WS-NUM-GOOD                 VALUE 'G'.
               88  WS-NUM-EMPTY                VALUE 'E'.
               88  WS-NUM-BAD                  VALUE 'B'.
       01  WS-FLAGS.
           05  WS-SEND-MODE            PIC X.
               88  WS-SEND-ERASE               VALUE 'E'.
               88  WS-SEND-DATA                VALUE 'D'.
      *    The field in error, and the field that takes the cursor.
           05  WS-ERROR-FIELD          PIC X.
               88  WS-NO-ERROR                 VALUE SPACE.
               88  WS-ERROR-ACTION             VALUE 'A'.
               88  WS-ERROR-RESNO              VALUE 'R'.
               88  WS-ERROR-GUESTNO            VALUE 'G'.
               88  WS-ERROR-TYPE               VALUE 'T'.
               88  WS-ERROR-ARRIVAL            VALUE 'V'.
               88  WS-ERROR-DEPART             VALUE 'D'.
               88  WS-ERROR-GUESTS             VALUE 'N'.
               88  WS-ERROR-DEPOSIT            VALUE 'P'.
           05  WS-CURSOR-FIELD         PIC X.
               88  WS-CURSOR-DEFAULT           VALUE SPACE.
               88  WS-CURSOR-GUESTNO           VALUE 'G'.
               88  WS-CURSOR-TYPE              VALUE 'T'.
      *    At F10 a record missing means another user removed it.
           05  WS-CHECK-PASS           PIC X.
               88  WS-FIRST-CHECK              VALUE 'F'.
               88  WS-RECHECK                  VALUE 'R'.
           05  WS-RECORD-STATE         PIC X.
               88  WS-RECORD-FOUND             VALUE 'F'.
               88  WS-RECORD-GONE              VALUE 'G'.
      *    BR-04 applies to a new arrival date only (BR-15).
           05  WS-LEAD-CHECK           PIC X.
               88  WS-CHECK-LEAD               VALUE 'Y'.
               88  WS-SKIP-LEAD                VALUE 'N'.
       01  WS-EDITS.
           05  WS-NIGHTS-EDIT          PIC Z9.
           05  WS-RATE-EDIT            PIC ZZ,ZZ9.99.
           05  WS-DISC-EDIT.
               10  WS-DISC-DIGITS      PIC Z9.
               10  FILLER              PIC X     VALUE '%'.
           05  WS-TOTAL-EDIT           PIC ZZZ,ZZ9.99.
           05  WS-BALANCE-EDIT         PIC -ZZZ,ZZ9.99.
           05  WS-ROOM-EDIT            PIC 9(3).
           05  WS-MAXOCC-EDIT          PIC 9.
       01  WS-DATE-TEXT                PIC X(10).
       01  WS-MESSAGE                  PIC X(79).
           EXEC SQL INCLUDE SQLCA END-EXEC.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  WS-HOST.
           05  WS-CAPACITY             PIC S9(9) USAGE COMP-3.
           05  WS-BOOKED               PIC S9(9) USAGE COMP-3.
           05  WS-NIGHT-TEXT           PIC X(10).
           05  WS-TYPE-CODE            PIC X(3).
           05  WS-EXCLUDE-RESNO        PIC S9(7) USAGE COMP-3.
           05  WS-OLD-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-NEW-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-BALANCE-SUM          PIC S9(9)V99 USAGE COMP-3.
           05  WS-BALANCE-NI           PIC S9(4) USAGE COMP-5.
           05  WS-BUS-ISO              PIC X(10).
           EXEC SQL END DECLARE SECTION END-EXEC.
       COPY BIDCCTL.
       COPY BIDCRSV.
       COPY BIDCGST.
       COPY BIDCRTY.
       COPY BIDCFOL.
       COPY BIDCCHG.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCPRIC.
       COPY BIDCERR.
       COPY BIDM02.
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       RESERVATION-MAIN.
           EXEC CICS HANDLE ABEND PROGRAM('BIDE00') END-EXEC
           IF EIBCALEN = LENGTH OF BIDCCOMM
               MOVE DFHCOMMAREA (1:LENGTH OF BIDCCOMM) TO BIDCCOMM
           ELSE
               INITIALIZE BIDCCOMM
           END-IF
           PERFORM READ-CONTROL
           SET WS-NO-ERROR TO TRUE
           SET WS-CURSOR-DEFAULT TO TRUE
           SET WS-FIRST-CHECK TO TRUE
           MOVE SPACES TO WS-MESSAGE
           IF EIBCALEN = 0 OR NOT CA-VALID
              OR CA-PROGRAM NOT = WS-PROGRAM
               PERFORM START-RESERVATION
           ELSE
               MOVE CA-INPUT (1:LENGTH OF WS-RES-INPUT)
                 TO WS-RES-INPUT
               PERFORM SET-CONTEXT
               IF CA-STATE-CONFIRM
                   EVALUATE EIBAID
                       WHEN DFHPF3
                           PERFORM RETURN-TO-MENU
                       WHEN DFHPF10
                           PERFORM CONFIRM-UPDATE
                       WHEN DFHPF12
                           PERFORM LEAVE-CONFIRM
                       WHEN OTHER
                           PERFORM REJECT-KEY
                   END-EVALUATE
               ELSE
                   EVALUATE EIBAID
                       WHEN DFHENTER
                           PERFORM CHECK-ENTRIES
                       WHEN DFHPF3
                           PERFORM RETURN-TO-MENU
                       WHEN DFHPF10
                           PERFORM NOTHING-TO-CONFIRM
                       WHEN DFHPF12
                           PERFORM GO-BACK
                       WHEN OTHER
                           PERFORM REJECT-KEY
                   END-EVALUATE
               END-IF
           END-IF
           EXEC CICS RETURN TRANSID('BD02')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'RESERVATION-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD02' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      *---------------------------------------------------------------*
      * Session handling: first entry, context, keys and screen I/O.
      *---------------------------------------------------------------*

      * First display. CA-LINK and CA-PAGING stay as the caller left
      * them, so F12 can resume the F03 list page.
       START-RESERVATION.
           IF EIBCALEN = 0 OR NOT CA-VALID
               INITIALIZE BIDCCOMM
               SET CA-VALID TO TRUE
           END-IF
           PERFORM SET-CONTEXT
           SET CA-STATE-ENTRY TO TRUE
           MOVE SPACE TO CA-ACTION
           INITIALIZE CA-COUNTERS
           MOVE SPACES TO CA-INPUT
           PERFORM RESET-SCREEN
           EVALUATE CA-LINK-ACTION
               WHEN 'N'
                   PERFORM START-FROM-AVAILABILITY
               WHEN 'I'
                   MOVE 'I' TO RI-ACTION RI-LAST-ACTION
                   MOVE CA-RES-NO TO WS-RES-NO
                   MOVE WS-RES-NO TO RI-RESNO RI-LAST-RESNO
                   PERFORM INQUIRE-RESERVATION
           END-EVALUATE
           MOVE SPACES TO CA-LINK-TYPE CA-LINK-ACTION CA-LINK-MSG-ID
           MOVE ZERO TO CA-LINK-ARRIVAL CA-LINK-DEPARTURE
                        CA-LINK-GUESTS
           MOVE RI-ACTION TO CA-ACTION
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * F01 F6: action N with the selected type and stay, and BI106I.
       START-FROM-AVAILABILITY.
           MOVE 'N' TO RI-ACTION RI-LAST-ACTION
           MOVE CA-LINK-TYPE TO RI-TYPE
           MOVE CA-LINK-ARRIVAL TO ED-DATE
           SET ED-DATE-FROM-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE-TEXT TO RI-ARRIVAL
           MOVE CA-LINK-DEPARTURE TO ED-DATE
           SET ED-DATE-FROM-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE-TEXT TO RI-DEPART
           IF CA-LINK-GUESTS > ZERO
               MOVE CA-LINK-GUESTS TO RI-GUESTS
           END-IF
           MOVE CA-LINK-MSG-ID TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-CURSOR-GUESTNO TO TRUE.

       SET-CONTEXT.
           MOVE WS-PROGRAM TO CA-PROGRAM
           MOVE WS-FUNCTION TO CA-FUNCTION
           MOVE WS-SCREEN-ID TO CA-SCREEN
           MOVE WS-BUSINESS-DATE TO CA-BUSINESS-DATE
           MOVE CTL-AUDIT-STATE TO CA-AUDIT-STATE.

      * An empty screen with every field open.
       RESET-SCREEN.
           INITIALIZE WS-RES-INPUT
           SET RI-STAY-HIDDEN TO TRUE
           SET RI-RECORD-HIDDEN TO TRUE
           SET RI-MODE-OPEN TO TRUE.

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
           PERFORM SET-BUSINESS-DATE.

       SET-BUSINESS-DATE.
           IF CTL-BUS-DATE-NI < 0
               MOVE SPACES TO CTL-BUS-DATE
           END-IF
           MOVE CTL-BUS-DATE TO WS-DATE-TEXT WS-BUS-ISO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF NOT ED-RC-OK
               MOVE 'SET-BUSINESS-DATE' TO ER-PARAGRAPH
               MOVE 'SELECT BICTL' TO ER-COMMAND
               MOVE 'CTL_BUS_DATE IS NOT A VALID BUSINESS DATE'
                 TO ER-DETAIL
               PERFORM LEAVE-FOR-ERROR-HANDLER
           END-IF
           MOVE ED-DATE TO WS-BUSINESS-DATE
           COMPUTE WS-BUSINESS-DAY =
               FUNCTION INTEGER-OF-DATE (WS-BUSINESS-DATE).

       RETURN-TO-MENU.
           MOVE SPACES TO CA-INPUT CA-NEXT-MSG-ID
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

      * F12 outside the confirm state: back to the F03 list page when
      * F03 opened this screen, otherwise an empty screen.
       GO-BACK.
           IF CA-RETURN-FUNCTION = 'F03'
               MOVE SPACES TO CA-INPUT CA-NEXT-MSG-ID
               EXEC CICS XCTL PROGRAM('BIDO03')
                    COMMAREA(BIDCCOMM)
                    LENGTH(LENGTH OF BIDCCOMM)
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
               MOVE 'GO-BACK' TO ER-PARAGRAPH
               MOVE 'XCTL BIDO03' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF
           PERFORM CLEAR-SCREEN.

       CLEAR-SCREEN.
           PERFORM RESET-SCREEN
           MOVE SPACE TO CA-ACTION
           SET CA-STATE-ENTRY TO TRUE
           INITIALIZE CA-COUNTERS
           MOVE SPACES TO WS-MESSAGE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * F12 in the confirm state: the checked input opens again.
       LEAVE-CONFIRM.
           SET CA-STATE-ENTRY TO TRUE
           IF CA-ACTION-CHANGE
               SET WS-CURSOR-TYPE TO TRUE
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * F10 with nothing to confirm keeps the input (BI019E).
       NOTHING-TO-CONFIRM.
           PERFORM RECEIVE-SCREEN
           MOVE 'BI019E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * Clear and attention keys send no data, so the screen comes
      * back from the context area, in the state it was in.
       REJECT-KEY.
           MOVE 'BI002E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * Inputs return with every key but Clear and the attention keys,
      * since the program sends them with the modified-data tag set.
       RECEIVE-SCREEN.
           EXEC CICS RECEIVE MAP('BI02A') MAPSET('BIDM02')
                INTO(BI02AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE ACTIONI TO RI-ACTION
                   MOVE RESNOI TO RI-RESNO
                   MOVE GUESTNOI TO RI-GUESTNO
                   MOVE RTYPEI TO RI-TYPE
                   MOVE ARRIVALI TO RI-ARRIVAL
                   MOVE DEPARTI TO RI-DEPART
                   MOVE GUESTSI TO RI-GUESTS
                   MOVE DEPOSITI TO RI-DEPOSIT
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO RI-FIELDS
               WHEN OTHER
                   MOVE 'RECEIVE-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI02A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT RI-FIELDS REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           MOVE FUNCTION UPPER-CASE (RI-FIELDS) TO RI-FIELDS.

      * Builds BI02A from WS-RES-INPUT and keeps that copy in the
      * context area. Field attributes follow the mode and state.
       SEND-SCREEN.
           MOVE LOW-VALUES TO BI02AO
           MOVE WS-DATE-TEXT TO HDDATEO
           MOVE RI-ACTION TO ACTIONO
           MOVE RI-RESNO TO RESNOO
           MOVE RI-GUESTNO TO GUESTNOO
           MOVE RI-TYPE TO RTYPEO
           MOVE RI-ARRIVAL TO ARRIVALO
           MOVE RI-DEPART TO DEPARTO
           MOVE RI-GUESTS TO GUESTSO
           MOVE RI-DEPOSIT TO DEPOSITO
           MOVE RI-GNAME TO GNAMEO
           MOVE RI-LOYALTY TO LOYALTYO
           MOVE RI-TDESC TO TDESCO
           PERFORM SHOW-STAY-FIELDS
           PERFORM SHOW-RECORD-FIELDS
           PERFORM SET-INPUT-ATTRIBUTES
           PERFORM SET-CURSOR
           MOVE WS-MESSAGE TO MSGLINEO
           MOVE WS-RES-INPUT TO CA-INPUT (1:LENGTH OF WS-RES-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI02A') MAPSET('BIDM02')
                    FROM(BI02AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI02A') MAPSET('BIDM02')
                    FROM(BI02AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI02A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * Numeric output fields are blank when no stay is shown.
       SHOW-STAY-FIELDS.
           IF RI-STAY-SHOWN
               MOVE RI-NIGHTS TO WS-NIGHTS-EDIT
               MOVE WS-NIGHTS-EDIT TO NIGHTSO
               MOVE RI-RATE TO WS-RATE-EDIT
               MOVE WS-RATE-EDIT TO RATEO
               MOVE RI-DISC TO WS-DISC-DIGITS
               MOVE WS-DISC-EDIT TO DISCO
               MOVE RI-ESTIMATE TO WS-TOTAL-EDIT
               MOVE WS-TOTAL-EDIT TO ESTIMATO
               MOVE RI-ESTTAX TO WS-TOTAL-EDIT
               MOVE WS-TOTAL-EDIT TO ESTTAXO
           ELSE
               MOVE SPACES TO NIGHTSO RATEO DISCO ESTIMATO ESTTAXO
           END-IF.

      * The room stays blank before check-in.
       SHOW-RECORD-FIELDS.
           IF RI-RECORD-SHOWN
               MOVE RI-STATUS TO RSTATUSO
               IF RI-ROOM = ZERO
                   MOVE SPACES TO ROOMO
               ELSE
                   MOVE RI-ROOM TO WS-ROOM-EDIT
                   MOVE WS-ROOM-EDIT TO ROOMO
               END-IF
               MOVE RI-BALANCE TO WS-BALANCE-EDIT
               MOVE WS-BALANCE-EDIT TO BALANCEO
           ELSE
               MOVE SPACES TO RSTATUSO ROOMO BALANCEO
           END-IF.

      * Protect-on-confirm: every input autoskip with the tag kept, so
      * the values still return. Outside it, the mode opens fields.
       SET-INPUT-ATTRIBUTES.
           IF CA-STATE-CONFIRM OR RI-MODE-DONE
               MOVE AT-ASKIP-FSET TO ACTIONA RESNOA GUESTNOA RTYPEA
                                     ARRIVALA DEPARTA GUESTSA DEPOSITA
           ELSE
               MOVE AT-UNPROT-FSET TO ACTIONA RESNOA
               EVALUATE TRUE
                   WHEN RI-MODE-OPEN
                       MOVE AT-UNPROT-FSET TO GUESTNOA RTYPEA ARRIVALA
                                              DEPARTA GUESTSA DEPOSITA
                   WHEN RI-MODE-CHANGE
                       MOVE AT-ASKIP-FSET TO GUESTNOA DEPOSITA
                       MOVE AT-UNPROT-FSET TO RTYPEA ARRIVALA DEPARTA
                                              GUESTSA
                   WHEN OTHER
                       MOVE AT-ASKIP-FSET TO GUESTNOA RTYPEA ARRIVALA
                                             DEPARTA GUESTSA DEPOSITA
               END-EVALUATE
           END-IF.

      * The field in error turns bright and takes the cursor; without
      * an error the cursor rests on the first open input field.
       SET-CURSOR.
           EVALUATE TRUE
               WHEN WS-ERROR-ACTION
                   MOVE AT-UNPROT-BRT-FSET TO ACTIONA
                   MOVE AT-CURSOR-LENGTH TO ACTIONL
               WHEN WS-ERROR-RESNO
                   MOVE AT-UNPROT-BRT-FSET TO RESNOA
                   MOVE AT-CURSOR-LENGTH TO RESNOL
               WHEN WS-ERROR-GUESTNO
                   MOVE AT-UNPROT-BRT-FSET TO GUESTNOA
                   MOVE AT-CURSOR-LENGTH TO GUESTNOL
               WHEN WS-ERROR-TYPE
                   MOVE AT-UNPROT-BRT-FSET TO RTYPEA
                   MOVE AT-CURSOR-LENGTH TO RTYPEL
               WHEN WS-ERROR-ARRIVAL
                   MOVE AT-UNPROT-BRT-FSET TO ARRIVALA
                   MOVE AT-CURSOR-LENGTH TO ARRIVALL
               WHEN WS-ERROR-DEPART
                   MOVE AT-UNPROT-BRT-FSET TO DEPARTA
                   MOVE AT-CURSOR-LENGTH TO DEPARTL
               WHEN WS-ERROR-GUESTS
                   MOVE AT-UNPROT-BRT-FSET TO GUESTSA
                   MOVE AT-CURSOR-LENGTH TO GUESTSL
               WHEN WS-ERROR-DEPOSIT
                   MOVE AT-UNPROT-BRT-FSET TO DEPOSITA
                   MOVE AT-CURSOR-LENGTH TO DEPOSITL
               WHEN WS-CURSOR-GUESTNO
                   MOVE AT-CURSOR-LENGTH TO GUESTNOL
               WHEN WS-CURSOR-TYPE
                   MOVE AT-CURSOR-LENGTH TO RTYPEL
               WHEN OTHER
                   MOVE AT-CURSOR-LENGTH TO ACTIONL
           END-EVALUATE.

      *---------------------------------------------------------------*
      * Enter: check the input of the action typed.
      *---------------------------------------------------------------*

      * A changed action or number restarts the action as if typed on
      * an empty screen. After a booking, Enter starts afresh.
       CHECK-ENTRIES.
           PERFORM RECEIVE-SCREEN
           IF RI-MODE-DONE
               PERFORM CLEAR-SCREEN
           ELSE
               IF RI-ACTION NOT = RI-LAST-ACTION
                  OR RI-RESNO NOT = RI-LAST-RESNO
                   PERFORM RESTART-ACTION
               END-IF
               MOVE RI-ACTION TO RI-LAST-ACTION CA-ACTION
               EVALUATE RI-ACTION
                   WHEN 'N'
                       PERFORM CHECK-NEW
                   WHEN 'C'
                       IF RI-MODE-CHANGE
                           PERFORM CHECK-CHANGE
                       ELSE
                           PERFORM OPEN-CHANGE
                       END-IF
                   WHEN 'X'
                       PERFORM CHECK-CANCEL
                   WHEN 'I'
                       PERFORM INQUIRE-RESERVATION
                   WHEN OTHER
                       MOVE 'BI201E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-ACTION TO TRUE
               END-EVALUATE
               MOVE RI-RESNO TO RI-LAST-RESNO
               SET WS-SEND-DATA TO TRUE
               PERFORM SEND-SCREEN
           END-IF.

      * Values the program filled in, not the user, are dropped.
       RESTART-ACTION.
           IF NOT RI-MODE-OPEN
               MOVE SPACES TO RI-GUESTNO RI-TYPE RI-ARRIVAL RI-DEPART
                              RI-GUESTS RI-DEPOSIT
           END-IF
           INITIALIZE RI-SHOWN RI-CHECKED RI-ORIGINAL
           SET RI-STAY-HIDDEN TO TRUE
           SET RI-RECORD-HIDDEN TO TRUE
           SET RI-MODE-OPEN TO TRUE
           INITIALIZE CA-COUNTERS.

      * N: check in screen order, then enter the confirm state.
       CHECK-NEW.
           PERFORM VALIDATE-NEW
           IF WS-NO-ERROR
               SET CA-STATE-CONFIRM TO TRUE
               MOVE 'BI207I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * Guest, room type, stay, guests, free rooms and deposit. Also
      * the recheck of F10, which re-reads every record.
       VALIDATE-NEW.
           SET WS-NO-ERROR TO TRUE
           SET RI-STAY-HIDDEN TO TRUE
           SET RI-RECORD-HIDDEN TO TRUE
           PERFORM CHECK-GUEST
           IF WS-NO-ERROR
               PERFORM CHECK-ROOM-TYPE
           END-IF
           IF WS-NO-ERROR
               MOVE RTY-RATE TO WS-RATE
               SET WS-CHECK-LEAD TO TRUE
               PERFORM CHECK-ARRIVAL
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-DEPARTURE
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-GUESTS
           END-IF
           IF WS-NO-ERROR
               MOVE ZERO TO WS-EXCLUDE-RESNO
               PERFORM CHECK-AVAILABILITY
           END-IF
           IF WS-NO-ERROR
               PERFORM PRICE-STAY
               PERFORM CHECK-DEPOSIT
           END-IF
           IF WS-NO-ERROR
               MOVE WS-GUEST-NO TO RC-GUEST
               MOVE RTY-CODE TO RC-TYPE
               MOVE WS-DEPOSIT TO RC-DEPOSIT
               PERFORM KEEP-CHECKED-STAY
               MOVE 'GST' TO CA-CNT-FILE (WS-SLOT-GST)
               MOVE RI-GUESTNO TO CA-CNT-KEY (WS-SLOT-GST)
               MOVE GST-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT-GST)
               MOVE WS-SLOT-GST TO CA-COUNTER-USED
           END-IF.

      * C, first Enter: show the reservation and open its stay when
      * it is booked (BR-15).
       OPEN-CHANGE.
           PERFORM FIND-RESERVATION
           IF WS-NO-ERROR
               IF RSV-ST-BOOKED
                   SET RI-MODE-CHANGE TO TRUE
                   MOVE RSV-TYPE TO RO-TYPE
                   MOVE WS-ARRIVAL-DATE TO RO-ARRIVAL
                   MOVE WS-DEPART-DATE TO RO-DEPART
                   MOVE RSV-GUESTS TO RO-GUESTS
                   MOVE RSV-RATE TO RO-RATE
                   MOVE RSV-DISC TO RO-DISC
                   MOVE 'BI217I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-CURSOR-TYPE TO TRUE
               ELSE
                   PERFORM REFUSE-NOT-BOOKED
               END-IF
           END-IF.

      * C, next Enter: check like N, then enter the confirm state.
       CHECK-CHANGE.
           PERFORM VALIDATE-CHANGE
           IF WS-NO-ERROR
               SET CA-STATE-CONFIRM TO TRUE
               MOVE 'BI210I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * BR-15: type, dates and guests rechecked; a new type takes its
      * current rate; discount and deposit never change. The stay
      * itself is excluded from the booked count.
       VALIDATE-CHANGE.
           SET WS-NO-ERROR TO TRUE
           MOVE RI-RESNO TO WS-RES-NO
           SET RI-STAY-HIDDEN TO TRUE
           PERFORM CHECK-ROOM-TYPE
           IF WS-NO-ERROR
               IF RTY-CODE = RO-TYPE
                   MOVE RO-RATE TO WS-RATE
               ELSE
                   MOVE RTY-RATE TO WS-RATE
               END-IF
               MOVE RO-DISC TO WS-DISC
               SET WS-SKIP-LEAD TO TRUE
               PERFORM CHECK-ARRIVAL
               IF WS-NO-ERROR AND WS-ARRIVAL-DATE NOT = RO-ARRIVAL
                   SET WS-CHECK-LEAD TO TRUE
                   PERFORM CHECK-ARRIVAL
               END-IF
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-DEPARTURE
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-GUESTS
           END-IF
           IF WS-NO-ERROR
               IF RTY-CODE = RO-TYPE
                  AND WS-ARRIVAL-DATE = RO-ARRIVAL
                  AND WS-DEPART-DATE = RO-DEPART
                  AND WS-GUESTS = RO-GUESTS
                   MOVE 'BI218E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-TYPE TO TRUE
               END-IF
           END-IF
           IF WS-NO-ERROR
               MOVE WS-RES-NO TO WS-EXCLUDE-RESNO
               PERFORM CHECK-AVAILABILITY
           END-IF
           IF WS-NO-ERROR
               PERFORM PRICE-STAY
               MOVE RTY-CODE TO RC-TYPE
               PERFORM KEEP-CHECKED-STAY
           END-IF.

      * X: show the reservation and the fee of BR-16, then enter the
      * confirm state.
       CHECK-CANCEL.
           PERFORM FIND-RESERVATION
           IF WS-NO-ERROR
               IF RSV-ST-BOOKED
                   PERFORM COMPUTE-CANCEL-FEE
                   MOVE WS-FEE TO RC-FEE
                   SET CA-STATE-CONFIRM TO TRUE
                   IF WS-FEE = ZERO
                       MOVE 'BI212I' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                   ELSE
                       MOVE SPACES TO ED-VALUES
                       MOVE WS-FEE TO ED-AMOUNT
                       PERFORM EDIT-AMOUNT
                       MOVE ED-AMOUNT-TEXT TO ED-VALUE (1)
                       MOVE 'BI213W' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE-VALUES
                   END-IF
               ELSE
                   PERFORM REFUSE-NOT-BOOKED
               END-IF
           END-IF.

      * I: show the reservation with its estimate and balance.
       INQUIRE-RESERVATION.
           PERFORM FIND-RESERVATION
           IF WS-NO-ERROR
               MOVE 'BI216I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * BI209E names the status the reservation has.
       REFUSE-NOT-BOOKED.
           MOVE SPACES TO ED-VALUES
           MOVE RI-STATUS TO ED-VALUE (1)
           MOVE 'BI209E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE-VALUES
           SET WS-ERROR-RESNO TO TRUE.

      *---------------------------------------------------------------*
      * Field checks, in screen order.
      *---------------------------------------------------------------*

      * The number in RI-RESNO, read with its guest and room type.
       FIND-RESERVATION.
           SET WS-NO-ERROR TO TRUE
           MOVE RI-RESNO TO WS-NUM-TEXT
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
                   MOVE WS-RES-NO TO RI-RESNO CA-RES-NO
                   PERFORM READ-RESERVATION
                   IF WS-RECORD-GONE
                       MOVE 'BI011E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-RESNO TO TRUE
                   ELSE
                       PERFORM SHOW-RESERVATION
                   END-IF
           END-EVALUATE.

      * BI009E, BI025E, then the guest on file (BI012E); fills the
      * name and loyalty level, and the discount of BR-08.
       CHECK-GUEST.
           MOVE SPACES TO RI-GNAME RI-LOYALTY
           MOVE RI-GUESTNO TO WS-NUM-TEXT
           PERFORM PARSE-NUMBER
           EVALUATE TRUE
               WHEN WS-NUM-EMPTY
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTNO TO TRUE
               WHEN WS-NUM-BAD
                   MOVE 'BI025E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTNO TO TRUE
               WHEN OTHER
                   MOVE WS-NUM-VALUE TO WS-GUEST-NO
                   MOVE WS-GUEST-NO TO RI-GUESTNO
                   PERFORM READ-GUEST
                   IF WS-RECORD-GONE
                       IF WS-RECHECK
                           MOVE 'BI010E' TO ED-MSG-ID
                       ELSE
                           MOVE 'BI012E' TO ED-MSG-ID
                       END-IF
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-GUESTNO TO TRUE
                   ELSE
                       PERFORM SHOW-GUEST
                   END-IF
           END-EVALUATE.

      * BI009E, then the room type on file (BI013E).
       CHECK-ROOM-TYPE.
           MOVE SPACES TO RI-TDESC
           IF RI-TYPE = SPACES
               MOVE 'BI009E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-TYPE TO TRUE
           ELSE
               MOVE RI-TYPE TO RTY-CODE
               PERFORM READ-ROOM-TYPE
               IF WS-RECORD-GONE
                   IF WS-RECHECK
                       MOVE 'BI010E' TO ED-MSG-ID
                   ELSE
                       MOVE 'BI013E' TO ED-MSG-ID
                   END-IF
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-TYPE TO TRUE
               ELSE
                   MOVE RTY-DESC TO RI-TDESC
                   MOVE RTY-MAXOCC TO WS-MAXOCC
               END-IF
           END-IF.

      * BI009E, BI006E, then BR-04 when WS-CHECK-LEAD is set.
       CHECK-ARRIVAL.
           MOVE RI-ARRIVAL TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF NOT ED-RC-OK
               MOVE ED-MSG-LINE TO WS-MESSAGE
               SET WS-ERROR-ARRIVAL TO TRUE
           ELSE
               MOVE ED-DATE TO WS-ARRIVAL-DATE
               COMPUTE WS-ARRIVAL-DAY =
                   FUNCTION INTEGER-OF-DATE (WS-ARRIVAL-DATE)
               IF WS-CHECK-LEAD
                   EVALUATE TRUE
                       WHEN WS-ARRIVAL-DAY < WS-BUSINESS-DAY
                           MOVE 'BI020E' TO ED-MSG-ID
                           PERFORM FORMAT-MESSAGE
                           SET WS-ERROR-ARRIVAL TO TRUE
                       WHEN WS-ARRIVAL-DAY - WS-BUSINESS-DAY
                            > WS-MAX-LEAD-DAYS
                           MOVE 'BI023E' TO ED-MSG-ID
                           PERFORM FORMAT-MESSAGE
                           SET WS-ERROR-ARRIVAL TO TRUE
                   END-EVALUATE
               END-IF
           END-IF.

      * BI009E, BI006E, then BR-05 and BR-03: 1 to 14 nights.
       CHECK-DEPARTURE.
           MOVE RI-DEPART TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF NOT ED-RC-OK
               MOVE ED-MSG-LINE TO WS-MESSAGE
               SET WS-ERROR-DEPART TO TRUE
           ELSE
               MOVE ED-DATE TO WS-DEPART-DATE
               COMPUTE WS-DEPART-DAY =
                   FUNCTION INTEGER-OF-DATE (WS-DEPART-DATE)
               EVALUATE TRUE
                   WHEN WS-DEPART-DAY NOT > WS-ARRIVAL-DAY
                       MOVE 'BI021E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-DEPART TO TRUE
                   WHEN WS-DEPART-DAY - WS-ARRIVAL-DAY > WS-MAX-NIGHTS
                       MOVE 'BI022E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-DEPART TO TRUE
                   WHEN OTHER
                       COMPUTE WS-NIGHTS = WS-DEPART-DAY
                                         - WS-ARRIVAL-DAY
               END-EVALUATE
           END-IF.

      * Guests required, a digit from 1 to 9 (BI024E), and at most the
      * maximum occupancy of the room type (BR-06, BI205E).
       CHECK-GUESTS.
           EVALUATE TRUE
               WHEN RI-GUESTS = SPACE
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTS TO TRUE
               WHEN RI-GUESTS IS NOT NUMERIC OR RI-GUESTS = '0'
                   MOVE 'BI024E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTS TO TRUE
               WHEN OTHER
                   MOVE RI-GUESTS TO WS-GUESTS
                   IF WS-GUESTS > WS-MAXOCC
                       MOVE SPACES TO ED-VALUES
                       MOVE RTY-CODE TO ED-VALUE (1)
                       MOVE WS-MAXOCC TO WS-MAXOCC-EDIT
                       MOVE WS-MAXOCC-EDIT TO ED-VALUE (2)
                       MOVE 'BI205E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE-VALUES
                       SET WS-ERROR-GUESTS TO TRUE
                   END-IF
           END-EVALUATE.

      * BR-07: every night of the stay needs a free room of the type;
      * WS-EXCLUDE-RESNO names the reservation being changed.
       CHECK-AVAILABILITY.
           MOVE RTY-CODE TO WS-TYPE-CODE
           PERFORM COUNT-ROOMS-IN-SERVICE
           MOVE WS-CAPACITY TO WS-FREE-LOWEST
           PERFORM VARYING WS-NIGHT-DAY FROM WS-ARRIVAL-DAY BY 1
                   UNTIL WS-NIGHT-DAY NOT < WS-DEPART-DAY
                      OR WS-FREE-LOWEST < 1
               PERFORM COUNT-BOOKED-ON-NIGHT
               COMPUTE WS-FREE = WS-CAPACITY - WS-BOOKED
               IF WS-FREE < WS-FREE-LOWEST
                   MOVE WS-FREE TO WS-FREE-LOWEST
               END-IF
           END-PERFORM
           IF WS-FREE-LOWEST < 1
               MOVE 'BI206E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-TYPE TO TRUE
           END-IF.

      * BR-14: an optional amount, zero when empty, at most the
      * estimate total (BI008E, BI215E).
       CHECK-DEPOSIT.
           MOVE RI-DEPOSIT TO ED-AMOUNT-TEXT
           MOVE SPACE TO ED-SIGN
           SET ED-CHECK-AMOUNT TO TRUE
           PERFORM CALL-EDIT-SERVICES
           EVALUATE TRUE
               WHEN ED-RC-EMPTY
                   MOVE ZERO TO WS-DEPOSIT
               WHEN ED-RC-OK
                   MOVE ED-AMOUNT TO WS-DEPOSIT
               WHEN OTHER
                   MOVE ED-MSG-LINE TO WS-MESSAGE
                   SET WS-ERROR-DEPOSIT TO TRUE
           END-EVALUATE
           IF WS-NO-ERROR AND WS-DEPOSIT > WS-ESTIMATE
               MOVE SPACES TO ED-VALUES
               MOVE WS-ESTIMATE TO ED-AMOUNT
               PERFORM EDIT-AMOUNT
               MOVE ED-AMOUNT-TEXT TO ED-VALUE (1)
               MOVE 'BI215E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE-VALUES
               SET WS-ERROR-DEPOSIT TO TRUE
           END-IF.

      * A number field: spaces around it are dropped; digits only,
      * so the text before the first space plus the spaces fill it.
       PARSE-NUMBER.
           MOVE FUNCTION TRIM (WS-NUM-TEXT) TO WS-NUM-TEXT
           MOVE ZERO TO WS-NUM-DIGITS WS-NUM-SPACES WS-NUM-VALUE
           INSPECT WS-NUM-TEXT TALLYING WS-NUM-DIGITS
               FOR CHARACTERS BEFORE INITIAL SPACE
           INSPECT WS-NUM-TEXT TALLYING WS-NUM-SPACES FOR ALL SPACE
           EVALUATE TRUE
               WHEN WS-NUM-DIGITS = ZERO
                   SET WS-NUM-EMPTY TO TRUE
               WHEN WS-NUM-DIGITS + WS-NUM-SPACES
                    NOT = LENGTH OF WS-NUM-TEXT
                   SET WS-NUM-BAD TO TRUE
               WHEN WS-NUM-TEXT (1:WS-NUM-DIGITS) IS NOT NUMERIC
                   SET WS-NUM-BAD TO TRUE
               WHEN OTHER
                   SET WS-NUM-GOOD TO TRUE
                   COMPUTE WS-NUM-VALUE =
                       FUNCTION NUMVAL (WS-NUM-TEXT (1:WS-NUM-DIGITS))
           END-EVALUATE.

      *---------------------------------------------------------------*
      * Display of the records read.
      *---------------------------------------------------------------*

      * The display name is last name, comma, space and first name.
       SHOW-GUEST.
           MOVE SPACES TO RI-GNAME
           STRING FUNCTION TRIM (GST-LAST) DELIMITED BY SIZE
                  ', ' DELIMITED BY SIZE
                  FUNCTION TRIM (GST-FIRST) DELIMITED BY SIZE
             INTO RI-GNAME
           END-STRING
           EVALUATE GST-LOYALTY
               WHEN 'S'
                   MOVE 'Silver' TO RI-LOYALTY
                   MOVE 5 TO WS-DISC
               WHEN 'G'
                   MOVE 'Gold' TO RI-LOYALTY
                   MOVE 10 TO WS-DISC
               WHEN OTHER
                   MOVE 'None' TO RI-LOYALTY
                   MOVE ZERO TO WS-DISC
           END-EVALUATE.

      * Every field of the reservation as read, with the estimate of
      * its stay at the locked rate and discount (BR-13).
       SHOW-RESERVATION.
           MOVE RSV-GUEST TO WS-GUEST-NO
           MOVE WS-GUEST-NO TO RI-GUESTNO
           PERFORM SHOW-GUEST
           MOVE RSV-TYPE TO RI-TYPE
           MOVE RTY-DESC TO RI-TDESC
           MOVE RSV-ARRIVAL TO RI-ARRIVAL ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE TO WS-ARRIVAL-DATE
           COMPUTE WS-ARRIVAL-DAY =
               FUNCTION INTEGER-OF-DATE (WS-ARRIVAL-DATE)
           MOVE RSV-DEPART TO RI-DEPART ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE TO WS-DEPART-DATE
           MOVE RSV-GUESTS TO WS-GUESTS
           MOVE WS-GUESTS TO RI-GUESTS
           MOVE RSV-DEPOSIT TO ED-AMOUNT
           PERFORM EDIT-AMOUNT
           MOVE ED-AMOUNT-TEXT TO RI-DEPOSIT
           EVALUATE TRUE
               WHEN RSV-ST-BOOKED
                   MOVE 'Booked' TO RI-STATUS
               WHEN RSV-ST-CHECKED-IN
                   MOVE 'Checked in' TO RI-STATUS
               WHEN RSV-ST-CHECKED-OUT
                   MOVE 'Checked out' TO RI-STATUS
               WHEN RSV-ST-CANCELED
                   MOVE 'Canceled' TO RI-STATUS
               WHEN OTHER
                   MOVE 'No-show' TO RI-STATUS
           END-EVALUATE
           MOVE RSV-ROOM TO RI-ROOM
           MOVE RSV-RATE TO WS-RATE
           MOVE RSV-DISC TO WS-DISC
           PERFORM PRICE-STAY
           PERFORM READ-BALANCE
           SET RI-RECORD-SHOWN TO TRUE
           SET RI-MODE-SHOWN TO TRUE
           MOVE 'RSV' TO CA-CNT-FILE (WS-SLOT-RSV)
           MOVE RI-RESNO TO CA-CNT-KEY (WS-SLOT-RSV)
           MOVE RSV-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT-RSV)
           MOVE WS-SLOT-RSV TO CA-COUNTER-USED.

      * The checked stay and its prices, for the screen and for F10.
       KEEP-CHECKED-STAY.
           MOVE WS-ARRIVAL-DATE TO RC-ARRIVAL
           MOVE WS-DEPART-DATE TO RC-DEPART
           MOVE WS-GUESTS TO RC-GUESTS
           MOVE WS-RATE TO RC-RATE
           MOVE WS-DISC TO RC-DISC
           MOVE WS-ESTIMATE TO RC-ESTIMATE
           MOVE 'RTY' TO CA-CNT-FILE (WS-SLOT-RTY)
           MOVE RTY-CODE TO CA-CNT-KEY (WS-SLOT-RTY)
           MOVE RTY-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT-RTY)
           IF CA-COUNTER-USED < WS-SLOT-RTY
               MOVE WS-SLOT-RTY TO CA-COUNTER-USED
           END-IF.

      *---------------------------------------------------------------*
      * Pricing through BIDR01, called dynamically.
      *---------------------------------------------------------------*

      * BR-13: the stay estimate at WS-RATE and WS-DISC, taxed at the
      * rate of charge code ROOM.
       PRICE-STAY.
           MOVE 'ROOM' TO CHG-CODE
           PERFORM READ-CHARGE-CODE
           MOVE CHG-TAXRATE TO WS-ROOM-TAXRATE
           INITIALIZE BIDCPRIC
           SET PR-PRICE-STAY TO TRUE
           MOVE WS-RATE TO PR-RATE
           MOVE WS-DISC TO PR-DISC
           MOVE WS-ROOM-TAXRATE TO PR-TAXRATE
           MOVE WS-ARRIVAL-DATE TO PR-FROM
           MOVE WS-DEPART-DATE TO PR-TO
           CALL WS-PRICER USING BIDCPRIC
           IF NOT PR-RC-OK
               MOVE 'PRICE-STAY' TO ER-PARAGRAPH
               MOVE 'CALL BIDR01' TO ER-COMMAND
               MOVE 'THE PRICING ROUTINE REJECTED A CHECKED STAY'
                 TO ER-DETAIL
               PERFORM LEAVE-FOR-ERROR-HANDLER
           END-IF
           MOVE PR-TOTAL TO WS-ESTIMATE RI-ESTIMATE
           MOVE PR-TAX TO WS-ESTTAX RI-ESTTAX
           MOVE PR-NIGHTS TO RI-NIGHTS
           MOVE WS-RATE TO RI-RATE
           MOVE WS-DISC TO RI-DISC
           SET RI-STAY-SHOWN TO TRUE.

      * BR-16: free while the business date is at least two days
      * before arrival; later the fee is the net price of the first
      * night (BR-09) at the locked rate and discount.
       COMPUTE-CANCEL-FEE.
           COMPUTE WS-LEAD-DAYS = WS-ARRIVAL-DAY - WS-BUSINESS-DAY
           IF WS-LEAD-DAYS NOT < WS-FREE-CANCEL-DAYS
               MOVE ZERO TO WS-FEE PR-NET PR-TAX
           ELSE
               MOVE 'CANX' TO CHG-CODE
               PERFORM READ-CHARGE-CODE
               INITIALIZE BIDCPRIC
               SET PR-PRICE-NIGHT TO TRUE
               MOVE RSV-RATE TO PR-RATE
               MOVE RSV-DISC TO PR-DISC
               MOVE CHG-TAXRATE TO PR-TAXRATE
               MOVE WS-ARRIVAL-DATE TO PR-FROM
               CALL WS-PRICER USING BIDCPRIC
               IF NOT PR-RC-OK
                   MOVE 'COMPUTE-CANCEL-FEE' TO ER-PARAGRAPH
                   MOVE 'CALL BIDR01' TO ER-COMMAND
                   MOVE 'THE PRICING ROUTINE REJECTED A FIRST NIGHT'
                     TO ER-DETAIL
                   PERFORM LEAVE-FOR-ERROR-HANDLER
               END-IF
               MOVE PR-NET TO WS-FEE
           END-IF.

      *---------------------------------------------------------------*
      * F10: recheck under locks, update, audit and commit.
      *---------------------------------------------------------------*

      * BR-29: while the night audit runs, F10 updates nothing and the
      * confirm state stays.
       CONFIRM-UPDATE.
           SET WS-RECHECK TO TRUE
           PERFORM LOCK-CONTROL
           IF CTL-AUDIT-STATE = 'R'
               MOVE 'BI004E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               EVALUATE TRUE
                   WHEN CA-ACTION-NEW
                       PERFORM CONFIRM-NEW
                   WHEN CA-ACTION-CHANGE
                       PERFORM CONFIRM-CHANGE
                   WHEN CA-ACTION-CANCEL
                       PERFORM CONFIRM-CANCEL
                   WHEN OTHER
                       SET CA-STATE-ENTRY TO TRUE
                       MOVE 'BI019E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
               END-EVALUATE
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * BR-30: the control row is read with an update lock, which
      * also makes concurrent bookings recount free rooms in turn.
       LOCK-CONTROL.
           EXEC SQL
               SELECT CTL_BUS_DATE, CTL_NEXT_RESNO, CTL_AUDIT_STATE,
                      CHANGE_COUNT
                 INTO :CTL-BUS-DATE :CTL-BUS-DATE-NI,
                      :CTL-NEXT-RESNO, :CTL-AUDIT-STATE,
                      :CTL-CHANGE-COUNT
                 FROM BICTL
                WHERE CTL_KEY = 1
                 WITH RS USE AND KEEP UPDATE LOCKS
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'LOCK-CONTROL' TO ER-PARAGRAPH
               MOVE 'SELECT BICTL FOR UPDATE' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           PERFORM SET-BUSINESS-DATE
           MOVE CTL-AUDIT-STATE TO CA-AUDIT-STATE.

      * N: every rule again on the current records, the counters of
      * guest and room type as seen at Enter, then the inserts.
       CONFIRM-NEW.
           SET CA-STATE-ENTRY TO TRUE
           MOVE CA-CNT-VALUE (WS-SLOT-GST) TO WS-SEEN-GST-COUNT
           MOVE CA-CNT-VALUE (WS-SLOT-RTY) TO WS-SEEN-RTY-COUNT
           PERFORM VALIDATE-NEW
           IF WS-NO-ERROR
               IF GST-CHANGE-COUNT NOT = WS-SEEN-GST-COUNT
                  OR RTY-CHANGE-COUNT NOT = WS-SEEN-RTY-COUNT
                   MOVE 'BI005E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               ELSE
                   PERFORM APPLY-NEW
               END-IF
           END-IF.

      * Number from BICTL, the reservation and the DEPO line in one
      * unit of work; a deposit line takes sequence 1.
       APPLY-NEW.
           MOVE CTL-NEXT-RESNO TO WS-RES-NO
           MOVE CTL-CHANGE-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           EXEC SQL
               UPDATE BICTL
                  SET CTL_NEXT_RESNO = CTL_NEXT_RESNO + 1,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE CTL_KEY = 1
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   PERFORM INSERT-RESERVATION
                   IF RC-DEPOSIT > ZERO
                       PERFORM INSERT-DEPOSIT-LINE
                   END-IF
                   PERFORM WRITE-AUDIT
                   PERFORM COMMIT-UPDATE
                   MOVE WS-RES-NO TO RI-RESNO RI-LAST-RESNO CA-RES-NO
                   MOVE 'Booked' TO RI-STATUS
                   MOVE ZERO TO RI-ROOM
                   PERFORM READ-BALANCE
                   SET RI-RECORD-SHOWN TO TRUE
                   SET RI-MODE-DONE TO TRUE
                   MOVE SPACES TO ED-VALUES
                   MOVE RI-RESNO TO ED-VALUE (1)
                   MOVE RC-ESTIMATE TO ED-AMOUNT
                   PERFORM EDIT-AMOUNT
                   MOVE ED-AMOUNT-TEXT TO ED-VALUE (2)
                   MOVE 'BI208I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
               WHEN +100
                   PERFORM ROLL-BACK-CHANGED
               WHEN OTHER
                   MOVE 'APPLY-NEW' TO ER-PARAGRAPH
                   MOVE 'UPDATE BICTL' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

       INSERT-RESERVATION.
           MOVE WS-RES-NO TO RSV-NUMBER
           MOVE RC-GUEST TO RSV-GUEST
           MOVE RC-TYPE TO RSV-TYPE
           PERFORM SET-RESERVATION-DATES
           MOVE RC-GUESTS TO RSV-GUESTS
           SET RSV-ST-BOOKED TO TRUE
           MOVE ZERO TO RSV-ROOM
           MOVE RC-RATE TO RSV-RATE
           MOVE RC-DISC TO RSV-DISC
           MOVE RC-DEPOSIT TO RSV-DEPOSIT
           MOVE SPACES TO RSV-POSTED-THRU
           MOVE -1 TO RSV-POSTED-THRU-NI
           MOVE WS-BUS-ISO TO RSV-BOOKED-ON
           MOVE ZERO TO RSV-BOOKED-ON-NI
           IF RC-DEPOSIT > ZERO
               MOVE 2 TO RSV-NEXT-SEQ
           ELSE
               MOVE 1 TO RSV-NEXT-SEQ
           END-IF
           SET RSV-INV-NO TO TRUE
           MOVE ZERO TO RSV-CHANGE-COUNT
           EXEC SQL
               INSERT INTO BIRSV
                   (RSV_NUMBER, RSV_GUEST, RSV_TYPE, RSV_ARRIVAL,
                    RSV_DEPART, RSV_GUESTS, RSV_STATUS, RSV_ROOM,
                    RSV_RATE, RSV_DISC, RSV_DEPOSIT, RSV_POSTED_THRU,
                    RSV_BOOKED_ON, RSV_NEXT_SEQ, RSV_INVOICED,
                    CHANGE_COUNT)
               VALUES
                   (:RSV-NUMBER, :RSV-GUEST, :RSV-TYPE,
                    :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                    :RSV-DEPART :RSV-DEPART-NI, :RSV-GUESTS,
                    :RSV-STATUS, :RSV-ROOM, :RSV-RATE, :RSV-DISC,
                    :RSV-DEPOSIT, :RSV-POSTED-THRU :RSV-POSTED-THRU-NI,
                    :RSV-BOOKED-ON :RSV-BOOKED-ON-NI, :RSV-NEXT-SEQ,
                    :RSV-INVOICED, :RSV-CHANGE-COUNT)
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'INSERT-RESERVATION' TO ER-PARAGRAPH
               MOVE 'INSERT BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * BR-14: the deposit is a DEPO line with the negative amount,
      * taxed by its charge code (BR-11).
       INSERT-DEPOSIT-LINE.
           MOVE 'DEPO' TO CHG-CODE
           PERFORM READ-CHARGE-CODE
           MOVE 1 TO FOL-SEQ
           COMPUTE FOL-AMOUNT = ZERO - RC-DEPOSIT
           COMPUTE FOL-TAX ROUNDED = FOL-AMOUNT * CHG-TAXRATE / 100
           PERFORM INSERT-FOLIO-LINE.

      * C: the reservation under an update lock, its counter, then
      * every rule again and the update guarded by the counter. A
      * room type changed since Enter also counts as a change.
       CONFIRM-CHANGE.
           SET CA-STATE-ENTRY TO TRUE
           PERFORM LOCK-RESERVATION
           EVALUATE TRUE
               WHEN WS-RECORD-GONE
                   PERFORM SHOW-RECORD-GONE
               WHEN RSV-CHANGE-COUNT NOT = CA-CNT-VALUE (WS-SLOT-RSV)
                   PERFORM SHOW-CHANGED-RESERVATION
               WHEN OTHER
                   MOVE CA-CNT-VALUE (WS-SLOT-RTY) TO WS-SEEN-RTY-COUNT
                   PERFORM VALIDATE-CHANGE
                   IF WS-NO-ERROR
                       IF RTY-CHANGE-COUNT NOT = WS-SEEN-RTY-COUNT
                           MOVE 'BI005E' TO ED-MSG-ID
                           PERFORM FORMAT-MESSAGE
                       ELSE
                           PERFORM APPLY-CHANGE
                       END-IF
                   END-IF
           END-EVALUATE.

       APPLY-CHANGE.
           MOVE RC-TYPE TO RSV-TYPE
           PERFORM SET-RESERVATION-DATES
           MOVE RC-GUESTS TO RSV-GUESTS
           MOVE RC-RATE TO RSV-RATE
           MOVE CA-CNT-VALUE (WS-SLOT-RSV) TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           EXEC SQL
               UPDATE BIRSV
                  SET RSV_TYPE = :RSV-TYPE,
                      RSV_ARRIVAL = :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                      RSV_DEPART = :RSV-DEPART :RSV-DEPART-NI,
                      RSV_GUESTS = :RSV-GUESTS,
                      RSV_RATE = :RSV-RATE,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE RSV_NUMBER = :RSV-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   PERFORM WRITE-AUDIT
                   PERFORM COMMIT-UPDATE
                   PERFORM REREAD-RESERVATION
                   MOVE SPACES TO ED-VALUES
                   MOVE RI-RESNO TO ED-VALUE (1)
                   MOVE 'BI211I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
               WHEN +100
                   PERFORM ROLL-BACK-CHANGED
               WHEN OTHER
                   MOVE 'APPLY-CHANGE' TO ER-PARAGRAPH
                   MOVE 'UPDATE BIRSV' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * X: the reservation under an update lock, its counter, the
      * status and the fee on the current business date again.
       CONFIRM-CANCEL.
           SET CA-STATE-ENTRY TO TRUE
           PERFORM LOCK-RESERVATION
           EVALUATE TRUE
               WHEN WS-RECORD-GONE
                   PERFORM SHOW-RECORD-GONE
               WHEN RSV-CHANGE-COUNT NOT = CA-CNT-VALUE (WS-SLOT-RSV)
                   PERFORM SHOW-CHANGED-RESERVATION
               WHEN NOT RSV-ST-BOOKED
                   PERFORM REREAD-RESERVATION
                   PERFORM REFUSE-NOT-BOOKED
               WHEN OTHER
                   PERFORM APPLY-CANCEL
           END-EVALUATE.

      * The status becomes C; a fee is a CANX line at the next folio
      * sequence. The deposit stays on the closed folio.
       APPLY-CANCEL.
           MOVE RSV-ARRIVAL TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE TO WS-ARRIVAL-DATE
           COMPUTE WS-ARRIVAL-DAY =
               FUNCTION INTEGER-OF-DATE (WS-ARRIVAL-DATE)
           PERFORM COMPUTE-CANCEL-FEE
           MOVE RSV-NEXT-SEQ TO FOL-SEQ
           IF WS-FEE > ZERO
               ADD 1 TO RSV-NEXT-SEQ
           END-IF
           MOVE CA-CNT-VALUE (WS-SLOT-RSV) TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           EXEC SQL
               UPDATE BIRSV
                  SET RSV_STATUS = 'C',
                      RSV_NEXT_SEQ = :RSV-NEXT-SEQ,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE RSV_NUMBER = :RSV-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   IF WS-FEE > ZERO
                       MOVE PR-NET TO FOL-AMOUNT
                       MOVE PR-TAX TO FOL-TAX
                       PERFORM INSERT-FOLIO-LINE
                   END-IF
                   PERFORM WRITE-AUDIT
                   PERFORM COMMIT-UPDATE
                   PERFORM REREAD-RESERVATION
                   MOVE SPACES TO ED-VALUES
                   MOVE RI-RESNO TO ED-VALUE (1)
                   MOVE RI-BALANCE TO ED-AMOUNT
                   PERFORM EDIT-AMOUNT
                   MOVE ED-AMOUNT-TEXT TO ED-VALUE (2)
                   MOVE 'BI214I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
               WHEN +100
                   PERFORM ROLL-BACK-CHANGED
               WHEN OTHER
                   MOVE 'APPLY-CANCEL' TO ER-PARAGRAPH
                   MOVE 'UPDATE BIRSV' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * A counter that changed after the lock means another user won;
      * nothing of this action may stay.
       ROLL-BACK-CHANGED.
           EXEC CICS SYNCPOINT ROLLBACK
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'ROLL-BACK-CHANGED' TO ER-PARAGRAPH
               MOVE 'SYNCPOINT ROLLBACK' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF
           IF CA-ACTION-NEW
               MOVE 'BI005E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               PERFORM SHOW-CHANGED-RESERVATION
           END-IF.

      * BI005E with the current data; C opens the stay again.
       SHOW-CHANGED-RESERVATION.
           PERFORM REREAD-RESERVATION
           IF WS-NO-ERROR
               IF CA-ACTION-CHANGE AND RSV-ST-BOOKED
                   SET RI-MODE-CHANGE TO TRUE
                   MOVE RSV-TYPE TO RO-TYPE
                   MOVE WS-ARRIVAL-DATE TO RO-ARRIVAL
                   MOVE WS-DEPART-DATE TO RO-DEPART
                   MOVE RSV-GUESTS TO RO-GUESTS
                   MOVE RSV-RATE TO RO-RATE
                   MOVE RSV-DISC TO RO-DISC
               END-IF
               MOVE 'BI005E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * BI010E keeps action and number and clears the rest.
       SHOW-RECORD-GONE.
           MOVE SPACES TO RI-GUESTNO RI-TYPE RI-ARRIVAL RI-DEPART
                          RI-GUESTS RI-DEPOSIT
           INITIALIZE RI-SHOWN RI-CHECKED RI-ORIGINAL
           SET RI-STAY-HIDDEN TO TRUE
           SET RI-RECORD-HIDDEN TO TRUE
           SET RI-MODE-OPEN TO TRUE
           INITIALIZE CA-COUNTERS
           MOVE 'BI010E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE.

      * The reservation of RI-RESNO as it is now, shown in full.
       REREAD-RESERVATION.
           SET WS-NO-ERROR TO TRUE
           MOVE RI-RESNO TO WS-RES-NO
           PERFORM READ-RESERVATION
           IF WS-RECORD-GONE
               PERFORM SHOW-RECORD-GONE
               SET WS-ERROR-RESNO TO TRUE
           ELSE
               PERFORM SHOW-RESERVATION
           END-IF.

      * Date host variables hold YYYY-MM-DD.
       SET-RESERVATION-DATES.
           MOVE RC-ARRIVAL TO ED-DATE
           SET ED-DATE-FROM-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE-TEXT TO RSV-ARRIVAL
           MOVE RC-DEPART TO ED-DATE
           SET ED-DATE-FROM-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE-TEXT TO RSV-DEPART
           MOVE ZERO TO RSV-ARRIVAL-NI RSV-DEPART-NI.

      * CHANGE-COUNT wraps from 9999999 to 0.
       NEXT-COUNT.
           IF WS-OLD-COUNT = 9999999
               MOVE ZERO TO WS-NEW-COUNT
           ELSE
               COMPUTE WS-NEW-COUNT = WS-OLD-COUNT + 1
           END-IF.

      * One 80-byte record per committed update, written inside the
      * unit of work so a rollback drops it too.
       WRITE-AUDIT.
           INITIALIZE BIDCAUD
           MOVE WS-BUSINESS-DATE TO AU-BUSINESS-DATE
           MOVE EIBTRNID TO AU-TRANSID
           MOVE WS-FUNCTION TO AU-FUNCTION
           MOVE CA-ACTION TO AU-ACTION
           MOVE 'RSV' TO AU-FILE
           MOVE WS-RES-NO TO AU-KEY
           MOVE EIBTRMID TO AU-TERMID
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

      * BR-27: the updates of one action commit together.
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

      *---------------------------------------------------------------*
      * Db2 access.
      *---------------------------------------------------------------*

      * The reservation joined with its guest and room type.
       READ-RESERVATION.
           MOVE WS-RES-NO TO RSV-NUMBER
           EXEC SQL
               SELECT R.RSV_GUEST, R.RSV_TYPE, R.RSV_ARRIVAL,
                      R.RSV_DEPART, R.RSV_GUESTS, R.RSV_STATUS,
                      R.RSV_ROOM, R.RSV_RATE, R.RSV_DISC,
                      R.RSV_DEPOSIT, R.RSV_NEXT_SEQ, R.CHANGE_COUNT,
                      G.GST_LAST, G.GST_FIRST, G.GST_LOYALTY,
                      T.RTY_DESC, T.RTY_MAXOCC
                 INTO :RSV-GUEST, :RSV-TYPE,
                      :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                      :RSV-DEPART :RSV-DEPART-NI, :RSV-GUESTS,
                      :RSV-STATUS, :RSV-ROOM, :RSV-RATE, :RSV-DISC,
                      :RSV-DEPOSIT, :RSV-NEXT-SEQ, :RSV-CHANGE-COUNT,
                      :GST-LAST, :GST-FIRST, :GST-LOYALTY,
                      :RTY-DESC, :RTY-MAXOCC
                 FROM BIRSV R, BIGST G, BIRTY T
                WHERE R.RSV_NUMBER = :RSV-NUMBER
                  AND G.GST_NUMBER = R.RSV_GUEST
                  AND T.RTY_CODE = R.RSV_TYPE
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

      * F10 of C and X: the row keeps its update lock until commit.
       LOCK-RESERVATION.
           MOVE RI-RESNO TO WS-RES-NO
           MOVE WS-RES-NO TO RSV-NUMBER
           EXEC SQL
               SELECT RSV_TYPE, RSV_ARRIVAL, RSV_STATUS, RSV_RATE,
                      RSV_DISC, RSV_NEXT_SEQ, CHANGE_COUNT
                 INTO :RSV-TYPE, :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                      :RSV-STATUS, :RSV-RATE, :RSV-DISC,
                      :RSV-NEXT-SEQ, :RSV-CHANGE-COUNT
                 FROM BIRSV
                WHERE RSV_NUMBER = :RSV-NUMBER
                 WITH RS USE AND KEEP UPDATE LOCKS
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-RECORD-FOUND TO TRUE
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'LOCK-RESERVATION' TO ER-PARAGRAPH
                   MOVE 'SELECT BIRSV FOR UPDATE' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

       READ-GUEST.
           MOVE WS-GUEST-NO TO GST-NUMBER
           EXEC SQL
               SELECT GST_LAST, GST_FIRST, GST_LOYALTY, CHANGE_COUNT
                 INTO :GST-LAST, :GST-FIRST, :GST-LOYALTY,
                      :GST-CHANGE-COUNT
                 FROM BIGST
                WHERE GST_NUMBER = :GST-NUMBER
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-RECORD-FOUND TO TRUE
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'READ-GUEST' TO ER-PARAGRAPH
                   MOVE 'SELECT BIGST' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

       READ-ROOM-TYPE.
           EXEC SQL
               SELECT RTY_DESC, RTY_MAXOCC, RTY_RATE, CHANGE_COUNT
                 INTO :RTY-DESC, :RTY-MAXOCC, :RTY-RATE,
                      :RTY-CHANGE-COUNT
                 FROM BIRTY
                WHERE RTY_CODE = :RTY-CODE
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-RECORD-FOUND TO TRUE
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'READ-ROOM-TYPE' TO ER-PARAGRAPH
                   MOVE 'SELECT BIRTY' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

       READ-CHARGE-CODE.
           EXEC SQL
               SELECT CHG_DESC, CHG_TAXRATE
                 INTO :CHG-DESC, :CHG-TAXRATE
                 FROM BICHG
                WHERE CHG_CODE = :CHG-CODE
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'READ-CHARGE-CODE' TO ER-PARAGRAPH
               MOVE 'SELECT BICHG' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * BR-12: the balance is the sum of all nets and taxes; a folio
      * without lines has none, so SUM is null.
       READ-BALANCE.
           MOVE WS-RES-NO TO FOL-RESNO
           EXEC SQL
               SELECT SUM(FOL_AMOUNT + FOL_TAX)
                 INTO :WS-BALANCE-SUM :WS-BALANCE-NI
                 FROM BIFOL
                WHERE FOL_RESNO = :FOL-RESNO
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'READ-BALANCE' TO ER-PARAGRAPH
               MOVE 'SELECT SUM BIFOL' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           IF WS-BALANCE-NI < 0
               MOVE ZERO TO WS-BALANCE-SUM
           END-IF
           MOVE WS-BALANCE-SUM TO RI-BALANCE.

      * The line text is the description of its charge code.
       INSERT-FOLIO-LINE.
           MOVE WS-RES-NO TO FOL-RESNO
           MOVE WS-BUS-ISO TO FOL-DATE
           MOVE ZERO TO FOL-DATE-NI FOL-CHANGE-COUNT
           MOVE CHG-CODE TO FOL-CODE
           MOVE CHG-DESC TO FOL-DESC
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
           END-IF.

       COUNT-ROOMS-IN-SERVICE.
           EXEC SQL
               SELECT COUNT(*)
                 INTO :WS-CAPACITY
                 FROM BIROM
                WHERE ROM_TYPE = :WS-TYPE-CODE
                  AND ROM_STATUS = 'S'
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-ROOMS-IN-SERVICE' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIROM' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * A stay covers night n when it arrives on or before n and
      * departs after n; arrivals more than 13 days before n cannot
      * cover it (BR-03), which bounds the range on index BIRSVX3.
       COUNT-BOOKED-ON-NIGHT.
           COMPUTE WS-NIGHT-DATE =
               FUNCTION DATE-OF-INTEGER (WS-NIGHT-DAY)
           MOVE WS-NIGHT-DATE TO ED-DATE
           SET ED-DATE-FROM-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE-TEXT TO WS-NIGHT-TEXT
           EXEC SQL
               SELECT COUNT(*)
                 INTO :WS-BOOKED
                 FROM BIRSV
                WHERE RSV_TYPE = :WS-TYPE-CODE
                  AND RSV_ARRIVAL <= DATE(:WS-NIGHT-TEXT)
                  AND RSV_ARRIVAL > DATE(:WS-NIGHT-TEXT) - 14 DAYS
                  AND RSV_DEPART > DATE(:WS-NIGHT-TEXT)
                  AND RSV_STATUS IN ('B', 'I')
                  AND RSV_NUMBER <> :WS-EXCLUDE-RESNO
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-BOOKED-ON-NIGHT' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * Edit services, messages and failures.
      *---------------------------------------------------------------*

      * ED-AMOUNT in, the amount without leading spaces out.
       EDIT-AMOUNT.
           SET ED-EDIT-AMOUNT TO TRUE
           PERFORM CALL-EDIT-SERVICES.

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
