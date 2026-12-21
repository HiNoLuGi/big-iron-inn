       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO07.
      *****************************************************************
      * BIDO07: Big Iron Inn rooms and room types F07, variant D.
      * Transaction BD07, screens BI07A and BI07B in mapset BIDM07.
      *
      * BI07A maintains rooms (table BIROM) and BI07B room types
      * (table BIRTY); F4 switches between them outside the confirm
      * state. Pseudo-conversational: each task ends with RETURN
      * TRANSID and the context area BIDCCOMM, whose CA-SCREEN names
      * the screen shown and whose CA-INPUT keeps its fields.
      * - Enter checks the action and key, then the fields. C reads
      *   the record and takes typed fields as changes; blank fields
      *   keep their values.
      * - BR-24: a room that leaves service or its type must not
      *   overbook the type. A loop over the nights from the business
      *   date to the last open departure counts the overlapping
      *   reservations with COUNT(*) and compares them with the rooms
      *   left in service.
      * - BR-25 and BR-26 guard deletes and a lower occupancy.
      * - F10 locks the record, compares CHANGE_COUNT with the value
      *   seen at Enter (BR-28), rechecks the rules, applies INSERT,
      *   UPDATE ... WHERE CHANGE_COUNT = :old or a searched DELETE,
      *   writes an audit record to TD queue BDAU and commits (BR-27).
      *   It refuses while the night audit runs (BR-29).
      * An unexpected RESP or SQLCODE rolls back and passes control
      * to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO07'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F07'.
       01  WS-ROOM-SCREEN              PIC X(5)  VALUE 'BI07A'.
       01  WS-TYPE-SCREEN              PIC X(5)  VALUE 'BI07B'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
      * BI07A, kept in CA-INPUT between tasks.
       01  WS-ROOM-INPUT.
           05  RI-ACTION               PIC X.
           05  RI-ROOMNO               PIC X(3).
           05  RI-DATA.
               10  RI-TYPE             PIC X(3).
               10  RI-STATUS           PIC X.
               10  RI-HKEEP            PIC X.
           05  RI-TDESC                PIC X(30).
           05  RI-FLOOR                PIC X.
           05  RI-OCCUP                PIC X(7).
      *    The input fields as last sent, to tell typed values from
      *    those left over from another room.
           05  RI-SENT                 PIC X(5).
           05  RI-SHOWN-ROOMNO         PIC 9(3).
      * BI07B, kept in CA-INPUT between tasks.
       01  WS-TYPE-INPUT.
           05  TI-ACTION               PIC X.
           05  TI-CODE                 PIC X(3).
           05  TI-DATA.
               10  TI-DESC             PIC X(30).
               10  TI-BEDS             PIC X.
               10  TI-MAXOCC           PIC X.
               10  TI-RATE             PIC X(9).
           05  TI-ROOMS                PIC X(3).
           05  TI-INSERV               PIC X(3).
           05  TI-SENT.
               10  TI-SENT-DESC        PIC X(30).
               10  TI-SENT-BEDS        PIC X.
               10  TI-SENT-MAXOCC      PIC X.
               10  TI-SENT-RATE        PIC X(9).
           05  TI-SHOWN-CODE           PIC X(3).
      * The sent copy of BI07A input fields, laid out like RI-DATA.
       01  WS-ROOM-SENT.
           05  RS-TYPE                 PIC X(3).
           05  RS-STATUS               PIC X.
           05  RS-HKEEP                PIC X.
      * Slot of CA-COUNTER: the counter seen at Enter.
       01  WS-SLOT                     PIC 9     VALUE 1.
       01  WS-VALUES.
           05  WS-BUSINESS-DATE        PIC 9(8).
           05  WS-ROOM-NO              PIC 9(3).
           05  WS-OCCUP-EDIT           PIC 9(7).
           05  WS-COUNT-EDIT           PIC ZZ9.
           05  WS-SEEN-COUNT           PIC 9(7).
           05  WS-DIGIT                PIC 9.
      *    The room as read: what BR-24 compares the change with.
           05  WS-OLD-TYPE             PIC X(3).
           05  WS-OLD-STATUS           PIC X.
           05  WS-OLD-HKEEP            PIC X.
           05  WS-OLD-OCCUPIED         PIC 9(7).
      *    The room type as read, and the values checked at Enter.
           05  WS-OLD-DESC             PIC X(30).
           05  WS-OLD-BEDS             PIC 9.
           05  WS-OLD-MAXOCC           PIC 9.
           05  WS-OLD-RATE             PIC S9(5)V99 USAGE COMP-3.
           05  WS-NEW-DESC             PIC X(30).
           05  WS-NEW-BEDS             PIC 9.
           05  WS-NEW-RATE             PIC S9(5)V99 USAGE COMP-3.
      * BR-24 night loop.
       01  WS-NIGHT-LOOP.
           05  WS-DAY                  PIC 9(7).
           05  WS-LAST-DAY             PIC 9(7).
           05  WS-OVERBOOK-NIGHT       PIC X(10).
           05  WS-OVERBOOK-FLAG        PIC X.
               88  WS-OVERBOOKED               VALUE 'Y'.
               88  WS-NOT-OVERBOOKED           VALUE 'N'.
       01  WS-FLAGS.
           05  WS-SEND-MODE            PIC X.
               88  WS-SEND-ERASE               VALUE 'E'.
               88  WS-SEND-DATA                VALUE 'D'.
      *    Field in error: action and key on both screens, then the
      *    fields of BI07A (T, S, H) or BI07B (D, B, M, R).
           05  WS-ERROR-FIELD          PIC X.
               88  WS-NO-ERROR                 VALUE SPACE.
               88  WS-ERROR-ACTION             VALUE 'A'.
               88  WS-ERROR-KEY                VALUE 'K'.
               88  WS-ERROR-TYPE               VALUE 'T'.
               88  WS-ERROR-STATUS             VALUE 'S'.
               88  WS-ERROR-HKEEP              VALUE 'H'.
               88  WS-ERROR-DESC               VALUE 'D'.
               88  WS-ERROR-BEDS               VALUE 'B'.
               88  WS-ERROR-MAXOCC             VALUE 'M'.
               88  WS-ERROR-RATE               VALUE 'R'.
           05  WS-RECORD-STATE         PIC X.
               88  WS-RECORD-FOUND             VALUE 'F'.
               88  WS-RECORD-GONE              VALUE 'G'.
           05  WS-TYPE-STATE           PIC X.
               88  WS-TYPE-FOUND               VALUE 'F'.
               88  WS-TYPE-GONE                VALUE 'G'.
           05  WS-UPDATE-STATE         PIC X.
               88  WS-UPDATE-DONE              VALUE 'Y'.
               88  WS-UPDATE-MISSED            VALUE 'N'.
           05  WS-KEY-STATE            PIC X.
               88  WS-SAME-KEY                 VALUE 'Y'.
               88  WS-OTHER-KEY                VALUE 'N'.
       01  WS-INPUT-ATTR               PIC X.
      * Audit action letter A, C or D and the record it names.
       01  WS-AUDIT-ACTION             PIC X.
       01  WS-AUDIT-FILE               PIC X(3).
       01  WS-AUDIT-KEY                PIC X(10).
       01  WS-DATE-TEXT                PIC X(10).
       01  WS-MESSAGE                  PIC X(79).
           EXEC SQL INCLUDE SQLCA END-EXEC.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  WS-HOST.
           05  WS-OLD-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-NEW-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-BUS-ISO              PIC X(10).
           05  WS-NIGHT-ISO            PIC X(10).
           05  WS-LAST-DEPART          PIC X(10).
           05  WS-LAST-DEPART-NI       PIC S9(4) USAGE COMP-5.
           05  WS-CHECK-TYPE           PIC X(3).
           05  WS-BOOKED               PIC S9(9) USAGE COMP-3.
           05  WS-CAPACITY             PIC S9(9) USAGE COMP-3.
           05  WS-ROOMS                PIC S9(9) USAGE COMP-3.
           05  WS-IN-SERVICE           PIC S9(9) USAGE COMP-3.
           05  WS-RESERVED             PIC S9(9) USAGE COMP-3.
           05  WS-NEW-MAXOCC           PIC S9(1) USAGE COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
       COPY BIDCCTL.
       COPY BIDCRTY.
       COPY BIDCROM.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCERR.
       COPY BIDM07.
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       ROOMS-MAIN.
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
               PERFORM START-ROOMS
           ELSE
               PERFORM LOAD-INPUT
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
                       WHEN DFHPF4
                           PERFORM SWITCH-SCREEN
                       WHEN DFHPF10
                           PERFORM NOTHING-TO-CONFIRM
                       WHEN DFHPF12
                           PERFORM CLEAR-SCREEN
                       WHEN OTHER
                           PERFORM REJECT-KEY
                   END-EVALUATE
               END-IF
           END-IF
           EXEC CICS RETURN TRANSID('BD07')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'ROOMS-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD07' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      *---------------------------------------------------------------*
      * Session handling: first entry, context, keys and screen I/O.
      *---------------------------------------------------------------*

      * The menu opens the room screen.
       START-ROOMS.
           IF EIBCALEN = 0 OR NOT CA-VALID
               INITIALIZE BIDCCOMM
               SET CA-VALID TO TRUE
           END-IF
           MOVE WS-ROOM-SCREEN TO CA-SCREEN
           PERFORM SET-CONTEXT
           PERFORM CLEAR-SCREEN.

       SET-CONTEXT.
           MOVE WS-PROGRAM TO CA-PROGRAM
           MOVE WS-FUNCTION TO CA-FUNCTION
           MOVE WS-BUSINESS-DATE TO CA-BUSINESS-DATE
           MOVE CTL-AUDIT-STATE TO CA-AUDIT-STATE.

       LOAD-INPUT.
           IF CA-SCREEN = WS-TYPE-SCREEN
               MOVE CA-INPUT (1:LENGTH OF WS-TYPE-INPUT)
                 TO WS-TYPE-INPUT
           ELSE
               MOVE WS-ROOM-SCREEN TO CA-SCREEN
               MOVE CA-INPUT (1:LENGTH OF WS-ROOM-INPUT)
                 TO WS-ROOM-INPUT
           END-IF.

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

      * F4: the other screen, empty.
       SWITCH-SCREEN.
           IF CA-SCREEN = WS-TYPE-SCREEN
               MOVE WS-ROOM-SCREEN TO CA-SCREEN
           ELSE
               MOVE WS-TYPE-SCREEN TO CA-SCREEN
           END-IF
           MOVE SPACES TO CA-INPUT
           PERFORM CLEAR-SCREEN.

      * F12 outside the confirm state: an empty screen.
       CLEAR-SCREEN.
           INITIALIZE WS-ROOM-INPUT WS-TYPE-INPUT
           SET CA-STATE-ENTRY TO TRUE
           MOVE ZERO TO CA-ROOM-NO
           MOVE SPACES TO CA-ROOM-TYPE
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

       RECEIVE-SCREEN.
           IF CA-SCREEN = WS-TYPE-SCREEN
               PERFORM RECEIVE-TYPE-SCREEN
           ELSE
               PERFORM RECEIVE-ROOM-SCREEN
           END-IF.

      * Every BI07A input folds to upper case.
       RECEIVE-ROOM-SCREEN.
           EXEC CICS RECEIVE MAP('BI07A') MAPSET('BIDM07')
                INTO(BI07AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE AACTIONI TO RI-ACTION
                   MOVE AROOMNOI TO RI-ROOMNO
                   MOVE ATYPEI TO RI-TYPE
                   MOVE ASTATUSI TO RI-STATUS
                   MOVE AHKEEPI TO RI-HKEEP
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO RI-ACTION RI-ROOMNO RI-DATA
               WHEN OTHER
                   MOVE 'RECEIVE-ROOM-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI07A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT RI-ACTION REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           INSPECT RI-ROOMNO REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           INSPECT RI-DATA REPLACING ALL '_' BY SPACE
                                     ALL LOW-VALUE BY SPACE
           MOVE FUNCTION UPPER-CASE (RI-ACTION) TO RI-ACTION
           MOVE FUNCTION UPPER-CASE (RI-DATA) TO RI-DATA
           MOVE FUNCTION TRIM (RI-TYPE LEADING) TO RI-TYPE.

      * The description keeps its case; the other inputs fold.
       RECEIVE-TYPE-SCREEN.
           EXEC CICS RECEIVE MAP('BI07B') MAPSET('BIDM07')
                INTO(BI07BI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE BACTIONI TO TI-ACTION
                   MOVE BCODEI TO TI-CODE
                   MOVE BDESCI TO TI-DESC
                   MOVE BBEDSI TO TI-BEDS
                   MOVE BMAXOCCI TO TI-MAXOCC
                   MOVE BRATEI TO TI-RATE
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO TI-ACTION TI-CODE TI-DATA
               WHEN OTHER
                   MOVE 'RECEIVE-TYPE-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI07B' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT TI-ACTION REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           INSPECT TI-CODE REPLACING ALL '_' BY SPACE
                                     ALL LOW-VALUE BY SPACE
           INSPECT TI-DATA REPLACING ALL '_' BY SPACE
                                     ALL LOW-VALUE BY SPACE
           MOVE FUNCTION UPPER-CASE (TI-ACTION) TO TI-ACTION
           MOVE FUNCTION UPPER-CASE (TI-CODE) TO TI-CODE
           MOVE FUNCTION TRIM (TI-CODE LEADING) TO TI-CODE
           MOVE FUNCTION TRIM (TI-DESC LEADING) TO TI-DESC.

       SEND-SCREEN.
           IF CA-SCREEN = WS-TYPE-SCREEN
               PERFORM SEND-TYPE-SCREEN
           ELSE
               PERFORM SEND-ROOM-SCREEN
           END-IF.

      * Builds BI07A from WS-ROOM-INPUT and keeps that copy, with the
      * input fields as sent, in the context area.
       SEND-ROOM-SCREEN.
           MOVE LOW-VALUES TO BI07AO
           MOVE WS-DATE-TEXT TO ADATEO
           MOVE RI-ACTION TO AACTIONO
           MOVE RI-ROOMNO TO AROOMNOO
           MOVE RI-TYPE TO ATYPEO
           MOVE RI-TDESC TO ATDESCO
           MOVE RI-FLOOR TO AFLOORO
           MOVE RI-STATUS TO ASTATUSO
           MOVE RI-HKEEP TO AHKEEPO
           MOVE RI-OCCUP TO AOCCUPO
           PERFORM SET-ROOM-ATTRIBUTES
           MOVE WS-MESSAGE TO AMSGO
           MOVE RI-DATA TO RI-SENT
           MOVE WS-ROOM-INPUT
             TO CA-INPUT (1:LENGTH OF WS-ROOM-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI07A') MAPSET('BIDM07')
                    FROM(BI07AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI07A') MAPSET('BIDM07')
                    FROM(BI07AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-ROOM-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI07A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

       SEND-TYPE-SCREEN.
           MOVE LOW-VALUES TO BI07BO
           MOVE WS-DATE-TEXT TO BDATEO
           MOVE TI-ACTION TO BACTIONO
           MOVE TI-CODE TO BCODEO
           MOVE TI-DESC TO BDESCO
           MOVE TI-BEDS TO BBEDSO
           MOVE TI-MAXOCC TO BMAXOCCO
           MOVE TI-RATE TO BRATEO
           MOVE TI-ROOMS TO BROOMSO
           MOVE TI-INSERV TO BINSERVO
           PERFORM SET-TYPE-ATTRIBUTES
           MOVE WS-MESSAGE TO BMSGO
           MOVE TI-DATA TO TI-SENT
           MOVE WS-TYPE-INPUT
             TO CA-INPUT (1:LENGTH OF WS-TYPE-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI07B') MAPSET('BIDM07')
                    FROM(BI07BO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI07B') MAPSET('BIDM07')
                    FROM(BI07BO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-TYPE-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI07B' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * The confirm state protects every input; leaving it restores
      * them. The field in error turns bright and takes the cursor;
      * otherwise the cursor rests on the action.
       SET-ROOM-ATTRIBUTES.
           IF CA-STATE-CONFIRM OR CA-STATE-DELETE
               MOVE AT-ASKIP-FSET TO WS-INPUT-ATTR
           ELSE
               MOVE AT-UNPROT-FSET TO WS-INPUT-ATTR
           END-IF
           MOVE WS-INPUT-ATTR TO AACTIONA AROOMNOA ATYPEA ASTATUSA
                                 AHKEEPA
           EVALUATE TRUE
               WHEN WS-ERROR-KEY
                   MOVE AT-UNPROT-BRT-FSET TO AROOMNOA
                   MOVE AT-CURSOR-LENGTH TO AROOMNOL
               WHEN WS-ERROR-TYPE
                   MOVE AT-UNPROT-BRT-FSET TO ATYPEA
                   MOVE AT-CURSOR-LENGTH TO ATYPEL
               WHEN WS-ERROR-STATUS
                   MOVE AT-UNPROT-BRT-FSET TO ASTATUSA
                   MOVE AT-CURSOR-LENGTH TO ASTATUSL
               WHEN WS-ERROR-HKEEP
                   MOVE AT-UNPROT-BRT-FSET TO AHKEEPA
                   MOVE AT-CURSOR-LENGTH TO AHKEEPL
               WHEN WS-ERROR-ACTION
                   MOVE AT-UNPROT-BRT-FSET TO AACTIONA
                   MOVE AT-CURSOR-LENGTH TO AACTIONL
               WHEN OTHER
                   MOVE AT-CURSOR-LENGTH TO AACTIONL
           END-EVALUATE.

       SET-TYPE-ATTRIBUTES.
           IF CA-STATE-CONFIRM OR CA-STATE-DELETE
               MOVE AT-ASKIP-FSET TO WS-INPUT-ATTR
           ELSE
               MOVE AT-UNPROT-FSET TO WS-INPUT-ATTR
           END-IF
           MOVE WS-INPUT-ATTR TO BACTIONA BCODEA BDESCA BBEDSA
                                 BMAXOCCA BRATEA
           EVALUATE TRUE
               WHEN WS-ERROR-KEY
                   MOVE AT-UNPROT-BRT-FSET TO BCODEA
                   MOVE AT-CURSOR-LENGTH TO BCODEL
               WHEN WS-ERROR-DESC
                   MOVE AT-UNPROT-BRT-FSET TO BDESCA
                   MOVE AT-CURSOR-LENGTH TO BDESCL
               WHEN WS-ERROR-BEDS
                   MOVE AT-UNPROT-BRT-FSET TO BBEDSA
                   MOVE AT-CURSOR-LENGTH TO BBEDSL
               WHEN WS-ERROR-MAXOCC
                   MOVE AT-UNPROT-BRT-FSET TO BMAXOCCA
                   MOVE AT-CURSOR-LENGTH TO BMAXOCCL
               WHEN WS-ERROR-RATE
                   MOVE AT-UNPROT-BRT-FSET TO BRATEA
                   MOVE AT-CURSOR-LENGTH TO BRATEL
               WHEN WS-ERROR-ACTION
                   MOVE AT-UNPROT-BRT-FSET TO BACTIONA
                   MOVE AT-CURSOR-LENGTH TO BACTIONL
               WHEN OTHER
                   MOVE AT-CURSOR-LENGTH TO BACTIONL
           END-EVALUATE.

      *---------------------------------------------------------------*
      * Enter: check the action, the key and the fields.
      *---------------------------------------------------------------*

       CHECK-ENTRIES.
           PERFORM RECEIVE-SCREEN
           IF CA-SCREEN = WS-TYPE-SCREEN
               PERFORM CHECK-TYPE-ENTRIES
           ELSE
               PERFORM CHECK-ROOM-ENTRIES
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * BI07A: BI016E, then BR-33 for the room number (BI009E, BI702E)
      * and the action.
       CHECK-ROOM-ENTRIES.
           INITIALIZE CA-COUNTERS
           EVALUATE TRUE
               WHEN RI-ACTION NOT = 'A' AND NOT = 'C'
                                    AND NOT = 'D' AND NOT = 'I'
                   SET WS-ERROR-ACTION TO TRUE
                   MOVE 'BI016E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN RI-ROOMNO = SPACES
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN OTHER
                   PERFORM CHECK-ROOM-NUMBER
           END-EVALUATE
           IF WS-NO-ERROR
               PERFORM READ-ROOM
               EVALUATE TRUE
                   WHEN RI-ACTION = 'A'
                       PERFORM CHECK-ROOM-ADD
                   WHEN WS-RECORD-GONE
                       PERFORM CLEAR-ROOM
                       SET WS-ERROR-KEY TO TRUE
                       MOVE 'BI704E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                   WHEN RI-ACTION = 'C'
                       PERFORM CHECK-ROOM-CHANGE
                   WHEN RI-ACTION = 'D'
                       PERFORM CHECK-ROOM-DELETE
                   WHEN OTHER
                       PERFORM SHOW-ROOM
               END-EVALUATE
           END-IF.

      * BR-33: three digits, floor 1 to 9, room 01 to 99.
       CHECK-ROOM-NUMBER.
           MOVE FUNCTION TRIM (RI-ROOMNO) TO RI-ROOMNO
           IF RI-ROOMNO IS NUMERIC
              AND RI-ROOMNO (1:1) NOT = '0'
              AND RI-ROOMNO (2:2) NOT = '00'
               MOVE RI-ROOMNO TO WS-ROOM-NO
               MOVE RI-ROOMNO (1:1) TO WS-DIGIT
           ELSE
               SET WS-ERROR-KEY TO TRUE
               MOVE 'BI702E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * A: BI703E, then the room type (BI009E, BI013E), status and
      * housekeeping state with their defaults S and C.
       CHECK-ROOM-ADD.
           MOVE SPACES TO RI-TDESC RI-OCCUP
           MOVE WS-DIGIT TO RI-FLOOR
           MOVE WS-ROOM-NO TO RI-SHOWN-ROOMNO
           IF RI-STATUS = SPACE
               MOVE 'S' TO RI-STATUS
           END-IF
           IF RI-HKEEP = SPACE
               MOVE 'C' TO RI-HKEEP
           END-IF
           EVALUATE TRUE
               WHEN WS-RECORD-FOUND
                   SET WS-ERROR-KEY TO TRUE
                   MOVE SPACES TO ED-VALUES
                   MOVE RI-ROOMNO TO ED-VALUE (1)
                   MOVE 'BI703E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE-VALUES
               WHEN RI-TYPE = SPACES
                   SET WS-ERROR-TYPE TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN OTHER
                   PERFORM CHECK-ROOM-FIELDS
           END-EVALUATE
           IF WS-NO-ERROR
               SET CA-ACTION-ADD TO TRUE
               SET CA-STATE-CONFIRM TO TRUE
               MOVE 'BI017I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * The type must be on file (BI013E); status S or O (BI705E);
      * housekeeping C or D (BI706E).
       CHECK-ROOM-FIELDS.
           MOVE RI-TYPE TO RTY-CODE
           PERFORM READ-TYPE
           EVALUATE TRUE
               WHEN WS-TYPE-GONE
                   MOVE SPACES TO RI-TDESC
                   SET WS-ERROR-TYPE TO TRUE
                   MOVE 'BI013E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN RI-STATUS NOT = 'S' AND NOT = 'O'
                   MOVE RTY-DESC TO RI-TDESC
                   SET WS-ERROR-STATUS TO TRUE
                   MOVE 'BI705E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN RI-HKEEP NOT = 'C' AND NOT = 'D'
                   MOVE RTY-DESC TO RI-TDESC
                   SET WS-ERROR-HKEEP TO TRUE
                   MOVE 'BI706E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN OTHER
                   MOVE RTY-DESC TO RI-TDESC
           END-EVALUATE.

      * C: typed fields change the room, blank ones keep its values;
      * then BR-24 (BI707E, BI708E), or BI007I when nothing changes.
       CHECK-ROOM-CHANGE.
           PERFORM MERGE-ROOM-INPUT
           PERFORM SHOW-ROOM-DERIVED
           PERFORM CHECK-ROOM-FIELDS
           IF WS-NO-ERROR
               PERFORM TEST-ROOM-CHANGE-RULES
           END-IF
           EVALUATE TRUE
               WHEN NOT WS-NO-ERROR
                   CONTINUE
               WHEN RI-TYPE = WS-OLD-TYPE AND RI-STATUS = WS-OLD-STATUS
                AND RI-HKEEP = WS-OLD-HKEEP
                   MOVE 'BI007I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN OTHER
                   PERFORM KEEP-ROOM-COUNTER
                   SET CA-ACTION-CHANGE TO TRUE
                   SET CA-STATE-CONFIRM TO TRUE
                   MOVE 'BI017I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
           END-EVALUATE.

      * Same room as shown: every non-blank field counts as typed.
      * Another room: a field still holding what the screen showed
      * belongs to the old room, so the new room's value replaces it.
       MERGE-ROOM-INPUT.
           IF WS-ROOM-NO = RI-SHOWN-ROOMNO
               SET WS-SAME-KEY TO TRUE
           ELSE
               SET WS-OTHER-KEY TO TRUE
           END-IF
           MOVE RI-SENT TO WS-ROOM-SENT
           IF RI-TYPE = SPACES
              OR (WS-OTHER-KEY AND RI-TYPE = RS-TYPE)
               MOVE WS-OLD-TYPE TO RI-TYPE
           END-IF
           IF RI-STATUS = SPACE
              OR (WS-OTHER-KEY AND RI-STATUS = RS-STATUS)
               MOVE WS-OLD-STATUS TO RI-STATUS
           END-IF
           IF RI-HKEEP = SPACE
              OR (WS-OTHER-KEY AND RI-HKEEP = RS-HKEEP)
               MOVE WS-OLD-HKEEP TO RI-HKEEP
           END-IF
           MOVE WS-ROOM-NO TO RI-SHOWN-ROOMNO.

      * BR-24 on the room as read (WS-OLD-*) and the values on screen.
      * An occupied room keeps its service and type (BI707E); a room
      * in service that leaves service or its type must not overbook
      * its old type on any night (BI708E).
       TEST-ROOM-CHANGE-RULES.
           IF RI-STATUS = 'O' AND WS-OLD-STATUS = 'S'
               SET WS-ERROR-STATUS TO TRUE
           ELSE
               IF RI-TYPE NOT = WS-OLD-TYPE
                   SET WS-ERROR-TYPE TO TRUE
               END-IF
           END-IF
           EVALUATE TRUE
               WHEN WS-NO-ERROR
                   CONTINUE
               WHEN WS-OLD-OCCUPIED NOT = ZERO
                   PERFORM SET-OCCUPIED-MESSAGE
               WHEN WS-OLD-STATUS = 'S'
                   MOVE WS-OLD-TYPE TO WS-CHECK-TYPE
                   PERFORM CHECK-OVERBOOKING
                   IF WS-OVERBOOKED
                       PERFORM SET-OVERBOOKED-MESSAGE
                   ELSE
                       SET WS-NO-ERROR TO TRUE
                   END-IF
               WHEN OTHER
                   SET WS-NO-ERROR TO TRUE
           END-EVALUATE.

       SET-OCCUPIED-MESSAGE.
           MOVE SPACES TO ED-VALUES
           MOVE RI-ROOMNO TO ED-VALUE (1)
           MOVE 'BI707E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE-VALUES.

       SET-OVERBOOKED-MESSAGE.
           MOVE SPACES TO ED-VALUES
           MOVE WS-CHECK-TYPE TO ED-VALUE (1)
           MOVE WS-OVERBOOK-NIGHT TO ED-VALUE (2)
           MOVE 'BI708E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE-VALUES.

      * D: BR-24 (BI707E, and BI708E for a room in service) and BR-25
      * (BI709E). A refused delete clears the fields below the key,
      * so none of them is taken for typed input later.
       CHECK-ROOM-DELETE.
           PERFORM SHOW-ROOM
           PERFORM TEST-ROOM-DELETE-RULES
           IF WS-NO-ERROR
               PERFORM KEEP-ROOM-COUNTER
               SET CA-ACTION-DELETE TO TRUE
               SET CA-STATE-DELETE TO TRUE
               MOVE 'BI018W' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               PERFORM CLEAR-ROOM
           END-IF.

       TEST-ROOM-DELETE-RULES.
           EVALUATE TRUE
               WHEN WS-OLD-OCCUPIED NOT = ZERO
                   SET WS-ERROR-KEY TO TRUE
                   PERFORM SET-OCCUPIED-MESSAGE
               WHEN OTHER
                   PERFORM COUNT-ROOM-RESERVATIONS
                   IF WS-RESERVED > ZERO
                       SET WS-ERROR-KEY TO TRUE
                       MOVE SPACES TO ED-VALUES
                       MOVE RI-ROOMNO TO ED-VALUE (1)
                       MOVE 'BI709E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE-VALUES
                   END-IF
           END-EVALUATE
           IF WS-NO-ERROR AND WS-OLD-STATUS = 'S'
               MOVE WS-OLD-TYPE TO WS-CHECK-TYPE
               PERFORM CHECK-OVERBOOKING
               IF WS-OVERBOOKED
                   SET WS-ERROR-KEY TO TRUE
                   PERFORM SET-OVERBOOKED-MESSAGE
               END-IF
           END-IF.

      * The room as read onto the screen.
       SHOW-ROOM.
           MOVE WS-OLD-TYPE TO RI-TYPE
           MOVE WS-OLD-STATUS TO RI-STATUS
           MOVE WS-OLD-HKEEP TO RI-HKEEP
           MOVE WS-ROOM-NO TO RI-SHOWN-ROOMNO
           PERFORM SHOW-ROOM-DERIVED
           MOVE RI-TYPE TO RTY-CODE
           PERFORM READ-TYPE
           IF WS-TYPE-FOUND
               MOVE RTY-DESC TO RI-TDESC
           ELSE
               MOVE SPACES TO RI-TDESC
           END-IF.

      * Floor from the room number; occupant blank when vacant.
       SHOW-ROOM-DERIVED.
           MOVE WS-DIGIT TO RI-FLOOR
           IF WS-OLD-OCCUPIED = ZERO
               MOVE SPACES TO RI-OCCUP
           ELSE
               MOVE WS-OLD-OCCUPIED TO WS-OCCUP-EDIT
               MOVE WS-OCCUP-EDIT TO RI-OCCUP
           END-IF.

       KEEP-ROOM-COUNTER.
           MOVE WS-ROOM-NO TO CA-ROOM-NO
           MOVE ROM-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT)
           MOVE 'ROM' TO CA-CNT-FILE (WS-SLOT)
           MOVE RI-ROOMNO TO CA-CNT-KEY (WS-SLOT)
           MOVE 1 TO CA-COUNTER-USED.

      * Everything below the room number goes blank.
       CLEAR-ROOM.
           MOVE SPACES TO RI-DATA RI-TDESC RI-FLOOR RI-OCCUP
           MOVE ZERO TO RI-SHOWN-ROOMNO CA-ROOM-NO
           INITIALIZE CA-COUNTERS.

      * BI07B: BI016E, then the code (BI009E, BI710E) and the action.
       CHECK-TYPE-ENTRIES.
           INITIALIZE CA-COUNTERS
           EVALUATE TRUE
               WHEN TI-ACTION NOT = 'A' AND NOT = 'C'
                                    AND NOT = 'D' AND NOT = 'I'
                   SET WS-ERROR-ACTION TO TRUE
                   MOVE 'BI016E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN TI-CODE = SPACES
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN TI-CODE NOT ALPHABETIC-UPPER
                 OR TI-CODE (2:1) = SPACE OR TI-CODE (3:1) = SPACE
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI710E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
           END-EVALUATE
           IF WS-NO-ERROR
               MOVE TI-CODE TO RTY-CODE
               PERFORM READ-TYPE
               EVALUATE TRUE
                   WHEN TI-ACTION = 'A'
                       PERFORM CHECK-TYPE-ADD
                   WHEN WS-TYPE-GONE
                       PERFORM CLEAR-TYPE
                       SET WS-ERROR-KEY TO TRUE
                       MOVE 'BI013E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                   WHEN TI-ACTION = 'C'
                       PERFORM CHECK-TYPE-CHANGE
                   WHEN TI-ACTION = 'D'
                       PERFORM CHECK-TYPE-DELETE
                   WHEN OTHER
                       PERFORM SHOW-TYPE
               END-EVALUATE
           END-IF.

      * A: BI711E, then every field as typed.
       CHECK-TYPE-ADD.
           MOVE TI-CODE TO TI-SHOWN-CODE
           MOVE ZERO TO WS-ROOMS WS-IN-SERVICE
           PERFORM SHOW-TYPE-COUNTS
           IF WS-TYPE-FOUND
               SET WS-ERROR-KEY TO TRUE
               MOVE SPACES TO ED-VALUES
               MOVE TI-CODE TO ED-VALUE (1)
               MOVE 'BI711E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE-VALUES
           ELSE
               PERFORM CHECK-TYPE-FIELDS
           END-IF
           IF WS-NO-ERROR
               SET CA-ACTION-ADD TO TRUE
               SET CA-STATE-CONFIRM TO TRUE
               MOVE 'BI017I' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * The description is required (BI009E); beds and occupancy are
      * digits (BI025E) in range (BI712E); the rate is an amount
      * (BI008E) from 1.00 to 9999.99 (BI713E). Sets WS-NEW-*.
       CHECK-TYPE-FIELDS.
           EVALUATE TRUE
               WHEN TI-DESC = SPACES
                   SET WS-ERROR-DESC TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
               WHEN TI-BEDS = SPACE
                   SET WS-ERROR-BEDS TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
               WHEN TI-BEDS NOT NUMERIC
                   SET WS-ERROR-BEDS TO TRUE
                   MOVE 'BI025E' TO ED-MSG-ID
               WHEN TI-BEDS < '1' OR TI-BEDS > '4'
                   SET WS-ERROR-BEDS TO TRUE
                   MOVE 'BI712E' TO ED-MSG-ID
               WHEN TI-MAXOCC = SPACE
                   SET WS-ERROR-MAXOCC TO TRUE
                   MOVE 'BI009E' TO ED-MSG-ID
               WHEN TI-MAXOCC NOT NUMERIC
                   SET WS-ERROR-MAXOCC TO TRUE
                   MOVE 'BI025E' TO ED-MSG-ID
               WHEN TI-MAXOCC < TI-BEDS OR TI-MAXOCC > '6'
                   SET WS-ERROR-MAXOCC TO TRUE
                   MOVE 'BI712E' TO ED-MSG-ID
           END-EVALUATE
           IF NOT WS-NO-ERROR
               PERFORM FORMAT-MESSAGE
           ELSE
               MOVE TI-RATE TO ED-AMOUNT-TEXT
               MOVE SPACE TO ED-SIGN
               SET ED-CHECK-AMOUNT TO TRUE
               PERFORM CALL-EDIT-SERVICES
               EVALUATE TRUE
                   WHEN NOT ED-RC-OK
                       SET WS-ERROR-RATE TO TRUE
                       MOVE ED-MSG-LINE TO WS-MESSAGE
                   WHEN ED-AMOUNT < 1.00 OR ED-AMOUNT > 9999.99
                       SET WS-ERROR-RATE TO TRUE
                       MOVE 'BI713E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                   WHEN OTHER
                       MOVE ED-AMOUNT TO WS-NEW-RATE
                       MOVE TI-DESC TO WS-NEW-DESC
                       MOVE TI-BEDS TO WS-NEW-BEDS
                       MOVE TI-MAXOCC TO WS-NEW-MAXOCC
                       PERFORM EDIT-RATE
               END-EVALUATE
           END-IF.

      * WS-NEW-RATE in its screen form, such as 92.00.
       EDIT-RATE.
           MOVE WS-NEW-RATE TO ED-AMOUNT
           SET ED-EDIT-AMOUNT TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-AMOUNT-TEXT TO TI-RATE.

      * C: typed fields change the type, blank ones keep its values;
      * then BR-26 for a lower occupancy (BI723E).
       CHECK-TYPE-CHANGE.
           PERFORM KEEP-OLD-TYPE
           PERFORM MERGE-TYPE-INPUT
           PERFORM COUNT-TYPE-ROOMS
           PERFORM SHOW-TYPE-COUNTS
           PERFORM CHECK-TYPE-FIELDS
           IF WS-NO-ERROR AND WS-NEW-MAXOCC < WS-OLD-MAXOCC
               PERFORM COUNT-LARGER-BOOKINGS
               IF WS-RESERVED > ZERO
                   SET WS-ERROR-MAXOCC TO TRUE
                   MOVE 'BI723E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               END-IF
           END-IF
           EVALUATE TRUE
               WHEN NOT WS-NO-ERROR
                   CONTINUE
               WHEN WS-NEW-DESC = WS-OLD-DESC
                AND WS-NEW-BEDS = WS-OLD-BEDS
                AND WS-NEW-MAXOCC = WS-OLD-MAXOCC
                AND WS-NEW-RATE = WS-OLD-RATE
                   MOVE 'BI007I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN OTHER
                   PERFORM KEEP-TYPE-COUNTER
                   SET CA-ACTION-CHANGE TO TRUE
                   SET CA-STATE-CONFIRM TO TRUE
                   MOVE 'BI017I' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
           END-EVALUATE.

       KEEP-OLD-TYPE.
           MOVE RTY-DESC TO WS-OLD-DESC
           MOVE RTY-BEDS TO WS-OLD-BEDS
           MOVE RTY-MAXOCC TO WS-OLD-MAXOCC
           MOVE RTY-RATE TO WS-OLD-RATE.

      * The same rule as MERGE-ROOM-INPUT, for the room type fields.
       MERGE-TYPE-INPUT.
           IF TI-CODE = TI-SHOWN-CODE
               SET WS-SAME-KEY TO TRUE
           ELSE
               SET WS-OTHER-KEY TO TRUE
           END-IF
           IF TI-DESC = SPACES
              OR (WS-OTHER-KEY AND TI-DESC = TI-SENT-DESC)
               MOVE WS-OLD-DESC TO TI-DESC
           END-IF
           IF TI-BEDS = SPACE
              OR (WS-OTHER-KEY AND TI-BEDS = TI-SENT-BEDS)
               MOVE WS-OLD-BEDS TO TI-BEDS
           END-IF
           IF TI-MAXOCC = SPACE
              OR (WS-OTHER-KEY AND TI-MAXOCC = TI-SENT-MAXOCC)
               MOVE WS-OLD-MAXOCC TO TI-MAXOCC
           END-IF
           IF TI-RATE = SPACES
              OR (WS-OTHER-KEY AND TI-RATE = TI-SENT-RATE)
               MOVE WS-OLD-RATE TO WS-NEW-RATE
               PERFORM EDIT-RATE
           END-IF
           MOVE TI-CODE TO TI-SHOWN-CODE.

      * D: BR-26, no rooms and no reservations (BI714E). A refused
      * delete clears the fields below the key.
       CHECK-TYPE-DELETE.
           PERFORM SHOW-TYPE
           PERFORM COUNT-TYPE-RESERVATIONS
           IF WS-ROOMS > ZERO OR WS-RESERVED > ZERO
               PERFORM CLEAR-TYPE
               SET WS-ERROR-KEY TO TRUE
               MOVE SPACES TO ED-VALUES
               MOVE TI-CODE TO ED-VALUE (1)
               MOVE 'BI714E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE-VALUES
           ELSE
               PERFORM KEEP-TYPE-COUNTER
               SET CA-ACTION-DELETE TO TRUE
               SET CA-STATE-DELETE TO TRUE
               MOVE 'BI018W' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF.

      * The room type as read onto the screen, with its room counts.
       SHOW-TYPE.
           PERFORM KEEP-OLD-TYPE
           MOVE RTY-DESC TO TI-DESC
           MOVE WS-OLD-BEDS TO TI-BEDS
           MOVE WS-OLD-MAXOCC TO TI-MAXOCC
           MOVE WS-OLD-RATE TO WS-NEW-RATE
           PERFORM EDIT-RATE
           MOVE TI-CODE TO TI-SHOWN-CODE
           PERFORM COUNT-TYPE-ROOMS
           PERFORM SHOW-TYPE-COUNTS.

       SHOW-TYPE-COUNTS.
           MOVE WS-ROOMS TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO TI-ROOMS
           MOVE WS-IN-SERVICE TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO TI-INSERV.

       KEEP-TYPE-COUNTER.
           MOVE TI-CODE TO CA-ROOM-TYPE
           MOVE RTY-CHANGE-COUNT TO CA-CNT-VALUE (WS-SLOT)
           MOVE 'RTY' TO CA-CNT-FILE (WS-SLOT)
           MOVE TI-CODE TO CA-CNT-KEY (WS-SLOT)
           MOVE 1 TO CA-COUNTER-USED.

      * Everything below the code goes blank.
       CLEAR-TYPE.
           MOVE SPACES TO TI-DATA TI-ROOMS TI-INSERV TI-SHOWN-CODE
           MOVE SPACES TO CA-ROOM-TYPE
           INITIALIZE CA-COUNTERS.

      *---------------------------------------------------------------*
      * BR-24 night loop: booked(T, n) <= capacity(T) after a room of
      * type T leaves service or its type, for every night n from the
      * business date up to the last departure of an open reservation.
      *---------------------------------------------------------------*

      * WS-CHECK-TYPE in; WS-OVERBOOKED and the first such night out.
       CHECK-OVERBOOKING.
           SET WS-NOT-OVERBOOKED TO TRUE
           MOVE SPACES TO WS-OVERBOOK-NIGHT
           EXEC SQL
               SELECT COUNT(*)
                 INTO :WS-CAPACITY
                 FROM BIROM
                WHERE ROM_TYPE = :WS-CHECK-TYPE
                  AND ROM_STATUS = 'S'
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'CHECK-OVERBOOKING' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIROM' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
      *    The room that leaves is still counted; it no longer serves.
           SUBTRACT 1 FROM WS-CAPACITY
           EXEC SQL
               SELECT MAX(RSV_DEPART)
                 INTO :WS-LAST-DEPART :WS-LAST-DEPART-NI
                 FROM BIRSV
                WHERE RSV_TYPE = :WS-CHECK-TYPE
                  AND RSV_STATUS IN ('B', 'I')
                  AND RSV_DEPART > :WS-BUS-ISO
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'CHECK-OVERBOOKING' TO ER-PARAGRAPH
               MOVE 'SELECT MAX BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           IF WS-LAST-DEPART-NI NOT < 0
               MOVE WS-LAST-DEPART TO ED-DATE-TEXT
               SET ED-DATE-TO-NUMBER TO TRUE
               PERFORM CALL-EDIT-SERVICES
               COMPUTE WS-LAST-DAY = FUNCTION INTEGER-OF-DATE (ED-DATE)
               COMPUTE WS-DAY =
                   FUNCTION INTEGER-OF-DATE (WS-BUSINESS-DATE)
               PERFORM CHECK-ONE-NIGHT
                   UNTIL WS-DAY NOT < WS-LAST-DAY
                      OR WS-OVERBOOKED
           END-IF.

      * BR-07: a reservation holds night n when it arrives on or
      * before n and departs after it.
       CHECK-ONE-NIGHT.
           COMPUTE ED-DATE = FUNCTION DATE-OF-INTEGER (WS-DAY)
           SET ED-DATE-FROM-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE-TEXT TO WS-NIGHT-ISO
           EXEC SQL
               SELECT COUNT(*)
                 INTO :WS-BOOKED
                 FROM BIRSV
                WHERE RSV_TYPE = :WS-CHECK-TYPE
                  AND RSV_STATUS IN ('B', 'I')
                  AND RSV_ARRIVAL <= :WS-NIGHT-ISO
                  AND RSV_DEPART > :WS-NIGHT-ISO
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'CHECK-ONE-NIGHT' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           IF WS-BOOKED > WS-CAPACITY
               SET WS-OVERBOOKED TO TRUE
               MOVE WS-NIGHT-ISO TO WS-OVERBOOK-NIGHT
           END-IF
           ADD 1 TO WS-DAY.

      *---------------------------------------------------------------*
      * F10: apply on current data, as one unit of work.
      *---------------------------------------------------------------*

       CONFIRM-UPDATE.
           IF CA-AUDIT-RUNNING
               MOVE 'BI004E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               SET CA-STATE-ENTRY TO TRUE
               IF CA-SCREEN = WS-TYPE-SCREEN
                   PERFORM APPLY-TYPE
               ELSE
                   PERFORM APPLY-ROOM
               END-IF
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

       APPLY-ROOM.
           MOVE RI-ROOMNO TO WS-ROOM-NO
           MOVE RI-ROOMNO (1:1) TO WS-DIGIT
           MOVE 'ROM' TO WS-AUDIT-FILE
           MOVE RI-ROOMNO TO WS-AUDIT-KEY
           EVALUATE TRUE
               WHEN CA-ACTION-ADD
                   PERFORM APPLY-ROOM-ADD
               WHEN CA-ACTION-CHANGE
                   PERFORM APPLY-ROOM-CHANGE
               WHEN OTHER
                   PERFORM APPLY-ROOM-DELETE
           END-EVALUATE.

      * The room type row is locked, so it cannot go meanwhile.
       APPLY-ROOM-ADD.
           MOVE RI-TYPE TO RTY-CODE
           PERFORM LOCK-TYPE
           IF WS-TYPE-GONE
               PERFORM ROLL-BACK
               SET WS-ERROR-TYPE TO TRUE
               MOVE 'BI013E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               MOVE WS-ROOM-NO TO ROM-NUMBER
               MOVE RI-TYPE TO ROM-TYPE
               MOVE WS-DIGIT TO ROM-FLOOR
               MOVE RI-STATUS TO ROM-STATUS
               MOVE RI-HKEEP TO ROM-HKEEP
               EXEC SQL
                   INSERT INTO BIROM
                          (ROM_NUMBER, ROM_TYPE, ROM_FLOOR,
                           ROM_STATUS, ROM_HKEEP, ROM_OCCUPIED_BY,
                           CHANGE_COUNT)
                   VALUES (:ROM-NUMBER, :ROM-TYPE, :ROM-FLOOR,
                           :ROM-STATUS, :ROM-HKEEP, 0, 0)
               END-EXEC
               EVALUATE SQLCODE
                   WHEN 0
                       MOVE 'A' TO WS-AUDIT-ACTION
                       PERFORM FINISH-UPDATE
                       MOVE 'BI715I' TO ED-MSG-ID
                       PERFORM FORMAT-ROOM-MESSAGE
      *            Another user added the room since Enter.
                   WHEN -803
                       PERFORM ROLL-BACK
                       SET WS-ERROR-KEY TO TRUE
                       MOVE 'BI703E' TO ED-MSG-ID
                       PERFORM FORMAT-ROOM-MESSAGE
                   WHEN OTHER
                       MOVE 'APPLY-ROOM-ADD' TO ER-PARAGRAPH
                       MOVE 'INSERT BIROM' TO ER-COMMAND
                       PERFORM SQL-FAILURE
               END-EVALUATE
           END-IF.

      * BR-28: lock the room, compare its counter, recheck BR-24.
       APPLY-ROOM-CHANGE.
           PERFORM LOCK-CURRENT-ROOM
           IF WS-RECORD-FOUND
               IF RI-TYPE NOT = WS-OLD-TYPE
                   MOVE RI-TYPE TO RTY-CODE
                   PERFORM LOCK-TYPE
               ELSE
                   SET WS-TYPE-FOUND TO TRUE
               END-IF
               IF WS-TYPE-GONE
                   PERFORM ROLL-BACK
                   SET WS-ERROR-TYPE TO TRUE
                   MOVE 'BI013E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               ELSE
                   PERFORM TEST-ROOM-CHANGE-RULES
                   IF WS-NO-ERROR
                       PERFORM UPDATE-ROOM
                   ELSE
                       PERFORM ROLL-BACK
                   END-IF
               END-IF
           END-IF.

       UPDATE-ROOM.
           MOVE WS-SEEN-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           MOVE WS-ROOM-NO TO ROM-NUMBER
           MOVE RI-TYPE TO ROM-TYPE
           MOVE RI-STATUS TO ROM-STATUS
           MOVE RI-HKEEP TO ROM-HKEEP
           EXEC SQL
               UPDATE BIROM SET
                      ROM_TYPE = :ROM-TYPE,
                      ROM_STATUS = :ROM-STATUS,
                      ROM_HKEEP = :ROM-HKEEP,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE ROM_NUMBER = :ROM-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   MOVE 'C' TO WS-AUDIT-ACTION
                   PERFORM FINISH-UPDATE
                   MOVE WS-NEW-COUNT TO ROM-CHANGE-COUNT
                   MOVE 'BI716I' TO ED-MSG-ID
                   PERFORM FORMAT-ROOM-MESSAGE
               WHEN +100
                   PERFORM SHOW-CHANGED-ROOM
               WHEN OTHER
                   MOVE 'UPDATE-ROOM' TO ER-PARAGRAPH
                   MOVE 'UPDATE BIROM' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * BR-28, then BR-24 and BR-25 again, then a searched DELETE that
      * repeats the counter test.
       APPLY-ROOM-DELETE.
           PERFORM LOCK-CURRENT-ROOM
           IF WS-RECORD-FOUND
               PERFORM TEST-ROOM-DELETE-RULES
               IF WS-NO-ERROR
                   PERFORM DELETE-ROOM
               ELSE
                   PERFORM ROLL-BACK
                   PERFORM CLEAR-ROOM
               END-IF
           END-IF.

       DELETE-ROOM.
           MOVE WS-SEEN-COUNT TO WS-OLD-COUNT
           MOVE WS-ROOM-NO TO ROM-NUMBER
           EXEC SQL
               DELETE FROM BIROM
                WHERE ROM_NUMBER = :ROM-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   MOVE 'D' TO WS-AUDIT-ACTION
                   PERFORM FINISH-UPDATE
                   PERFORM CLEAR-ROOM
                   MOVE 'BI717I' TO ED-MSG-ID
                   PERFORM FORMAT-ROOM-MESSAGE
               WHEN +100
                   PERFORM SHOW-CHANGED-ROOM
      *        A reservation assigned the room since the check: the
      *        foreign key refuses, which BR-25 explains.
               WHEN -532
                   PERFORM ROLL-BACK
                   PERFORM CLEAR-ROOM
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI709E' TO ED-MSG-ID
                   PERFORM FORMAT-ROOM-MESSAGE
               WHEN OTHER
                   MOVE 'DELETE-ROOM' TO ER-PARAGRAPH
                   MOVE 'DELETE BIROM' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * The locked room becomes WS-OLD-*; a room gone shows BI010E and
      * a changed counter BI005E with the current data.
       LOCK-CURRENT-ROOM.
           MOVE CA-CNT-VALUE (WS-SLOT) TO WS-SEEN-COUNT
           PERFORM LOCK-ROOM
           EVALUATE TRUE
               WHEN WS-RECORD-GONE
                   PERFORM ROLL-BACK
                   PERFORM CLEAR-ROOM
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI010E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN ROM-CHANGE-COUNT NOT = WS-SEEN-COUNT
                   PERFORM SHOW-CHANGED-ROOM
                   SET WS-RECORD-GONE TO TRUE
           END-EVALUATE.

      * BI005E: the current room replaces the input; the confirm
      * state ends.
       SHOW-CHANGED-ROOM.
           PERFORM ROLL-BACK
           PERFORM READ-ROOM
           IF WS-RECORD-GONE
               PERFORM CLEAR-ROOM
               SET WS-ERROR-KEY TO TRUE
               MOVE 'BI010E' TO ED-MSG-ID
           ELSE
               PERFORM SHOW-ROOM
               MOVE 'BI005E' TO ED-MSG-ID
           END-IF
           PERFORM FORMAT-MESSAGE.

       FORMAT-ROOM-MESSAGE.
           MOVE SPACES TO ED-VALUES
           MOVE RI-ROOMNO TO ED-VALUE (1)
           PERFORM FORMAT-MESSAGE-VALUES.

       APPLY-TYPE.
           MOVE 'RTY' TO WS-AUDIT-FILE
           MOVE TI-CODE TO WS-AUDIT-KEY
           EVALUATE TRUE
               WHEN CA-ACTION-ADD
                   PERFORM APPLY-TYPE-ADD
               WHEN CA-ACTION-CHANGE
                   PERFORM APPLY-TYPE-CHANGE
               WHEN OTHER
                   PERFORM APPLY-TYPE-DELETE
           END-EVALUATE.

       APPLY-TYPE-ADD.
           PERFORM PARSE-SHOWN-TYPE
           MOVE TI-CODE TO RTY-CODE
           PERFORM MOVE-TYPE-COLUMNS
           EXEC SQL
               INSERT INTO BIRTY
                      (RTY_CODE, RTY_DESC, RTY_BEDS, RTY_MAXOCC,
                       RTY_RATE, CHANGE_COUNT)
               VALUES (:RTY-CODE, :RTY-DESC, :RTY-BEDS, :RTY-MAXOCC,
                       :RTY-RATE, 0)
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   MOVE 'A' TO WS-AUDIT-ACTION
                   PERFORM FINISH-UPDATE
                   MOVE 'BI718I' TO ED-MSG-ID
                   PERFORM FORMAT-TYPE-MESSAGE
      *        Another user added the room type since Enter.
               WHEN -803
                   PERFORM ROLL-BACK
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI711E' TO ED-MSG-ID
                   PERFORM FORMAT-TYPE-MESSAGE
               WHEN OTHER
                   MOVE 'APPLY-TYPE-ADD' TO ER-PARAGRAPH
                   MOVE 'INSERT BIRTY' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * BR-28: lock the type, compare its counter, recheck BR-26.
       APPLY-TYPE-CHANGE.
           PERFORM LOCK-CURRENT-TYPE
           IF WS-TYPE-FOUND
               PERFORM PARSE-SHOWN-TYPE
               IF WS-NEW-MAXOCC < RTY-MAXOCC
                   PERFORM COUNT-LARGER-BOOKINGS
               ELSE
                   MOVE ZERO TO WS-RESERVED
               END-IF
               IF WS-RESERVED > ZERO
                   PERFORM ROLL-BACK
                   SET WS-ERROR-MAXOCC TO TRUE
                   MOVE 'BI723E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               ELSE
                   PERFORM UPDATE-TYPE
               END-IF
           END-IF.

       UPDATE-TYPE.
           MOVE WS-SEEN-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           MOVE TI-CODE TO RTY-CODE
           PERFORM MOVE-TYPE-COLUMNS
           EXEC SQL
               UPDATE BIRTY SET
                      RTY_DESC = :RTY-DESC,
                      RTY_BEDS = :RTY-BEDS,
                      RTY_MAXOCC = :RTY-MAXOCC,
                      RTY_RATE = :RTY-RATE,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE RTY_CODE = :RTY-CODE
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   MOVE 'C' TO WS-AUDIT-ACTION
                   PERFORM FINISH-UPDATE
                   MOVE 'BI719I' TO ED-MSG-ID
                   PERFORM FORMAT-TYPE-MESSAGE
               WHEN +100
                   PERFORM SHOW-CHANGED-TYPE
               WHEN OTHER
                   MOVE 'UPDATE-TYPE' TO ER-PARAGRAPH
                   MOVE 'UPDATE BIRTY' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * BR-28, then BR-26 again, then a searched DELETE that repeats
      * the counter test.
       APPLY-TYPE-DELETE.
           PERFORM LOCK-CURRENT-TYPE
           IF WS-TYPE-FOUND
               PERFORM COUNT-TYPE-ROOMS
               PERFORM COUNT-TYPE-RESERVATIONS
               IF WS-ROOMS > ZERO OR WS-RESERVED > ZERO
                   PERFORM ROLL-BACK
                   PERFORM CLEAR-TYPE
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI714E' TO ED-MSG-ID
                   PERFORM FORMAT-TYPE-MESSAGE
               ELSE
                   PERFORM DELETE-TYPE
               END-IF
           END-IF.

       DELETE-TYPE.
           MOVE WS-SEEN-COUNT TO WS-OLD-COUNT
           MOVE TI-CODE TO RTY-CODE
           EXEC SQL
               DELETE FROM BIRTY
                WHERE RTY_CODE = :RTY-CODE
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   MOVE 'D' TO WS-AUDIT-ACTION
                   PERFORM FINISH-UPDATE
                   PERFORM CLEAR-TYPE
                   MOVE 'BI720I' TO ED-MSG-ID
                   PERFORM FORMAT-TYPE-MESSAGE
               WHEN +100
                   PERFORM SHOW-CHANGED-TYPE
      *        A room or reservation of the type since the check: the
      *        foreign key refuses, which BR-26 explains.
               WHEN -532
                   PERFORM ROLL-BACK
                   PERFORM CLEAR-TYPE
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI714E' TO ED-MSG-ID
                   PERFORM FORMAT-TYPE-MESSAGE
               WHEN OTHER
                   MOVE 'DELETE-TYPE' TO ER-PARAGRAPH
                   MOVE 'DELETE BIRTY' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

       LOCK-CURRENT-TYPE.
           MOVE CA-CNT-VALUE (WS-SLOT) TO WS-SEEN-COUNT
           MOVE TI-CODE TO RTY-CODE
           PERFORM LOCK-TYPE
           EVALUATE TRUE
               WHEN WS-TYPE-GONE
                   PERFORM ROLL-BACK
                   PERFORM CLEAR-TYPE
                   SET WS-ERROR-KEY TO TRUE
                   MOVE 'BI010E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN RTY-CHANGE-COUNT NOT = WS-SEEN-COUNT
                   PERFORM SHOW-CHANGED-TYPE
                   SET WS-TYPE-GONE TO TRUE
           END-EVALUATE.

      * BI005E: the current room type replaces the input.
       SHOW-CHANGED-TYPE.
           PERFORM ROLL-BACK
           MOVE TI-CODE TO RTY-CODE
           PERFORM READ-TYPE
           IF WS-TYPE-GONE
               PERFORM CLEAR-TYPE
               SET WS-ERROR-KEY TO TRUE
               MOVE 'BI010E' TO ED-MSG-ID
           ELSE
               PERFORM SHOW-TYPE
               MOVE 'BI005E' TO ED-MSG-ID
           END-IF
           PERFORM FORMAT-MESSAGE.

      * The values checked at Enter, back from their screen form.
       PARSE-SHOWN-TYPE.
           MOVE TI-DESC TO WS-NEW-DESC
           MOVE TI-BEDS TO WS-NEW-BEDS
           MOVE TI-MAXOCC TO WS-NEW-MAXOCC
           MOVE TI-RATE TO ED-AMOUNT-TEXT
           MOVE SPACE TO ED-SIGN
           SET ED-CHECK-AMOUNT TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-AMOUNT TO WS-NEW-RATE.

       MOVE-TYPE-COLUMNS.
           MOVE WS-NEW-DESC TO RTY-DESC
           MOVE WS-NEW-BEDS TO RTY-BEDS
           MOVE WS-NEW-MAXOCC TO RTY-MAXOCC
           MOVE WS-NEW-RATE TO RTY-RATE.

       FORMAT-TYPE-MESSAGE.
           MOVE SPACES TO ED-VALUES
           MOVE TI-CODE TO ED-VALUE (1)
           PERFORM FORMAT-MESSAGE-VALUES.

      * BR-27: audit record and commit; the record stays shown.
       FINISH-UPDATE.
           PERFORM WRITE-AUDIT
           PERFORM COMMIT-UPDATE
           INITIALIZE CA-COUNTERS.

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
           IF WS-AUDIT-FILE = 'ROM'
               MOVE 'ROM' TO AU-FILE
           ELSE
               MOVE 'RTY' TO AU-FILE
           END-IF
           MOVE WS-AUDIT-KEY TO AU-KEY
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

      * WS-ROOM-NO in; the room into WS-OLD-* and ROM-CHANGE-COUNT.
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

      * F10: the room row keeps its update lock until the commit.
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
                   MOVE ROM-TYPE TO WS-OLD-TYPE
                   MOVE ROM-STATUS TO WS-OLD-STATUS
                   MOVE ROM-HKEEP TO WS-OLD-HKEEP
                   MOVE ROM-OCCUPIED-BY TO WS-OLD-OCCUPIED
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'READ-ROOM' TO ER-PARAGRAPH
                   MOVE 'SELECT BIROM' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * RTY-CODE in; the room type into DCLBIRTY.
       READ-TYPE.
           EXEC SQL
               SELECT RTY_DESC, RTY_BEDS, RTY_MAXOCC, RTY_RATE,
                      CHANGE_COUNT
                 INTO :RTY-DESC, :RTY-BEDS, :RTY-MAXOCC, :RTY-RATE,
                      :RTY-CHANGE-COUNT
                 FROM BIRTY
                WHERE RTY_CODE = :RTY-CODE
           END-EXEC
           PERFORM TEST-TYPE-READ.

      * F10: the room type row keeps its update lock until the commit.
       LOCK-TYPE.
           EXEC SQL
               SELECT RTY_DESC, RTY_BEDS, RTY_MAXOCC, RTY_RATE,
                      CHANGE_COUNT
                 INTO :RTY-DESC, :RTY-BEDS, :RTY-MAXOCC, :RTY-RATE,
                      :RTY-CHANGE-COUNT
                 FROM BIRTY
                WHERE RTY_CODE = :RTY-CODE
                 WITH RS USE AND KEEP UPDATE LOCKS
           END-EXEC
           PERFORM TEST-TYPE-READ.

       TEST-TYPE-READ.
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-TYPE-FOUND TO TRUE
               WHEN +100
                   SET WS-TYPE-GONE TO TRUE
               WHEN OTHER
                   MOVE 'READ-TYPE' TO ER-PARAGRAPH
                   MOVE 'SELECT BIRTY' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

      * BR-25: reservations naming the room in RSV_ROOM.
       COUNT-ROOM-RESERVATIONS.
           MOVE WS-ROOM-NO TO ROM-NUMBER
           EXEC SQL
               SELECT COUNT(*)
                 INTO :WS-RESERVED
                 FROM BIRSV
                WHERE RSV_ROOM = :ROM-NUMBER
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-ROOM-RESERVATIONS' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * The rooms of TI-CODE, all and in service.
       COUNT-TYPE-ROOMS.
           MOVE TI-CODE TO WS-CHECK-TYPE
           EXEC SQL
               SELECT COUNT(*),
                      COALESCE(SUM(CASE WHEN ROM_STATUS = 'S'
                                        THEN 1 ELSE 0 END), 0)
                 INTO :WS-ROOMS, :WS-IN-SERVICE
                 FROM BIROM
                WHERE ROM_TYPE = :WS-CHECK-TYPE
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-TYPE-ROOMS' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIROM' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * BR-26: reservations of TI-CODE in any status.
       COUNT-TYPE-RESERVATIONS.
           MOVE TI-CODE TO WS-CHECK-TYPE
           EXEC SQL
               SELECT COUNT(*)
                 INTO :WS-RESERVED
                 FROM BIRSV
                WHERE RSV_TYPE = :WS-CHECK-TYPE
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-TYPE-RESERVATIONS' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * BR-26: booked reservations of TI-CODE with more guests than
      * the new maximum occupancy.
       COUNT-LARGER-BOOKINGS.
           MOVE TI-CODE TO WS-CHECK-TYPE
           EXEC SQL
               SELECT COUNT(*)
                 INTO :WS-RESERVED
                 FROM BIRSV
                WHERE RSV_TYPE = :WS-CHECK-TYPE
                  AND RSV_STATUS = 'B'
                  AND RSV_GUESTS > :WS-NEW-MAXOCC
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'COUNT-LARGER-BOOKINGS' TO ER-PARAGRAPH
               MOVE 'SELECT COUNT BIRSV' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * Edit services, messages and failures.
      *---------------------------------------------------------------*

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
