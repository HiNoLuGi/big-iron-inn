       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDS00.
      *****************************************************************
      * BIDS00: Big Iron Inn audit writer, variant D.
      *
      * Runs as transaction BDAU without a terminal. CICS starts it
      * when the intrapartition TD queue BDAU reaches its trigger
      * level of 1, that is when a committed online update has
      * written its 80-byte audit record BIDCAUD.
      * The writer reads BDAU until the queue is empty and copies
      * each record unchanged to the extrapartition queue BDAL, the
      * technical audit log. Each record is committed after its copy,
      * so a failure repeats at most one record in the log.
      * Any other response fills BIDCERR, rolls back and transfers
      * to BIDE00; without a terminal BIDE00 ends with abend BIER.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       COPY BIDCCOMM.
       COPY BIDCERR.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
       01  WS-RECORD-LENGTH            PIC S9(4) COMP.
       01  WS-QUEUE-STATE              PIC X     VALUE 'M'.
           88  WS-QUEUE-HAS-MORE               VALUE 'M'.
           88  WS-QUEUE-EMPTY                  VALUE 'E'.
       01  WS-COPIED                   PIC 9(7)  VALUE ZERO.
       PROCEDURE DIVISION.
       COPY-AUDIT-RECORDS.
           PERFORM COPY-ONE-RECORD
               UNTIL WS-QUEUE-EMPTY
           EXEC CICS RETURN END-EXEC.

       COPY-ONE-RECORD.
           MOVE LENGTH OF BIDCAUD TO WS-RECORD-LENGTH
           EXEC CICS READQ TD QUEUE('BDAU')
                INTO(BIDCAUD)
                LENGTH(WS-RECORD-LENGTH)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE TRUE
               WHEN WS-RESP = DFHRESP(NORMAL)
                   PERFORM WRITE-LOG-RECORD
               WHEN WS-RESP = DFHRESP(QZERO)
                   SET WS-QUEUE-EMPTY TO TRUE
               WHEN OTHER
                   MOVE 'READQ TD BDAU' TO ER-COMMAND
                   MOVE 'COPY-ONE-RECORD' TO ER-PARAGRAPH
                   PERFORM FAIL-TO-HANDLER
           END-EVALUATE.

       WRITE-LOG-RECORD.
           EXEC CICS WRITEQ TD QUEUE('BDAL')
                FROM(BIDCAUD)
                LENGTH(LENGTH OF BIDCAUD)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'WRITEQ TD BDAL' TO ER-COMMAND
               MOVE 'WRITE-LOG-RECORD' TO ER-PARAGRAPH
               PERFORM FAIL-TO-HANDLER
           END-IF
           EXEC CICS SYNCPOINT
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SYNCPOINT' TO ER-COMMAND
               MOVE 'WRITE-LOG-RECORD' TO ER-PARAGRAPH
               PERFORM FAIL-TO-HANDLER
           END-IF
           ADD 1 TO WS-COPIED.

      * Roll back the open read, so the record stays on BDAU for the
      * next run, then let the error handler report the failure.
       FAIL-TO-HANDLER.
           SET ER-KIND-CICS TO TRUE
           MOVE 'BIDS00' TO ER-PROGRAM
           MOVE WS-RESP TO ER-RESP
           MOVE WS-RESP2 TO ER-RESP2
           MOVE EIBTRNID TO ER-TRANSID
           MOVE 'AUD' TO ER-FUNCTION
           MOVE WS-COPIED TO ER-DETAIL (1:7)
           MOVE ' records copied before the failure'
                TO ER-DETAIL (8:)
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
