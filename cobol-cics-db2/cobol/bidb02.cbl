       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDB02.
      *****************************************************************
      * BIDB02: Big Iron Inn batch job BJ02 night audit, variant D.
      *
      * Closes business date D of the control row in three phases:
      * 1  booked reservations arriving on or before D become no-shows
      *    with a NOSH line priced like a late cancellation (BR-17);
      * 2  checked-in reservations get the ROOM line of night D
      *    (BR-19); those departing on or before D are only listed
      *    as overdue;
      * 3  the business date moves to D plus one day and the audit
      *    fields of the control row are cleared.
      * Phases 1 and 2 read their keys in reservation order through a
      * held cursor and update each row through a FOR UPDATE OF cursor
      * with WHERE CURRENT OF. Every COMMIT=nnn
      * processed reservations, the phase and the last reservation
      * number go into the control row in the same commit, so a failed
      * run resumes after its last commit (BR-27). A night already
      * posted is skipped and a no-show is no longer booked, so a
      * resumed run changes nothing twice.
      * Parameters: COMMIT=nnn (1 to 999, default 5) and STOPAFTER=nnn
      * (1 to 999), which stops the job after that many interval
      * commits as a restart test aid.
      * Return codes: 0 done, 12 parameter or environment error, 16
      * STOPAFTER or an unexpected SQLCODE, which rolls back the open
      * interval and shows its details on SYSOUT.
      *****************************************************************
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT OPTIONAL PARM-FILE ASSIGN TO BIPARM
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-PARM-STATUS.
           SELECT LOG-FILE ASSIGN TO JOBLOG
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-LOG-STATUS.
           SELECT REPORT-FILE ASSIGN TO AUDRPT
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-RPT-STATUS.
       DATA DIVISION.
       FILE SECTION.
       FD  PARM-FILE RECORDING MODE F.
       01  PARM-RECORD                 PIC X(80).
       FD  LOG-FILE RECORDING MODE F.
       01  LOG-RECORD                  PIC X(100).
       FD  REPORT-FILE RECORDING MODE F.
       01  REPORT-RECORD               PIC X(80).
       WORKING-STORAGE SECTION.
       01  WS-STATUS-CODES.
           05  WS-PARM-STATUS          PIC XX.
           05  WS-LOG-STATUS           PIC XX.
           05  WS-RPT-STATUS           PIC XX.
       01  WS-FLAGS.
           05  WS-STOP-FLAG            PIC X         VALUE 'N'.
               88  WS-STOPPED                  VALUE 'Y'.
           05  WS-ROW-FLAG             PIC X.
               88  WS-ROW-FOUND                VALUE 'Y'.
               88  WS-NO-MORE-ROWS             VALUE 'N'.
           05  WS-COMMIT-FLAG          PIC X         VALUE 'N'.
               88  WS-COMMIT-GIVEN             VALUE 'Y'.
           05  WS-STOPAFTER-FLAG       PIC X         VALUE 'N'.
               88  WS-STOPAFTER-GIVEN          VALUE 'Y'.
           05  WS-FINISHED-FLAG        PIC X         VALUE 'N'.
               88  WS-FINISHED                 VALUE 'Y'.
           05  WS-FAILED-FLAG          PIC X         VALUE 'N'.
               88  WS-FAILED                   VALUE 'Y'.
           05  WS-LOCK-FLAG            PIC X.
               88  WS-ROW-LOCKED               VALUE 'Y'.
           05  WS-POSTED-FLAG          PIC X.
               88  WS-POSTED                   VALUE 'Y'.
       01  WS-RC                       PIC 9(2)      VALUE ZERO.
       01  WS-PRICER                   PIC X(8)      VALUE 'BIDR01'.
      * The parameter record and its items.
       01  WS-PARM-WORK.
           05  WS-PARM-TEXT            PIC X(80).
           05  WS-PARM-INNER           PIC X(80).
           05  WS-PARM-LEN             PIC 9(3).
           05  WS-PARM-PTR             PIC 9(3).
           05  WS-EQUALS               PIC 9(3).
           05  WS-ITEM                 PIC X(80).
           05  WS-KEYWORD              PIC X(20).
           05  WS-KEY-VALUE            PIC X(20).
           05  WS-VALUE-LEN            PIC 9(3).
           05  WS-VALUE-DIGITS         PIC X(3)      JUSTIFIED RIGHT.
           05  WS-VALUE-NUMBER REDEFINES WS-VALUE-DIGITS
                                       PIC 9(3).
           05  WS-VALUE-OK-FLAG        PIC X.
               88  WS-VALUE-OK                 VALUE 'Y'.
      * Run settings and restart state.
       01  WS-RUN.
           05  WS-COMMIT-SIZE          PIC 9(3)      VALUE 5.
           05  WS-STOP-AFTER           PIC 9(3)      VALUE ZERO.
           05  WS-COMMITS              PIC 9(5)      VALUE ZERO.
           05  WS-OPEN-COUNT           PIC 9(3)      VALUE ZERO.
           05  WS-START-PHASE          PIC 9.
           05  WS-PHASE                PIC 9.
           05  WS-LAST-KEY             PIC S9(7)     COMP-3.
      * Host variables of the cursors: business date D as a column,
      * the restart key and the key of the row being processed.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  WS-BUS-ISO                  PIC X(10).
       01  WS-START-KEY                PIC S9(7)     COMP-3.
       01  WS-ROW-KEY                  PIC S9(7)     COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
      * Business date D and the next date as numbers.
       01  WS-DATES.
           05  WS-BUS-DATE             PIC 9(8).
           05  WS-NEXT-DATE            PIC 9(8).
           05  WS-NEXT-ISO             PIC X(10).
           05  WS-DATE-WORK            PIC 9(8).
       01  WS-CHARGES.
           05  WS-NOSH-DESC            PIC X(30).
           05  WS-NOSH-TAXRATE         PIC S9(2)V99  COMP-3.
           05  WS-ROOM-TAXRATE         PIC S9(2)V99  COMP-3.
       01  WS-ROOM-NO                  PIC 9(3).
      * Report totals of this run.
       01  WS-TOTALS.
           05  WS-NOSHOW-COUNT         PIC 9(5)      VALUE ZERO.
           05  WS-NIGHT-COUNT          PIC 9(5)      VALUE ZERO.
           05  WS-OVERDUE-COUNT        PIC 9(5)      VALUE ZERO.
           05  WS-TOTAL-NET            PIC S9(9)V99  COMP-3
                                                     VALUE ZERO.
           05  WS-TOTAL-TAX            PIC S9(9)V99  COMP-3
                                                     VALUE ZERO.
       01  WS-EDIT-WORK.
           05  WS-NUMBER-EDITED        PIC Z(6)9.
           05  WS-LEADING              PIC 9(3).
           05  WS-NUMBER-TEXT          PIC X(20).
           05  WS-RESNO-TEXT           PIC 9(7).
       01  WS-PAGING.
           05  WS-PAGE-NO              PIC 9(3)      VALUE ZERO.
           05  WS-LINE-NO              PIC 9(3)      VALUE 99.
           05  WS-PAGE-LINES           PIC 9(3)      VALUE 60.
      * Report lines: 80 print positions, carriage control added by
      * the WRITE ... ADVANCING statements.
       01  RL-HEADING.
           05  FILLER                  PIC X(20)     VALUE
               'BJ02  BIG IRON INN  '.
           05  FILLER                  PIC X(27)     VALUE
               'NIGHT AUDIT'.
           05  FILLER                  PIC X(14)     VALUE
               'Business date '.
           05  RL-H-DATE               PIC X(10).
           05  FILLER                  PIC X(6)      VALUE '  Page'.
           05  RL-H-PAGE               PIC ZZ9.
       01  RL-COLUMNS.
           05  FILLER                  PIC X(20)     VALUE
               'Action      Res no  '.
           05  FILLER                  PIC X(26)     VALUE 'Guest'.
           05  FILLER                  PIC X(23)     VALUE
               'Room Code        Amount'.
           05  FILLER                  PIC X(11)     VALUE
               '        Tax'.
       01  RL-DETAIL.
           05  RL-D-ACTION             PIC X(11).
           05  FILLER                  PIC X.
           05  RL-D-RESNO              PIC 9(7).
           05  FILLER                  PIC X.
           05  RL-D-GUEST              PIC X(26).
           05  FILLER                  PIC X.
           05  RL-D-ROOM               PIC X(3).
           05  FILLER                  PIC X.
           05  RL-D-TAIL.
               10  RL-D-CODE           PIC X(4).
               10  FILLER              PIC X(3).
               10  RL-D-AMOUNT         PIC -(7)9.99.
               10  RL-D-TAX            PIC -(7)9.99.
           05  RL-D-OVERDUE REDEFINES RL-D-TAIL.
               10  FILLER              PIC X(10).
               10  RL-D-DEPART         PIC X(10).
               10  FILLER              PIC X(9).
       01  RL-TOTALS.
           05  FILLER                  PIC X(8)      VALUE 'No-shows'.
           05  RL-T-NOSHOWS            PIC Z(3)9.
           05  FILLER                  PIC X(14)     VALUE
               '   Room nights'.
           05  RL-T-NIGHTS             PIC Z(3)9.
           05  FILLER                  PIC X(10)     VALUE
               '   Overdue'.
           05  RL-T-OVERDUE            PIC Z(3)9.
           05  FILLER                  PIC X(6)      VALUE '   Net'.
           05  RL-T-NET                PIC -(7)9.99.
           05  FILLER                  PIC X(6)      VALUE '   Tax'.
           05  RL-T-TAX                PIC -(7)9.99.
       01  RL-NEW-DATE.
           05  FILLER                  PIC X(18)     VALUE
               'New business date '.
           05  RL-N-DATE               PIC X(10).
       01  WS-SQL-DETAIL.
           05  FILLER                  PIC X(8)      VALUE 'SQLCODE '.
           05  WS-SQLCODE-SHOWN        PIC -(9)9.
           05  FILLER                  PIC X(4)      VALUE ' AT '.
           05  WS-SQL-WHERE            PIC X(30).
           EXEC SQL INCLUDE SQLCA END-EXEC.
       COPY BIDCCTL.
       COPY BIDCGST.
       COPY BIDCRSV.
       COPY BIDCFOL.
       COPY BIDCCHG.
       COPY BIDCPRIC.
       COPY BIDCEDIT.
      * Db2 13 for z/OS makes a cursor with ORDER BY read-only unless
      * it is SENSITIVE STATIC scrollable (SQLCODE -126). So each phase
      * reads its keys in reservation order through a held read-only
      * cursor, which keeps its position across the interval commits,
      * and locks and updates each row through a single-row cursor
      * without ORDER BY, closed before the next commit.
      * Phase 1: booked reservations due on or before D, after the
      * restart key.
           EXEC SQL DECLARE NOSHKEY CURSOR WITH HOLD FOR
               SELECT RSV_NUMBER
                 FROM BIRSV
                WHERE RSV_STATUS = 'B'
                  AND RSV_ARRIVAL <= :WS-BUS-ISO
                  AND RSV_NUMBER > :WS-START-KEY
                ORDER BY RSV_NUMBER
                  FOR FETCH ONLY
           END-EXEC.
           EXEC SQL DECLARE NOSHROW CURSOR FOR
               SELECT RSV_GUEST, RSV_ARRIVAL, RSV_RATE, RSV_DISC,
                      RSV_NEXT_SEQ, CHANGE_COUNT
                 FROM BIRSV
                WHERE RSV_NUMBER = :WS-ROW-KEY
                  AND RSV_STATUS = 'B'
                  FOR UPDATE OF RSV_STATUS, RSV_NEXT_SEQ, CHANGE_COUNT
           END-EXEC.
      * Phase 2: checked-in reservations after the restart key.
           EXEC SQL DECLARE NIGHTKEY CURSOR WITH HOLD FOR
               SELECT RSV_NUMBER
                 FROM BIRSV
                WHERE RSV_STATUS = 'I'
                  AND RSV_NUMBER > :WS-START-KEY
                ORDER BY RSV_NUMBER
                  FOR FETCH ONLY
           END-EXEC.
           EXEC SQL DECLARE NIGHTROW CURSOR FOR
               SELECT RSV_GUEST, RSV_DEPART, RSV_ROOM, RSV_RATE,
                      RSV_DISC, RSV_POSTED_THRU, RSV_NEXT_SEQ,
                      CHANGE_COUNT
                 FROM BIRSV
                WHERE RSV_NUMBER = :WS-ROW-KEY
                  AND RSV_STATUS = 'I'
                  FOR UPDATE OF RSV_POSTED_THRU, RSV_NEXT_SEQ,
                                CHANGE_COUNT
           END-EXEC.
       PROCEDURE DIVISION.
       MAIN-LINE.
           OPEN OUTPUT LOG-FILE
           IF WS-LOG-STATUS NOT = '00'
               DISPLAY 'BIDB02 CANNOT OPEN JOBLOG, STATUS '
                   WS-LOG-STATUS
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           PERFORM CHECK-PARAMETER
           IF NOT WS-STOPPED
               PERFORM READ-CONTROL
           END-IF
           IF NOT WS-STOPPED
               PERFORM READ-CHARGE-CODES
           END-IF
           IF NOT WS-STOPPED
               OPEN OUTPUT REPORT-FILE
               IF WS-RPT-STATUS NOT = '00'
                   DISPLAY 'BIDB02 CANNOT OPEN AUDRPT, STATUS '
                       WS-RPT-STATUS
                   MOVE 12 TO WS-RC
                   SET WS-STOPPED TO TRUE
               END-IF
           END-IF
           IF NOT WS-STOPPED
               MOVE SPACES TO RL-DETAIL
               PERFORM START-OR-RESUME
               IF NOT WS-STOPPED AND WS-START-PHASE < 2
                   PERFORM MARK-NO-SHOWS
               END-IF
               IF NOT WS-STOPPED
                   IF WS-START-PHASE < 2
                       MOVE ZERO TO WS-START-KEY
                   END-IF
                   PERFORM POST-ROOM-NIGHTS
               END-IF
               IF NOT WS-STOPPED
                   PERFORM ADVANCE-BUSINESS-DATE
               END-IF
               IF NOT WS-FAILED
                   PERFORM PRINT-TOTALS
               END-IF
               CLOSE REPORT-FILE
           END-IF
           CLOSE LOG-FILE
           MOVE WS-RC TO RETURN-CODE
           STOP RUN.

      *---------------------------------------------------------------*
      * Parameter, control row and charge codes.
      *---------------------------------------------------------------*
      * Reads at most one record of KEYWORD=value items separated by
      * commas. Apostrophes around the whole record are dropped, since
      * JCL keeps them when it substitutes a quoted PARM value.
       CHECK-PARAMETER.
           MOVE SPACES TO WS-PARM-TEXT
           OPEN INPUT PARM-FILE
           IF WS-PARM-STATUS = '00' OR '05'
               READ PARM-FILE INTO WS-PARM-TEXT
                   AT END MOVE SPACES TO WS-PARM-TEXT
               END-READ
               CLOSE PARM-FILE
           END-IF
           PERFORM MEASURE-PARAMETER
           IF WS-PARM-LEN > 1 AND WS-PARM-TEXT (1:1) = "'"
                              AND WS-PARM-TEXT (WS-PARM-LEN:1) = "'"
               MOVE SPACES TO WS-PARM-INNER
               IF WS-PARM-LEN > 2
                   MOVE WS-PARM-TEXT (2:WS-PARM-LEN - 2)
                       TO WS-PARM-INNER
               END-IF
               MOVE WS-PARM-INNER TO WS-PARM-TEXT
               PERFORM MEASURE-PARAMETER
           END-IF
           MOVE 1 TO WS-PARM-PTR
           PERFORM UNTIL WS-PARM-PTR > WS-PARM-LEN OR WS-STOPPED
               MOVE SPACES TO WS-ITEM
               UNSTRING WS-PARM-TEXT (1:WS-PARM-LEN) DELIMITED BY ','
                   INTO WS-ITEM
                   WITH POINTER WS-PARM-PTR
               END-UNSTRING
               PERFORM CHECK-PARAMETER-ITEM
           END-PERFORM.

       MEASURE-PARAMETER.
           IF WS-PARM-TEXT = SPACES
               MOVE ZERO TO WS-PARM-LEN
           ELSE
               COMPUTE WS-PARM-LEN = FUNCTION LENGTH
                   (FUNCTION TRIM (WS-PARM-TEXT TRAILING))
           END-IF.

      * COMMIT and STOPAFTER, each at most once, with 1 to 3 digits
      * worth 1 to 999. An item needs exactly one equal sign.
       CHECK-PARAMETER-ITEM.
           MOVE SPACES TO WS-KEYWORD WS-KEY-VALUE
           MOVE ZERO TO WS-EQUALS
           INSPECT WS-ITEM TALLYING WS-EQUALS FOR ALL '='
           UNSTRING WS-ITEM DELIMITED BY '='
               INTO WS-KEYWORD WS-KEY-VALUE
           END-UNSTRING
           PERFORM CHECK-COUNT-VALUE
           IF WS-EQUALS NOT = 1
               MOVE 'N' TO WS-VALUE-OK-FLAG
           END-IF
           EVALUATE WS-KEYWORD
               WHEN 'COMMIT'
                   IF WS-VALUE-OK AND NOT WS-COMMIT-GIVEN
                       MOVE WS-VALUE-NUMBER TO WS-COMMIT-SIZE
                       SET WS-COMMIT-GIVEN TO TRUE
                   ELSE
                       PERFORM REJECT-PARAMETER-ITEM
                   END-IF
               WHEN 'STOPAFTER'
                   IF WS-VALUE-OK AND NOT WS-STOPAFTER-GIVEN
                       MOVE WS-VALUE-NUMBER TO WS-STOP-AFTER
                       SET WS-STOPAFTER-GIVEN TO TRUE
                   ELSE
                       PERFORM REJECT-PARAMETER-ITEM
                   END-IF
               WHEN OTHER
                   PERFORM REJECT-PARAMETER-ITEM
           END-EVALUATE.

       CHECK-COUNT-VALUE.
           MOVE 'N' TO WS-VALUE-OK-FLAG
           MOVE ZERO TO WS-VALUE-LEN
           IF WS-KEY-VALUE NOT = SPACES
               COMPUTE WS-VALUE-LEN = FUNCTION LENGTH
                   (FUNCTION TRIM (WS-KEY-VALUE TRAILING))
           END-IF
           IF WS-VALUE-LEN > 0 AND WS-VALUE-LEN < 4
               IF WS-KEY-VALUE (1:WS-VALUE-LEN) IS NUMERIC
                   MOVE ZEROS TO WS-VALUE-DIGITS
                   MOVE WS-KEY-VALUE (1:WS-VALUE-LEN)
                       TO WS-VALUE-DIGITS
                   INSPECT WS-VALUE-DIGITS REPLACING LEADING SPACE
                       BY ZERO
                   IF WS-VALUE-NUMBER > ZERO
                       SET WS-VALUE-OK TO TRUE
                   END-IF
               END-IF
           END-IF.

       REJECT-PARAMETER-ITEM.
           MOVE 'BI909E' TO ED-MSG-ID
           MOVE SPACES TO ED-VALUES
           MOVE WS-ITEM TO ED-VALUE (1)
           PERFORM WRITE-MESSAGE
           MOVE 12 TO WS-RC
           SET WS-STOPPED TO TRUE.

      * The control row gives D and the restart state; a missing row
      * or date is an environment error.
       READ-CONTROL.
           MOVE 'SELECT BICTL' TO WS-SQL-WHERE
           EXEC SQL SELECT CTL_BUS_DATE, CTL_AUDIT_STATE,
                           CTL_AUDIT_PHASE, CTL_AUDIT_LASTKEY,
                           CHANGE_COUNT
                      INTO :CTL-BUS-DATE :CTL-BUS-DATE-NI,
                           :CTL-AUDIT-STATE, :CTL-AUDIT-PHASE,
                           :CTL-AUDIT-LASTKEY, :CTL-CHANGE-COUNT
                      FROM BICTL
                     WHERE CTL_KEY = 1
           END-EXEC
           EVALUATE TRUE
               WHEN SQLCODE = 100
                   PERFORM STORE-NOT-READY
               WHEN SQLCODE NOT = ZERO
                   PERFORM SQL-FAILED
               WHEN CTL-BUS-DATE-NI < ZERO
                   PERFORM STORE-NOT-READY
               WHEN OTHER
                   MOVE CTL-BUS-DATE TO WS-BUS-ISO
                   MOVE WS-BUS-ISO TO ED-DATE-TEXT
                   SET ED-DATE-TO-NUMBER TO TRUE
                   CALL 'BIDR02' USING BIDCEDIT
                   MOVE ED-DATE TO WS-BUS-DATE
           END-EVALUATE.

      * The NOSH description and the tax percents of NOSH and ROOM.
       READ-CHARGE-CODES.
           MOVE 'SELECT BICHG NOSH' TO WS-SQL-WHERE
           EXEC SQL SELECT CHG_DESC, CHG_TAXRATE
                      INTO :CHG-DESC, :CHG-TAXRATE
                      FROM BICHG
                     WHERE CHG_CODE = 'NOSH'
           END-EXEC
           PERFORM CHECK-CHARGE-CODE
           MOVE CHG-DESC TO WS-NOSH-DESC
           MOVE CHG-TAXRATE TO WS-NOSH-TAXRATE
           IF NOT WS-STOPPED
               MOVE 'SELECT BICHG ROOM' TO WS-SQL-WHERE
               EXEC SQL SELECT CHG_TAXRATE
                          INTO :CHG-TAXRATE
                          FROM BICHG
                         WHERE CHG_CODE = 'ROOM'
               END-EXEC
               PERFORM CHECK-CHARGE-CODE
               MOVE CHG-TAXRATE TO WS-ROOM-TAXRATE
           END-IF.

       CHECK-CHARGE-CODE.
           EVALUATE SQLCODE
               WHEN ZERO
                   CONTINUE
               WHEN 100
                   PERFORM STORE-NOT-READY
               WHEN OTHER
                   PERFORM SQL-FAILED
           END-EVALUATE.

       STORE-NOT-READY.
           DISPLAY 'BIDB02 THE STORE LACKS ' WS-SQL-WHERE
           MOVE 12 TO WS-RC
           SET WS-STOPPED TO TRUE.

      *---------------------------------------------------------------*
      * Audit phases.
      *---------------------------------------------------------------*
      * A blank audit state starts a run and commits state R, phase 1
      * and last key zero; state R resumes after the saved phase and
      * last key.
       START-OR-RESUME.
           IF CTL-AUDIT-STATE = 'R'
               MOVE CTL-AUDIT-PHASE TO WS-START-PHASE
               IF WS-START-PHASE = ZERO
                   MOVE 1 TO WS-START-PHASE
               END-IF
               MOVE CTL-AUDIT-LASTKEY TO WS-START-KEY
               MOVE 'BI905I' TO ED-MSG-ID
               MOVE SPACES TO ED-VALUES
               MOVE WS-START-PHASE TO ED-VALUE (1)
               MOVE CTL-AUDIT-LASTKEY TO WS-RESNO-TEXT
               MOVE WS-RESNO-TEXT TO ED-VALUE (2)
               PERFORM WRITE-MESSAGE
           ELSE
               MOVE 1 TO WS-START-PHASE
               MOVE ZERO TO WS-START-KEY
               MOVE 'R' TO CTL-AUDIT-STATE
               MOVE 1 TO WS-PHASE
               MOVE ZERO TO WS-LAST-KEY
               PERFORM SAVE-CONTROL
               IF NOT WS-STOPPED
                   MOVE 'BI904I' TO ED-MSG-ID
                   MOVE SPACES TO ED-VALUES
                   MOVE WS-BUS-ISO TO ED-VALUE (1)
                   PERFORM WRITE-MESSAGE
               END-IF
           END-IF.

      * Phase 1 (BR-17): each due booking becomes a no-show with a NOSH
      * line priced like the late cancellation fee of BR-16.
       MARK-NO-SHOWS.
           MOVE 1 TO WS-PHASE
           MOVE 'OPEN NOSHKEY' TO WS-SQL-WHERE
           EXEC SQL OPEN NOSHKEY END-EXEC
           PERFORM CHECK-SQL
           IF NOT WS-STOPPED
               PERFORM FETCH-NO-SHOW-KEY
           END-IF
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               PERFORM MARK-ONE-NO-SHOW
               IF NOT WS-STOPPED
                   PERFORM FETCH-NO-SHOW-KEY
               END-IF
           END-PERFORM
           IF NOT WS-STOPPED AND WS-OPEN-COUNT > ZERO
               PERFORM END-INTERVAL
           END-IF
           IF NOT WS-FAILED
               EXEC SQL CLOSE NOSHKEY END-EXEC
           END-IF.

       FETCH-NO-SHOW-KEY.
           MOVE 'FETCH NOSHKEY' TO WS-SQL-WHERE
           EXEC SQL FETCH NOSHKEY INTO :WS-ROW-KEY END-EXEC
           PERFORM CHECK-FETCH.

      * Locks the row of the key through the single-row cursor NOSHROW,
      * updates it there, and closes the cursor before any commit. A
      * row no longer booked is skipped.
       MARK-ONE-NO-SHOW.
           MOVE 'N' TO WS-POSTED-FLAG
           MOVE WS-ROW-KEY TO RSV-NUMBER
           MOVE 'OPEN NOSHROW' TO WS-SQL-WHERE
           EXEC SQL OPEN NOSHROW END-EXEC
           PERFORM CHECK-SQL
           IF NOT WS-STOPPED
               MOVE 'FETCH NOSHROW' TO WS-SQL-WHERE
               EXEC SQL FETCH NOSHROW
                   INTO :RSV-GUEST, :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                        :RSV-RATE, :RSV-DISC, :RSV-NEXT-SEQ,
                        :RSV-CHANGE-COUNT
               END-EXEC
               PERFORM CHECK-ROW-FETCH
           END-IF
           IF NOT WS-STOPPED AND WS-ROW-LOCKED
               PERFORM POST-NO-SHOW
           END-IF
           IF NOT WS-FAILED
               EXEC SQL CLOSE NOSHROW END-EXEC
           END-IF
           IF NOT WS-STOPPED AND WS-POSTED
               ADD 1 TO WS-NOSHOW-COUNT
               MOVE 'No-show' TO RL-D-ACTION
               MOVE SPACES TO RL-D-ROOM
               PERFORM PRINT-POSTED-LINE
               PERFORM COUNT-PROCESSED
           END-IF.

       POST-NO-SHOW.
           MOVE RSV-ARRIVAL TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           CALL 'BIDR02' USING BIDCEDIT
           MOVE ED-DATE TO PR-FROM
           MOVE WS-NOSH-TAXRATE TO PR-TAXRATE
           PERFORM PRICE-NIGHT
           IF NOT WS-STOPPED
               MOVE WS-BUS-ISO TO FOL-DATE
               MOVE 'NOSH' TO FOL-CODE
               MOVE WS-NOSH-DESC TO FOL-DESC
               PERFORM INSERT-FOLIO-LINE
           END-IF
           IF NOT WS-STOPPED
               PERFORM NEXT-RESERVATION-COUNT
               MOVE 'UPDATE NOSHROW' TO WS-SQL-WHERE
               EXEC SQL UPDATE BIRSV
                           SET RSV_STATUS = 'N',
                               RSV_NEXT_SEQ = :RSV-NEXT-SEQ,
                               CHANGE_COUNT = :RSV-CHANGE-COUNT
                         WHERE CURRENT OF NOSHROW
               END-EXEC
               PERFORM CHECK-SQL
           END-IF
           IF NOT WS-STOPPED
               SET WS-POSTED TO TRUE
           END-IF.

      * Phase 2 (BR-19): night D for every checked-in stay departing
      * after D and not yet posted through D; a stay departing on or
      * before D is listed as overdue and left unchanged.
       POST-ROOM-NIGHTS.
           MOVE 2 TO WS-PHASE
           MOVE 'OPEN NIGHTKEY' TO WS-SQL-WHERE
           EXEC SQL OPEN NIGHTKEY END-EXEC
           PERFORM CHECK-SQL
           IF NOT WS-STOPPED
               PERFORM FETCH-STAY-KEY
           END-IF
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               PERFORM POST-ONE-STAY
               IF NOT WS-STOPPED
                   PERFORM FETCH-STAY-KEY
               END-IF
           END-PERFORM
           IF NOT WS-STOPPED AND WS-OPEN-COUNT > ZERO
               PERFORM END-INTERVAL
           END-IF
           IF NOT WS-FAILED
               EXEC SQL CLOSE NIGHTKEY END-EXEC
           END-IF.

       FETCH-STAY-KEY.
           MOVE 'FETCH NIGHTKEY' TO WS-SQL-WHERE
           EXEC SQL FETCH NIGHTKEY INTO :WS-ROW-KEY END-EXEC
           PERFORM CHECK-FETCH.

      * Locks the row of the key through the single-row cursor
      * NIGHTROW and closes the cursor before any commit. A row no
      * longer checked in is skipped.
       POST-ONE-STAY.
           MOVE 'N' TO WS-POSTED-FLAG
           MOVE WS-ROW-KEY TO RSV-NUMBER
           MOVE 'OPEN NIGHTROW' TO WS-SQL-WHERE
           EXEC SQL OPEN NIGHTROW END-EXEC
           PERFORM CHECK-SQL
           IF NOT WS-STOPPED
               MOVE 'FETCH NIGHTROW' TO WS-SQL-WHERE
               EXEC SQL FETCH NIGHTROW
                   INTO :RSV-GUEST, :RSV-DEPART :RSV-DEPART-NI,
                        :RSV-ROOM, :RSV-RATE, :RSV-DISC,
                        :RSV-POSTED-THRU :RSV-POSTED-THRU-NI,
                        :RSV-NEXT-SEQ, :RSV-CHANGE-COUNT
               END-EXEC
               PERFORM CHECK-ROW-FETCH
           END-IF
           IF NOT WS-STOPPED AND WS-ROW-LOCKED
               PERFORM CHECK-ONE-STAY
           END-IF
           IF NOT WS-FAILED
               EXEC SQL CLOSE NIGHTROW END-EXEC
           END-IF
           IF NOT WS-STOPPED AND WS-POSTED
               ADD 1 TO WS-NIGHT-COUNT
               MOVE 'Room night' TO RL-D-ACTION
               MOVE WS-ROOM-NO TO RL-D-ROOM
               PERFORM PRINT-POSTED-LINE
               PERFORM COUNT-PROCESSED
           END-IF.

       CHECK-ONE-STAY.
           MOVE RSV-ROOM TO WS-ROOM-NO
           MOVE RSV-DEPART TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           CALL 'BIDR02' USING BIDCEDIT
           MOVE ED-DATE TO WS-DATE-WORK
           IF WS-DATE-WORK NOT > WS-BUS-DATE
               PERFORM LIST-OVERDUE
           ELSE
               MOVE ZERO TO WS-DATE-WORK
               IF RSV-POSTED-THRU-NI NOT < ZERO
                   MOVE RSV-POSTED-THRU TO ED-DATE-TEXT
                   SET ED-DATE-TO-NUMBER TO TRUE
                   CALL 'BIDR02' USING BIDCEDIT
                   MOVE ED-DATE TO WS-DATE-WORK
               END-IF
               IF WS-DATE-WORK < WS-BUS-DATE
                   PERFORM POST-NIGHT
               END-IF
           END-IF.

       LIST-OVERDUE.
           ADD 1 TO WS-OVERDUE-COUNT
           PERFORM READ-GUEST-NAME
           IF NOT WS-STOPPED
               MOVE SPACES TO RL-DETAIL
               MOVE 'Overdue' TO RL-D-ACTION
               MOVE RSV-NUMBER TO RL-D-RESNO
               MOVE WS-ROOM-NO TO RL-D-ROOM
               MOVE 'Departure' TO RL-D-OVERDUE (1:9)
               MOVE RSV-DEPART TO RL-D-DEPART
               PERFORM PRINT-DETAIL
           END-IF.

       POST-NIGHT.
           MOVE WS-BUS-DATE TO PR-FROM
           MOVE WS-ROOM-TAXRATE TO PR-TAXRATE
           PERFORM PRICE-NIGHT
           IF NOT WS-STOPPED
               MOVE WS-BUS-ISO TO FOL-DATE
               MOVE 'ROOM' TO FOL-CODE
               MOVE SPACES TO FOL-DESC
               STRING 'Room ' WS-ROOM-NO ' night ' WS-BUS-ISO
                   DELIMITED BY SIZE INTO FOL-DESC
               END-STRING
               PERFORM INSERT-FOLIO-LINE
           END-IF
           IF NOT WS-STOPPED
               PERFORM NEXT-RESERVATION-COUNT
               MOVE WS-BUS-ISO TO RSV-POSTED-THRU
               MOVE 'UPDATE NIGHTROW' TO WS-SQL-WHERE
               EXEC SQL UPDATE BIRSV
                           SET RSV_POSTED_THRU = :RSV-POSTED-THRU,
                               RSV_NEXT_SEQ = :RSV-NEXT-SEQ,
                               CHANGE_COUNT = :RSV-CHANGE-COUNT
                         WHERE CURRENT OF NIGHTROW
               END-EXEC
               PERFORM CHECK-SQL
           END-IF
           IF NOT WS-STOPPED
               SET WS-POSTED TO TRUE
           END-IF.

      * Phase 3: D plus one day becomes the business date and the
      * audit fields are cleared, in one commit.
       ADVANCE-BUSINESS-DATE.
           COMPUTE WS-NEXT-DATE = FUNCTION DATE-OF-INTEGER
               (FUNCTION INTEGER-OF-DATE (WS-BUS-DATE) + 1)
           MOVE WS-NEXT-DATE TO ED-DATE
           SET ED-DATE-FROM-NUMBER TO TRUE
           CALL 'BIDR02' USING BIDCEDIT
           MOVE ED-DATE-TEXT TO WS-NEXT-ISO
           MOVE WS-NEXT-ISO TO CTL-BUS-DATE
           MOVE SPACE TO CTL-AUDIT-STATE
           MOVE ZERO TO WS-PHASE WS-LAST-KEY
           PERFORM SAVE-CONTROL
           IF NOT WS-STOPPED
               SET WS-FINISHED TO TRUE
               MOVE 'BI907I' TO ED-MSG-ID
               MOVE SPACES TO ED-VALUES
               MOVE WS-NEXT-ISO TO ED-VALUE (1)
               PERFORM WRITE-MESSAGE
           END-IF.

      *---------------------------------------------------------------*
      * Units of work.
      *---------------------------------------------------------------*
       COUNT-PROCESSED.
           ADD 1 TO WS-OPEN-COUNT
           MOVE RSV-NUMBER TO WS-LAST-KEY
           IF WS-OPEN-COUNT NOT < WS-COMMIT-SIZE
               PERFORM END-INTERVAL
           END-IF.

      * An interval commit saves the phase and last key with the
      * updates of the interval; STOPAFTER counts only these commits.
       END-INTERVAL.
           PERFORM SAVE-CONTROL
           IF NOT WS-STOPPED
               MOVE ZERO TO WS-OPEN-COUNT
               ADD 1 TO WS-COMMITS
               IF WS-STOP-AFTER > ZERO
                  AND WS-COMMITS NOT < WS-STOP-AFTER
                   MOVE 'BI908S' TO ED-MSG-ID
                   MOVE SPACES TO ED-VALUES
                   MOVE WS-COMMITS TO WS-NUMBER-EDITED
                   PERFORM EDIT-NUMBER
                   MOVE WS-NUMBER-TEXT TO ED-VALUE (1)
                   PERFORM WRITE-MESSAGE
                   MOVE 16 TO WS-RC
                   SET WS-STOPPED TO TRUE
               END-IF
           END-IF.

      * Writes the audit fields, the business date and the next change
      * count of the control row, then commits the unit of work.
       SAVE-CONTROL.
           MOVE WS-PHASE TO CTL-AUDIT-PHASE
           MOVE WS-LAST-KEY TO CTL-AUDIT-LASTKEY
           IF CTL-CHANGE-COUNT = 9999999
               MOVE ZERO TO CTL-CHANGE-COUNT
           ELSE
               ADD 1 TO CTL-CHANGE-COUNT
           END-IF
           MOVE 'UPDATE BICTL' TO WS-SQL-WHERE
           EXEC SQL UPDATE BICTL
                       SET CTL_BUS_DATE = :CTL-BUS-DATE,
                           CTL_AUDIT_STATE = :CTL-AUDIT-STATE,
                           CTL_AUDIT_PHASE = :CTL-AUDIT-PHASE,
                           CTL_AUDIT_LASTKEY = :CTL-AUDIT-LASTKEY,
                           CHANGE_COUNT = :CTL-CHANGE-COUNT
                     WHERE CTL_KEY = 1
           END-EXEC
           PERFORM CHECK-SQL
           IF NOT WS-STOPPED
               MOVE 'COMMIT' TO WS-SQL-WHERE
               EXEC SQL COMMIT END-EXEC
               PERFORM CHECK-SQL
           END-IF.

      * Prices night PR-FROM of the fetched reservation through R01,
      * called dynamically so a pricing change needs no relink.
       PRICE-NIGHT.
           SET PR-PRICE-NIGHT TO TRUE
           MOVE RSV-RATE TO PR-RATE
           MOVE RSV-DISC TO PR-DISC
           MOVE ZERO TO PR-TO
           CALL WS-PRICER USING BIDCPRIC
           IF NOT PR-RC-OK
               MOVE RSV-NUMBER TO WS-RESNO-TEXT
               DISPLAY 'BIDB02 R01 REJECTED RESERVATION '
                   WS-RESNO-TEXT
               EXEC SQL ROLLBACK END-EXEC
               MOVE 16 TO WS-RC
               SET WS-FAILED TO TRUE
               SET WS-STOPPED TO TRUE
           END-IF.

      * The next folio line of the fetched reservation, FOL-DATE,
      * FOL-CODE and FOL-DESC set by the caller.
       INSERT-FOLIO-LINE.
           MOVE RSV-NUMBER TO FOL-RESNO
           MOVE RSV-NEXT-SEQ TO FOL-SEQ
           MOVE ZERO TO FOL-DATE-NI FOL-CHANGE-COUNT
           MOVE PR-NET TO FOL-AMOUNT
           MOVE PR-TAX TO FOL-TAX
           MOVE 'INSERT BIFOL' TO WS-SQL-WHERE
           EXEC SQL INSERT INTO BIFOL
               (FOL_RESNO, FOL_SEQ, FOL_DATE, FOL_CODE, FOL_DESC,
                FOL_AMOUNT, FOL_TAX, CHANGE_COUNT)
               VALUES (:FOL-RESNO, :FOL-SEQ, :FOL-DATE :FOL-DATE-NI,
                :FOL-CODE, :FOL-DESC, :FOL-AMOUNT, :FOL-TAX,
                :FOL-CHANGE-COUNT)
           END-EXEC
           PERFORM CHECK-SQL
           IF NOT WS-STOPPED
               ADD FOL-AMOUNT TO WS-TOTAL-NET
               ADD FOL-TAX TO WS-TOTAL-TAX
           END-IF.

      * The reservation update takes the next line sequence and the
      * next change count, which wraps from 9999999 to zero.
       NEXT-RESERVATION-COUNT.
           ADD 1 TO RSV-NEXT-SEQ
           IF RSV-CHANGE-COUNT = 9999999
               MOVE ZERO TO RSV-CHANGE-COUNT
           ELSE
               ADD 1 TO RSV-CHANGE-COUNT
           END-IF.

      *---------------------------------------------------------------*
      * Report.
      *---------------------------------------------------------------*
      * A no-show or room night line with the posted folio line.
       PRINT-POSTED-LINE.
           PERFORM READ-GUEST-NAME
           IF NOT WS-STOPPED
               MOVE RSV-NUMBER TO RL-D-RESNO
               MOVE FOL-CODE TO RL-D-CODE
               MOVE FOL-AMOUNT TO RL-D-AMOUNT
               MOVE FOL-TAX TO RL-D-TAX
               PERFORM PRINT-DETAIL
           END-IF.

      * The guest column shows the last name, a comma and the first
      * name, cut to the column width.
       READ-GUEST-NAME.
           MOVE 'SELECT BIGST' TO WS-SQL-WHERE
           EXEC SQL SELECT GST_LAST, GST_FIRST
                      INTO :GST-LAST, :GST-FIRST
                      FROM BIGST
                     WHERE GST_NUMBER = :RSV-GUEST
           END-EXEC
           PERFORM CHECK-SQL
           MOVE SPACES TO RL-D-GUEST
           IF NOT WS-STOPPED
               STRING FUNCTION TRIM (GST-LAST TRAILING) ', '
                      FUNCTION TRIM (GST-FIRST TRAILING)
                   DELIMITED BY SIZE INTO RL-D-GUEST
               END-STRING
           END-IF.

       PRINT-DETAIL.
           IF WS-LINE-NO NOT < WS-PAGE-LINES
               PERFORM PRINT-HEADINGS
           END-IF
           WRITE REPORT-RECORD FROM RL-DETAIL AFTER ADVANCING 1 LINE
           ADD 1 TO WS-LINE-NO
           MOVE SPACES TO RL-DETAIL.

       PRINT-HEADINGS.
           ADD 1 TO WS-PAGE-NO
           MOVE WS-PAGE-NO TO RL-H-PAGE
           MOVE WS-BUS-ISO TO RL-H-DATE
           WRITE REPORT-RECORD FROM RL-HEADING AFTER ADVANCING PAGE
           MOVE SPACES TO REPORT-RECORD
           WRITE REPORT-RECORD AFTER ADVANCING 1 LINE
           WRITE REPORT-RECORD FROM RL-COLUMNS AFTER ADVANCING 1 LINE
           MOVE 3 TO WS-LINE-NO.

      * The totals of this run's own actions; a finished run adds the
      * new business date. A failed run prints no totals, since its
      * open interval was rolled back.
       PRINT-TOTALS.
           IF WS-LINE-NO > WS-PAGE-LINES - 3
               PERFORM PRINT-HEADINGS
           END-IF
           MOVE WS-NOSHOW-COUNT TO RL-T-NOSHOWS
           MOVE WS-NIGHT-COUNT TO RL-T-NIGHTS
           MOVE WS-OVERDUE-COUNT TO RL-T-OVERDUE
           MOVE WS-TOTAL-NET TO RL-T-NET
           MOVE WS-TOTAL-TAX TO RL-T-TAX
           MOVE SPACES TO REPORT-RECORD
           WRITE REPORT-RECORD AFTER ADVANCING 1 LINE
           WRITE REPORT-RECORD FROM RL-TOTALS AFTER ADVANCING 1 LINE
           ADD 2 TO WS-LINE-NO
           IF WS-FINISHED
               MOVE WS-NEXT-ISO TO RL-N-DATE
               WRITE REPORT-RECORD FROM RL-NEW-DATE
                   AFTER ADVANCING 1 LINE
               ADD 1 TO WS-LINE-NO
           END-IF.

      *---------------------------------------------------------------*
      * Shared services.
      *---------------------------------------------------------------*
      * A number without leading spaces or zeros.
       EDIT-NUMBER.
           MOVE ZERO TO WS-LEADING
           INSPECT WS-NUMBER-EDITED TALLYING WS-LEADING
               FOR LEADING SPACE
           MOVE WS-NUMBER-EDITED (WS-LEADING + 1:) TO WS-NUMBER-TEXT.

      * Formats ED-MSG-ID with ED-VALUES through R02 and writes the
      * line to the job log.
       WRITE-MESSAGE.
           SET ED-FORMAT-MESSAGE TO TRUE
           CALL 'BIDR02' USING BIDCEDIT
           WRITE LOG-RECORD FROM ED-MSG-LINE.

       CHECK-FETCH.
           EVALUATE SQLCODE
               WHEN ZERO
                   SET WS-ROW-FOUND TO TRUE
               WHEN 100
                   SET WS-NO-MORE-ROWS TO TRUE
               WHEN OTHER
                   SET WS-NO-MORE-ROWS TO TRUE
                   PERFORM SQL-FAILED
           END-EVALUATE.

      * The single-row fetch: SQLCODE 100 means the row left the
      * status of its phase meanwhile, so it is skipped.
       CHECK-ROW-FETCH.
           EVALUATE SQLCODE
               WHEN ZERO
                   SET WS-ROW-LOCKED TO TRUE
               WHEN 100
                   MOVE 'N' TO WS-LOCK-FLAG
               WHEN OTHER
                   MOVE 'N' TO WS-LOCK-FLAG
                   PERFORM SQL-FAILED
           END-EVALUATE.

       CHECK-SQL.
           IF SQLCODE NOT = ZERO
               PERFORM SQL-FAILED
           END-IF.

      * An unexpected SQLCODE rolls back the open interval and stops
      * the job with return code 16; the details go to SYSOUT, since
      * the job log holds messages only. The next run resumes after
      * the last commit.
       SQL-FAILED.
           MOVE SQLCODE TO WS-SQLCODE-SHOWN
           DISPLAY 'BIDB02 ' WS-SQL-DETAIL
           EXEC SQL ROLLBACK END-EXEC
           MOVE 16 TO WS-RC
           SET WS-FAILED TO TRUE
           SET WS-STOPPED TO TRUE.
