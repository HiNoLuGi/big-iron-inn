       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDB05.
      *****************************************************************
      * BIDB05: Big Iron Inn batch job BJ05 canonical unload, variant D.
      *
      * Writes every row of the seven tables, in primary key order, to
      * its sequential file in the canonical layout of BIDCSEQ, so the
      * unload of every variant compares byte for byte. Then writes
      * one BI912I line per file and the BI914I control totals to the
      * job log. The job only reads; it takes no parameter, so any
      * parameter item ends it with BI909E and return code 12.
      * A null date column stands for the zero date 00000000.
      * Return codes: 0 done, 12 parameter or file error, 16 an
      * unexpected SQLCODE, whose details go to SYSOUT.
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
           SELECT CTL-OUT ASSIGN TO UNLDCTL
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-OUT-STATUS.
           SELECT RTY-OUT ASSIGN TO UNLDRTY
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-OUT-STATUS.
           SELECT ROM-OUT ASSIGN TO UNLDROM
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-OUT-STATUS.
           SELECT GST-OUT ASSIGN TO UNLDGST
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-OUT-STATUS.
           SELECT RSV-OUT ASSIGN TO UNLDRSV
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-OUT-STATUS.
           SELECT FOL-OUT ASSIGN TO UNLDFOL
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-OUT-STATUS.
           SELECT CHG-OUT ASSIGN TO UNLDCHG
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-OUT-STATUS.
       DATA DIVISION.
       FILE SECTION.
       FD  PARM-FILE RECORDING MODE F.
       01  PARM-RECORD                 PIC X(80).
       FD  LOG-FILE RECORDING MODE F.
       01  LOG-RECORD                  PIC X(100).
       FD  CTL-OUT RECORDING MODE F.
       01  CTL-OUT-REC                 PIC X(30).
       FD  RTY-OUT RECORDING MODE F.
       01  RTY-OUT-REC                 PIC X(44).
       FD  ROM-OUT RECORDING MODE F.
       01  ROM-OUT-REC                 PIC X(16).
       FD  GST-OUT RECORDING MODE F.
       01  GST-OUT-REC                 PIC X(200).
       FD  RSV-OUT RECORDING MODE F.
       01  RSV-OUT-REC                 PIC X(79).
       FD  FOL-OUT RECORDING MODE F.
       01  FOL-OUT-REC                 PIC X(74).
       FD  CHG-OUT RECORDING MODE F.
       01  CHG-OUT-REC                 PIC X(40).
       WORKING-STORAGE SECTION.
       01  WS-STATUS-CODES.
           05  WS-PARM-STATUS          PIC XX.
           05  WS-LOG-STATUS           PIC XX.
           05  WS-OUT-STATUS           PIC XX.
       01  WS-FLAGS.
           05  WS-STOP-FLAG            PIC X         VALUE 'N'.
               88  WS-STOPPED                  VALUE 'Y'.
           05  WS-ROW-FLAG             PIC X.
               88  WS-ROW-FOUND                VALUE 'Y'.
               88  WS-NO-MORE-ROWS             VALUE 'N'.
       01  WS-RC                       PIC 9(2)      VALUE ZERO.
      * Rows written per file, in the canonical file order.
       01  WS-COUNTS.
           05  WS-COUNT                PIC 9(7)      OCCURS 7 TIMES
                                                     VALUE ZERO.
       01  WS-FILE-NAMES.
           05  FILLER                  PIC X(12)     VALUE 'CONTROL'.
           05  FILLER                  PIC X(12)     VALUE 'ROOMTYPE'.
           05  FILLER                  PIC X(12)     VALUE 'ROOM'.
           05  FILLER                  PIC X(12)     VALUE 'GUEST'.
           05  FILLER                  PIC X(12)  VALUE 'RESERVATION'.
           05  FILLER                  PIC X(12)     VALUE 'FOLIO'.
           05  FILLER                  PIC X(12)     VALUE 'CHARGECODE'.
       01  WS-FILE-TABLE REDEFINES WS-FILE-NAMES.
           05  WS-FILE-NAME            PIC X(12)     OCCURS 7 TIMES.
       01  WS-FILE-NO                  PIC 9(2).
       01  WS-TOTALS.
           05  WS-TOTAL-NET            PIC S9(11)V99 PACKED-DECIMAL
                                                     VALUE ZERO.
           05  WS-TOTAL-TAX            PIC S9(11)V99 PACKED-DECIMAL
                                                     VALUE ZERO.
           05  WS-TOTAL-DEPOSIT        PIC S9(11)V99 PACKED-DECIMAL
                                                     VALUE ZERO.
       01  WS-TOTAL-WORK.
           05  WS-TOTAL-IN             PIC S9(11)V99 PACKED-DECIMAL.
           05  WS-TOTAL-EDITED         PIC -(11)9.99.
           05  WS-LEADING              PIC 9(3)      VALUE ZERO.
           05  WS-TOTAL-TEXT           PIC X(20).
           05  WS-COUNT-EDITED         PIC Z(6)9.
       01  WS-PARM-TEXT                PIC X(80).
      * A date column moves between YYYY-MM-DD and CCYYMMDD here.
       01  WS-ISO-DATE.
           05  WS-ISO-YEAR             PIC X(4).
           05  FILLER                  PIC X.
           05  WS-ISO-MONTH            PIC X(2).
           05  FILLER                  PIC X.
           05  WS-ISO-DAY              PIC X(2).
       01  WS-PLAIN-DATE.
           05  WS-PLAIN-YEAR           PIC X(4).
           05  WS-PLAIN-MONTH          PIC X(2).
           05  WS-PLAIN-DAY            PIC X(2).
       01  WS-DATE-NI                  PIC S9(4).
       01  WS-SQL-DETAIL.
           05  FILLER                  PIC X(8)      VALUE 'SQLCODE '.
           05  WS-SQLCODE-SHOWN        PIC -(9)9.
           05  FILLER                  PIC X(4)      VALUE ' AT '.
           05  WS-SQL-WHERE            PIC X(30).
           EXEC SQL INCLUDE SQLCA END-EXEC.
       COPY BIDCCTL.
       COPY BIDCRTY.
       COPY BIDCROM.
       COPY BIDCGST.
       COPY BIDCRSV.
       COPY BIDCFOL.
       COPY BIDCCHG.
       COPY BIDCSEQ.
       COPY BIDCEDIT.
      * One cursor per table, each in primary key order.
           EXEC SQL DECLARE CTLCUR CURSOR FOR
               SELECT CTL_BUS_DATE, CTL_NEXT_RESNO, CTL_NEXT_GUESTNO,
                      CTL_AUDIT_STATE, CTL_AUDIT_PHASE,
                      CTL_AUDIT_LASTKEY
                 FROM BICTL
                ORDER BY CTL_KEY
           END-EXEC.
           EXEC SQL DECLARE RTYCUR CURSOR FOR
               SELECT RTY_CODE, RTY_DESC, RTY_BEDS, RTY_MAXOCC,
                      RTY_RATE
                 FROM BIRTY
                ORDER BY RTY_CODE
           END-EXEC.
           EXEC SQL DECLARE ROMCUR CURSOR FOR
               SELECT ROM_NUMBER, ROM_TYPE, ROM_FLOOR, ROM_STATUS,
                      ROM_HKEEP, ROM_OCCUPIED_BY
                 FROM BIROM
                ORDER BY ROM_NUMBER
           END-EXEC.
           EXEC SQL DECLARE GSTCUR CURSOR FOR
               SELECT GST_NUMBER, GST_LAST, GST_FIRST, GST_ADDR1,
                      GST_ADDR2, GST_CITY, GST_POSTAL, GST_COUNTRY,
                      GST_PHONE, GST_EMAIL, GST_LOYALTY
                 FROM BIGST
                ORDER BY GST_NUMBER
           END-EXEC.
           EXEC SQL DECLARE RSVCUR CURSOR FOR
               SELECT RSV_NUMBER, RSV_GUEST, RSV_TYPE, RSV_ARRIVAL,
                      RSV_DEPART, RSV_GUESTS, RSV_STATUS, RSV_ROOM,
                      RSV_RATE, RSV_DISC, RSV_DEPOSIT, RSV_POSTED_THRU,
                      RSV_BOOKED_ON, RSV_NEXT_SEQ, RSV_INVOICED
                 FROM BIRSV
                ORDER BY RSV_NUMBER
           END-EXEC.
           EXEC SQL DECLARE FOLCUR CURSOR FOR
               SELECT FOL_RESNO, FOL_SEQ, FOL_DATE, FOL_CODE, FOL_DESC,
                      FOL_AMOUNT, FOL_TAX
                 FROM BIFOL
                ORDER BY FOL_RESNO, FOL_SEQ
           END-EXEC.
           EXEC SQL DECLARE CHGCUR CURSOR FOR
               SELECT CHG_CODE, CHG_DESC, CHG_KIND, CHG_TAXRATE
                 FROM BICHG
                ORDER BY CHG_CODE
           END-EXEC.
       PROCEDURE DIVISION.
       MAIN-LINE.
           OPEN OUTPUT LOG-FILE
           IF WS-LOG-STATUS NOT = '00'
               DISPLAY 'BIDB05 CANNOT OPEN JOBLOG, STATUS '
                   WS-LOG-STATUS
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           PERFORM CHECK-PARAMETER
           IF NOT WS-STOPPED
               PERFORM OPEN-UNLOAD-FILES
           END-IF
           IF NOT WS-STOPPED
               PERFORM UNLOAD-CONTROL
           END-IF
           IF NOT WS-STOPPED
               PERFORM UNLOAD-ROOM-TYPES
           END-IF
           IF NOT WS-STOPPED
               PERFORM UNLOAD-ROOMS
           END-IF
           IF NOT WS-STOPPED
               PERFORM UNLOAD-GUESTS
           END-IF
           IF NOT WS-STOPPED
               PERFORM UNLOAD-RESERVATIONS
           END-IF
           IF NOT WS-STOPPED
               PERFORM UNLOAD-FOLIO-LINES
           END-IF
           IF NOT WS-STOPPED
               PERFORM UNLOAD-CHARGE-CODES
           END-IF
           IF NOT WS-STOPPED
               CLOSE CTL-OUT RTY-OUT ROM-OUT GST-OUT RSV-OUT FOL-OUT
                     CHG-OUT
               PERFORM WRITE-CONTROL-TOTALS
           END-IF
           CLOSE LOG-FILE
           MOVE WS-RC TO RETURN-CODE
           STOP RUN.

      * The job takes no parameter: a blank or missing record is fine,
      * anything else is reported with BI909E.
       CHECK-PARAMETER.
           MOVE SPACES TO WS-PARM-TEXT
           OPEN INPUT PARM-FILE
           IF WS-PARM-STATUS = '00' OR '05'
               READ PARM-FILE INTO WS-PARM-TEXT
                   AT END MOVE SPACES TO WS-PARM-TEXT
               END-READ
               CLOSE PARM-FILE
           END-IF
           IF WS-PARM-TEXT NOT = SPACES
               MOVE 'BI909E' TO ED-MSG-ID
               MOVE SPACES TO ED-VALUES
               MOVE WS-PARM-TEXT TO ED-VALUE (1)
               PERFORM WRITE-MESSAGE
               MOVE 12 TO WS-RC
               SET WS-STOPPED TO TRUE
           END-IF.

       OPEN-UNLOAD-FILES.
           OPEN OUTPUT CTL-OUT RTY-OUT ROM-OUT GST-OUT RSV-OUT FOL-OUT
                       CHG-OUT
           IF WS-OUT-STATUS NOT = '00'
               DISPLAY 'BIDB05 CANNOT OPEN AN UNLOAD FILE, STATUS '
                   WS-OUT-STATUS
               MOVE 12 TO WS-RC
               SET WS-STOPPED TO TRUE
           END-IF.

       UNLOAD-CONTROL.
           MOVE 'OPEN CTLCUR' TO WS-SQL-WHERE
           EXEC SQL OPEN CTLCUR END-EXEC
           PERFORM CHECK-SQL
           PERFORM FETCH-CONTROL
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               MOVE CTL-BUS-DATE TO WS-ISO-DATE
               MOVE CTL-BUS-DATE-NI TO WS-DATE-NI
               PERFORM ISO-TO-PLAIN-DATE
               MOVE WS-PLAIN-DATE TO SQ-CTL-BUS-DATE
               MOVE CTL-NEXT-RESNO TO SQ-CTL-NEXT-RESNO
               MOVE CTL-NEXT-GUESTNO TO SQ-CTL-NEXT-GUESTNO
               MOVE CTL-AUDIT-STATE TO SQ-CTL-AUDIT-STATE
               MOVE CTL-AUDIT-PHASE TO SQ-CTL-AUDIT-PHASE
               MOVE CTL-AUDIT-LASTKEY TO SQ-CTL-AUDIT-LASTKEY
               WRITE CTL-OUT-REC FROM SQ-CTL-REC
               ADD 1 TO WS-COUNT (1)
               PERFORM FETCH-CONTROL
           END-PERFORM
           EXEC SQL CLOSE CTLCUR END-EXEC.

       FETCH-CONTROL.
           MOVE 'FETCH CTLCUR' TO WS-SQL-WHERE
           EXEC SQL FETCH CTLCUR
               INTO :CTL-BUS-DATE :CTL-BUS-DATE-NI, :CTL-NEXT-RESNO,
                    :CTL-NEXT-GUESTNO, :CTL-AUDIT-STATE,
                    :CTL-AUDIT-PHASE, :CTL-AUDIT-LASTKEY
           END-EXEC
           PERFORM CHECK-FETCH.

       UNLOAD-ROOM-TYPES.
           MOVE 'OPEN RTYCUR' TO WS-SQL-WHERE
           EXEC SQL OPEN RTYCUR END-EXEC
           PERFORM CHECK-SQL
           PERFORM FETCH-ROOM-TYPE
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               MOVE RTY-CODE TO SQ-RTY-CODE
               MOVE RTY-DESC TO SQ-RTY-DESC
               MOVE RTY-BEDS TO SQ-RTY-BEDS
               MOVE RTY-MAXOCC TO SQ-RTY-MAXOCC
               MOVE RTY-RATE TO SQ-RTY-RATE-E
               WRITE RTY-OUT-REC FROM SQ-RTY-REC
               ADD 1 TO WS-COUNT (2)
               PERFORM FETCH-ROOM-TYPE
           END-PERFORM
           EXEC SQL CLOSE RTYCUR END-EXEC.

       FETCH-ROOM-TYPE.
           MOVE 'FETCH RTYCUR' TO WS-SQL-WHERE
           EXEC SQL FETCH RTYCUR
               INTO :RTY-CODE, :RTY-DESC, :RTY-BEDS, :RTY-MAXOCC,
                    :RTY-RATE
           END-EXEC
           PERFORM CHECK-FETCH.

       UNLOAD-ROOMS.
           MOVE 'OPEN ROMCUR' TO WS-SQL-WHERE
           EXEC SQL OPEN ROMCUR END-EXEC
           PERFORM CHECK-SQL
           PERFORM FETCH-ROOM
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               MOVE ROM-NUMBER TO SQ-ROM-NUMBER
               MOVE ROM-TYPE TO SQ-ROM-TYPE
               MOVE ROM-FLOOR TO SQ-ROM-FLOOR
               MOVE ROM-STATUS TO SQ-ROM-STATUS
               MOVE ROM-HKEEP TO SQ-ROM-HKEEP
               MOVE ROM-OCCUPIED-BY TO SQ-ROM-OCCUPIED-BY
               WRITE ROM-OUT-REC FROM SQ-ROM-REC
               ADD 1 TO WS-COUNT (3)
               PERFORM FETCH-ROOM
           END-PERFORM
           EXEC SQL CLOSE ROMCUR END-EXEC.

       FETCH-ROOM.
           MOVE 'FETCH ROMCUR' TO WS-SQL-WHERE
           EXEC SQL FETCH ROMCUR
               INTO :ROM-NUMBER, :ROM-TYPE, :ROM-FLOOR, :ROM-STATUS,
                    :ROM-HKEEP, :ROM-OCCUPIED-BY
           END-EXEC
           PERFORM CHECK-FETCH.

       UNLOAD-GUESTS.
           MOVE 'OPEN GSTCUR' TO WS-SQL-WHERE
           EXEC SQL OPEN GSTCUR END-EXEC
           PERFORM CHECK-SQL
           PERFORM FETCH-GUEST
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               MOVE GST-NUMBER TO SQ-GST-NUMBER
               MOVE GST-LAST TO SQ-GST-LAST
               MOVE GST-FIRST TO SQ-GST-FIRST
               MOVE GST-ADDR1 TO SQ-GST-ADDR1
               MOVE GST-ADDR2 TO SQ-GST-ADDR2
               MOVE GST-CITY TO SQ-GST-CITY
               MOVE GST-POSTAL TO SQ-GST-POSTAL
               MOVE GST-COUNTRY TO SQ-GST-COUNTRY
               MOVE GST-PHONE TO SQ-GST-PHONE
               MOVE GST-EMAIL TO SQ-GST-EMAIL
               MOVE GST-LOYALTY TO SQ-GST-LOYALTY
               WRITE GST-OUT-REC FROM SQ-GST-REC
               ADD 1 TO WS-COUNT (4)
               PERFORM FETCH-GUEST
           END-PERFORM
           EXEC SQL CLOSE GSTCUR END-EXEC.

       FETCH-GUEST.
           MOVE 'FETCH GSTCUR' TO WS-SQL-WHERE
           EXEC SQL FETCH GSTCUR
               INTO :GST-NUMBER, :GST-LAST, :GST-FIRST, :GST-ADDR1,
                    :GST-ADDR2, :GST-CITY, :GST-POSTAL, :GST-COUNTRY,
                    :GST-PHONE, :GST-EMAIL, :GST-LOYALTY
           END-EXEC
           PERFORM CHECK-FETCH.

       UNLOAD-RESERVATIONS.
           MOVE 'OPEN RSVCUR' TO WS-SQL-WHERE
           EXEC SQL OPEN RSVCUR END-EXEC
           PERFORM CHECK-SQL
           PERFORM FETCH-RESERVATION
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               MOVE RSV-NUMBER TO SQ-RSV-NUMBER
               MOVE RSV-GUEST TO SQ-RSV-GUEST
               MOVE RSV-TYPE TO SQ-RSV-TYPE
               MOVE RSV-ARRIVAL TO WS-ISO-DATE
               MOVE RSV-ARRIVAL-NI TO WS-DATE-NI
               PERFORM ISO-TO-PLAIN-DATE
               MOVE WS-PLAIN-DATE TO SQ-RSV-ARRIVAL
               MOVE RSV-DEPART TO WS-ISO-DATE
               MOVE RSV-DEPART-NI TO WS-DATE-NI
               PERFORM ISO-TO-PLAIN-DATE
               MOVE WS-PLAIN-DATE TO SQ-RSV-DEPART
               MOVE RSV-GUESTS TO SQ-RSV-GUESTS
               MOVE RSV-STATUS TO SQ-RSV-STATUS
               MOVE RSV-ROOM TO SQ-RSV-ROOM
               MOVE RSV-RATE TO SQ-RSV-RATE-E
               MOVE RSV-DISC TO SQ-RSV-DISC
               MOVE RSV-DEPOSIT TO SQ-RSV-DEPOSIT-E
               ADD RSV-DEPOSIT TO WS-TOTAL-DEPOSIT
               MOVE RSV-POSTED-THRU TO WS-ISO-DATE
               MOVE RSV-POSTED-THRU-NI TO WS-DATE-NI
               PERFORM ISO-TO-PLAIN-DATE
               MOVE WS-PLAIN-DATE TO SQ-RSV-POSTED-THRU
               MOVE RSV-BOOKED-ON TO WS-ISO-DATE
               MOVE RSV-BOOKED-ON-NI TO WS-DATE-NI
               PERFORM ISO-TO-PLAIN-DATE
               MOVE WS-PLAIN-DATE TO SQ-RSV-BOOKED-ON
               MOVE RSV-NEXT-SEQ TO SQ-RSV-NEXT-SEQ
               MOVE RSV-INVOICED TO SQ-RSV-INVOICED
               WRITE RSV-OUT-REC FROM SQ-RSV-REC
               ADD 1 TO WS-COUNT (5)
               PERFORM FETCH-RESERVATION
           END-PERFORM
           EXEC SQL CLOSE RSVCUR END-EXEC.

       FETCH-RESERVATION.
           MOVE 'FETCH RSVCUR' TO WS-SQL-WHERE
           EXEC SQL FETCH RSVCUR
               INTO :RSV-NUMBER, :RSV-GUEST, :RSV-TYPE,
                    :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                    :RSV-DEPART :RSV-DEPART-NI,
                    :RSV-GUESTS, :RSV-STATUS, :RSV-ROOM, :RSV-RATE,
                    :RSV-DISC, :RSV-DEPOSIT,
                    :RSV-POSTED-THRU :RSV-POSTED-THRU-NI,
                    :RSV-BOOKED-ON :RSV-BOOKED-ON-NI,
                    :RSV-NEXT-SEQ, :RSV-INVOICED
           END-EXEC
           PERFORM CHECK-FETCH.

       UNLOAD-FOLIO-LINES.
           MOVE 'OPEN FOLCUR' TO WS-SQL-WHERE
           EXEC SQL OPEN FOLCUR END-EXEC
           PERFORM CHECK-SQL
           PERFORM FETCH-FOLIO-LINE
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               MOVE FOL-RESNO TO SQ-FOL-RESNO
               MOVE FOL-SEQ TO SQ-FOL-SEQ
               MOVE FOL-DATE TO WS-ISO-DATE
               MOVE FOL-DATE-NI TO WS-DATE-NI
               PERFORM ISO-TO-PLAIN-DATE
               MOVE WS-PLAIN-DATE TO SQ-FOL-DATE
               MOVE FOL-CODE TO SQ-FOL-CODE
               MOVE FOL-DESC TO SQ-FOL-DESC
               MOVE FOL-AMOUNT TO SQ-FOL-AMOUNT-E
               MOVE FOL-TAX TO SQ-FOL-TAX-E
               ADD FOL-AMOUNT TO WS-TOTAL-NET
               ADD FOL-TAX TO WS-TOTAL-TAX
               WRITE FOL-OUT-REC FROM SQ-FOL-REC
               ADD 1 TO WS-COUNT (6)
               PERFORM FETCH-FOLIO-LINE
           END-PERFORM
           EXEC SQL CLOSE FOLCUR END-EXEC.

       FETCH-FOLIO-LINE.
           MOVE 'FETCH FOLCUR' TO WS-SQL-WHERE
           EXEC SQL FETCH FOLCUR
               INTO :FOL-RESNO, :FOL-SEQ, :FOL-DATE :FOL-DATE-NI,
                    :FOL-CODE, :FOL-DESC, :FOL-AMOUNT, :FOL-TAX
           END-EXEC
           PERFORM CHECK-FETCH.

       UNLOAD-CHARGE-CODES.
           MOVE 'OPEN CHGCUR' TO WS-SQL-WHERE
           EXEC SQL OPEN CHGCUR END-EXEC
           PERFORM CHECK-SQL
           PERFORM FETCH-CHARGE-CODE
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               MOVE CHG-CODE TO SQ-CHG-CODE
               MOVE CHG-DESC TO SQ-CHG-DESC
               MOVE CHG-KIND TO SQ-CHG-KIND
               MOVE CHG-TAXRATE TO SQ-CHG-TAXRATE-E
               WRITE CHG-OUT-REC FROM SQ-CHG-REC
               ADD 1 TO WS-COUNT (7)
               PERFORM FETCH-CHARGE-CODE
           END-PERFORM
           EXEC SQL CLOSE CHGCUR END-EXEC.

       FETCH-CHARGE-CODE.
           MOVE 'FETCH CHGCUR' TO WS-SQL-WHERE
           EXEC SQL FETCH CHGCUR
               INTO :CHG-CODE, :CHG-DESC, :CHG-KIND, :CHG-TAXRATE
           END-EXEC
           PERFORM CHECK-FETCH.

      * A null date, or a stored date in YYYY-MM-DD, as CCYYMMDD.
       ISO-TO-PLAIN-DATE.
           IF WS-DATE-NI < ZERO
               MOVE ZEROS TO WS-PLAIN-DATE
           ELSE
               MOVE WS-ISO-YEAR TO WS-PLAIN-YEAR
               MOVE WS-ISO-MONTH TO WS-PLAIN-MONTH
               MOVE WS-ISO-DAY TO WS-PLAIN-DAY
           END-IF.

      * One BI912I line per file in the canonical order, then BI914I.
       WRITE-CONTROL-TOTALS.
           PERFORM VARYING WS-FILE-NO FROM 1 BY 1 UNTIL WS-FILE-NO > 7
               MOVE 'BI912I' TO ED-MSG-ID
               MOVE SPACES TO ED-VALUES
               MOVE WS-COUNT (WS-FILE-NO) TO WS-COUNT-EDITED
               PERFORM EDIT-COUNT
               MOVE WS-TOTAL-TEXT TO ED-VALUE (1)
               MOVE WS-FILE-NAME (WS-FILE-NO) TO ED-VALUE (2)
               PERFORM WRITE-MESSAGE
           END-PERFORM
           MOVE 'BI914I' TO ED-MSG-ID
           MOVE SPACES TO ED-VALUES
           MOVE WS-TOTAL-NET TO WS-TOTAL-IN
           PERFORM EDIT-TOTAL
           MOVE WS-TOTAL-TEXT TO ED-VALUE (1)
           MOVE WS-TOTAL-TAX TO WS-TOTAL-IN
           PERFORM EDIT-TOTAL
           MOVE WS-TOTAL-TEXT TO ED-VALUE (2)
           MOVE WS-TOTAL-DEPOSIT TO WS-TOTAL-IN
           PERFORM EDIT-TOTAL
           MOVE WS-TOTAL-TEXT TO ED-VALUE (3)
           PERFORM WRITE-MESSAGE.

      * A total as message amounts show it: no leading spaces or
      * zeros, two decimals and a leading minus when negative. The
      * totals may outgrow the seven digits of the R02 amount field,
      * so the program edits them itself.
       EDIT-TOTAL.
           MOVE WS-TOTAL-IN TO WS-TOTAL-EDITED
           MOVE ZERO TO WS-LEADING
           INSPECT WS-TOTAL-EDITED TALLYING WS-LEADING
               FOR LEADING SPACE
           MOVE WS-TOTAL-EDITED (WS-LEADING + 1:) TO WS-TOTAL-TEXT.

      * A count without leading spaces or zeros.
       EDIT-COUNT.
           MOVE ZERO TO WS-LEADING
           INSPECT WS-COUNT-EDITED TALLYING WS-LEADING
               FOR LEADING SPACE
           MOVE WS-COUNT-EDITED (WS-LEADING + 1:) TO WS-TOTAL-TEXT.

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

       CHECK-SQL.
           IF SQLCODE NOT = ZERO
               PERFORM SQL-FAILED
           END-IF.

      * An unexpected SQLCODE stops the job with return code 16; the
      * details go to SYSOUT, since the job log holds messages only.
       SQL-FAILED.
           MOVE SQLCODE TO WS-SQLCODE-SHOWN
           DISPLAY 'BIDB05 ' WS-SQL-DETAIL
           MOVE 16 TO WS-RC
           SET WS-STOPPED TO TRUE.
