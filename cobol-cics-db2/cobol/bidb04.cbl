       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDB04.
      *****************************************************************
      * BIDB04: Big Iron Inn batch job BJ04 guest invoice print,
      * variant D.
      *
      * Prints the invoice of every checked-out stay not yet invoiced,
      * in reservation order. A held cursor reads the keys, so its
      * position survives the commit after each invoice. Per invoice
      * the program reads the reservation and the guest, prints every
      * folio line through a cursor joining the charge codes, prints
      * the totals of BR-12, then sets RSV_INVOICED to Y with a
      * searched UPDATE and commits.
      * The invoice number is the reservation number and the invoice
      * date the business date. An invoice starts on a new page; more
      * than 30 folio lines continue on a new page with the headings
      * repeated.
      * Parameter: REPRINT=nnnnnnn prints that one checked-out
      * reservation and changes nothing.
      * Return codes: 0 printed, 4 nothing to print, 8 REPRINT of a
      * stay not checked out (BI911E), 12 parameter or environment
      * error, 16 unexpected SQLCODE, which rolls back the open
      * invoice and shows its details on SYSOUT.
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
           SELECT INVOICE-FILE ASSIGN TO INVPRT
               ORGANIZATION IS SEQUENTIAL
               FILE STATUS IS WS-INV-STATUS.
       DATA DIVISION.
       FILE SECTION.
       FD  PARM-FILE RECORDING MODE F.
       01  PARM-RECORD                 PIC X(80).
       FD  LOG-FILE RECORDING MODE F.
       01  LOG-RECORD                  PIC X(100).
       FD  INVOICE-FILE RECORDING MODE F.
       01  INVOICE-RECORD              PIC X(80).
       WORKING-STORAGE SECTION.
       01  WS-STATUS-CODES.
           05  WS-PARM-STATUS          PIC XX.
           05  WS-LOG-STATUS           PIC XX.
           05  WS-INV-STATUS           PIC XX.
       01  WS-FLAGS.
           05  WS-STOP-FLAG            PIC X         VALUE 'N'.
               88  WS-STOPPED                  VALUE 'Y'.
           05  WS-ROW-FLAG             PIC X.
               88  WS-ROW-FOUND                VALUE 'Y'.
               88  WS-NO-MORE-ROWS             VALUE 'N'.
           05  WS-REPRINT-FLAG         PIC X         VALUE 'N'.
               88  WS-REPRINT-GIVEN            VALUE 'Y'.
           05  WS-FAILED-FLAG          PIC X         VALUE 'N'.
               88  WS-FAILED                   VALUE 'Y'.
           05  WS-PRINTABLE-FLAG       PIC X.
               88  WS-PRINTABLE                VALUE 'Y'.
       01  WS-RC                       PIC 9(2)      VALUE ZERO.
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
           05  WS-VALUE-DIGITS         PIC X(7)      JUSTIFIED RIGHT.
           05  WS-VALUE-NUMBER REDEFINES WS-VALUE-DIGITS
                                       PIC 9(7).
           05  WS-VALUE-OK-FLAG        PIC X.
               88  WS-VALUE-OK                 VALUE 'Y'.
       01  WS-REPRINT-NO               PIC 9(7)      VALUE ZERO.
      * Host variable of the invoice being printed.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  WS-INV-KEY                  PIC S9(7)     COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
       01  WS-DATES.
           05  WS-BUS-ISO              PIC X(10).
           05  WS-ARRIVAL-DATE         PIC 9(8).
           05  WS-DEPART-DATE          PIC 9(8).
           05  WS-NIGHTS               PIC 9(3).
      * Invoice counters and the totals of BR-12.
       01  WS-COUNTS.
           05  WS-INVOICES             PIC 9(7)      VALUE ZERO.
           05  WS-PAGE-NO              PIC 9(3).
           05  WS-PAGE-LINES           PIC 9(3).
           05  WS-LINES-PER-PAGE       PIC 9(3)      VALUE 30.
       01  WS-INVOICE-TOTALS.
           05  WS-CHARGES              PIC S9(9)V99  COMP-3.
           05  WS-TAX                  PIC S9(9)V99  COMP-3.
           05  WS-PAYMENTS             PIC S9(9)V99  COMP-3.
           05  WS-BALANCE              PIC S9(9)V99  COMP-3.
       01  WS-EDIT-WORK.
           05  WS-NUMBER-EDITED        PIC Z(6)9.
           05  WS-LEADING              PIC 9(3).
           05  WS-NUMBER-TEXT          PIC X(20).
           05  WS-RESNO-TEXT           PIC 9(7).
           05  WS-ROOM-TEXT            PIC 9(3).
           05  WS-GUEST-TEXT           PIC 9(6).
           05  WS-LINE-PTR             PIC 9(3).
       01  WS-PRINT-LINE               PIC X(80).
      * Invoice lines: 80 print positions, carriage control added by
      * the WRITE ... ADVANCING statements.
       01  RL-TITLE.
           05  FILLER                  PIC X(64)     VALUE
               'BIG IRON INN'.
           05  FILLER                  PIC X(9)      VALUE
               'INVOICE  '.
           05  RL-T-INVOICE            PIC 9(7).
       01  RL-ADDRESS.
           05  FILLER                  PIC X(61)     VALUE
               '1 Mainframe Way, Port Iron'.
           05  FILLER                  PIC X(9)      VALUE
               'Date     '.
           05  RL-A-DATE               PIC X(10).
       01  RL-PAGE.
           05  FILLER                  PIC X(61)     VALUE SPACES.
           05  FILLER                  PIC X(4)      VALUE 'Page'.
           05  RL-P-PAGE               PIC Z(14)9.
       01  RL-COLUMNS.
           05  FILLER                  PIC X(58)     VALUE
               'Seq  Date       Code  Description'.
           05  FILLER                  PIC X(22)     VALUE
               'Amount         Tax'.
       01  RL-LINE.
           05  RL-L-SEQ                PIC 9(3).
           05  FILLER                  PIC X(2).
           05  RL-L-DATE               PIC X(10).
           05  FILLER                  PIC X.
           05  RL-L-CODE               PIC X(4).
           05  FILLER                  PIC X(2).
           05  RL-L-DESC               PIC X(30).
           05  RL-L-AMOUNT             PIC -(8)9.99.
           05  RL-L-TAX                PIC -(8)9.99.
           05  FILLER                  PIC X(4).
       01  RL-SUM.
           05  FILLER                  PIC X(41)     VALUE SPACES.
           05  RL-S-LABEL              PIC X(9).
           05  RL-S-AMOUNT             PIC -(10)9.99.
           05  FILLER                  PIC X(16)     VALUE SPACES.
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
       COPY BIDCEDIT.
      * The checked-out stays not yet invoiced, in reservation order.
      * WITH HOLD keeps the position across the commit after each
      * invoice; the flag is set by a searched UPDATE.
           EXEC SQL DECLARE INVKEY CURSOR WITH HOLD FOR
               SELECT RSV_NUMBER
                 FROM BIRSV
                WHERE RSV_STATUS = 'O'
                  AND RSV_INVOICED = 'N'
                ORDER BY RSV_NUMBER
                  FOR FETCH ONLY
           END-EXEC.
      * The folio lines of one invoice with the kind of their charge
      * code, which sorts each line into the totals of BR-12. The
      * cursor closes before the commit of the invoice.
           EXEC SQL DECLARE FOLLINES CURSOR FOR
               SELECT FOL_SEQ, FOL_DATE, FOL_CODE, FOL_DESC,
                      FOL_AMOUNT, FOL_TAX, CHG_KIND
                 FROM BIFOL
                INNER JOIN BICHG
                   ON CHG_CODE = FOL_CODE
                WHERE FOL_RESNO = :WS-INV-KEY
                ORDER BY FOL_SEQ
                  FOR FETCH ONLY
           END-EXEC.
       PROCEDURE DIVISION.
       MAIN-LINE.
           OPEN OUTPUT LOG-FILE
           IF WS-LOG-STATUS NOT = '00'
               DISPLAY 'BIDB04 CANNOT OPEN JOBLOG, STATUS '
                   WS-LOG-STATUS
               MOVE 12 TO RETURN-CODE
               STOP RUN
           END-IF
           PERFORM CHECK-PARAMETER
           IF NOT WS-STOPPED
               PERFORM READ-CONTROL
           END-IF
           IF NOT WS-STOPPED
               OPEN OUTPUT INVOICE-FILE
               IF WS-INV-STATUS NOT = '00'
                   DISPLAY 'BIDB04 CANNOT OPEN INVPRT, STATUS '
                       WS-INV-STATUS
                   MOVE 12 TO WS-RC
                   SET WS-STOPPED TO TRUE
               END-IF
           END-IF
           IF NOT WS-STOPPED
               IF WS-REPRINT-GIVEN
                   PERFORM REPRINT-ONE-INVOICE
               ELSE
                   PERFORM PRINT-NEW-INVOICES
               END-IF
               CLOSE INVOICE-FILE
           END-IF
           IF NOT WS-STOPPED
               MOVE 'BI910I' TO ED-MSG-ID
               MOVE SPACES TO ED-VALUES
               MOVE WS-INVOICES TO WS-NUMBER-EDITED
               PERFORM EDIT-NUMBER
               MOVE WS-NUMBER-TEXT TO ED-VALUE (1)
               PERFORM WRITE-MESSAGE
               IF WS-INVOICES = ZERO
                   MOVE 4 TO WS-RC
               END-IF
           END-IF
           CLOSE LOG-FILE
           MOVE WS-RC TO RETURN-CODE
           STOP RUN.

      *---------------------------------------------------------------*
      * Parameter and control row.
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

      * REPRINT at most once, with 1 to 7 digits worth more than zero.
      * An item needs exactly one equal sign.
       CHECK-PARAMETER-ITEM.
           MOVE SPACES TO WS-KEYWORD WS-KEY-VALUE
           MOVE ZERO TO WS-EQUALS
           INSPECT WS-ITEM TALLYING WS-EQUALS FOR ALL '='
           UNSTRING WS-ITEM DELIMITED BY '='
               INTO WS-KEYWORD WS-KEY-VALUE
           END-UNSTRING
           PERFORM CHECK-NUMBER-VALUE
           IF WS-EQUALS NOT = 1
               MOVE 'N' TO WS-VALUE-OK-FLAG
           END-IF
           EVALUATE WS-KEYWORD
               WHEN 'REPRINT'
                   IF WS-VALUE-OK AND NOT WS-REPRINT-GIVEN
                       MOVE WS-VALUE-NUMBER TO WS-REPRINT-NO
                       SET WS-REPRINT-GIVEN TO TRUE
                   ELSE
                       PERFORM REJECT-PARAMETER-ITEM
                   END-IF
               WHEN OTHER
                   PERFORM REJECT-PARAMETER-ITEM
           END-EVALUATE.

       CHECK-NUMBER-VALUE.
           MOVE 'N' TO WS-VALUE-OK-FLAG
           MOVE ZERO TO WS-VALUE-LEN
           IF WS-KEY-VALUE NOT = SPACES
               COMPUTE WS-VALUE-LEN = FUNCTION LENGTH
                   (FUNCTION TRIM (WS-KEY-VALUE TRAILING))
           END-IF
           IF WS-VALUE-LEN > 0 AND WS-VALUE-LEN < 8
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

      * The control row gives the invoice date; a missing row or date
      * is an environment error.
       READ-CONTROL.
           MOVE 'SELECT BICTL' TO WS-SQL-WHERE
           EXEC SQL SELECT CTL_BUS_DATE
                      INTO :CTL-BUS-DATE :CTL-BUS-DATE-NI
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
           END-EVALUATE.

       STORE-NOT-READY.
           DISPLAY 'BIDB04 THE STORE LACKS ' WS-SQL-WHERE
           MOVE 12 TO WS-RC
           SET WS-STOPPED TO TRUE.

      *---------------------------------------------------------------*
      * Invoice runs.
      *---------------------------------------------------------------*
      * REPRINT: the one reservation, which must be checked out; the
      * flag stays as it is and nothing is committed.
       REPRINT-ONE-INVOICE.
           MOVE WS-REPRINT-NO TO WS-INV-KEY
           PERFORM READ-RESERVATION
           IF NOT WS-STOPPED
               IF WS-PRINTABLE
                   PERFORM PRINT-INVOICE
                   IF NOT WS-STOPPED
                       ADD 1 TO WS-INVOICES
                   END-IF
               ELSE
                   MOVE 'BI911E' TO ED-MSG-ID
                   MOVE SPACES TO ED-VALUES
                   MOVE WS-REPRINT-NO TO WS-RESNO-TEXT
                   MOVE WS-RESNO-TEXT TO ED-VALUE (1)
                   PERFORM WRITE-MESSAGE
                   MOVE 8 TO WS-RC
                   SET WS-STOPPED TO TRUE
               END-IF
           END-IF.

      * Every checked-out stay not yet invoiced: print, flag, commit.
       PRINT-NEW-INVOICES.
           MOVE 'OPEN INVKEY' TO WS-SQL-WHERE
           EXEC SQL OPEN INVKEY END-EXEC
           PERFORM CHECK-SQL
           IF NOT WS-STOPPED
               PERFORM FETCH-INVOICE-KEY
           END-IF
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               PERFORM PRINT-NEW-INVOICE
               IF NOT WS-STOPPED
                   PERFORM FETCH-INVOICE-KEY
               END-IF
           END-PERFORM
           IF NOT WS-FAILED
               EXEC SQL CLOSE INVKEY END-EXEC
           END-IF.

       FETCH-INVOICE-KEY.
           MOVE 'FETCH INVKEY' TO WS-SQL-WHERE
           EXEC SQL FETCH INVKEY INTO :WS-INV-KEY END-EXEC
           PERFORM CHECK-FETCH.

      * A stay that left status O meanwhile is skipped. The UPDATE
      * names the key, so it needs no positioned cursor, and the
      * change count wraps from 9999999 to zero. SQLCODE 100 means
      * another run set the flag meanwhile, which leaves nothing to
      * change.
       PRINT-NEW-INVOICE.
           PERFORM READ-RESERVATION
           IF NOT WS-STOPPED AND WS-PRINTABLE
               PERFORM PRINT-INVOICE
           END-IF
           IF NOT WS-STOPPED AND WS-PRINTABLE
               MOVE 'UPDATE BIRSV' TO WS-SQL-WHERE
               EXEC SQL UPDATE BIRSV
                           SET RSV_INVOICED = 'Y',
                               CHANGE_COUNT =
                                 CASE WHEN CHANGE_COUNT = 9999999
                                      THEN 0
                                      ELSE CHANGE_COUNT + 1
                                 END
                         WHERE RSV_NUMBER = :WS-INV-KEY
                           AND RSV_INVOICED = 'N'
               END-EXEC
               IF SQLCODE NOT = 100
                   PERFORM CHECK-SQL
               END-IF
           END-IF
           IF NOT WS-STOPPED AND WS-PRINTABLE
               MOVE 'COMMIT' TO WS-SQL-WHERE
               EXEC SQL COMMIT END-EXEC
               PERFORM CHECK-SQL
           END-IF
           IF NOT WS-STOPPED AND WS-PRINTABLE
               ADD 1 TO WS-INVOICES
           END-IF.

      * The reservation of WS-INV-KEY and its guest; WS-PRINTABLE
      * tells whether it is checked out.
       READ-RESERVATION.
           MOVE 'N' TO WS-PRINTABLE-FLAG
           MOVE 'SELECT BIRSV' TO WS-SQL-WHERE
           EXEC SQL SELECT RSV_NUMBER, RSV_GUEST, RSV_ARRIVAL,
                           RSV_DEPART, RSV_STATUS, RSV_ROOM
                      INTO :RSV-NUMBER, :RSV-GUEST,
                           :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                           :RSV-DEPART :RSV-DEPART-NI,
                           :RSV-STATUS, :RSV-ROOM
                      FROM BIRSV
                     WHERE RSV_NUMBER = :WS-INV-KEY
           END-EXEC
           EVALUATE SQLCODE
               WHEN ZERO
                   IF RSV-ST-CHECKED-OUT
                       SET WS-PRINTABLE TO TRUE
                   END-IF
               WHEN 100
                   CONTINUE
               WHEN OTHER
                   PERFORM SQL-FAILED
           END-EVALUATE
           IF WS-PRINTABLE
               MOVE 'SELECT BIGST' TO WS-SQL-WHERE
               EXEC SQL SELECT GST_NUMBER, GST_LAST, GST_FIRST,
                               GST_ADDR1, GST_ADDR2, GST_CITY,
                               GST_POSTAL, GST_COUNTRY
                          INTO :GST-NUMBER, :GST-LAST, :GST-FIRST,
                               :GST-ADDR1, :GST-ADDR2, :GST-CITY,
                               :GST-POSTAL, :GST-COUNTRY
                          FROM BIGST
                         WHERE GST_NUMBER = :RSV-GUEST
               END-EXEC
               PERFORM CHECK-SQL
           END-IF.

      *---------------------------------------------------------------*
      * Invoice layout.
      *---------------------------------------------------------------*
      * One invoice: headings, guest address, stay, folio lines and
      * totals.
       PRINT-INVOICE.
           MOVE ZERO TO WS-PAGE-NO WS-CHARGES WS-TAX WS-PAYMENTS
           PERFORM PRINT-PAGE-HEADINGS
           PERFORM PRINT-GUEST-ADDRESS
           PERFORM PRINT-BLANK-LINE
           PERFORM PRINT-STAY-LINE
           PERFORM PRINT-BLANK-LINE
           WRITE INVOICE-RECORD FROM RL-COLUMNS AFTER ADVANCING 1 LINE
           MOVE ZERO TO WS-PAGE-LINES
           MOVE 'OPEN FOLLINES' TO WS-SQL-WHERE
           EXEC SQL OPEN FOLLINES END-EXEC
           PERFORM CHECK-SQL
           IF NOT WS-STOPPED
               PERFORM FETCH-FOLIO-LINE
           END-IF
           PERFORM UNTIL WS-NO-MORE-ROWS OR WS-STOPPED
               PERFORM PRINT-FOLIO-LINE
               PERFORM FETCH-FOLIO-LINE
           END-PERFORM
           IF NOT WS-FAILED
               EXEC SQL CLOSE FOLLINES END-EXEC
               PERFORM PRINT-TOTALS
           END-IF.

      * The title, address and page lines that head every page.
       PRINT-PAGE-HEADINGS.
           ADD 1 TO WS-PAGE-NO
           MOVE RSV-NUMBER TO RL-T-INVOICE
           MOVE WS-BUS-ISO TO RL-A-DATE
           MOVE WS-PAGE-NO TO RL-P-PAGE
           WRITE INVOICE-RECORD FROM RL-TITLE AFTER ADVANCING PAGE
           WRITE INVOICE-RECORD FROM RL-ADDRESS AFTER ADVANCING 1 LINE
           WRITE INVOICE-RECORD FROM RL-PAGE AFTER ADVANCING 1 LINE.

      * The first name and last name, then the address; blank address
      * lines are left out.
       PRINT-GUEST-ADDRESS.
           MOVE SPACES TO WS-PRINT-LINE
           STRING FUNCTION TRIM (GST-FIRST TRAILING) ' '
                  FUNCTION TRIM (GST-LAST TRAILING)
               DELIMITED BY SIZE INTO WS-PRINT-LINE
           END-STRING
           PERFORM PRINT-TEXT-LINE
           IF GST-ADDR1 NOT = SPACES
               MOVE GST-ADDR1 TO WS-PRINT-LINE
               PERFORM PRINT-TEXT-LINE
           END-IF
           IF GST-ADDR2 NOT = SPACES
               MOVE GST-ADDR2 TO WS-PRINT-LINE
               PERFORM PRINT-TEXT-LINE
           END-IF
           EVALUATE TRUE
               WHEN GST-POSTAL = SPACES AND GST-CITY = SPACES
                   CONTINUE
               WHEN GST-POSTAL = SPACES
                   MOVE GST-CITY TO WS-PRINT-LINE
                   PERFORM PRINT-TEXT-LINE
               WHEN OTHER
                   MOVE SPACES TO WS-PRINT-LINE
                   STRING FUNCTION TRIM (GST-POSTAL TRAILING) ' '
                          GST-CITY
                       DELIMITED BY SIZE INTO WS-PRINT-LINE
                   END-STRING
                   PERFORM PRINT-TEXT-LINE
           END-EVALUATE
           IF GST-COUNTRY NOT = SPACES
               MOVE SPACES TO WS-PRINT-LINE
               STRING 'Country ' GST-COUNTRY
                   DELIMITED BY SIZE INTO WS-PRINT-LINE
               END-STRING
               PERFORM PRINT-TEXT-LINE
           END-IF.

      * Arrival, departure, nights (BR-02), room and guest number.
       PRINT-STAY-LINE.
           MOVE RSV-ARRIVAL TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           CALL 'BIDR02' USING BIDCEDIT
           MOVE ED-DATE TO WS-ARRIVAL-DATE
           MOVE RSV-DEPART TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           CALL 'BIDR02' USING BIDCEDIT
           MOVE ED-DATE TO WS-DEPART-DATE
           MOVE ZERO TO WS-NIGHTS
           IF WS-DEPART-DATE > WS-ARRIVAL-DATE
               COMPUTE WS-NIGHTS =
                   FUNCTION INTEGER-OF-DATE (WS-DEPART-DATE)
                 - FUNCTION INTEGER-OF-DATE (WS-ARRIVAL-DATE)
           END-IF
           MOVE WS-NIGHTS TO WS-NUMBER-EDITED
           PERFORM EDIT-NUMBER
           MOVE RSV-ROOM TO WS-ROOM-TEXT
           MOVE RSV-GUEST TO WS-GUEST-TEXT
           MOVE SPACES TO WS-PRINT-LINE
           MOVE 1 TO WS-LINE-PTR
           STRING 'Stay ' RSV-ARRIVAL ' to ' RSV-DEPART ', '
                  FUNCTION TRIM (WS-NUMBER-TEXT TRAILING)
               DELIMITED BY SIZE INTO WS-PRINT-LINE
               WITH POINTER WS-LINE-PTR
           END-STRING
           IF WS-NIGHTS = 1
               STRING ' night, room ' DELIMITED BY SIZE
                   INTO WS-PRINT-LINE WITH POINTER WS-LINE-PTR
               END-STRING
           ELSE
               STRING ' nights, room ' DELIMITED BY SIZE
                   INTO WS-PRINT-LINE WITH POINTER WS-LINE-PTR
               END-STRING
           END-IF
           STRING WS-ROOM-TEXT ', guest ' WS-GUEST-TEXT
               DELIMITED BY SIZE INTO WS-PRINT-LINE
               WITH POINTER WS-LINE-PTR
           END-STRING
           PERFORM PRINT-TEXT-LINE.

       FETCH-FOLIO-LINE.
           MOVE 'FETCH FOLLINES' TO WS-SQL-WHERE
           EXEC SQL FETCH FOLLINES
               INTO :FOL-SEQ, :FOL-DATE :FOL-DATE-NI, :FOL-CODE,
                    :FOL-DESC, :FOL-AMOUNT, :FOL-TAX, :CHG-KIND
           END-EXEC
           PERFORM CHECK-FETCH.

      * A folio line; the 31st line of a page starts a new page with
      * the headings repeated. Kinds C and S add to the charges, P
      * and R to the payments, and every line to the tax (BR-12).
       PRINT-FOLIO-LINE.
           IF WS-PAGE-LINES NOT < WS-LINES-PER-PAGE
               PERFORM PRINT-PAGE-HEADINGS
               PERFORM PRINT-BLANK-LINE
               WRITE INVOICE-RECORD FROM RL-COLUMNS
                   AFTER ADVANCING 1 LINE
               MOVE ZERO TO WS-PAGE-LINES
           END-IF
           MOVE SPACES TO RL-LINE
           MOVE FOL-SEQ TO RL-L-SEQ
           IF FOL-DATE-NI NOT < ZERO
               MOVE FOL-DATE TO RL-L-DATE
           END-IF
           MOVE FOL-CODE TO RL-L-CODE
           MOVE FOL-DESC TO RL-L-DESC
           MOVE FOL-AMOUNT TO RL-L-AMOUNT
           MOVE FOL-TAX TO RL-L-TAX
           WRITE INVOICE-RECORD FROM RL-LINE AFTER ADVANCING 1 LINE
           ADD 1 TO WS-PAGE-LINES
           EVALUATE CHG-KIND
               WHEN 'C'
               WHEN 'S'
                   ADD FOL-AMOUNT TO WS-CHARGES
               WHEN 'P'
               WHEN 'R'
                   ADD FOL-AMOUNT TO WS-PAYMENTS
           END-EVALUATE
           ADD FOL-TAX TO WS-TAX.

      * Charges, tax, payments and the balance, which is their sum,
      * then the closing line.
       PRINT-TOTALS.
           COMPUTE WS-BALANCE = WS-CHARGES + WS-TAX + WS-PAYMENTS
           PERFORM PRINT-BLANK-LINE
           MOVE 'Charges' TO RL-S-LABEL
           MOVE WS-CHARGES TO RL-S-AMOUNT
           WRITE INVOICE-RECORD FROM RL-SUM AFTER ADVANCING 1 LINE
           MOVE 'Tax' TO RL-S-LABEL
           MOVE WS-TAX TO RL-S-AMOUNT
           WRITE INVOICE-RECORD FROM RL-SUM AFTER ADVANCING 1 LINE
           MOVE 'Payments' TO RL-S-LABEL
           MOVE WS-PAYMENTS TO RL-S-AMOUNT
           WRITE INVOICE-RECORD FROM RL-SUM AFTER ADVANCING 1 LINE
           MOVE 'Balance' TO RL-S-LABEL
           MOVE WS-BALANCE TO RL-S-AMOUNT
           WRITE INVOICE-RECORD FROM RL-SUM AFTER ADVANCING 1 LINE
           PERFORM PRINT-BLANK-LINE
           MOVE 'Thank you for staying at Big Iron Inn.'
               TO WS-PRINT-LINE
           PERFORM PRINT-TEXT-LINE.

       PRINT-TEXT-LINE.
           WRITE INVOICE-RECORD FROM WS-PRINT-LINE
               AFTER ADVANCING 1 LINE.

       PRINT-BLANK-LINE.
           MOVE SPACES TO WS-PRINT-LINE
           PERFORM PRINT-TEXT-LINE.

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

       CHECK-SQL.
           IF SQLCODE NOT = ZERO
               PERFORM SQL-FAILED
           END-IF.

      * An unexpected SQLCODE rolls back the open invoice and stops
      * the job with return code 16; the details go to SYSOUT, since
      * the job log holds messages only. Invoices committed before
      * stay flagged, so a rerun prints only the rest.
       SQL-FAILED.
           MOVE SQLCODE TO WS-SQLCODE-SHOWN
           DISPLAY 'BIDB04 ' WS-SQL-DETAIL
           EXEC SQL ROLLBACK END-EXEC
           MOVE 16 TO WS-RC
           SET WS-FAILED TO TRUE
           SET WS-STOPPED TO TRUE.
