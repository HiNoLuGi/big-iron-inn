       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO08.
      *****************************************************************
      * BIDO08: Big Iron Inn housekeeping sweep F08, variant D.
      * Transaction BD08, screen BI08A in mapset BIDM08.
      *
      * Records the end of a housekeeping round, floor by floor, with
      * visible progress. Between key presses the program is pseudo-
      * conversational like the others: RETURN TRANSID with BIDCCOMM,
      * whose CA-INPUT keeps the screen. The sweep itself is the one
      * conversational part: after Enter the task stays in a loop.
      * - Enter checks the scope (BI009E, BI801E, BI802E) and counts
      *   the rooms of each floor in scope; the night audit holds the
      *   sweep (BR-29, BI004E).
      * - The run opens cursor SWEEP_ROOMS WITH HOLD over BIROM in
      *   room number order and takes one floor per step. Each room
      *   is read again with an update lock, BR-31 decides its new
      *   housekeeping state, and UPDATE ... WHERE CHANGE_COUNT = :old
      *   applies it with an audit record to TD queue BDAU.
      * - Each step ends with SYNCPOINT (BR-32); the held cursor stays
      *   open across it, so no floor is read twice. SEND MAP ...
      *   DATAONLY WAIT shows each step without a key press; the
      *   keyboard stays locked until the last send, so keys pressed
      *   during the run do nothing.
      * The sweep needs no counter check from an earlier task: BR-31
      * gives the same result when repeated.
      * An unexpected RESP or SQLCODE rolls back and passes control
      * to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO08'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F08'.
       01  WS-SCREEN-ID                PIC X(5)  VALUE 'BI08A'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
      * BI08A shows one line per floor, at most nine.
       01  WS-ROW-LIMIT                PIC 9     VALUE 9.
      * The bar has one position per 2 percent.
       01  WS-BAR-SIZE                 PIC 9(2)  VALUE 50.
       01  WS-BAR-DONE                 PIC X(50) VALUE ALL '#'.
       01  WS-BAR-OPEN                 PIC X(50) VALUE ALL '.'.
      * The screen, kept in CA-INPUT between tasks.
       01  WS-SWEEP-INPUT.
           05  SW-SCOPE                PIC X.
           05  SW-ROW-COUNT            PIC 9.
           05  SW-ROW                  OCCURS 9 TIMES.
               10  SW-FLOOR            PIC X.
               10  SW-ROOMS            PIC X(3).
               10  SW-CLEANED          PIC X(3).
               10  SW-SERVICE          PIC X(3).
               10  SW-SKIPPED          PIC X(3).
               10  SW-STATE            PIC X(11).
           05  SW-TOTALS.
               10  SW-TROOMS           PIC X(3).
               10  SW-TCLEANED         PIC X(3).
               10  SW-TSERVICE         PIC X(3).
               10  SW-TSKIPPED         PIC X(3).
           05  SW-BAR                  PIC X(50).
           05  SW-PCT                  PIC X(4).
      * Line states of the functional specification.
       01  WS-STATE-NAMES.
           05  WS-STATE-WAITING        PIC X(11) VALUE 'Waiting'.
           05  WS-STATE-RUNNING        PIC X(11) VALUE 'In progress'.
           05  WS-STATE-DONE           PIC X(11) VALUE 'Done'.
      * The floors in scope with their rooms, counted at Enter.
       01  WS-FLOOR-TABLE.
           05  WS-FLOOR-COUNT          PIC 9.
           05  WS-FLOOR-ENTRY          OCCURS 9 TIMES.
               10  WS-FLOOR-NO         PIC 9.
               10  WS-FLOOR-ROOMS      PIC 9(3).
       01  WS-VALUES.
           05  WS-BUSINESS-DATE        PIC 9(8).
           05  WS-STEP                 PIC 9(2).
           05  WS-ROW                  PIC 9(2).
           05  WS-ROOMS-IN-SCOPE       PIC 9(4).
           05  WS-ROOMS-DONE           PIC 9(4).
           05  WS-PERCENT              PIC 9(3).
           05  WS-BAR-LENGTH           PIC 9(2).
           05  WS-COUNT-EDIT           PIC ZZ9.
           05  WS-ROOM-EDIT            PIC 9(3).
           05  WS-PERCENT-EDIT         PIC ZZ9.
      *    Counts of the floor in progress.
           05  WS-STEP-COUNTS.
               10  WS-STEP-ROOMS       PIC 9(3).
               10  WS-STEP-CLEANED     PIC 9(3).
               10  WS-STEP-SERVICE     PIC 9(3).
               10  WS-STEP-SKIPPED     PIC 9(3).
       01  WS-FLAGS.
           05  WS-SEND-MODE            PIC X.
               88  WS-SEND-ERASE               VALUE 'E'.
               88  WS-SEND-DATA                VALUE 'D'.
           05  WS-ERROR-FIELD          PIC X.
               88  WS-NO-ERROR                 VALUE SPACE.
               88  WS-ERROR-SCOPE              VALUE 'S'.
           05  WS-ROOMS-STATE          PIC X.
               88  WS-ROOMS-MORE               VALUE 'M'.
               88  WS-ROOMS-END                VALUE 'E'.
           05  WS-RECORD-STATE         PIC X.
               88  WS-RECORD-FOUND             VALUE 'F'.
               88  WS-RECORD-GONE              VALUE 'G'.
       01  WS-DATE-TEXT                PIC X(10).
       01  WS-MESSAGE                  PIC X(79).
           EXEC SQL INCLUDE SQLCA END-EXEC.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  WS-HOST.
           05  WS-OLD-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-NEW-COUNT            PIC S9(7) USAGE COMP-3.
           05  WS-FLOOR-LOW            PIC S9(1) USAGE COMP-3.
           05  WS-FLOOR-HIGH           PIC S9(1) USAGE COMP-3.
           05  WS-COUNT-FLOOR          PIC S9(1) USAGE COMP-3.
           05  WS-COUNT-ROOMS          PIC S9(9) USAGE COMP-3.
           05  WS-NEXT-ROOM            PIC S9(3) USAGE COMP-3.
           05  WS-NEXT-FLOOR           PIC S9(1) USAGE COMP-3.
           05  WS-NEW-HKEEP            PIC X(1).
           EXEC SQL END DECLARE SECTION END-EXEC.
       COPY BIDCCTL.
       COPY BIDCROM.
      * Rooms per floor in scope, in floor order.
           EXEC SQL DECLARE FLOOR_COUNTS CURSOR FOR
               SELECT ROM_FLOOR, COUNT(*)
                 FROM BIROM
                WHERE ROM_FLOOR BETWEEN :WS-FLOOR-LOW
                                    AND :WS-FLOOR-HIGH
                GROUP BY ROM_FLOOR
                ORDER BY ROM_FLOOR
           END-EXEC.
      * The rooms in scope in room number order, which is also floor
      * order (BR-33). WITH HOLD keeps the position across the
      * SYNCPOINT of each floor; the rows are read again by key with
      * an update lock, so the cursor itself only fetches.
           EXEC SQL DECLARE SWEEP_ROOMS CURSOR WITH HOLD FOR
               SELECT ROM_NUMBER, ROM_FLOOR
                 FROM BIROM
                WHERE ROM_FLOOR BETWEEN :WS-FLOOR-LOW
                                    AND :WS-FLOOR-HIGH
                ORDER BY ROM_NUMBER
                  FOR FETCH ONLY
           END-EXEC.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCERR.
       COPY BIDM08.
      * The nine floor lines of the symbolic map as one table; the
      * first filler covers the prefix, HDDATE and SCOPE.
       01  BI08AR REDEFINES BI08AI.
           05  FILLER                  PIC X(33).
           05  MR-LINE                 OCCURS 9 TIMES.
               10  MR-FLR-L            PIC S9(4) COMP.
               10  MR-FLR-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-FLR              PIC X.
               10  MR-RMS-L            PIC S9(4) COMP.
               10  MR-RMS-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-RMS              PIC X(3).
               10  MR-CLN-L            PIC S9(4) COMP.
               10  MR-CLN-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-CLN              PIC X(3).
               10  MR-SRV-L            PIC S9(4) COMP.
               10  MR-SRV-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-SRV              PIC X(3).
               10  MR-SKP-L            PIC S9(4) COMP.
               10  MR-SKP-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-SKP              PIC X(3).
               10  MR-STA-L            PIC S9(4) COMP.
               10  MR-STA-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-STA              PIC X(11).
           05  FILLER                  PIC X(180).
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       SWEEP-MAIN.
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
               PERFORM START-SWEEP
           ELSE
               MOVE CA-INPUT (1:LENGTH OF WS-SWEEP-INPUT)
                 TO WS-SWEEP-INPUT
               PERFORM SET-CONTEXT
               EVALUATE EIBAID
                   WHEN DFHENTER
                       PERFORM CHECK-AND-RUN
                   WHEN DFHPF3
                       PERFORM RETURN-TO-MENU
                   WHEN OTHER
                       PERFORM REJECT-KEY
               END-EVALUATE
           END-IF
           EXEC CICS RETURN TRANSID('BD08')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'SWEEP-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD08' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      *---------------------------------------------------------------*
      * Session handling: first entry, context, keys and screen I/O.
      *---------------------------------------------------------------*

       START-SWEEP.
           IF EIBCALEN = 0 OR NOT CA-VALID
               INITIALIZE BIDCCOMM
               SET CA-VALID TO TRUE
           END-IF
           PERFORM SET-CONTEXT
           SET CA-STATE-ENTRY TO TRUE
           INITIALIZE WS-SWEEP-INPUT
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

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

      * Only Enter and F3 are active. Clear and attention keys send no
      * data, so the screen comes back from the context area.
       REJECT-KEY.
           MOVE 'BI002E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * The scope folds to upper case; underscores and nulls are
      * blanks.
       RECEIVE-SCREEN.
           EXEC CICS RECEIVE MAP('BI08A') MAPSET('BIDM08')
                INTO(BI08AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE SCOPEI TO SW-SCOPE
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACE TO SW-SCOPE
               WHEN OTHER
                   MOVE 'RECEIVE-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI08A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT SW-SCOPE REPLACING ALL '_' BY SPACE
                                      ALL LOW-VALUE BY SPACE
           MOVE FUNCTION UPPER-CASE (SW-SCOPE) TO SW-SCOPE.

      * The screen with the keyboard freed: the end of every task.
       SEND-SCREEN.
           PERFORM BUILD-MAP
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI08A') MAPSET('BIDM08')
                    FROM(BI08AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI08A') MAPSET('BIDM08')
                    FROM(BI08AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI08A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * One step of the run: the keyboard stays locked, and WAIT puts
      * the screen on the terminal before the next step starts.
       SEND-PROGRESS.
           PERFORM BUILD-MAP
           EXEC CICS SEND MAP('BI08A') MAPSET('BIDM08')
                FROM(BI08AO)
                DATAONLY WAIT
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-PROGRESS' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI08A DATAONLY WAIT' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * Builds BI08A from WS-SWEEP-INPUT and keeps that copy in the
      * context area. DATAONLY skips low-value attributes, so every
      * floor line gets an explicit one: shown lines autoskip, unused
      * lines dark.
       BUILD-MAP.
           MOVE LOW-VALUES TO BI08AO
           MOVE WS-DATE-TEXT TO HDDATEO
           MOVE SW-SCOPE TO SCOPEO
           PERFORM VARYING WS-ROW FROM 1 BY 1
                   UNTIL WS-ROW > WS-ROW-LIMIT
               IF WS-ROW > SW-ROW-COUNT
                   MOVE SPACES TO MR-FLR (WS-ROW) MR-RMS (WS-ROW)
                                  MR-CLN (WS-ROW) MR-SRV (WS-ROW)
                                  MR-SKP (WS-ROW) MR-STA (WS-ROW)
                   MOVE AT-ASKIP-DRK TO MR-FLR-A (WS-ROW)
                                        MR-RMS-A (WS-ROW)
                                        MR-CLN-A (WS-ROW)
                                        MR-SRV-A (WS-ROW)
                                        MR-SKP-A (WS-ROW)
                                        MR-STA-A (WS-ROW)
               ELSE
                   MOVE SW-FLOOR (WS-ROW) TO MR-FLR (WS-ROW)
                   MOVE SW-ROOMS (WS-ROW) TO MR-RMS (WS-ROW)
                   MOVE SW-CLEANED (WS-ROW) TO MR-CLN (WS-ROW)
                   MOVE SW-SERVICE (WS-ROW) TO MR-SRV (WS-ROW)
                   MOVE SW-SKIPPED (WS-ROW) TO MR-SKP (WS-ROW)
                   MOVE SW-STATE (WS-ROW) TO MR-STA (WS-ROW)
                   MOVE AT-ASKIP TO MR-FLR-A (WS-ROW)
                                    MR-RMS-A (WS-ROW)
                                    MR-CLN-A (WS-ROW)
                                    MR-SRV-A (WS-ROW)
                                    MR-SKP-A (WS-ROW)
                                    MR-STA-A (WS-ROW)
               END-IF
           END-PERFORM
           MOVE SW-TROOMS TO TROOMSO
           MOVE SW-TCLEANED TO TCLEANO
           MOVE SW-TSERVICE TO TSERVO
           MOVE SW-TSKIPPED TO TSKIPO
           MOVE SW-BAR TO BARO
           MOVE SW-PCT TO PCTO
           PERFORM SET-ATTRIBUTES
           MOVE WS-MESSAGE TO MSGLINEO
           MOVE WS-SWEEP-INPUT
             TO CA-INPUT (1:LENGTH OF WS-SWEEP-INPUT).

      * The scope in error turns bright; the cursor rests on it.
       SET-ATTRIBUTES.
           IF WS-ERROR-SCOPE
               MOVE AT-UNPROT-BRT-FSET TO SCOPEA
           ELSE
               MOVE AT-UNPROT-FSET TO SCOPEA
           END-IF
           MOVE AT-CURSOR-LENGTH TO SCOPEL.

      *---------------------------------------------------------------*
      * Enter: check the scope, then run the sweep.
      *---------------------------------------------------------------*

       CHECK-AND-RUN.
           PERFORM RECEIVE-SCREEN
           PERFORM CLEAR-RESULTS
           PERFORM CHECK-SCOPE
           IF WS-NO-ERROR
               PERFORM LOAD-FLOORS
               PERFORM CHECK-FLOORS
           END-IF
           EVALUATE TRUE
               WHEN NOT WS-NO-ERROR
                   CONTINUE
               WHEN CA-AUDIT-RUNNING
                   MOVE 'BI004E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               WHEN WS-FLOOR-COUNT = ZERO
                   PERFORM FINISH-EMPTY
               WHEN OTHER
                   PERFORM RUN-SWEEP
           END-EVALUATE
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * Everything below the scope goes blank.
       CLEAR-RESULTS.
           MOVE ZERO TO SW-ROW-COUNT
           MOVE SPACES TO SW-TOTALS SW-BAR SW-PCT
           PERFORM VARYING WS-ROW FROM 1 BY 1
                   UNTIL WS-ROW > WS-ROW-LIMIT
               MOVE SPACES TO SW-ROW (WS-ROW)
           END-PERFORM.

      * BI009E, BI801E: A for all floors or one floor digit.
       CHECK-SCOPE.
           EVALUATE TRUE
               WHEN SW-SCOPE = SPACE
                   MOVE 'BI009E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-SCOPE TO TRUE
               WHEN SW-SCOPE = 'A'
                   MOVE 1 TO WS-FLOOR-LOW
                   MOVE 9 TO WS-FLOOR-HIGH
               WHEN SW-SCOPE >= '1' AND SW-SCOPE <= '9'
                   MOVE SW-SCOPE TO WS-FLOOR-NO (1)
                   MOVE WS-FLOOR-NO (1) TO WS-FLOOR-LOW WS-FLOOR-HIGH
               WHEN OTHER
                   MOVE 'BI801E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-SCOPE TO TRUE
           END-EVALUATE.

      * The floors in scope that have rooms, with their room counts.
       LOAD-FLOORS.
           MOVE ZERO TO WS-FLOOR-COUNT WS-ROOMS-IN-SCOPE
           EXEC SQL OPEN FLOOR_COUNTS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'LOAD-FLOORS' TO ER-PARAGRAPH
               MOVE 'OPEN FLOOR_COUNTS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           PERFORM FETCH-FLOOR-COUNT
           PERFORM UNTIL SQLCODE = +100
               ADD 1 TO WS-FLOOR-COUNT
               MOVE WS-COUNT-FLOOR TO WS-FLOOR-NO (WS-FLOOR-COUNT)
               MOVE WS-COUNT-ROOMS TO WS-FLOOR-ROOMS (WS-FLOOR-COUNT)
               ADD WS-COUNT-ROOMS TO WS-ROOMS-IN-SCOPE
               PERFORM FETCH-FLOOR-COUNT
           END-PERFORM
           EXEC SQL CLOSE FLOOR_COUNTS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'LOAD-FLOORS' TO ER-PARAGRAPH
               MOVE 'CLOSE FLOOR_COUNTS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

       FETCH-FLOOR-COUNT.
           EXEC SQL
               FETCH FLOOR_COUNTS
                INTO :WS-COUNT-FLOOR, :WS-COUNT-ROOMS
           END-EXEC
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'FETCH-FLOOR-COUNT' TO ER-PARAGRAPH
               MOVE 'FETCH FLOOR_COUNTS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * BI802E: a single floor must have rooms.
       CHECK-FLOORS.
           IF WS-FLOOR-COUNT = ZERO AND SW-SCOPE NOT = 'A'
               MOVE SPACES TO ED-VALUES
               MOVE SW-SCOPE TO ED-VALUE (1)
               MOVE 'BI802E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE-VALUES
               SET WS-ERROR-SCOPE TO TRUE
           END-IF.

      * A hotel without any room has nothing to sweep, so the run of
      * all floors ends at once with zero totals.
       FINISH-EMPTY.
           MOVE ZERO TO WS-ROOMS-DONE CA-SWEEP-CLEANED
                        CA-SWEEP-SERVICE CA-SWEEP-SKIPPED
           PERFORM SHOW-TOTALS
           PERFORM FINISH-SWEEP.

      *---------------------------------------------------------------*
      * The run: one floor per step, one unit of work per floor.
      *---------------------------------------------------------------*

      * Every floor line starts Waiting; then the steps follow without
      * any key press, and BI804I ends the run.
       RUN-SWEEP.
           SET CA-STATE-LOOP TO TRUE
           MOVE WS-FLOOR-COUNT TO SW-ROW-COUNT
           PERFORM VARYING WS-STEP FROM 1 BY 1
                   UNTIL WS-STEP > WS-FLOOR-COUNT
               MOVE WS-FLOOR-NO (WS-STEP) TO SW-FLOOR (WS-STEP)
               MOVE WS-STATE-WAITING TO SW-STATE (WS-STEP)
           END-PERFORM
           MOVE ZERO TO WS-ROOMS-DONE CA-SWEEP-CLEANED
                        CA-SWEEP-SERVICE CA-SWEEP-SKIPPED
           PERFORM SHOW-TOTALS
           PERFORM SEND-PROGRESS
           PERFORM OPEN-SWEEP-ROOMS
           PERFORM FETCH-SWEEP-ROOM
           PERFORM SWEEP-FLOOR
               VARYING WS-STEP FROM 1 BY 1
               UNTIL WS-STEP > WS-FLOOR-COUNT
           PERFORM CLOSE-SWEEP-ROOMS
           PERFORM FINISH-SWEEP
           SET CA-STATE-ENTRY TO TRUE.

      * BR-31 for the rooms of one floor, then BR-32: the floor
      * commits and its line shows the counts. Rooms of a floor that
      * appeared after Enter are passed over.
       SWEEP-FLOOR.
           MOVE WS-FLOOR-NO (WS-STEP) TO CA-FLOOR
           MOVE WS-STATE-RUNNING TO SW-STATE (WS-STEP)
           MOVE SPACES TO WS-MESSAGE
           PERFORM SEND-PROGRESS
           MOVE ZERO TO WS-STEP-ROOMS WS-STEP-CLEANED
                        WS-STEP-SERVICE WS-STEP-SKIPPED
           PERFORM FETCH-SWEEP-ROOM
               UNTIL WS-ROOMS-END OR WS-NEXT-FLOOR >= CA-FLOOR
           PERFORM SWEEP-ROOM
               UNTIL WS-ROOMS-END OR WS-NEXT-FLOOR NOT = CA-FLOOR
           PERFORM COMMIT-FLOOR
           PERFORM END-FLOOR
           PERFORM SEND-PROGRESS.

      * The floor line turns Done with its counts; totals, bar,
      * percent and BI803I follow.
       END-FLOOR.
           MOVE WS-STATE-DONE TO SW-STATE (WS-STEP)
           MOVE WS-STEP-ROOMS TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO SW-ROOMS (WS-STEP)
           MOVE WS-STEP-CLEANED TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO SW-CLEANED (WS-STEP)
           MOVE WS-STEP-SERVICE TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO SW-SERVICE (WS-STEP)
           MOVE WS-STEP-SKIPPED TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO SW-SKIPPED (WS-STEP)
           ADD WS-STEP-ROOMS TO WS-ROOMS-DONE
           ADD WS-STEP-CLEANED TO CA-SWEEP-CLEANED
           ADD WS-STEP-SERVICE TO CA-SWEEP-SERVICE
           ADD WS-STEP-SKIPPED TO CA-SWEEP-SKIPPED
           PERFORM SHOW-TOTALS
           MOVE SPACES TO ED-VALUES
           MOVE CA-FLOOR TO ED-VALUE (1)
           MOVE WS-STEP TO WS-COUNT-EDIT
           MOVE FUNCTION TRIM (WS-COUNT-EDIT) TO ED-VALUE (2)
           MOVE WS-FLOOR-COUNT TO ED-VALUE (3)
           MOVE 'BI803I' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE-VALUES.

      * Totals, and the share of rooms processed: one # per 2 percent,
      * both rounded down and capped at full, since rooms may come
      * and go during the run.
       SHOW-TOTALS.
           MOVE WS-ROOMS-DONE TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO SW-TROOMS
           MOVE CA-SWEEP-CLEANED TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO SW-TCLEANED
           MOVE CA-SWEEP-SERVICE TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO SW-TSERVICE
           MOVE CA-SWEEP-SKIPPED TO WS-COUNT-EDIT
           MOVE WS-COUNT-EDIT TO SW-TSKIPPED
           EVALUATE TRUE
               WHEN WS-ROOMS-IN-SCOPE = ZERO
                   MOVE ZERO TO WS-PERCENT WS-BAR-LENGTH
               WHEN WS-ROOMS-DONE >= WS-ROOMS-IN-SCOPE
                   MOVE 100 TO WS-PERCENT
                   MOVE WS-BAR-SIZE TO WS-BAR-LENGTH
               WHEN OTHER
                   COMPUTE WS-PERCENT =
                       WS-ROOMS-DONE * 100 / WS-ROOMS-IN-SCOPE
                   COMPUTE WS-BAR-LENGTH =
                       WS-ROOMS-DONE * WS-BAR-SIZE / WS-ROOMS-IN-SCOPE
           END-EVALUATE
           PERFORM SHOW-PROGRESS.

       SHOW-PROGRESS.
           MOVE WS-BAR-OPEN TO SW-BAR
           IF WS-BAR-LENGTH > ZERO
               MOVE WS-BAR-DONE (1:WS-BAR-LENGTH)
                 TO SW-BAR (1:WS-BAR-LENGTH)
           END-IF
           MOVE WS-PERCENT TO WS-PERCENT-EDIT
           MOVE SPACES TO SW-PCT
           STRING WS-PERCENT-EDIT DELIMITED BY SIZE
                  '%' DELIMITED BY SIZE
             INTO SW-PCT
           END-STRING.

      * The run is complete even when a room left meanwhile, so the
      * bar ends full; BI804I sums the run up.
       FINISH-SWEEP.
           MOVE 100 TO WS-PERCENT
           MOVE WS-BAR-SIZE TO WS-BAR-LENGTH
           PERFORM SHOW-PROGRESS
           MOVE SPACES TO ED-VALUES
           MOVE WS-ROOMS-DONE TO WS-COUNT-EDIT
           MOVE FUNCTION TRIM (WS-COUNT-EDIT) TO ED-VALUE (1)
           MOVE CA-SWEEP-CLEANED TO WS-COUNT-EDIT
           MOVE FUNCTION TRIM (WS-COUNT-EDIT) TO ED-VALUE (2)
           MOVE CA-SWEEP-SERVICE TO WS-COUNT-EDIT
           MOVE FUNCTION TRIM (WS-COUNT-EDIT) TO ED-VALUE (3)
           MOVE 'BI804I' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE-VALUES.

      * Each room is read again with an update lock, so a check-in or
      * check-out made meanwhile counts (BR-31). A room removed since
      * the fetch is passed over.
       SWEEP-ROOM.
           MOVE WS-NEXT-ROOM TO ROM-NUMBER
           PERFORM LOCK-ROOM
           IF WS-RECORD-FOUND
               ADD 1 TO WS-STEP-ROOMS
               EVALUATE TRUE
                   WHEN ROM-STATUS NOT = 'S'
                       ADD 1 TO WS-STEP-SKIPPED
                   WHEN ROM-OCCUPIED-BY NOT = ZERO AND ROM-HKEEP = 'C'
                       MOVE 'D' TO WS-NEW-HKEEP
                       PERFORM UPDATE-ROOM
                       ADD 1 TO WS-STEP-SERVICE
                   WHEN ROM-OCCUPIED-BY = ZERO AND ROM-HKEEP = 'D'
                       MOVE 'C' TO WS-NEW-HKEEP
                       PERFORM UPDATE-ROOM
                       ADD 1 TO WS-STEP-CLEANED
                   WHEN OTHER
                       CONTINUE
               END-EVALUATE
           END-IF
           PERFORM FETCH-SWEEP-ROOM.

      * The lock taken by LOCK-ROOM makes +100 impossible here, so
      * any SQLCODE but 0 is a failure. The audit record goes into
      * the same unit of work.
       UPDATE-ROOM.
           MOVE ROM-CHANGE-COUNT TO WS-OLD-COUNT
           PERFORM NEXT-COUNT
           EXEC SQL
               UPDATE BIROM SET
                      ROM_HKEEP = :WS-NEW-HKEEP,
                      CHANGE_COUNT = :WS-NEW-COUNT
                WHERE ROM_NUMBER = :ROM-NUMBER
                  AND CHANGE_COUNT = :WS-OLD-COUNT
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'UPDATE-ROOM' TO ER-PARAGRAPH
               MOVE 'UPDATE BIROM' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           PERFORM WRITE-AUDIT.

      * CHANGE-COUNT wraps from 9999999 to 0.
       NEXT-COUNT.
           IF WS-OLD-COUNT = 9999999
               MOVE ZERO TO WS-NEW-COUNT
           ELSE
               COMPUTE WS-NEW-COUNT = WS-OLD-COUNT + 1
           END-IF.

      * One 80-byte record per room the sweep changes. S means sweep.
       WRITE-AUDIT.
           INITIALIZE BIDCAUD
           MOVE WS-BUSINESS-DATE TO AU-BUSINESS-DATE
           MOVE EIBTRNID TO AU-TRANSID
           MOVE WS-FUNCTION TO AU-FUNCTION
           MOVE 'S' TO AU-ACTION
           MOVE 'ROM' TO AU-FILE
           MOVE ROM-NUMBER TO WS-ROOM-EDIT
           MOVE WS-ROOM-EDIT TO AU-KEY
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

      * BR-32: the rooms of the floor and their audit records commit
      * together and release their locks; SWEEP_ROOMS stays open.
       COMMIT-FLOOR.
           EXEC CICS SYNCPOINT
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'COMMIT-FLOOR' TO ER-PARAGRAPH
               MOVE 'SYNCPOINT' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      *---------------------------------------------------------------*
      * Db2 access.
      *---------------------------------------------------------------*

       OPEN-SWEEP-ROOMS.
           EXEC SQL OPEN SWEEP_ROOMS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'OPEN-SWEEP-ROOMS' TO ER-PARAGRAPH
               MOVE 'OPEN SWEEP_ROOMS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           SET WS-ROOMS-MORE TO TRUE.

       FETCH-SWEEP-ROOM.
           EXEC SQL
               FETCH SWEEP_ROOMS
                INTO :WS-NEXT-ROOM, :WS-NEXT-FLOOR
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   CONTINUE
               WHEN +100
                   SET WS-ROOMS-END TO TRUE
               WHEN OTHER
                   MOVE 'FETCH-SWEEP-ROOM' TO ER-PARAGRAPH
                   MOVE 'FETCH SWEEP_ROOMS' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

       CLOSE-SWEEP-ROOMS.
           EXEC SQL CLOSE SWEEP_ROOMS END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'CLOSE-SWEEP-ROOMS' TO ER-PARAGRAPH
               MOVE 'CLOSE SWEEP_ROOMS' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF.

      * The row keeps its update lock until the floor commits.
       LOCK-ROOM.
           EXEC SQL
               SELECT ROM_TYPE, ROM_FLOOR, ROM_STATUS, ROM_HKEEP,
                      ROM_OCCUPIED_BY, CHANGE_COUNT
                 INTO :ROM-TYPE, :ROM-FLOOR, :ROM-STATUS, :ROM-HKEEP,
                      :ROM-OCCUPIED-BY, :ROM-CHANGE-COUNT
                 FROM BIROM
                WHERE ROM_NUMBER = :ROM-NUMBER
                 WITH RS USE AND KEEP UPDATE LOCKS
           END-EXEC
           EVALUATE SQLCODE
               WHEN 0
                   SET WS-RECORD-FOUND TO TRUE
               WHEN +100
                   SET WS-RECORD-GONE TO TRUE
               WHEN OTHER
                   MOVE 'LOCK-ROOM' TO ER-PARAGRAPH
                   MOVE 'SELECT BIROM FOR UPDATE' TO ER-COMMAND
                   PERFORM SQL-FAILURE
           END-EVALUATE.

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
