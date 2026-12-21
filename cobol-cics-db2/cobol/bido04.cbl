       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO04.
      *****************************************************************
      * BIDO04: Big Iron Inn check-in F04, variant D.
      * Transaction BD04, screen BI04A in mapset BIDM04.
      *
      * Assigns a room to a guest arriving today (BR-18). Pseudo-
      * conversational: each task ends with RETURN TRANSID and the
      * context area BIDCCOMM, whose CA-INPUT keeps the screen.
      * - Enter with a new reservation number shows the reservation,
      *   requires status B and arrival on the business date, lists
      *   the clean free rooms of its type through a cursor on index
      *   BIROMX1 and proposes the lowest one. A proposal enters the
      *   confirm state with the room still open for overtyping.
      * - Enter with a room typed checks it: BI403E to BI407E.
      * - F10 locks the reservation and the room, rechecks every rule
      *   and the counters seen at Enter (BR-28), updates both rows
      *   with UPDATE ... WHERE CHANGE_COUNT = :old, writes an audit
      *   record to TD queue BDAU and commits (BR-27). It refuses
      *   while the night audit runs (BR-29).
      * An unexpected RESP or SQLCODE rolls back and passes control
      * to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO04'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F04'.
       01  WS-SCREEN-ID                PIC X(5)  VALUE 'BI04A'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
      * BI04A lists at most this many rooms, then a plus sign.
       01  WS-FREE-LIMIT               PIC 9(2)  VALUE 19.
      * The screen, kept in CA-INPUT between tasks.
       01  WS-CHECKIN-INPUT.
           05  CK-FIELDS.
               10  CK-RESNO            PIC X(7).
               10  CK-ROOM             PIC X(3).
           05  CK-SHOWN.
               10  CK-GNAME            PIC X(46).
               10  CK-TYPE             PIC X(3).
               10  CK-TDESC            PIC X(30).
               10  CK-ARRIVAL          PIC X(10).
               10  CK-DEPART           PIC X(10).
               10  CK-GUESTS           PIC X.
               10  CK-NIGHTS           PIC X(2).
               10  CK-STATUS           PIC X(11).
               10  CK-FREE             PIC X(79).
      *    What the screen shows and which inputs it opens.
           05  CK-MODE                 PIC X.
      *        Nothing shown: only the reservation number is open.
               88  CK-MODE-EMPTY               VALUE SPACE.
      *        A reservation that cannot check in now.
               88  CK-MODE-REFUSED             VALUE 'R'.
      *        A reservation ready to check in: the room is open.
               88  CK-MODE-READY               VALUE 'S'.
      *        Checked in by this screen: the room is protected.
               88  CK-MODE-DONE                VALUE 'D'.
           05  CK-SHOWN-RESNO          PIC 9(7).
      * Slots of CA-COUNTER: the counters seen at Enter.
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
           05  WS-ARRIVAL-DAY          PIC 9(7).
           05  WS-DEPART-DAY           PIC 9(7).
           05  WS-NIGHTS               PIC 9(2).
           05  WS-FREE-COUNT           PIC 9(2).
           05  WS-FREE-FIRST           PIC 9(3).
           05  WS-FREE-PTR             PIC 9(3).
           05  WS-ROOM-EDIT            PIC 9(3).
           05  WS-NIGHTS-EDIT          PIC Z9.
           05  WS-SEEN-RSV-COUNT       PIC 9(7).
           05  WS-SEEN-ROM-COUNT       PIC 9(7).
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
               88  WS-ERROR-ROOM               VALUE 'M'.
           05  WS-RECORD-STATE         PIC X.
               88  WS-RECORD-FOUND             VALUE 'F'.
               88  WS-RECORD-GONE              VALUE 'G'.
           05  WS-ROOM-STATE           PIC X.
               88  WS-ROOM-OK                  VALUE 'Y'.
               88  WS-ROOM-REFUSED             VALUE 'N'.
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
           EXEC SQL END DECLARE SECTION END-EXEC.
       COPY BIDCCTL.
       COPY BIDCRSV.
       COPY BIDCGST.
       COPY BIDCRTY.
       COPY BIDCROM.
      * The clean free rooms of one type in room number order; the
      * ORDER BY matches index BIROMX1 (ROM_TYPE, ROM_NUMBER).
           EXEC SQL DECLARE FREE_ROOMS CURSOR FOR
               SELECT ROM_NUMBER
                 FROM BIROM
                WHERE ROM_TYPE = :ROM-TYPE
                  AND ROM_STATUS = 'S'
                  AND ROM_OCCUPIED_BY = 0
                  AND ROM_HKEEP = 'C'
                ORDER BY ROM_TYPE, ROM_NUMBER
           END-EXEC.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCERR.
       COPY BIDM04.
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       CHECK-IN-MAIN.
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
               PERFORM START-CHECK-IN
           ELSE
               MOVE CA-INPUT (1:LENGTH OF WS-CHECKIN-INPUT)
                 TO WS-CHECKIN-INPUT
               PERFORM SET-CONTEXT
               IF CA-STATE-CONFIRM
                   EVALUATE EIBAID
                       WHEN DFHENTER
                           PERFORM CHECK-TYPED-ROOM
                       WHEN DFHPF3
                           PERFORM RETURN-TO-MENU
                       WHEN DFHPF10
                           PERFORM CONFIRM-CHECK-IN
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
           EXEC CICS RETURN TRANSID('BD04')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'CHECK-IN-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD04' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      *---------------------------------------------------------------*
      * Session handling: first entry, context, keys and screen I/O.
      *---------------------------------------------------------------*

       START-CHECK-IN.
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
           INITIALIZE WS-CHECKIN-INPUT
           SET CK-MODE-EMPTY TO TRUE
           SET CA-STATE-ENTRY TO TRUE
           MOVE ZERO TO CA-RES-NO CA-ROOM-NO
           MOVE SPACES TO CA-ROOM-TYPE
           INITIALIZE CA-COUNTERS
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * F12 in the confirm state: the reservation number opens again.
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
      * back from the context area.
       REJECT-KEY.
           MOVE 'BI002E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

       RECEIVE-SCREEN.
           EXEC CICS RECEIVE MAP('BI04A') MAPSET('BIDM04')
                INTO(BI04AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE RESNOI TO CK-RESNO
                   MOVE ROOMI TO CK-ROOM
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO CK-FIELDS
               WHEN OTHER
                   MOVE 'RECEIVE-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI04A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT CK-FIELDS REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE.

      * Builds BI04A from WS-CHECKIN-INPUT and keeps that copy in the
      * context area.
       SEND-SCREEN.
           MOVE LOW-VALUES TO BI04AO
           MOVE WS-DATE-TEXT TO HDDATEO
           MOVE CK-RESNO TO RESNOO
           MOVE CK-ROOM TO ROOMO
           MOVE CK-GNAME TO GNAMEO
           MOVE CK-TYPE TO RTYPEO
           MOVE CK-TDESC TO TDESCO
           MOVE CK-ARRIVAL TO ARRIVALO
           MOVE CK-DEPART TO DEPARTO
           MOVE CK-GUESTS TO GUESTSO
           MOVE CK-NIGHTS TO NIGHTSO
           MOVE CK-STATUS TO RSTATUSO
           MOVE CK-FREE TO FREEO
           PERFORM SET-ATTRIBUTES
           MOVE WS-MESSAGE TO MSGLINEO
           MOVE WS-CHECKIN-INPUT
             TO CA-INPUT (1:LENGTH OF WS-CHECKIN-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI04A') MAPSET('BIDM04')
                    FROM(BI04AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI04A') MAPSET('BIDM04')
                    FROM(BI04AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI04A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * The confirm state protects the number and keeps the room open;
      * the room is open only for a reservation ready to check in.
      * The field in error turns bright and takes the cursor;
      * otherwise the cursor rests on the first open input.
       SET-ATTRIBUTES.
           IF CA-STATE-CONFIRM
               MOVE AT-ASKIP-FSET TO RESNOA
           ELSE
               MOVE AT-UNPROT-FSET TO RESNOA
           END-IF
           IF CA-STATE-CONFIRM OR CK-MODE-READY
               MOVE AT-UNPROT-FSET TO ROOMA
           ELSE
               MOVE AT-ASKIP-FSET TO ROOMA
           END-IF
           EVALUATE TRUE
               WHEN WS-ERROR-RESNO
                   MOVE AT-UNPROT-BRT-FSET TO RESNOA
                   MOVE AT-CURSOR-LENGTH TO RESNOL
               WHEN WS-ERROR-ROOM
                   MOVE AT-UNPROT-BRT-FSET TO ROOMA
                   MOVE AT-CURSOR-LENGTH TO ROOML
               WHEN CA-STATE-CONFIRM OR CK-MODE-READY
                   MOVE AT-CURSOR-LENGTH TO ROOML
               WHEN OTHER
                   MOVE AT-CURSOR-LENGTH TO RESNOL
           END-EVALUATE.

      *---------------------------------------------------------------*
      * Enter: show a reservation, propose a room or check one.
      *---------------------------------------------------------------*

      * A new number, or a room left blank, shows the reservation and
      * proposes a room; the same number with a room checks that room.
       CHECK-ENTRIES.
           PERFORM RECEIVE-SCREEN
           PERFORM CHECK-RESERVATION-NUMBER
           IF WS-NO-ERROR
               IF WS-RES-NO NOT = CK-SHOWN-RESNO
                  OR NOT CK-MODE-READY
                  OR CK-ROOM = SPACES
                   PERFORM SHOW-AND-PROPOSE
               ELSE
                   PERFORM RECHECK-AND-CHECK-ROOM
               END-IF
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * Enter in the confirm state: the room, possibly overtyped, is
      * checked again on current data.
       CHECK-TYPED-ROOM.
           PERFORM RECEIVE-SCREEN
           MOVE CK-SHOWN-RESNO TO WS-RES-NO
           MOVE WS-RES-NO TO CK-RESNO
           PERFORM RECHECK-AND-CHECK-ROOM
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * BI009E, BI025E: the number is required and numeric.
       CHECK-RESERVATION-NUMBER.
           MOVE CK-RESNO TO WS-NUM-TEXT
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
                   MOVE WS-RES-NO TO CK-RESNO
           END-EVALUATE.

      * First Enter of a reservation: BI011E, BI401E, BI402E, then the
      * free rooms and the proposal (BR-18), BI408W or BI409I.
       SHOW-AND-PROPOSE.
           SET CA-STATE-ENTRY TO TRUE
           MOVE SPACES TO CK-ROOM
           PERFORM SHOW-RESERVATION
           IF WS-NO-ERROR
               PERFORM LIST-FREE-ROOMS
               IF WS-FREE-COUNT = ZERO
                   SET CK-MODE-REFUSED TO TRUE
                   MOVE 'BI408W' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               ELSE
                   MOVE WS-FREE-FIRST TO WS-ROOM-EDIT
                   MOVE WS-ROOM-EDIT TO CK-ROOM
                   PERFORM CHECK-ROOM
               END-IF
           END-IF.

      * Same reservation, room typed: reread the reservation, refresh
      * the free rooms and check the room.
       RECHECK-AND-CHECK-ROOM.
           SET CA-STATE-ENTRY TO TRUE
           PERFORM SHOW-RESERVATION
           IF WS-NO-ERROR
               PERFORM LIST-FREE-ROOMS
               PERFORM CHECK-ROOM
           END-IF.

      * Reads and shows the reservation of WS-RES-NO and checks that
      * it can check in today. Keeps its counter for F10.
       SHOW-RESERVATION.
           PERFORM READ-RESERVATION
           IF WS-RECORD-GONE
               PERFORM CLEAR-RESERVATION
               MOVE 'BI011E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-RESNO TO TRUE
           ELSE
               PERFORM MOVE-RESERVATION
               PERFORM CHECK-CAN-CHECK-IN
           END-IF.

      * BR-18: status B (BI401E) and arrival today (BI402E).
       CHECK-CAN-CHECK-IN.
           EVALUATE TRUE
               WHEN NOT RSV-ST-BOOKED
                   SET CK-MODE-REFUSED TO TRUE
                   MOVE SPACES TO CK-ROOM CK-FREE
                   MOVE SPACES TO ED-VALUES
                   MOVE CK-STATUS TO ED-VALUE (1)
                   MOVE 'BI401E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
                   SET WS-ERROR-RESNO TO TRUE
               WHEN RSV-ARRIVAL NOT = WS-BUS-ISO
                   SET CK-MODE-REFUSED TO TRUE
                   MOVE SPACES TO CK-ROOM CK-FREE
                   MOVE SPACES TO ED-VALUES
                   MOVE CK-ARRIVAL TO ED-VALUE (1)
                   MOVE 'BI402E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
                   SET WS-ERROR-RESNO TO TRUE
               WHEN OTHER
                   SET CK-MODE-READY TO TRUE
           END-EVALUATE.

      * The reservation fields of the screen and the counter seen.
       MOVE-RESERVATION.
           MOVE WS-RES-NO TO CK-SHOWN-RESNO CA-RES-NO
           MOVE RSV-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT-RSV)
           MOVE 'RSV' TO CA-CNT-FILE (WS-SLOT-RSV)
           MOVE CK-RESNO TO CA-CNT-KEY (WS-SLOT-RSV)
           MOVE SPACES TO CK-GNAME
           STRING FUNCTION TRIM (GST-LAST) DELIMITED BY SIZE
                  ', ' DELIMITED BY SIZE
                  FUNCTION TRIM (GST-FIRST) DELIMITED BY SIZE
             INTO CK-GNAME
           END-STRING
           MOVE RSV-TYPE TO CK-TYPE CA-ROOM-TYPE
           MOVE RTY-DESC TO CK-TDESC
           IF RSV-ARRIVAL-NI < 0
               MOVE SPACES TO RSV-ARRIVAL
           END-IF
           IF RSV-DEPART-NI < 0
               MOVE SPACES TO RSV-DEPART
           END-IF
           MOVE RSV-ARRIVAL TO CK-ARRIVAL
           MOVE RSV-DEPART TO CK-DEPART
           MOVE RSV-GUESTS TO CK-GUESTS
           PERFORM COMPUTE-NIGHTS
           SET WS-ST-IX TO 1
           SEARCH WS-STATUS-ENTRY
               AT END
                   MOVE RSV-STATUS TO CK-STATUS
               WHEN WS-STATUS-CODE (WS-ST-IX) = RSV-STATUS
                   MOVE WS-STATUS-NAME (WS-ST-IX) TO CK-STATUS
           END-SEARCH.

      * BR-02: the stay has departure minus arrival nights.
       COMPUTE-NIGHTS.
           MOVE SPACES TO CK-NIGHTS
           MOVE RSV-ARRIVAL TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF ED-RC-OK
               COMPUTE WS-ARRIVAL-DAY =
                   FUNCTION INTEGER-OF-DATE (ED-DATE)
               MOVE RSV-DEPART TO ED-DATE-TEXT
               SET ED-DATE-TO-NUMBER TO TRUE
               PERFORM CALL-EDIT-SERVICES
               IF ED-RC-OK
                   COMPUTE WS-DEPART-DAY =
                       FUNCTION INTEGER-OF-DATE (ED-DATE)
                   COMPUTE WS-NIGHTS = WS-DEPART-DAY - WS-ARRIVAL-DAY
                   MOVE WS-NIGHTS TO WS-NIGHTS-EDIT
                   MOVE WS-NIGHTS-EDIT TO CK-NIGHTS
               END-IF
           END-IF.

      * Everything below the reservation number goes blank.
       CLEAR-RESERVATION.
           MOVE SPACES TO CK-ROOM
           INITIALIZE CK-SHOWN
           MOVE ZERO TO CK-SHOWN-RESNO CA-RES-NO CA-ROOM-NO
           SET CK-MODE-EMPTY TO TRUE
           INITIALIZE CA-COUNTERS.

      * BI403E to BI407E in this order; a room that passes enters the
      * confirm state with its counter kept for F10 (BI409I).
       CHECK-ROOM.
           MOVE CK-ROOM TO WS-NUM-TEXT
           PERFORM PARSE-NUMBER
           EVALUATE TRUE
               WHEN WS-NUM-EMPTY
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-ROOM TO TRUE
               WHEN WS-NUM-BAD OR WS-NUM-VALUE > 999
                   MOVE 'BI025E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-ROOM TO TRUE
               WHEN OTHER
                   MOVE WS-NUM-VALUE TO WS-ROOM-NO WS-ROOM-EDIT
                   MOVE WS-ROOM-EDIT TO CK-ROOM
                   PERFORM READ-ROOM
                   PERFORM TEST-ROOM-RULES
                   IF WS-ROOM-OK
                       MOVE WS-ROOM-NO TO CA-ROOM-NO
                       MOVE ROM-CHANGE-COUNT
                         TO CA-CNT-VALUE (WS-SLOT-ROM)
                       MOVE 'ROM' TO CA-CNT-FILE (WS-SLOT-ROM)
                       MOVE CK-ROOM TO CA-CNT-KEY (WS-SLOT-ROM)
                       MOVE 2 TO CA-COUNTER-USED
                       SET CA-STATE-CONFIRM TO TRUE
                       MOVE 'BI409I' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                   END-IF
           END-EVALUATE.

      * The room just read against BR-18; sets the message on failure.
       TEST-ROOM-RULES.
           SET WS-ROOM-REFUSED TO TRUE
           MOVE SPACES TO ED-VALUES
           MOVE CK-ROOM TO ED-VALUE (1)
           EVALUATE TRUE
               WHEN WS-RECORD-GONE
                   MOVE 'BI403E' TO ED-MSG-ID
               WHEN ROM-TYPE NOT = CA-ROOM-TYPE
                   MOVE CA-ROOM-TYPE TO ED-VALUE (2)
                   MOVE 'BI404E' TO ED-MSG-ID
               WHEN ROM-STATUS NOT = 'S'
                   MOVE 'BI405E' TO ED-MSG-ID
               WHEN ROM-OCCUPIED-BY NOT = ZERO
                   MOVE 'BI406E' TO ED-MSG-ID
               WHEN ROM-HKEEP NOT = 'C'
                   MOVE 'BI407E' TO ED-MSG-ID
               WHEN OTHER
                   SET WS-ROOM-OK TO TRUE
           END-EVALUATE
           IF WS-ROOM-REFUSED
               PERFORM FORMAT-MESSAGE-VALUES
               SET WS-ERROR-ROOM TO TRUE
           END-IF.

      * Up to 19 clean free rooms of the type, each followed by a
      * space, and a plus sign when more exist; the first is kept.
       LIST-FREE-ROOMS.
           MOVE SPACES TO CK-FREE
           MOVE ZERO TO WS-FREE-COUNT WS-FREE-FIRST
           MOVE 1 TO WS-FREE-PTR
           MOVE CA-ROOM-TYPE TO ROM-TYPE
           EXEC SQL OPEN FREE_ROOMS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'LIST-FREE-ROOMS' TO ER-PARAGRAPH
               MOVE 'OPEN FREE_ROOMS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           PERFORM FETCH-FREE-ROOM
           PERFORM UNTIL SQLCODE = +100
                      OR WS-FREE-COUNT > WS-FREE-LIMIT
               ADD 1 TO WS-FREE-COUNT
               IF WS-FREE-COUNT = 1
                   MOVE ROM-NUMBER TO WS-FREE-FIRST
               END-IF
               IF WS-FREE-COUNT > WS-FREE-LIMIT
                   STRING '+' DELIMITED BY SIZE
                     INTO CK-FREE WITH POINTER WS-FREE-PTR
                   END-STRING
               ELSE
                   MOVE ROM-NUMBER TO WS-ROOM-EDIT
                   STRING WS-ROOM-EDIT DELIMITED BY SIZE
                          ' ' DELIMITED BY SIZE
                     INTO CK-FREE WITH POINTER WS-FREE-PTR
                   END-STRING
                   PERFORM FETCH-FREE-ROOM
               END-IF
           END-PERFORM
           EXEC SQL CLOSE FREE_ROOMS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'LIST-FREE-ROOMS' TO ER-PARAGRAPH
               MOVE 'CLOSE FREE_ROOMS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

       FETCH-FREE-ROOM.
           EXEC SQL
               FETCH FREE_ROOMS
                INTO :ROM-NUMBER
           END-EXEC
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'FETCH-FREE-ROOM' TO ER-PARAGRAPH
               MOVE 'FETCH FREE_ROOMS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * F10: check in on current data, as one unit of work.
      *---------------------------------------------------------------*

      * An overtyped room is checked first, never applied unchecked.
       CONFIRM-CHECK-IN.
           PERFORM RECEIVE-SCREEN
           MOVE CK-ROOM TO WS-NUM-TEXT
           PERFORM PARSE-NUMBER
           EVALUATE TRUE
               WHEN NOT WS-NUM-GOOD OR WS-NUM-VALUE NOT = CA-ROOM-NO
                   MOVE CK-SHOWN-RESNO TO WS-RES-NO
                   MOVE WS-RES-NO TO CK-RESNO
                   PERFORM RECHECK-AND-CHECK-ROOM
               WHEN CA-AUDIT-RUNNING
                   MOVE 'BI004E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN OTHER
                   PERFORM APPLY-CHECK-IN
           END-EVALUATE
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * BR-28: lock both rows, recheck the rules, then the counters.
      * A rule that fails keeps its own message (BI406E for a room
      * taken meanwhile) and proposes the next free room.
       APPLY-CHECK-IN.
           SET CA-STATE-ENTRY TO TRUE
           MOVE CK-SHOWN-RESNO TO WS-RES-NO
           MOVE CA-CNT-VALUE (WS-SLOT-RSV) TO WS-SEEN-RSV-COUNT
           MOVE CA-CNT-VALUE (WS-SLOT-ROM) TO WS-SEEN-ROM-COUNT
           MOVE CA-ROOM-NO TO WS-ROOM-NO
           PERFORM LOCK-RESERVATION
           IF WS-RECORD-GONE
               PERFORM ROLL-BACK
               PERFORM CLEAR-RESERVATION
               MOVE 'BI010E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-RESNO TO TRUE
           ELSE
               PERFORM MOVE-RESERVATION
               PERFORM CHECK-CAN-CHECK-IN
               IF WS-NO-ERROR
                   PERFORM LOCK-ROOM
                   PERFORM TEST-ROOM-RULES
               END-IF
               EVALUATE TRUE
                   WHEN NOT WS-NO-ERROR
                       PERFORM ROLL-BACK
                       PERFORM PROPOSE-AGAIN
                   WHEN RSV-CHANGE-COUNT NOT = WS-SEEN-RSV-COUNT
                     OR ROM-CHANGE-COUNT NOT = WS-SEEN-ROM-COUNT
                       PERFORM SHOW-CHANGED-DATA
                   WHEN OTHER
                       PERFORM UPDATE-ROWS
               END-EVALUATE
           END-IF.

      * After a failed recheck: refreshed free rooms, a new proposal.
       PROPOSE-AGAIN.
           IF CK-MODE-READY
               PERFORM LIST-FREE-ROOMS
               IF WS-FREE-COUNT = ZERO
                   MOVE SPACES TO CK-ROOM
               ELSE
                   MOVE WS-FREE-FIRST TO WS-ROOM-EDIT
                   MOVE WS-ROOM-EDIT TO CK-ROOM
               END-IF
           END-IF.

      * BI005E with the current data; the confirm state ends.
       SHOW-CHANGED-DATA.
           PERFORM ROLL-BACK
           PERFORM PROPOSE-AGAIN
           MOVE 'BI005E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE.

      * Both updates repeat the counter test in their WHERE clause;
      * +100 means another user changed the row, so all rolls back.
       UPDATE-ROWS.
           PERFORM UPDATE-RESERVATION
           IF WS-UPDATE-DONE
               PERFORM UPDATE-ROOM
           END-IF
           IF WS-UPDATE-DONE
               PERFORM WRITE-AUDIT
               PERFORM COMMIT-UPDATE
               SET CK-MODE-DONE TO TRUE
               MOVE WS-STATUS-NAME (2) TO CK-STATUS
               PERFORM LIST-FREE-ROOMS
               INITIALIZE CA-COUNTERS
               MOVE SPACES TO ED-VALUES
               MOVE CK-ROOM TO ED-VALUE (1)
               MOVE 'BI410I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE-VALUES
           ELSE
               PERFORM SHOW-CHANGED-DATA
           END-IF.

      * BR-18: status I and the assigned room.
       UPDATE-RESERVATION.
           MOVE WS-SEEN-RSV-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           MOVE WS-RES-NO TO RSV-NUMBER
           MOVE WS-ROOM-NO TO RSV-ROOM
           EXEC SQL
               UPDATE BIRSV SET
                      RSV_STATUS = 'I',
                      RSV_ROOM = :RSV-ROOM,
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

      * BR-18: the room is occupied by the reservation.
       UPDATE-ROOM.
           MOVE WS-SEEN-ROM-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           MOVE WS-ROOM-NO TO ROM-NUMBER
           MOVE WS-RES-NO TO ROM-OCCUPIED-BY
           EXEC SQL
               UPDATE BIROM SET
                      ROM_OCCUPIED_BY = :ROM-OCCUPIED-BY,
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
      * unit of work so a rollback drops it too. K means check-in.
       WRITE-AUDIT.
           INITIALIZE BIDCAUD
           MOVE WS-BUSINESS-DATE TO AU-BUSINESS-DATE
           MOVE EIBTRNID TO AU-TRANSID
           MOVE WS-FUNCTION TO AU-FUNCTION
           MOVE 'K' TO AU-ACTION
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

      * BR-27: both updates and the audit record commit together.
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

      * Releases the update locks of a check-in that does not apply.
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

      * The reservation joined with its guest and room type.
       READ-RESERVATION.
           MOVE WS-RES-NO TO RSV-NUMBER
           EXEC SQL
               SELECT R.RSV_TYPE, R.RSV_ARRIVAL, R.RSV_DEPART,
                      R.RSV_GUESTS, R.RSV_STATUS, R.CHANGE_COUNT,
                      G.GST_LAST, G.GST_FIRST, T.RTY_DESC
                 INTO :RSV-TYPE, :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                      :RSV-DEPART :RSV-DEPART-NI, :RSV-GUESTS,
                      :RSV-STATUS, :RSV-CHANGE-COUNT,
                      :GST-LAST, :GST-FIRST, :RTY-DESC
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

      * F10: the same join, the row keeping its update lock until the
      * commit or rollback.
       LOCK-RESERVATION.
           MOVE WS-RES-NO TO RSV-NUMBER
           EXEC SQL
               SELECT R.RSV_TYPE, R.RSV_ARRIVAL, R.RSV_DEPART,
                      R.RSV_GUESTS, R.RSV_STATUS, R.CHANGE_COUNT,
                      G.GST_LAST, G.GST_FIRST, T.RTY_DESC
                 INTO :RSV-TYPE, :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                      :RSV-DEPART :RSV-DEPART-NI, :RSV-GUESTS,
                      :RSV-STATUS, :RSV-CHANGE-COUNT,
                      :GST-LAST, :GST-FIRST, :RTY-DESC
                 FROM BIRSV R, BIGST G, BIRTY T
                WHERE R.RSV_NUMBER = :RSV-NUMBER
                  AND G.GST_NUMBER = R.RSV_GUEST
                  AND T.RTY_CODE = R.RSV_TYPE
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

       READ-ROOM.
           MOVE WS-ROOM-NO TO ROM-NUMBER
           EXEC SQL
               SELECT ROM_TYPE, ROM_STATUS, ROM_HKEEP,
                      ROM_OCCUPIED_BY, CHANGE_COUNT
                 INTO :ROM-TYPE, :ROM-STATUS, :ROM-HKEEP,
                      :ROM-OCCUPIED-BY, :ROM-CHANGE-COUNT
                 FROM BIROM
                WHERE ROM_NUMBER = :ROM-NUMBER
           END-EXEC
           PERFORM TEST-ROOM-READ.

      * F10: the room row keeps its update lock until the commit, so
      * two check-ins to one room take turns.
       LOCK-ROOM.
           MOVE WS-ROOM-NO TO ROM-NUMBER
           EXEC SQL
               SELECT ROM_TYPE, ROM_STATUS, ROM_HKEEP,
                      ROM_OCCUPIED_BY, CHANGE_COUNT
                 INTO :ROM-TYPE, :ROM-STATUS, :ROM-HKEEP,
                      :ROM-OCCUPIED-BY, :ROM-CHANGE-COUNT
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
