       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO01.
      *****************************************************************
      * BIDO01: Big Iron Inn room availability F01, variant D.
      * Transaction BD01, screen BI01A in mapset BIDM01.
      *
      * Shows which room types have a free room on every night of a
      * stay, and starts a booking from the list. Pseudo-
      * conversational: each task ends with RETURN TRANSID and the
      * context area BIDCCOMM, whose CA-INPUT keeps the last input
      * and the list shown.
      * - First entry: EIBCALEN zero, or an area another program
      *   handed over by XCTL; the screen comes up empty.
      * - Enter: checks the stay (BR-03 to BR-05) and the guests,
      *   then lists up to ten room types in code order that take
      *   that many guests. For each type, the free count is the
      *   lowest of rooms in service less reservations booked or
      *   checked in on each night (BR-07), counted with COUNT(*)
      *   per night. Free types show the stay total of the pricing
      *   routine BIDR01, called through a data name (BR-13).
      * - F6: exactly one line marked S, with a free room, opens F02
      *   by XCTL to BIDO02 with the type and the stay filled in.
      * - F3 returns to the menu BIDO00; F12 clears the screen.
      * - Any other key, Clear and the attention keys included,
      *   rebuilds the screen from the context area with BI002E.
      * The function reads only; it updates nothing.
      * An unexpected RESP or SQLCODE rolls back and passes control
      * to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO01'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F01'.
       01  WS-SCREEN-ID                PIC X(5)  VALUE 'BI01A'.
      * The pricing routine is called dynamically through this name.
       01  WS-PRICER                   PIC X(8)  VALUE 'BIDR01'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
       01  WS-MAX-LINES                PIC 9(2)  VALUE 10.
       01  WS-MAX-NIGHTS               PIC 9(2)  VALUE 14.
       01  WS-MAX-LEAD-DAYS            PIC 9(3)  VALUE 365.
      * The screen input and the list, kept in CA-INPUT between tasks.
       01  WS-AVAIL-INPUT.
           05  AI-ARRIVAL              PIC X(10).
           05  AI-DEPART               PIC X(10).
           05  AI-GUESTS               PIC X.
      *    The stay of the list shown; AI-LINE-COUNT zero for none.
           05  AI-LIST-ARRIVAL         PIC 9(8).
           05  AI-LIST-DEPART          PIC 9(8).
           05  AI-LIST-GUESTS          PIC 9.
           05  AI-NIGHTS               PIC 9(2).
           05  AI-LINE-COUNT           PIC 9(2).
           05  AI-LINE                 OCCURS 10 TIMES.
               10  AL-SEL              PIC X.
               10  AL-TYPE             PIC X(3).
               10  AL-DESC             PIC X(30).
               10  AL-BEDS             PIC 9.
               10  AL-MAXOCC           PIC 9.
               10  AL-RATE             PIC S9(5)V99 COMP-3.
               10  AL-FREE             PIC 9(3).
               10  AL-TOTAL            PIC S9(7)V99 COMP-3.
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
       01  WS-COUNTS.
           05  WS-LINE                 PIC 9(2).
           05  WS-FREE                 PIC S9(5).
           05  WS-FREE-LOWEST          PIC S9(5).
           05  WS-FREE-TYPES           PIC 9(2).
           05  WS-MARKED               PIC 9(2).
           05  WS-MARKED-LINE          PIC 9(2).
       01  WS-FLAGS.
           05  WS-TYPES-FLAG           PIC X.
               88  WS-MORE-TYPES               VALUE 'M'.
               88  WS-NO-MORE-TYPES            VALUE 'E'.
           05  WS-SEND-MODE            PIC X.
               88  WS-SEND-ERASE               VALUE 'E'.
               88  WS-SEND-DATA                VALUE 'D'.
      *    The field in error; a list line also sets WS-ERROR-LINE.
           05  WS-ERROR-FIELD          PIC X.
               88  WS-NO-ERROR                 VALUE SPACE.
               88  WS-ERROR-ARRIVAL            VALUE 'A'.
               88  WS-ERROR-DEPART             VALUE 'D'.
               88  WS-ERROR-GUESTS             VALUE 'G'.
               88  WS-ERROR-SELECTION          VALUE 'S'.
           05  WS-ERROR-LINE           PIC 9(2).
       01  WS-EDITS.
           05  WS-NIGHTS-EDIT          PIC Z9.
           05  WS-RATE-EDIT            PIC ZZ,ZZ9.99.
           05  WS-FREE-EDIT            PIC ZZ9.
           05  WS-TOTAL-EDIT           PIC ZZZ,ZZ9.99.
       01  WS-DATE-TEXT                PIC X(10).
       01  WS-MESSAGE                  PIC X(79).
           EXEC SQL INCLUDE SQLCA END-EXEC.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  WS-HOST.
           05  WS-GUESTS-MIN           PIC S9(1) USAGE COMP-3.
           05  WS-CAPACITY             PIC S9(9) USAGE COMP-3.
           05  WS-BOOKED               PIC S9(9) USAGE COMP-3.
           05  WS-NIGHT-TEXT           PIC X(10).
           EXEC SQL END DECLARE SECTION END-EXEC.
       COPY BIDCCTL.
       COPY BIDCRTY.
       COPY BIDCCHG.
      * Room types that take at least the guests asked for.
           EXEC SQL DECLARE BIRTY_CSR CURSOR FOR
               SELECT RTY_CODE, RTY_DESC, RTY_BEDS, RTY_MAXOCC,
                      RTY_RATE
                 FROM BIRTY
                WHERE RTY_MAXOCC >= :WS-GUESTS-MIN
                ORDER BY RTY_CODE
           END-EXEC.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCPRIC.
       COPY BIDCERR.
       COPY BIDM01.
      * The ten list lines of BI01A as a table: the fields SELnn to
      * TOTnn of one line follow each other in the symbolic map,
      * after the prefix and the named fields of rows 1 to 5.
       01  BI01AR REDEFINES BI01AI.
           05  FILLER                  PIC X(70).
           05  MR-LINE                 OCCURS 10 TIMES.
               10  MR-SELL             PIC S9(4) COMP.
               10  MR-SELA             PIC X.
               10  MR-SELC             PIC X.
               10  MR-SELH             PIC X.
               10  MR-SEL              PIC X.
               10  MR-TYPL             PIC S9(4) COMP.
               10  MR-TYPA             PIC X.
               10  FILLER              PIC X(2).
               10  MR-TYP              PIC X(3).
               10  MR-DSCL             PIC S9(4) COMP.
               10  MR-DSCA             PIC X.
               10  FILLER              PIC X(2).
               10  MR-DSC              PIC X(30).
               10  MR-BEDL             PIC S9(4) COMP.
               10  MR-BEDA             PIC X.
               10  FILLER              PIC X(2).
               10  MR-BED              PIC X.
               10  MR-MAXL             PIC S9(4) COMP.
               10  MR-MAXA             PIC X.
               10  FILLER              PIC X(2).
               10  MR-MAX              PIC X.
               10  MR-RATL             PIC S9(4) COMP.
               10  MR-RATA             PIC X.
               10  FILLER              PIC X(2).
               10  MR-RAT              PIC X(9).
               10  MR-FREL             PIC S9(4) COMP.
               10  MR-FREA             PIC X.
               10  FILLER              PIC X(2).
               10  MR-FRE              PIC X(3).
               10  MR-TOTL             PIC S9(4) COMP.
               10  MR-TOTA             PIC X.
               10  FILLER              PIC X(2).
               10  MR-TOT              PIC X(10).
           05  FILLER                  PIC X(84).
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       AVAILABILITY-MAIN.
           EXEC CICS HANDLE ABEND PROGRAM('BIDE00') END-EXEC
           IF EIBCALEN = LENGTH OF BIDCCOMM
               MOVE DFHCOMMAREA (1:LENGTH OF BIDCCOMM) TO BIDCCOMM
           ELSE
               INITIALIZE BIDCCOMM
           END-IF
           PERFORM READ-CONTROL
           IF EIBCALEN = 0 OR NOT CA-VALID
              OR CA-PROGRAM NOT = WS-PROGRAM
               PERFORM START-AVAILABILITY
           ELSE
               MOVE CA-INPUT (1:LENGTH OF WS-AVAIL-INPUT)
                 TO WS-AVAIL-INPUT
               PERFORM SET-CONTEXT
               EVALUATE EIBAID
                   WHEN DFHENTER
                       PERFORM SEARCH-AVAILABILITY
                   WHEN DFHPF3
                       PERFORM RETURN-TO-MENU
                   WHEN DFHPF6
                       PERFORM BOOK-SELECTED-TYPE
                   WHEN DFHPF12
                       PERFORM CLEAR-SCREEN
                   WHEN OTHER
                       PERFORM REJECT-KEY
               END-EVALUATE
           END-IF
           EXEC CICS RETURN TRANSID('BD01')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'AVAILABILITY-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD01' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      * First display: a fresh context and an empty screen.
       START-AVAILABILITY.
           INITIALIZE BIDCCOMM
           SET CA-VALID TO TRUE
           PERFORM SET-CONTEXT
           PERFORM CLEAR-SCREEN.

       SET-CONTEXT.
           MOVE WS-PROGRAM TO CA-PROGRAM
           MOVE WS-FUNCTION TO CA-FUNCTION
           MOVE WS-SCREEN-ID TO CA-SCREEN
           MOVE WS-BUSINESS-DATE TO CA-BUSINESS-DATE
           MOVE CTL-AUDIT-STATE TO CA-AUDIT-STATE
           SET CA-STATE-ENTRY TO TRUE.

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
           MOVE CTL-BUS-DATE TO WS-DATE-TEXT ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF NOT ED-RC-OK
               MOVE 'READ-CONTROL' TO ER-PARAGRAPH
               MOVE 'SELECT BICTL' TO ER-COMMAND
               MOVE 'CTL_BUS_DATE IS NOT A VALID BUSINESS DATE'
                 TO ER-DETAIL
               PERFORM LEAVE-FOR-ERROR-HANDLER
           END-IF
           MOVE ED-DATE TO WS-BUSINESS-DATE
           COMPUTE WS-BUSINESS-DAY =
               FUNCTION INTEGER-OF-DATE (WS-BUSINESS-DATE).

      * F12, and the first display: empty inputs and no list.
       CLEAR-SCREEN.
           INITIALIZE WS-AVAIL-INPUT
           MOVE SPACES TO WS-MESSAGE
           SET WS-NO-ERROR TO TRUE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

       RETURN-TO-MENU.
           MOVE SPACES TO CA-INPUT CA-NEXT-MSG-ID
           EXEC CICS XCTL PROGRAM('BIDO00')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'RETURN-TO-MENU' TO ER-PARAGRAPH
           MOVE 'XCTL BIDO00' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      * Clear and attention keys send no data, so the last input and
      * the list come back from the context area.
       REJECT-KEY.
           MOVE 'BI002E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-NO-ERROR TO TRUE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * Inputs return with every key but Clear and the attention keys,
      * since the map sends them with the modified-data tag set.
       RECEIVE-SCREEN.
           EXEC CICS RECEIVE MAP('BI01A') MAPSET('BIDM01')
                INTO(BI01AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE ARRIVALI TO AI-ARRIVAL
                   MOVE DEPARTI TO AI-DEPART
                   MOVE GUESTSI TO AI-GUESTS
                   PERFORM VARYING WS-LINE FROM 1 BY 1
                           UNTIL WS-LINE > AI-LINE-COUNT
                       MOVE MR-SEL (WS-LINE) TO AL-SEL (WS-LINE)
                   END-PERFORM
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO AI-ARRIVAL AI-DEPART AI-GUESTS
                   PERFORM VARYING WS-LINE FROM 1 BY 1
                           UNTIL WS-LINE > AI-LINE-COUNT
                       MOVE SPACE TO AL-SEL (WS-LINE)
                   END-PERFORM
               WHEN OTHER
                   MOVE 'RECEIVE-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI01A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT AI-ARRIVAL REPLACING ALL '_' BY SPACE
                                        ALL LOW-VALUE BY SPACE
           INSPECT AI-DEPART REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           INSPECT AI-GUESTS REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           PERFORM VARYING WS-LINE FROM 1 BY 1
                   UNTIL WS-LINE > AI-LINE-COUNT
               INSPECT AL-SEL (WS-LINE)
                   REPLACING ALL '_' BY SPACE ALL LOW-VALUE BY SPACE
               MOVE FUNCTION UPPER-CASE (AL-SEL (WS-LINE))
                 TO AL-SEL (WS-LINE)
           END-PERFORM
           MOVE FUNCTION UPPER-CASE (AI-ARRIVAL) TO AI-ARRIVAL
           MOVE FUNCTION UPPER-CASE (AI-DEPART) TO AI-DEPART
           MOVE FUNCTION UPPER-CASE (AI-GUESTS) TO AI-GUESTS.

      * Enter: check the stay, then list the room types. An error
      * drops the list, since it no longer matches the input.
       SEARCH-AVAILABILITY.
           PERFORM RECEIVE-SCREEN
           SET WS-NO-ERROR TO TRUE
           PERFORM CHECK-ARRIVAL
           IF WS-NO-ERROR
               PERFORM CHECK-DEPARTURE
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-GUESTS
           END-IF
           IF WS-NO-ERROR
               PERFORM LIST-ROOM-TYPES
           ELSE
               MOVE ZERO TO AI-LINE-COUNT AI-NIGHTS
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * BI009E, BI006E, then BR-04: from the business date up to
      * 365 days after it.
       CHECK-ARRIVAL.
           MOVE AI-ARRIVAL TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF NOT ED-RC-OK
               MOVE ED-MSG-LINE TO WS-MESSAGE
               SET WS-ERROR-ARRIVAL TO TRUE
           ELSE
               MOVE ED-DATE TO WS-ARRIVAL-DATE
               COMPUTE WS-ARRIVAL-DAY =
                   FUNCTION INTEGER-OF-DATE (WS-ARRIVAL-DATE)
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
           END-IF.

      * BI009E, BI006E, then BR-05 and BR-03: 1 to 14 nights.
       CHECK-DEPARTURE.
           MOVE AI-DEPART TO ED-DATE-TEXT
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

      * Guests are optional; when given, a digit from 1 to 9.
       CHECK-GUESTS.
           EVALUATE TRUE
               WHEN AI-GUESTS = SPACE
                   MOVE ZERO TO WS-GUESTS
               WHEN AI-GUESTS IS NUMERIC AND AI-GUESTS NOT = '0'
                   MOVE AI-GUESTS TO WS-GUESTS
               WHEN OTHER
                   MOVE 'BI024E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTS TO TRUE
           END-EVALUATE.

      * Up to ten room types in code order, each with its free count
      * and, when free, its stay total; then BI101I or BI102W.
       LIST-ROOM-TYPES.
           PERFORM VARYING WS-LINE FROM 1 BY 1
                   UNTIL WS-LINE > WS-MAX-LINES
               INITIALIZE AI-LINE (WS-LINE)
           END-PERFORM
           MOVE ZERO TO AI-LINE-COUNT WS-FREE-TYPES
           MOVE WS-ARRIVAL-DATE TO AI-LIST-ARRIVAL
           MOVE WS-DEPART-DATE TO AI-LIST-DEPART
           MOVE WS-GUESTS TO AI-LIST-GUESTS
           MOVE WS-NIGHTS TO AI-NIGHTS
           PERFORM READ-ROOM-TAX-RATE
           MOVE WS-GUESTS TO WS-GUESTS-MIN
           EXEC SQL OPEN BIRTY_CSR END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'LIST-ROOM-TYPES' TO ER-PARAGRAPH
               MOVE 'OPEN BIRTY_CSR' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           SET WS-MORE-TYPES TO TRUE
           PERFORM FETCH-ROOM-TYPE
           PERFORM UNTIL WS-NO-MORE-TYPES
                      OR AI-LINE-COUNT = WS-MAX-LINES
               ADD 1 TO AI-LINE-COUNT
               PERFORM FILL-LINE
               PERFORM FETCH-ROOM-TYPE
           END-PERFORM
           EXEC SQL CLOSE BIRTY_CSR END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'LIST-ROOM-TYPES' TO ER-PARAGRAPH
               MOVE 'CLOSE BIRTY_CSR' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           IF WS-FREE-TYPES > 0
               MOVE AI-NIGHTS TO WS-NIGHTS-EDIT
               MOVE 'BI101I' TO ED-MSG-ID
               MOVE SPACES TO ED-VALUES
               MOVE FUNCTION TRIM (WS-NIGHTS-EDIT) TO ED-VALUE (1)
               SET ED-FORMAT-MESSAGE TO TRUE
               PERFORM CALL-EDIT-SERVICES
               MOVE ED-MSG-LINE TO WS-MESSAGE
           ELSE
               MOVE 'BI102W' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

       FETCH-ROOM-TYPE.
           EXEC SQL
               FETCH BIRTY_CSR
                INTO :RTY-CODE, :RTY-DESC, :RTY-BEDS, :RTY-MAXOCC,
                     :RTY-RATE
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   CONTINUE
               WHEN +100
                   SET WS-NO-MORE-TYPES TO TRUE
               WHEN OTHER
                   MOVE 'FETCH-ROOM-TYPE' TO ER-PARAGRAPH
                   MOVE 'FETCH BIRTY_CSR' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * BR-07: free(T, n) is the rooms of the type in service less
      * the reservations of the type booked or checked in on night
      * n; the line shows the lowest over the stay, never below zero.
       FILL-LINE.
           MOVE AI-LINE-COUNT TO WS-LINE
           MOVE RTY-CODE TO AL-TYPE (WS-LINE)
           MOVE RTY-DESC TO AL-DESC (WS-LINE)
           MOVE RTY-BEDS TO AL-BEDS (WS-LINE)
           MOVE RTY-MAXOCC TO AL-MAXOCC (WS-LINE)
           MOVE RTY-RATE TO AL-RATE (WS-LINE)
           PERFORM COUNT-ROOMS-IN-SERVICE
           MOVE WS-CAPACITY TO WS-FREE-LOWEST
           PERFORM VARYING WS-NIGHT-DAY FROM WS-ARRIVAL-DAY BY 1
                   UNTIL WS-NIGHT-DAY NOT < WS-DEPART-DAY
                      OR WS-FREE-LOWEST NOT > 0
               PERFORM COUNT-BOOKED-ON-NIGHT
               COMPUTE WS-FREE = WS-CAPACITY - WS-BOOKED
               IF WS-FREE < WS-FREE-LOWEST
                   MOVE WS-FREE TO WS-FREE-LOWEST
               END-IF
           END-PERFORM
           IF WS-FREE-LOWEST > 0
               MOVE WS-FREE-LOWEST TO AL-FREE (WS-LINE)
               PERFORM PRICE-STAY
               ADD 1 TO WS-FREE-TYPES
           ELSE
               MOVE ZERO TO AL-FREE (WS-LINE) AL-TOTAL (WS-LINE)
           END-IF.

       COUNT-ROOMS-IN-SERVICE.
           EXEC SQL
               SELECT COUNT(*)
                 INTO :WS-CAPACITY
                 FROM BIROM
                WHERE ROM_TYPE = :RTY-CODE
                  AND ROM_STATUS = 'S'
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-ROOMS-IN-SERVICE' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIROM' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * A stay covers night n when it arrives on or before n and
      * departs after n. Type and arrival match index BIRSVX3; since
      * a stay lasts at most 14 nights (BR-03), arrivals more than
      * 13 days before n cannot cover it, which bounds the range.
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
                WHERE RSV_TYPE = :RTY-CODE
                  AND RSV_ARRIVAL <= DATE(:WS-NIGHT-TEXT)
                  AND RSV_ARRIVAL > DATE(:WS-NIGHT-TEXT) - 14 DAYS
                  AND RSV_DEPART > DATE(:WS-NIGHT-TEXT)
                  AND RSV_STATUS IN ('B', 'I')
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-BOOKED-ON-NIGHT' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * BR-13 without loyalty discount: R01 prices the stay with the
      * tax rate of charge code ROOM.
       PRICE-STAY.
           INITIALIZE BIDCPRIC
           SET PR-PRICE-STAY TO TRUE
           MOVE RTY-RATE TO PR-RATE
           MOVE ZERO TO PR-DISC
           MOVE CHG-TAXRATE TO PR-TAXRATE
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
           MOVE PR-TOTAL TO AL-TOTAL (WS-LINE).

       READ-ROOM-TAX-RATE.
           MOVE 'ROOM' TO CHG-CODE
           EXEC SQL
               SELECT CHG_TAXRATE
                 INTO :CHG-TAXRATE
                 FROM BICHG
                WHERE CHG_CODE = :CHG-CODE
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'READ-ROOM-TAX-RATE' TO ER-PARAGRAPH
               MOVE 'SELECT BICHG' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * F6: exactly one line marked S (BI103E), nothing but S in the
      * column (BI104E), and a free room for the type (BI105E).
       BOOK-SELECTED-TYPE.
           PERFORM RECEIVE-SCREEN
           SET WS-NO-ERROR TO TRUE
           MOVE ZERO TO WS-MARKED WS-MARKED-LINE WS-ERROR-LINE
           PERFORM VARYING WS-LINE FROM 1 BY 1
                   UNTIL WS-LINE > AI-LINE-COUNT
                      OR NOT WS-NO-ERROR
               EVALUATE AL-SEL (WS-LINE)
                   WHEN SPACE
                       CONTINUE
                   WHEN 'S'
                       ADD 1 TO WS-MARKED
                       IF WS-MARKED-LINE = ZERO
                           MOVE WS-LINE TO WS-MARKED-LINE
                       END-IF
                   WHEN OTHER
                       MOVE 'BI104E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-SELECTION TO TRUE
                       MOVE WS-LINE TO WS-ERROR-LINE
               END-EVALUATE
           END-PERFORM
           IF WS-NO-ERROR AND WS-MARKED NOT = 1
               MOVE 'BI103E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-SELECTION TO TRUE
               MOVE WS-MARKED-LINE TO WS-ERROR-LINE
               IF WS-ERROR-LINE = ZERO AND AI-LINE-COUNT > 0
                   MOVE 1 TO WS-ERROR-LINE
               END-IF
           END-IF
           IF WS-NO-ERROR
               IF AL-FREE (WS-MARKED-LINE) = ZERO
                   MOVE 'BI105E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-SELECTION TO TRUE
                   MOVE WS-MARKED-LINE TO WS-ERROR-LINE
               END-IF
           END-IF
           IF WS-NO-ERROR
               PERFORM START-RESERVATION
           ELSE
               SET WS-SEND-DATA TO TRUE
               PERFORM SEND-SCREEN
           END-IF.

      * F02 starts with action N, the marked type, the stay of the
      * list and BI106I, all handed over in CA-LINK.
       START-RESERVATION.
           MOVE AL-TYPE (WS-MARKED-LINE) TO CA-LINK-TYPE
           MOVE AI-LIST-ARRIVAL TO CA-LINK-ARRIVAL
           MOVE AI-LIST-DEPART TO CA-LINK-DEPARTURE
           MOVE AI-LIST-GUESTS TO CA-LINK-GUESTS
           MOVE 'N' TO CA-LINK-ACTION
           MOVE 'BI106I' TO CA-LINK-MSG-ID
           MOVE SPACES TO CA-INPUT CA-NEXT-MSG-ID
           EXEC CICS XCTL PROGRAM('BIDO02')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'START-RESERVATION' TO ER-PARAGRAPH
           MOVE 'XCTL BIDO02' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      * Builds BI01A from WS-AVAIL-INPUT and keeps that copy in the
      * context area. Unused lines go out dark and protected.
       SEND-SCREEN.
           MOVE LOW-VALUES TO BI01AO
           MOVE WS-DATE-TEXT TO HDDATEO
           MOVE AI-ARRIVAL TO ARRIVALO
           MOVE AI-DEPART TO DEPARTO
           MOVE AI-GUESTS TO GUESTSO
           MOVE AT-UNPROT-FSET TO ARRIVALA DEPARTA GUESTSA
           IF AI-LINE-COUNT = ZERO
               MOVE SPACES TO NIGHTSO
           ELSE
               MOVE AI-NIGHTS TO WS-NIGHTS-EDIT
               MOVE WS-NIGHTS-EDIT TO NIGHTSO
           END-IF
           PERFORM VARYING WS-LINE FROM 1 BY 1
                   UNTIL WS-LINE > WS-MAX-LINES
               IF WS-LINE > AI-LINE-COUNT
                   PERFORM SHOW-UNUSED-LINE
               ELSE
                   PERFORM SHOW-LINE
               END-IF
           END-PERFORM
           EVALUATE TRUE
               WHEN WS-ERROR-ARRIVAL
                   MOVE AT-UNPROT-BRT-FSET TO ARRIVALA
                   MOVE AT-CURSOR-LENGTH TO ARRIVALL
               WHEN WS-ERROR-DEPART
                   MOVE AT-UNPROT-BRT-FSET TO DEPARTA
                   MOVE AT-CURSOR-LENGTH TO DEPARTL
               WHEN WS-ERROR-GUESTS
                   MOVE AT-UNPROT-BRT-FSET TO GUESTSA
                   MOVE AT-CURSOR-LENGTH TO GUESTSL
               WHEN WS-ERROR-SELECTION AND WS-ERROR-LINE > ZERO
                   MOVE AT-UNPROT-BRT-FSET TO MR-SELA (WS-ERROR-LINE)
                   MOVE AT-CURSOR-LENGTH TO MR-SELL (WS-ERROR-LINE)
               WHEN OTHER
                   MOVE AT-CURSOR-LENGTH TO ARRIVALL
           END-EVALUATE
           MOVE WS-MESSAGE TO MSGLINEO
           MOVE WS-AVAIL-INPUT TO CA-INPUT (1:LENGTH OF WS-AVAIL-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI01A') MAPSET('BIDM01')
                    FROM(BI01AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI01A') MAPSET('BIDM01')
                    FROM(BI01AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI01A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * The total stays blank when the type has no free room.
       SHOW-LINE.
           MOVE AL-SEL (WS-LINE) TO MR-SEL (WS-LINE)
           MOVE AT-UNPROT-FSET TO MR-SELA (WS-LINE)
           MOVE AL-TYPE (WS-LINE) TO MR-TYP (WS-LINE)
           MOVE AL-DESC (WS-LINE) TO MR-DSC (WS-LINE)
           MOVE AL-BEDS (WS-LINE) TO MR-BED (WS-LINE)
           MOVE AL-MAXOCC (WS-LINE) TO MR-MAX (WS-LINE)
           MOVE AL-RATE (WS-LINE) TO WS-RATE-EDIT
           MOVE WS-RATE-EDIT TO MR-RAT (WS-LINE)
           MOVE AL-FREE (WS-LINE) TO WS-FREE-EDIT
           MOVE WS-FREE-EDIT TO MR-FRE (WS-LINE)
           IF AL-FREE (WS-LINE) > ZERO
               MOVE AL-TOTAL (WS-LINE) TO WS-TOTAL-EDIT
               MOVE WS-TOTAL-EDIT TO MR-TOT (WS-LINE)
           ELSE
               MOVE SPACES TO MR-TOT (WS-LINE)
           END-IF
           MOVE AT-ASKIP TO MR-TYPA (WS-LINE) MR-DSCA (WS-LINE)
                            MR-BEDA (WS-LINE) MR-MAXA (WS-LINE)
                            MR-RATA (WS-LINE) MR-FREA (WS-LINE)
                            MR-TOTA (WS-LINE).

       SHOW-UNUSED-LINE.
           MOVE SPACES TO MR-SEL (WS-LINE) MR-TYP (WS-LINE)
                          MR-DSC (WS-LINE) MR-BED (WS-LINE)
                          MR-MAX (WS-LINE) MR-RAT (WS-LINE)
                          MR-FRE (WS-LINE) MR-TOT (WS-LINE)
           MOVE AT-ASKIP-DRK TO MR-SELA (WS-LINE) MR-TYPA (WS-LINE)
                                MR-DSCA (WS-LINE) MR-BEDA (WS-LINE)
                                MR-MAXA (WS-LINE) MR-RATA (WS-LINE)
                                MR-FREA (WS-LINE) MR-TOTA (WS-LINE).

      * ED-MSG-ID in, the formatted message line out in WS-MESSAGE.
       FORMAT-MESSAGE.
           MOVE SPACES TO ED-VALUES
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
