       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO06.
      *****************************************************************
      * BIDO06: Big Iron Inn guest maintenance F06, variant D.
      * Transaction BD06, screen BI06A in mapset BIDM06.
      *
      * Adds, changes, deletes or shows one guest of table BIGST.
      * Pseudo-conversational: each task ends with RETURN TRANSID and
      * the context area BIDCCOMM, whose CA-INPUT keeps the screen.
      * - A checks the guest fields at once and enters the confirm
      *   state; F10 takes the next number from the control record,
      *   read with an update lock (BR-30), and inserts the guest.
      * - I, C and D read the guest and count its reservations by
      *   status. C opens the guest fields, and the next Enter checks
      *   them. D refuses a guest with any reservation (BR-23).
      * - F10 locks the guest, compares CHANGE_COUNT with the value
      *   seen at Enter (BR-28), rechecks BR-23 for D, updates with
      *   ... WHERE CHANGE_COUNT = :old or deletes with a searched
      *   DELETE, writes an audit record to TD queue BDAU and commits
      *   (BR-27). It refuses while the night audit runs (BR-29).
      * An unexpected RESP or SQLCODE rolls back and passes control
      * to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO06'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F06'.
       01  WS-SCREEN-ID                PIC X(5)  VALUE 'BI06A'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
      * The screen, kept in CA-INPUT between tasks.
       01  WS-GUEST-INPUT.
           05  GI-ACTION               PIC X.
           05  GI-GUESTNO              PIC X(6).
           05  GI-GUEST.
               10  GI-LAST             PIC X(25).
               10  GI-FIRST            PIC X(20).
               10  GI-ADDR1            PIC X(30).
               10  GI-ADDR2            PIC X(30).
               10  GI-CITY             PIC X(20).
               10  GI-POSTAL           PIC X(10).
               10  GI-COUNTRY          PIC X(2).
               10  GI-PHONE            PIC X(16).
               10  GI-EMAIL            PIC X(40).
               10  GI-LOYALTY          PIC X.
           05  GI-OPEN                 PIC X(3).
           05  GI-TOTAL                PIC X(3).
      *    What the screen shows and which inputs it opens.
           05  GI-MODE                 PIC X.
      *        Nothing shown: every input is open.
               88  GI-MODE-EMPTY               VALUE SPACE.
      *        A guest only shown: the guest fields are protected.
               88  GI-MODE-SHOWN               VALUE 'S'.
      *        A guest open for change, or just saved.
               88  GI-MODE-EDIT                VALUE 'E'.
      *        A new guest: the guest number is protected.
               88  GI-MODE-ADD                 VALUE 'A'.
           05  GI-SHOWN-GUESTNO        PIC 9(6).
      *    The guest fields as read, to tell a change from none.
           05  GI-READ-GUEST           PIC X(194).
      * Slot of CA-COUNTER: the guest counter seen at Enter.
       01  WS-SLOT-GST                 PIC 9     VALUE 1.
       01  WS-VALUES.
           05  WS-BUSINESS-DATE        PIC 9(8).
           05  WS-GUEST-NO             PIC 9(6).
           05  WS-OPEN-COUNT           PIC 9(7).
           05  WS-TOTAL-COUNT          PIC 9(7).
           05  WS-COUNT-EDIT           PIC ZZ9.
           05  WS-SEEN-GST-COUNT       PIC 9(7).
      * Character checks of the guest fields.
       01  WS-TEXT-CHECK.
           05  WS-POS                  PIC 9(2).
           05  WS-LENGTH               PIC 9(2).
           05  WS-AT-POS               PIC 9(2).
           05  WS-AT-COUNT             PIC 9(2).
           05  WS-DOT-COUNT            PIC 9(2).
           05  WS-SPACE-COUNT          PIC 9(2).
           05  WS-CHAR                 PIC X.
               88  WS-PHONE-CHAR               VALUE '0' THRU '9'
                                                     ' ' '+' '-'
                                                     '(' ')'.
           05  WS-TEXT-FLAG            PIC X.
               88  WS-TEXT-GOOD                VALUE 'G'.
               88  WS-TEXT-BAD                 VALUE 'B'.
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
               88  WS-ERROR-ACTION             VALUE 'A'.
               88  WS-ERROR-GUESTNO            VALUE 'G'.
               88  WS-ERROR-LAST               VALUE 'L'.
               88  WS-ERROR-FIRST              VALUE 'F'.
               88  WS-ERROR-ADDR1              VALUE '1'.
               88  WS-ERROR-CITY               VALUE 'C'.
               88  WS-ERROR-POSTAL             VALUE 'P'.
               88  WS-ERROR-COUNTRY            VALUE 'Y'.
               88  WS-ERROR-PHONE              VALUE 'H'.
               88  WS-ERROR-EMAIL              VALUE 'E'.
               88  WS-ERROR-LOYALTY            VALUE 'O'.
           05  WS-RECORD-STATE         PIC X.
               88  WS-RECORD-FOUND             VALUE 'F'.
               88  WS-RECORD-GONE              VALUE 'G'.
           05  WS-UPDATE-STATE         PIC X.
               88  WS-UPDATE-DONE              VALUE 'Y'.
               88  WS-UPDATE-MISSED            VALUE 'N'.
       01  WS-GUEST-ATTR               PIC X.
      * Audit action letter: A add, C change, D delete.
       01  WS-AUDIT-ACTION             PIC X.
       01  WS-DATE-TEXT                PIC X(10).
       01  WS-MESSAGE                  PIC X(79).
           EXEC SQL INCLUDE SQLCA END-EXEC.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  WS-HOST.
           05  WS-OLD-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-NEW-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-NEXT-GUESTNO         PIC S9(6) USAGE COMP-3.
           05  WS-STATUS-COUNT         PIC S9(9) USAGE COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
       COPY BIDCCTL.
       COPY BIDCGST.
       COPY BIDCRSV.
      * BR-23: the reservations of one guest counted by status; the
      * guest leads index BIRSVX1.
           EXEC SQL DECLARE GUEST_STATUS CURSOR FOR
               SELECT RSV_STATUS, COUNT(*)
                 FROM BIRSV
                WHERE RSV_GUEST = :RSV-GUEST
                GROUP BY RSV_STATUS
           END-EXEC.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCERR.
       COPY BIDM06.
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       GUEST-MAIN.
           EXEC CICS HANDLE ABEND PROGRAM('BIDE00') END-EXEC
           IF EIBCALEN = LENGTH OF BIDCCOMM
               MOVE DFHCOMMAREA (1:LENGTH OF BIDCCOMM) TO BIDCCOMM
           ELSE
               INITIALIZE BIDCCOMM
           END-IF
           PERFORM READ-CONTROL
           SET WS-NO-ERROR TO TRUE
           MOVE SPACES TO WS-MESSAGE
           IF EIBCALEN = 0 OR NOT CA-VALID
              OR CA-PROGRAM NOT = WS-PROGRAM
               PERFORM START-GUEST
           ELSE
               MOVE CA-INPUT (1:LENGTH OF WS-GUEST-INPUT)
                 TO WS-GUEST-INPUT
               PERFORM SET-CONTEXT
               IF CA-STATE-CONFIRM OR CA-STATE-DELETE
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
                           PERFORM CLEAR-SCREEN
                       WHEN OTHER
                           PERFORM REJECT-KEY
                   END-EVALUATE
               END-IF
           END-IF
           EXEC CICS RETURN TRANSID('BD06')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'GUEST-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD06' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      *---------------------------------------------------------------*
      * Session handling: first entry, context, keys and screen I/O.
      *---------------------------------------------------------------*

       START-GUEST.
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
           MOVE ED-DATE TO WS-BUSINESS-DATE.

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

      * F12 outside the confirm state: an empty screen.
       CLEAR-SCREEN.
           INITIALIZE WS-GUEST-INPUT
           SET GI-MODE-EMPTY TO TRUE
           SET CA-STATE-ENTRY TO TRUE
           MOVE ZERO TO CA-GUEST-NO
           INITIALIZE CA-COUNTERS
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * F12 in the confirm state: the inputs open again.
       LEAVE-CONFIRM.
           SET CA-STATE-ENTRY TO TRUE
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

       NOTHING-TO-CONFIRM.
           PERFORM RECEIVE-SCREEN
           MOVE 'BI019E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * Clear and attention keys send no data, so the screen comes
      * back from the context area; so do other keys while confirming.
       REJECT-KEY.
           MOVE 'BI002E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * Names, address lines, city and email keep their case; the
      * other inputs fold to upper case. Text starts in column one.
       RECEIVE-SCREEN.
           EXEC CICS RECEIVE MAP('BI06A') MAPSET('BIDM06')
                INTO(BI06AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE ACTIONI TO GI-ACTION
                   MOVE GUESTNOI TO GI-GUESTNO
                   MOVE GLASTI TO GI-LAST
                   MOVE GFIRSTI TO GI-FIRST
                   MOVE ADDR1I TO GI-ADDR1
                   MOVE ADDR2I TO GI-ADDR2
                   MOVE CITYI TO GI-CITY
                   MOVE POSTALI TO GI-POSTAL
                   MOVE COUNTRYI TO GI-COUNTRY
                   MOVE PHONEI TO GI-PHONE
                   MOVE EMAILI TO GI-EMAIL
                   MOVE LOYALTYI TO GI-LOYALTY
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO GI-ACTION GI-GUESTNO GI-GUEST
               WHEN OTHER
                   MOVE 'RECEIVE-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI06A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT GI-ACTION REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           INSPECT GI-GUESTNO REPLACING ALL '_' BY SPACE
                                        ALL LOW-VALUE BY SPACE
           INSPECT GI-GUEST REPLACING ALL '_' BY SPACE
                                      ALL LOW-VALUE BY SPACE
           MOVE FUNCTION UPPER-CASE (GI-ACTION) TO GI-ACTION
           MOVE FUNCTION UPPER-CASE (GI-POSTAL) TO GI-POSTAL
           MOVE FUNCTION UPPER-CASE (GI-COUNTRY) TO GI-COUNTRY
           MOVE FUNCTION UPPER-CASE (GI-PHONE) TO GI-PHONE
           MOVE FUNCTION UPPER-CASE (GI-LOYALTY) TO GI-LOYALTY
           MOVE FUNCTION TRIM (GI-LAST LEADING) TO GI-LAST
           MOVE FUNCTION TRIM (GI-FIRST LEADING) TO GI-FIRST
           MOVE FUNCTION TRIM (GI-ADDR1 LEADING) TO GI-ADDR1
           MOVE FUNCTION TRIM (GI-ADDR2 LEADING) TO GI-ADDR2
           MOVE FUNCTION TRIM (GI-CITY LEADING) TO GI-CITY
           MOVE FUNCTION TRIM (GI-POSTAL LEADING) TO GI-POSTAL
           MOVE FUNCTION TRIM (GI-COUNTRY LEADING) TO GI-COUNTRY
           MOVE FUNCTION TRIM (GI-PHONE LEADING) TO GI-PHONE
           MOVE FUNCTION TRIM (GI-EMAIL LEADING) TO GI-EMAIL.

      * Builds BI06A from WS-GUEST-INPUT and keeps that copy in the
      * context area. Every input gets an explicit attribute, since
      * DATAONLY skips the low-value ones.
       SEND-SCREEN.
           MOVE LOW-VALUES TO BI06AO
           MOVE WS-DATE-TEXT TO HDDATEO
           MOVE GI-ACTION TO ACTIONO
           MOVE GI-GUESTNO TO GUESTNOO
           MOVE GI-LAST TO GLASTO
           MOVE GI-FIRST TO GFIRSTO
           MOVE GI-ADDR1 TO ADDR1O
           MOVE GI-ADDR2 TO ADDR2O
           MOVE GI-CITY TO CITYO
           MOVE GI-POSTAL TO POSTALO
           MOVE GI-COUNTRY TO COUNTRYO
           MOVE GI-PHONE TO PHONEO
           MOVE GI-EMAIL TO EMAILO
           MOVE GI-LOYALTY TO LOYALTYO
           MOVE GI-OPEN TO OPENBKO
           MOVE GI-TOTAL TO TOTALBKO
           PERFORM SET-ATTRIBUTES
           MOVE WS-MESSAGE TO MSGLINEO
           MOVE WS-GUEST-INPUT
             TO CA-INPUT (1:LENGTH OF WS-GUEST-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI06A') MAPSET('BIDM06')
                    FROM(BI06AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI06A') MAPSET('BIDM06')
                    FROM(BI06AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI06A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * The confirm state protects every input. Otherwise a guest
      * only shown keeps its fields protected, and Add protects the
      * number it assigns. The field in error turns bright and takes
      * the cursor; otherwise the cursor rests on the action.
       SET-ATTRIBUTES.
           EVALUATE TRUE
               WHEN CA-STATE-CONFIRM OR CA-STATE-DELETE
                   MOVE AT-ASKIP-FSET TO ACTIONA GUESTNOA
                                         WS-GUEST-ATTR
               WHEN GI-MODE-SHOWN
                   MOVE AT-UNPROT-FSET TO ACTIONA GUESTNOA
                   MOVE AT-ASKIP-FSET TO WS-GUEST-ATTR
               WHEN GI-MODE-ADD
                   MOVE AT-UNPROT-FSET TO ACTIONA WS-GUEST-ATTR
                   MOVE AT-ASKIP-FSET TO GUESTNOA
               WHEN OTHER
                   MOVE AT-UNPROT-FSET TO ACTIONA GUESTNOA
                                          WS-GUEST-ATTR
           END-EVALUATE
           MOVE WS-GUEST-ATTR TO GLASTA GFIRSTA ADDR1A ADDR2A CITYA
                                 POSTALA COUNTRYA PHONEA EMAILA
                                 LOYALTYA
           EVALUATE TRUE
               WHEN WS-ERROR-ACTION
                   MOVE AT-UNPROT-BRT-FSET TO ACTIONA
                   MOVE AT-CURSOR-LENGTH TO ACTIONL
               WHEN WS-ERROR-GUESTNO
                   MOVE AT-UNPROT-BRT-FSET TO GUESTNOA
                   MOVE AT-CURSOR-LENGTH TO GUESTNOL
               WHEN WS-ERROR-LAST
                   MOVE AT-UNPROT-BRT-FSET TO GLASTA
                   MOVE AT-CURSOR-LENGTH TO GLASTL
               WHEN WS-ERROR-FIRST
                   MOVE AT-UNPROT-BRT-FSET TO GFIRSTA
                   MOVE AT-CURSOR-LENGTH TO GFIRSTL
               WHEN WS-ERROR-ADDR1
                   MOVE AT-UNPROT-BRT-FSET TO ADDR1A
                   MOVE AT-CURSOR-LENGTH TO ADDR1L
               WHEN WS-ERROR-CITY
                   MOVE AT-UNPROT-BRT-FSET TO CITYA
                   MOVE AT-CURSOR-LENGTH TO CITYL
               WHEN WS-ERROR-POSTAL
                   MOVE AT-UNPROT-BRT-FSET TO POSTALA
                   MOVE AT-CURSOR-LENGTH TO POSTALL
               WHEN WS-ERROR-COUNTRY
                   MOVE AT-UNPROT-BRT-FSET TO COUNTRYA
                   MOVE AT-CURSOR-LENGTH TO COUNTRYL
               WHEN WS-ERROR-PHONE
                   MOVE AT-UNPROT-BRT-FSET TO PHONEA
                   MOVE AT-CURSOR-LENGTH TO PHONEL
               WHEN WS-ERROR-EMAIL
                   MOVE AT-UNPROT-BRT-FSET TO EMAILA
                   MOVE AT-CURSOR-LENGTH TO EMAILL
               WHEN WS-ERROR-LOYALTY
                   MOVE AT-UNPROT-BRT-FSET TO LOYALTYA
                   MOVE AT-CURSOR-LENGTH TO LOYALTYL
               WHEN OTHER
                   MOVE AT-CURSOR-LENGTH TO ACTIONL
           END-EVALUATE.

      *---------------------------------------------------------------*
      * Enter: check an action, show a guest or check its fields.
      *---------------------------------------------------------------*

       CHECK-ENTRIES.
           PERFORM RECEIVE-SCREEN
           EVALUATE GI-ACTION
               WHEN 'A'
                   PERFORM CHECK-ADD
               WHEN 'C'
                   MOVE GI-GUESTNO TO WS-NUM-TEXT
                   PERFORM PARSE-NUMBER
                   IF GI-MODE-EDIT AND WS-NUM-GOOD
                      AND WS-NUM-VALUE = GI-SHOWN-GUESTNO
                       PERFORM CHECK-CHANGE
                   ELSE
                       PERFORM SHOW-GUEST
                   END-IF
               WHEN 'D'
               WHEN 'I'
                   PERFORM SHOW-GUEST
               WHEN OTHER
                   MOVE 'BI016E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-ACTION TO TRUE
           END-EVALUATE
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * A: the number comes at F10, so the guest fields are checked
      * at once and the guest number stays blank.
       CHECK-ADD.
           SET GI-MODE-ADD TO TRUE
           MOVE SPACES TO GI-GUESTNO GI-OPEN GI-TOTAL
           MOVE ZERO TO GI-SHOWN-GUESTNO CA-GUEST-NO
           INITIALIZE CA-COUNTERS
           PERFORM VALIDATE-GUEST
           IF WS-NO-ERROR
               SET CA-ACTION-ADD TO TRUE
               SET CA-STATE-CONFIRM TO TRUE
               MOVE 'BI017I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * C on the guest open for change: its fields as typed.
       CHECK-CHANGE.
           PERFORM VALIDATE-GUEST
           EVALUATE TRUE
               WHEN NOT WS-NO-ERROR
                   CONTINUE
               WHEN GI-GUEST = GI-READ-GUEST
                   MOVE 'BI007I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN OTHER
                   SET CA-ACTION-CHANGE TO TRUE
                   SET CA-STATE-CONFIRM TO TRUE
                   MOVE 'BI017I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
           END-EVALUATE.

      * I, C and D: BI009E, BI025E and BI012E for the number, then the
      * guest with BI615I; D checks BR-23 and asks for F10.
       SHOW-GUEST.
           MOVE GI-GUESTNO TO WS-NUM-TEXT
           PERFORM PARSE-NUMBER
           EVALUATE TRUE
               WHEN WS-NUM-EMPTY
                   PERFORM CLEAR-GUEST
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTNO TO TRUE
               WHEN WS-NUM-BAD
                   PERFORM CLEAR-GUEST
                   MOVE 'BI025E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTNO TO TRUE
               WHEN OTHER
                   MOVE WS-NUM-VALUE TO WS-GUEST-NO
                   PERFORM READ-GUEST
                   IF WS-RECORD-GONE
                       PERFORM CLEAR-GUEST
                       MOVE WS-GUEST-NO TO GI-GUESTNO
                       MOVE 'BI012E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-GUESTNO TO TRUE
                   ELSE
                       PERFORM MOVE-GUEST
                       PERFORM COUNT-RESERVATIONS
                       PERFORM DECIDE-SHOWN-GUEST
                   END-IF
           END-EVALUATE.

       DECIDE-SHOWN-GUEST.
           EVALUATE GI-ACTION
               WHEN 'C'
                   SET GI-MODE-EDIT TO TRUE
                   MOVE 'BI615I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN 'D'
                   SET GI-MODE-SHOWN TO TRUE
                   PERFORM TEST-DELETE-RULES
                   IF WS-NO-ERROR
                       SET CA-ACTION-DELETE TO TRUE
                       SET CA-STATE-DELETE TO TRUE
                       MOVE 'BI018W' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                   END-IF
               WHEN OTHER
                   SET GI-MODE-SHOWN TO TRUE
                   MOVE 'BI615I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
           END-EVALUATE.

      * BR-23: open reservations (BI613E), then closed ones (BI614E).
       TEST-DELETE-RULES.
           EVALUATE TRUE
               WHEN WS-OPEN-COUNT > ZERO
                   MOVE 'BI613E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTNO TO TRUE
               WHEN WS-TOTAL-COUNT > ZERO
                   MOVE 'BI614E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTNO TO TRUE
           END-EVALUATE.

      * The guest just read onto the screen, with its counter for F10.
       MOVE-GUEST.
           MOVE WS-GUEST-NO TO GI-GUESTNO GI-SHOWN-GUESTNO CA-GUEST-NO
           MOVE GST-LAST TO GI-LAST
           MOVE GST-FIRST TO GI-FIRST
           MOVE GST-ADDR1 TO GI-ADDR1
           MOVE GST-ADDR2 TO GI-ADDR2
           MOVE GST-CITY TO GI-CITY
           MOVE GST-POSTAL TO GI-POSTAL
           MOVE GST-COUNTRY TO GI-COUNTRY
           MOVE GST-PHONE TO GI-PHONE
           MOVE GST-EMAIL TO GI-EMAIL
           MOVE GST-LOYALTY TO GI-LOYALTY
           MOVE GI-GUEST TO GI-READ-GUEST
           MOVE GST-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT-GST)
           MOVE 'GST' TO CA-CNT-FILE (WS-SLOT-GST)
           MOVE GI-GUESTNO TO CA-CNT-KEY (WS-SLOT-GST)
           MOVE 1 TO CA-COUNTER-USED.

      * Everything below the guest number goes blank.
       CLEAR-GUEST.
           MOVE SPACES TO GI-GUEST GI-OPEN GI-TOTAL GI-READ-GUEST
           MOVE ZERO TO GI-SHOWN-GUESTNO CA-GUEST-NO
           SET GI-MODE-EMPTY TO TRUE
           INITIALIZE CA-COUNTERS.

      * The guest fields in screen order; the first error stops.
       VALIDATE-GUEST.
           EVALUATE TRUE
               WHEN GI-LAST = SPACES
                   SET WS-ERROR-LAST TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
               WHEN GI-LAST (1:1) NOT ALPHABETIC
                   SET WS-ERROR-LAST TO TRUE
                   MOVE 'BI603E' TO ED-MSG-ID
               WHEN GI-FIRST = SPACES
                   SET WS-ERROR-FIRST TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
               WHEN GI-ADDR1 = SPACES
                   SET WS-ERROR-ADDR1 TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
               WHEN GI-CITY = SPACES
                   SET WS-ERROR-CITY TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
               WHEN GI-POSTAL = SPACES
                   SET WS-ERROR-POSTAL TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
               WHEN GI-COUNTRY NOT ALPHABETIC-UPPER
                 OR GI-COUNTRY (1:1) = SPACE
                 OR GI-COUNTRY (2:1) = SPACE
                   SET WS-ERROR-COUNTRY TO TRUE
                   MOVE 'BI604E' TO ED-MSG-ID
           END-EVALUATE
           IF WS-NO-ERROR
               PERFORM CHECK-PHONE
               IF WS-TEXT-BAD
                   SET WS-ERROR-PHONE TO TRUE
                   MOVE 'BI605E' TO ED-MSG-ID
               END-IF
           END-IF
           IF WS-NO-ERROR
               PERFORM CHECK-EMAIL
               IF WS-TEXT-BAD
                   SET WS-ERROR-EMAIL TO TRUE
                   MOVE 'BI606E' TO ED-MSG-ID
               END-IF
           END-IF
           IF WS-NO-ERROR
               IF GI-LOYALTY = SPACE
                   MOVE 'N' TO GI-LOYALTY
               END-IF
               IF GI-LOYALTY NOT = 'N' AND NOT = 'S' AND NOT = 'G'
                   SET WS-ERROR-LOYALTY TO TRUE
                   MOVE 'BI607E' TO ED-MSG-ID
               END-IF
           END-IF
           IF NOT WS-NO-ERROR
               PERFORM FORMAT-MESSAGE
           END-IF.

      * Optional; digits, spaces and + - ( ) only.
       CHECK-PHONE.
           SET WS-TEXT-GOOD TO TRUE
           PERFORM VARYING WS-POS FROM 1 BY 1
                   UNTIL WS-POS > LENGTH OF GI-PHONE
               MOVE GI-PHONE (WS-POS:1) TO WS-CHAR
               IF NOT WS-PHONE-CHAR
                   SET WS-TEXT-BAD TO TRUE
               END-IF
           END-PERFORM.

      * Optional; one @ after at least one character, no spaces, and
      * a domain holding a point, with no point at either end.
       CHECK-EMAIL.
           SET WS-TEXT-GOOD TO TRUE
           IF GI-EMAIL NOT = SPACES
               PERFORM VARYING WS-LENGTH FROM LENGTH OF GI-EMAIL
                       BY -1
                       UNTIL GI-EMAIL (WS-LENGTH:1) NOT = SPACE
                   CONTINUE
               END-PERFORM
               MOVE ZERO TO WS-AT-COUNT WS-SPACE-COUNT WS-AT-POS
               INSPECT GI-EMAIL (1:WS-LENGTH)
                   TALLYING WS-AT-COUNT FOR ALL '@'
                            WS-SPACE-COUNT FOR ALL SPACE
               PERFORM VARYING WS-POS FROM 1 BY 1
                       UNTIL WS-POS > WS-LENGTH OR WS-AT-POS > ZERO
                   IF GI-EMAIL (WS-POS:1) = '@'
                       MOVE WS-POS TO WS-AT-POS
                   END-IF
               END-PERFORM
               EVALUATE TRUE
                   WHEN WS-AT-COUNT NOT = 1
                     OR WS-SPACE-COUNT NOT = ZERO
                     OR WS-AT-POS = 1
                     OR WS-AT-POS = WS-LENGTH
                       SET WS-TEXT-BAD TO TRUE
                   WHEN GI-EMAIL (WS-AT-POS + 1:1) = '.'
                     OR GI-EMAIL (WS-LENGTH:1) = '.'
                       SET WS-TEXT-BAD TO TRUE
                   WHEN OTHER
                       MOVE ZERO TO WS-DOT-COUNT
                       INSPECT GI-EMAIL (WS-AT-POS + 1:
                                         WS-LENGTH - WS-AT-POS)
                           TALLYING WS-DOT-COUNT FOR ALL '.'
                       IF WS-DOT-COUNT = ZERO
                           SET WS-TEXT-BAD TO TRUE
                       END-IF
               END-EVALUATE
           END-IF.

      * BR-23: open means booked or checked in; the total counts all.
       COUNT-RESERVATIONS.
           MOVE ZERO TO WS-OPEN-COUNT WS-TOTAL-COUNT
           MOVE WS-GUEST-NO TO RSV-GUEST
           EXEC SQL OPEN GUEST_STATUS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-RESERVATIONS' TO ER-PARAGRAPH
               MOVE 'OPEN GUEST_STATUS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           PERFORM FETCH-GUEST-STATUS
           PERFORM UNTIL SQLCODE = +100
               ADD WS-STATUS-COUNT TO WS-TOTAL-COUNT
               IF RSV-STATUS = 'B' OR RSV-STATUS = 'I'
                   ADD WS-STATUS-COUNT TO WS-OPEN-COUNT
               END-IF
               PERFORM FETCH-GUEST-STATUS
           END-PERFORM
           EXEC SQL CLOSE GUEST_STATUS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-RESERVATIONS' TO ER-PARAGRAPH
               MOVE 'CLOSE GUEST_STATUS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           MOVE WS-OPEN-COUNT TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO GI-OPEN
           MOVE WS-TOTAL-COUNT TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO GI-TOTAL.

       FETCH-GUEST-STATUS.
           EXEC SQL
               FETCH GUEST_STATUS
                INTO :RSV-STATUS, :WS-STATUS-COUNT
           END-EXEC
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'FETCH-GUEST-STATUS' TO ER-PARAGRAPH
               MOVE 'FETCH GUEST_STATUS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * F10: add, change or delete on current data, one unit of work.
      *---------------------------------------------------------------*

       CONFIRM-UPDATE.
           IF CA-AUDIT-RUNNING
               MOVE 'BI004E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               SET CA-STATE-ENTRY TO TRUE
               EVALUATE TRUE
                   WHEN CA-ACTION-ADD
                       PERFORM APPLY-ADD
                   WHEN CA-ACTION-CHANGE
                       PERFORM APPLY-CHANGE
                   WHEN OTHER
                       PERFORM APPLY-DELETE
               END-EVALUATE
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * BR-30: the control record, locked, gives the number and is
      * advanced in the same unit of work.
       APPLY-ADD.
           PERFORM LOCK-CONTROL
           IF CTL-AUDIT-STATE = 'R'
               PERFORM ROLL-BACK
               SET CA-STATE-CONFIRM TO TRUE
               MOVE 'BI004E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               MOVE CTL-NEXT-GUESTNO TO WS-GUEST-NO
               PERFORM INSERT-GUEST
               PERFORM UPDATE-CONTROL
               IF WS-UPDATE-DONE
                   MOVE 'A' TO WS-AUDIT-ACTION
                   PERFORM WRITE-AUDIT
                   PERFORM COMMIT-UPDATE
                   MOVE ZERO TO GST-CHANGE-COUNT
                   PERFORM MOVE-SAVED-GUEST
                   MOVE ZERO TO WS-OPEN-COUNT
                   MOVE WS-OPEN-COUNT TO WS-COUNT-EDIT
                   MOVE WS-COUNT-EDIT TO GI-OPEN GI-TOTAL
                   MOVE SPACES TO ED-VALUES
                   MOVE GI-GUESTNO TO ED-VALUE (1)
                   MOVE 'BI609I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
               ELSE
                   PERFORM ROLL-BACK
                   SET CA-STATE-CONFIRM TO TRUE
                   MOVE 'BI005E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               END-IF
           END-IF.

      * BR-28: lock the guest and compare its counter first.
       APPLY-CHANGE.
           MOVE CA-GUEST-NO TO WS-GUEST-NO
           MOVE CA-CNT-VALUE (WS-SLOT-GST) TO WS-SEEN-GST-COUNT
           PERFORM LOCK-GUEST
           EVALUATE TRUE
               WHEN WS-RECORD-GONE
                   PERFORM SHOW-GUEST-GONE
               WHEN GST-CHANGE-COUNT NOT = WS-SEEN-GST-COUNT
                   PERFORM SHOW-CHANGED-GUEST
               WHEN OTHER
                   PERFORM UPDATE-GUEST
                   IF WS-UPDATE-DONE
                       MOVE 'C' TO WS-AUDIT-ACTION
                       PERFORM WRITE-AUDIT
                       PERFORM COMMIT-UPDATE
                       MOVE WS-NEW-COUNT TO GST-CHANGE-COUNT
                       PERFORM MOVE-SAVED-GUEST
                       MOVE SPACES TO ED-VALUES
                       MOVE GI-GUESTNO TO ED-VALUE (1)
                       MOVE 'BI610I' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE-VALUES
                   ELSE
                       PERFORM SHOW-CHANGED-GUEST
                   END-IF
           END-EVALUATE.

      * BR-28 and BR-23 again on the locked guest, then a searched
      * DELETE that repeats the counter test.
       APPLY-DELETE.
           MOVE CA-GUEST-NO TO WS-GUEST-NO
           MOVE CA-CNT-VALUE (WS-SLOT-GST) TO WS-SEEN-GST-COUNT
           PERFORM LOCK-GUEST
           EVALUATE TRUE
               WHEN WS-RECORD-GONE
                   PERFORM SHOW-GUEST-GONE
               WHEN GST-CHANGE-COUNT NOT = WS-SEEN-GST-COUNT
                   PERFORM SHOW-CHANGED-GUEST
               WHEN OTHER
                   PERFORM COUNT-RESERVATIONS
                   PERFORM TEST-DELETE-RULES
                   IF WS-NO-ERROR
                       PERFORM DELETE-GUEST
                   ELSE
                       PERFORM ROLL-BACK
                   END-IF
           END-EVALUATE.

       DELETE-GUEST.
           MOVE WS-SEEN-GST-COUNT TO WS-OLD-COUNT
           MOVE WS-GUEST-NO TO GST-NUMBER
           EXEC SQL
               DELETE FROM BIGST
                WHERE GST_NUMBER = :GST-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   MOVE 'D' TO WS-AUDIT-ACTION
                   PERFORM WRITE-AUDIT
                   PERFORM COMMIT-UPDATE
                   PERFORM CLEAR-GUEST
                   MOVE SPACES TO ED-VALUES
                   MOVE GI-GUESTNO TO ED-VALUE (1)
                   MOVE 'BI612I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
               WHEN +100
                   PERFORM SHOW-CHANGED-GUEST
      *        A reservation booked since the count: the foreign key
      *        refuses the delete, which BR-23 explains.
               WHEN -532
                   PERFORM ROLL-BACK
                   MOVE 'BI613E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTNO TO TRUE
               WHEN OTHER
                   MOVE 'DELETE-GUEST' TO ER-PARAGRAPH
                   MOVE 'DELETE BIGST' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * BI010E: another user removed the guest.
       SHOW-GUEST-GONE.
           PERFORM ROLL-BACK
           PERFORM CLEAR-GUEST
           MOVE 'BI010E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-ERROR-GUESTNO TO TRUE.

      * BI005E with the current data; the confirm state ends.
       SHOW-CHANGED-GUEST.
           PERFORM ROLL-BACK
           PERFORM READ-GUEST
           IF WS-RECORD-GONE
               PERFORM SHOW-GUEST-GONE
           ELSE
               PERFORM MOVE-GUEST
               PERFORM COUNT-RESERVATIONS
               IF CA-ACTION-CHANGE
                   SET GI-MODE-EDIT TO TRUE
               ELSE
                   SET GI-MODE-SHOWN TO TRUE
               END-IF
               MOVE 'BI005E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * After A or C: the saved guest stays open for a change.
       MOVE-SAVED-GUEST.
           MOVE WS-GUEST-NO TO GI-GUESTNO GI-SHOWN-GUESTNO CA-GUEST-NO
           MOVE GI-GUEST TO GI-READ-GUEST
           MOVE GST-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT-GST)
           MOVE 'GST' TO CA-CNT-FILE (WS-SLOT-GST)
           MOVE GI-GUESTNO TO CA-CNT-KEY (WS-SLOT-GST)
           MOVE 1 TO CA-COUNTER-USED
           SET GI-MODE-EDIT TO TRUE.

       MOVE-GUEST-COLUMNS.
           MOVE WS-GUEST-NO TO GST-NUMBER
           MOVE GI-LAST TO GST-LAST
           MOVE GI-FIRST TO GST-FIRST
           MOVE GI-ADDR1 TO GST-ADDR1
           MOVE GI-ADDR2 TO GST-ADDR2
           MOVE GI-CITY TO GST-CITY
           MOVE GI-POSTAL TO GST-POSTAL
           MOVE GI-COUNTRY TO GST-COUNTRY
           MOVE GI-PHONE TO GST-PHONE
           MOVE GI-EMAIL TO GST-EMAIL
           MOVE GI-LOYALTY TO GST-LOYALTY.

       INSERT-GUEST.
           PERFORM MOVE-GUEST-COLUMNS
           EXEC SQL
               INSERT INTO BIGST
                      (GST_NUMBER, GST_LAST, GST_FIRST, GST_ADDR1,
                       GST_ADDR2, GST_CITY, GST_POSTAL, GST_COUNTRY,
                       GST_PHONE, GST_EMAIL, GST_LOYALTY,
                       CHANGE_COUNT)
               VALUES (:GST-NUMBER, :GST-LAST, :GST-FIRST,
                       :GST-ADDR1, :GST-ADDR2, :GST-CITY,
                       :GST-POSTAL, :GST-COUNTRY, :GST-PHONE,
                       :GST-EMAIL, :GST-LOYALTY, 0)
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'INSERT-GUEST' TO ER-PARAGRAPH
               MOVE 'INSERT BIGST' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

       UPDATE-GUEST.
           MOVE WS-SEEN-GST-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           PERFORM MOVE-GUEST-COLUMNS
           EXEC SQL
               UPDATE BIGST SET
                      GST_LAST = :GST-LAST,
                      GST_FIRST = :GST-FIRST,
                      GST_ADDR1 = :GST-ADDR1,
                      GST_ADDR2 = :GST-ADDR2,
                      GST_CITY = :GST-CITY,
                      GST_POSTAL = :GST-POSTAL,
                      GST_COUNTRY = :GST-COUNTRY,
                      GST_PHONE = :GST-PHONE,
                      GST_EMAIL = :GST-EMAIL,
                      GST_LOYALTY = :GST-LOYALTY,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE GST_NUMBER = :GST-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           PERFORM TEST-UPDATE
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'UPDATE-GUEST' TO ER-PARAGRAPH
               MOVE 'UPDATE BIGST' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * BR-30: the next guest number moves on; numbers never return.
       UPDATE-CONTROL.
           MOVE CTL-CHANGE-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           COMPUTE WS-NEXT-GUESTNO = CTL-NEXT-GUESTNO + 1
           EXEC SQL
               UPDATE BICTL SET
                      CTL_NEXT_GUESTNO = :WS-NEXT-GUESTNO,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE CTL_KEY = 1
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           PERFORM TEST-UPDATE
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'UPDATE-CONTROL' TO ER-PARAGRAPH
               MOVE 'UPDATE BICTL' TO ER-COMMAND
               PERFORM SQL-FAILURE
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

      * One 80-byte record per committed update, written inside the
      * unit of work so a rollback drops it too.
       WRITE-AUDIT.
           INITIALIZE BIDCAUD
           MOVE WS-BUSINESS-DATE TO AU-BUSINESS-DATE
           MOVE EIBTRNID TO AU-TRANSID
           MOVE WS-FUNCTION TO AU-FUNCTION
           MOVE WS-AUDIT-ACTION TO AU-ACTION
           MOVE 'GST' TO AU-FILE
           MOVE WS-GUEST-NO TO AU-KEY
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

      * BR-27: the updates and the audit record commit together.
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

      * Releases the update locks of an update that does not apply.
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

       READ-GUEST.
           MOVE WS-GUEST-NO TO GST-NUMBER
           EXEC SQL
               SELECT GST_LAST, GST_FIRST, GST_ADDR1, GST_ADDR2,
                      GST_CITY, GST_POSTAL, GST_COUNTRY, GST_PHONE,
                      GST_EMAIL, GST_LOYALTY, CHANGE_COUNT
                 INTO :GST-LAST, :GST-FIRST, :GST-ADDR1, :GST-ADDR2,
                      :GST-CITY, :GST-POSTAL, :GST-COUNTRY,
                      :GST-PHONE, :GST-EMAIL, :GST-LOYALTY,
                      :GST-CHANGE-COUNT
                 FROM BIGST
                WHERE GST_NUMBER = :GST-NUMBER
           END-EXEC
           PERFORM TEST-GUEST-READ.

      * F10: the guest row keeps its update lock until the commit or
      * rollback, so two users take turns.
       LOCK-GUEST.
           MOVE WS-GUEST-NO TO GST-NUMBER
           EXEC SQL
               SELECT GST_LAST, GST_FIRST, GST_ADDR1, GST_ADDR2,
                      GST_CITY, GST_POSTAL, GST_COUNTRY, GST_PHONE,
                      GST_EMAIL, GST_LOYALTY, CHANGE_COUNT
                 INTO :GST-LAST, :GST-FIRST, :GST-ADDR1, :GST-ADDR2,
                      :GST-CITY, :GST-POSTAL, :GST-COUNTRY,
                      :GST-PHONE, :GST-EMAIL, :GST-LOYALTY,
                      :GST-CHANGE-COUNT
                 FROM BIGST
                WHERE GST_NUMBER = :GST-NUMBER
                 WITH RS USE AND KEEP UPDATE LOCKS
           END-EXEC
           PERFORM TEST-GUEST-READ.

       TEST-GUEST-READ.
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

      * BR-30: the control row stays locked until the commit, so two
      * users adding guests take turns and never share a number.
       LOCK-CONTROL.
           EXEC SQL
               SELECT CTL_NEXT_GUESTNO, CTL_AUDIT_STATE, CHANGE_COUNT
                 INTO :CTL-NEXT-GUESTNO, :CTL-AUDIT-STATE,
                      :CTL-CHANGE-COUNT
                 FROM BICTL
                WHERE CTL_KEY = 1
                 WITH RS USE AND KEEP UPDATE LOCKS
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'LOCK-CONTROL' TO ER-PARAGRAPH
               MOVE 'SELECT BICTL FOR UPDATE' TO ER-COMMAND
               PERFORM SQL-FAILURE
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
