       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDE00.
      *****************************************************************
      * BIDE00: Big Iron Inn error handler, variant D.
      *
      * Shows what went wrong when the environment fails, then ends
      * the session. Two ways lead here:
      * - XCTL from a program that met an unexpected RESP or SQLCODE,
      *   with the error block BIDCERR as COMMAREA.
      * - The abend exit: every online program names BIDE00 in
      *   HANDLE ABEND PROGRAM, and CICS passes that program's
      *   COMMAREA (if any), so EIBCALEN may be zero or non-zero.
      * The handler rolls back any work the caller left open, sends
      * one technical screen with the program, command, response
      * codes and transaction, and returns without a TRANSID. When
      * the screen cannot be sent, such as in a task without a
      * terminal, it abends with code BIER so the failure is logged.
      * Acceptance scenarios never compare this screen.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY BIDCERR.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
       01  WS-NUMBER-EDITED            PIC -(9)9.
       01  WS-SCREEN.
           05  WS-ROW                  PIC X(80) OCCURS 24 TIMES.
       01  WS-SCREEN-LENGTH            PIC S9(4) COMP VALUE +1920.
       01  WS-NOT-GIVEN                PIC X(9)  VALUE '(unknown)'.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(200).
       PROCEDURE DIVISION.
       HANDLE-ERROR.
           EXEC CICS HANDLE ABEND CANCEL END-EXEC
           IF EIBCALEN NOT < LENGTH OF BIDCERR
               MOVE DFHCOMMAREA(1:LENGTH OF BIDCERR) TO BIDCERR
               IF ER-VALID
                   PERFORM TAKE-CALLER-DETAILS
               ELSE
                   PERFORM TAKE-ABEND-DETAILS
               END-IF
           ELSE
               PERFORM TAKE-ABEND-DETAILS
           END-IF
           IF ER-NOT-ROLLED-BACK
               PERFORM ROLL-BACK-WORK
           END-IF
           PERFORM BUILD-SCREEN
           PERFORM SEND-SCREEN
           EXEC CICS RETURN END-EXEC.

      * Abend exit: ask CICS which program abended and with what code.
      * CICS passes the failing level's COMMAREA, so EIBCALEN > 0 when
      * the program that set HANDLE ABEND had one.
       TAKE-ABEND-DETAILS.
           INITIALIZE BIDCERR
           SET ER-VALID TO TRUE
           SET ER-NOT-ROLLED-BACK TO TRUE
           SET ER-KIND-ABEND TO TRUE
           MOVE 'ABEND EXIT' TO ER-COMMAND
           EXEC CICS ASSIGN ABCODE(ER-ABCODE)
                            ABPROGRAM(ER-PROGRAM)
                            RESP(WS-RESP)
                            RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE SPACES TO ER-ABCODE ER-PROGRAM
           END-IF
           IF ER-PROGRAM = LOW-VALUES
               MOVE SPACES TO ER-PROGRAM
           END-IF
           IF ER-ABCODE = SPACES AND ER-PROGRAM = SPACES
              AND EIBCALEN > 0
               MOVE SPACES TO ER-COMMAND
               MOVE 'COMMAREA IS NOT AN ERROR BLOCK' TO ER-DETAIL
           END-IF
           MOVE EIBTRNID TO ER-TRANSID
           MOVE EIBTRMID TO ER-TERMID.

      * XCTL: keep the caller's error block and fill missing IDs.
       TAKE-CALLER-DETAILS.
           IF ER-TRANSID = SPACES
               MOVE EIBTRNID TO ER-TRANSID
           END-IF
           IF ER-TERMID = SPACES
               MOVE EIBTRMID TO ER-TERMID
           END-IF.

      * Drop every update of the failed unit of work (BR-27).
       ROLL-BACK-WORK.
           EXEC CICS SYNCPOINT ROLLBACK
                RESP(WS-RESP)
           END-EXEC
           IF WS-RESP = DFHRESP(NORMAL)
               SET ER-ROLLED-BACK TO TRUE
           END-IF.

       BUILD-SCREEN.
           MOVE SPACES TO WS-SCREEN
           MOVE 'BIE00'             TO WS-ROW (1) (2:5)
           MOVE 'BIG IRON INN'      TO WS-ROW (1) (9:12)
           MOVE 'TECHNICAL ERROR'   TO WS-ROW (1) (23:15)
           MOVE 'A technical problem stopped this transaction.'
                                    TO WS-ROW (3) (2:)
           IF ER-ROLLED-BACK
               MOVE 'The changes of the current action were not saved.'
                                    TO WS-ROW (4) (2:)
           ELSE
               MOVE 'The changes of the current action may be lost.'
                                    TO WS-ROW (4) (2:)
           END-IF
           MOVE 'Program . . . . :'     TO WS-ROW (6) (2:)
           MOVE ER-PROGRAM              TO WS-ROW (6) (20:)
           MOVE 'Paragraph . . . :'     TO WS-ROW (7) (2:)
           MOVE ER-PARAGRAPH            TO WS-ROW (7) (20:)
           MOVE 'Command . . . . :'     TO WS-ROW (8) (2:)
           MOVE ER-COMMAND              TO WS-ROW (8) (20:)
           MOVE 'RESP  . . . . . :'     TO WS-ROW (9) (2:)
           MOVE ER-RESP                 TO WS-NUMBER-EDITED
           MOVE WS-NUMBER-EDITED        TO WS-ROW (9) (20:)
           MOVE 'RESP2 . . . . . :'     TO WS-ROW (10) (2:)
           MOVE ER-RESP2                TO WS-NUMBER-EDITED
           MOVE WS-NUMBER-EDITED        TO WS-ROW (10) (20:)
           MOVE 'SQLCODE . . . . :'     TO WS-ROW (11) (2:)
           MOVE ER-SQLCODE              TO WS-NUMBER-EDITED
           MOVE WS-NUMBER-EDITED        TO WS-ROW (11) (20:)
           MOVE 'SQLSTATE  . . . :'     TO WS-ROW (12) (2:)
           MOVE ER-SQLSTATE             TO WS-ROW (12) (20:)
           MOVE 'Abend code  . . :'     TO WS-ROW (13) (2:)
           MOVE ER-ABCODE               TO WS-ROW (13) (20:)
           MOVE 'Transaction . . :'     TO WS-ROW (14) (2:)
           MOVE ER-TRANSID              TO WS-ROW (14) (20:)
           MOVE 'Terminal  . . . :'     TO WS-ROW (15) (2:)
           MOVE ER-TERMID               TO WS-ROW (15) (20:)
           MOVE 'Function  . . . :'     TO WS-ROW (16) (2:)
           MOVE ER-FUNCTION             TO WS-ROW (16) (20:)
           MOVE 'Detail  . . . . :'     TO WS-ROW (17) (2:)
           MOVE ER-DETAIL (1:60)        TO WS-ROW (17) (20:)
           IF ER-PROGRAM = SPACES
               MOVE WS-NOT-GIVEN        TO WS-ROW (6) (20:)
           END-IF
           IF ER-COMMAND = SPACES
               MOVE WS-NOT-GIVEN        TO WS-ROW (8) (20:)
           END-IF
           MOVE 'Please report the details above to system support.'
                                    TO WS-ROW (20) (2:)
           MOVE 'The session has ended; clear the screen to start over.'
                                    TO WS-ROW (21) (2:).

      * The screen is the last thing the user sees; without it the
      * task abends so that the failure still reaches the log.
       SEND-SCREEN.
           EXEC CICS SEND TEXT FROM(WS-SCREEN)
                LENGTH(WS-SCREEN-LENGTH)
                ERASE
                FREEKB
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               EXEC CICS ABEND ABCODE('BIER') END-EXEC
           END-IF.
