       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO00.
      *****************************************************************
      * BIDO00: Big Iron Inn main menu F00, variant D. Transaction BD00.
      *
      * Every session starts here, and every function comes back here
      * with F3. The menu shows screen BI00A and runs
      * pseudo-conversationally: each task ends with RETURN TRANSID
      * and the context area BIDCCOMM.
      * - First entry: EIBCALEN zero, or an area another program
      *   handed over by XCTL. The menu reads the business date from
      *   BICTL and shows an empty selection.
      * - Enter: the selection 1 to 8 picks a program from a table
      *   searched with SEARCH, and the menu passes control to it
      *   with XCTL. Any other selection shows BI001E.
      * - F3: the terminal is cleared, BI003I is sent alone with
      *   SEND TEXT ERASE, and a bare RETURN ends the session.
      * - Any other key, Clear and the attention keys included,
      *   rebuilds the screen from the context area with BI002E.
      * An unexpected RESP or SQLCODE rolls back and passes control
      * to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO00'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F00'.
       01  WS-SCREEN-ID                PIC X(5)  VALUE 'BI00A'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
      * One entry per menu line: the selection and its program.
       01  WS-PROGRAM-VALUES.
           05  FILLER                  PIC X(9)  VALUE '1BIDO01'.
           05  FILLER                  PIC X(9)  VALUE '2BIDO02'.
           05  FILLER                  PIC X(9)  VALUE '3BIDO03'.
           05  FILLER                  PIC X(9)  VALUE '4BIDO04'.
           05  FILLER                  PIC X(9)  VALUE '5BIDO05'.
           05  FILLER                  PIC X(9)  VALUE '6BIDO06'.
           05  FILLER                  PIC X(9)  VALUE '7BIDO07'.
           05  FILLER                  PIC X(9)  VALUE '8BIDO08'.
       01  WS-PROGRAM-TABLE REDEFINES WS-PROGRAM-VALUES.
           05  PT-ENTRY                OCCURS 8 TIMES
                                       INDEXED BY PT-INDEX.
               10  PT-KEY              PIC X.
               10  PT-PROGRAM          PIC X(8).
       01  WS-TARGET-PROGRAM           PIC X(8).
      * The menu input kept in CA-INPUT between tasks.
       01  WS-MENU-INPUT.
           05  MI-SELECTION            PIC X.
       01  WS-SEND-FLAGS.
           05  WS-SEND-MODE            PIC X.
               88  WS-SEND-ERASE               VALUE 'E'.
               88  WS-SEND-DATA                VALUE 'D'.
           05  WS-FIELD-FLAG           PIC X.
               88  WS-FIELD-IN-ERROR           VALUE 'Y'.
               88  WS-FIELD-CORRECT            VALUE 'N'.
       01  WS-DATE-TEXT                PIC X(10).
       01  WS-BUSINESS-DATE            PIC 9(8).
       01  WS-MESSAGE                  PIC X(79).
       01  WS-END-TEXT                 PIC X(79).
       01  WS-END-LENGTH               PIC S9(4) COMP.
           EXEC SQL INCLUDE SQLCA END-EXEC.
       COPY BIDCCTL.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCERR.
       COPY BIDM00.
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       MENU-MAIN.
           EXEC CICS HANDLE ABEND PROGRAM('BIDE00') END-EXEC
           IF EIBCALEN = LENGTH OF BIDCCOMM
               MOVE DFHCOMMAREA (1:LENGTH OF BIDCCOMM) TO BIDCCOMM
           ELSE
               INITIALIZE BIDCCOMM
           END-IF
           PERFORM READ-BUSINESS-DATE
           IF EIBCALEN = 0 OR NOT CA-VALID
              OR CA-PROGRAM NOT = WS-PROGRAM
               PERFORM START-MENU
           ELSE
               EVALUATE EIBAID
                   WHEN DFHENTER
                       PERFORM SELECT-FUNCTION
                   WHEN DFHPF3
                       PERFORM END-SESSION
                   WHEN OTHER
                       PERFORM REJECT-KEY
               END-EVALUATE
           END-IF
           EXEC CICS RETURN TRANSID('BD00')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'MENU-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD00' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      * First display: a fresh context and an empty selection. A
      * message handed back by a function, if any, shows at once.
       START-MENU.
           MOVE SPACES TO WS-MESSAGE
           IF CA-VALID AND CA-NEXT-MSG-ID NOT = SPACES
               MOVE CA-NEXT-MSG-ID TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           END-IF
           INITIALIZE BIDCCOMM
           SET CA-VALID TO TRUE
           PERFORM SET-CONTEXT
           MOVE SPACES TO WS-MENU-INPUT
           SET WS-FIELD-CORRECT TO TRUE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-MENU.

       SET-CONTEXT.
           MOVE WS-PROGRAM TO CA-PROGRAM
           MOVE WS-FUNCTION TO CA-FUNCTION
           MOVE WS-SCREEN-ID TO CA-SCREEN
           MOVE WS-BUSINESS-DATE TO CA-BUSINESS-DATE
           MOVE CTL-AUDIT-STATE TO CA-AUDIT-STATE
           SET CA-STATE-ENTRY TO TRUE.

      * BR-01: the business date comes from the control record only.
       READ-BUSINESS-DATE.
           EXEC SQL
               SELECT CTL_BUS_DATE, CTL_AUDIT_STATE
                 INTO :CTL-BUS-DATE :CTL-BUS-DATE-NI,
                      :CTL-AUDIT-STATE
                 FROM BICTL
                WHERE CTL_KEY = 1
           END-EXEC
           IF SQLCODE NOT = 0
               MOVE 'READ-BUSINESS-DATE' TO ER-PARAGRAPH
               MOVE 'SELECT BICTL' TO ER-COMMAND
               PERFORM SQL-FAILURE
           END-IF
           IF CTL-BUS-DATE-NI < 0
               MOVE SPACES TO CTL-BUS-DATE
           END-IF
           MOVE CTL-BUS-DATE TO WS-DATE-TEXT ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           MOVE ED-DATE TO WS-BUSINESS-DATE.

      * Enter: the selection picks the program of its menu line.
       SELECT-FUNCTION.
           PERFORM SET-CONTEXT
           EXEC CICS RECEIVE MAP('BI00A') MAPSET('BIDM00')
                INTO(BI00AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE MENUSELI TO MI-SELECTION
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO MI-SELECTION
               WHEN OTHER
                   MOVE 'SELECT-FUNCTION' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI00A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT MI-SELECTION REPLACING ALL '_' BY SPACE
                                          ALL LOW-VALUE BY SPACE
           SET PT-INDEX TO 1
           SEARCH PT-ENTRY
               AT END
                   MOVE 'BI001E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-FIELD-IN-ERROR TO TRUE
                   SET WS-SEND-DATA TO TRUE
                   PERFORM SEND-MENU
               WHEN PT-KEY (PT-INDEX) = MI-SELECTION
                   PERFORM START-FUNCTION
           END-SEARCH.

      * The chosen program sees another owner in CA-PROGRAM and
      * shows its first screen with empty input fields.
       START-FUNCTION.
           MOVE PT-PROGRAM (PT-INDEX) TO WS-TARGET-PROGRAM
           INITIALIZE CA-KEYS CA-COUNTERS CA-LINK CA-PAGING
           MOVE SPACES TO CA-INPUT CA-NEXT-MSG-ID
           EXEC CICS XCTL PROGRAM(WS-TARGET-PROGRAM)
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'START-FUNCTION' TO ER-PARAGRAPH
           STRING 'XCTL ' WS-TARGET-PROGRAM DELIMITED BY SIZE
               INTO ER-COMMAND
           END-STRING
           PERFORM CICS-FAILURE.

      * F3: BI003I alone on a cleared screen, then no next transaction.
       END-SESSION.
           MOVE 'BI003I' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           MOVE WS-MESSAGE TO WS-END-TEXT
           COMPUTE WS-END-LENGTH =
               FUNCTION LENGTH (FUNCTION TRIM (WS-END-TEXT TRAILING))
           EXEC CICS SEND TEXT FROM(WS-END-TEXT)
                LENGTH(WS-END-LENGTH)
                ERASE
                FREEKB
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'END-SESSION' TO ER-PARAGRAPH
               MOVE 'SEND TEXT' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF
           EXEC CICS RETURN END-EXEC.

      * Clear and attention keys send no data, so the last input
      * comes back from the context area.
       REJECT-KEY.
           PERFORM SET-CONTEXT
           MOVE CA-INPUT (1:LENGTH OF WS-MENU-INPUT) TO WS-MENU-INPUT
           MOVE 'BI002E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-FIELD-CORRECT TO TRUE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-MENU.

      * The whole screen goes out after ERASE; an error after Enter
      * resends the data only. The cursor rests on the selection.
       SEND-MENU.
           MOVE LOW-VALUES TO BI00AO
           MOVE WS-DATE-TEXT TO HDDATEO
           MOVE MI-SELECTION TO MENUSELO
           MOVE WS-MESSAGE TO MSGLINEO
           IF WS-FIELD-IN-ERROR
               MOVE AT-UNPROT-BRT-FSET TO MENUSELA
           ELSE
               MOVE AT-UNPROT-FSET TO MENUSELA
           END-IF
           MOVE AT-CURSOR-LENGTH TO MENUSELL
           MOVE WS-MENU-INPUT TO CA-INPUT (1:LENGTH OF WS-MENU-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI00A') MAPSET('BIDM00')
                    FROM(BI00AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI00A') MAPSET('BIDM00')
                    FROM(BI00AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-MENU' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI00A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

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
