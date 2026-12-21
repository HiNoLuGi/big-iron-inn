       IDENTIFICATION DIVISION.
       PROGRAM-ID. BIDO03.
      *****************************************************************
      * BIDO03: Big Iron Inn reservation list F03, variant D.
      * Transaction BD03, screen BI03A in mapset BIDM03.
      *
      * Lists the reservations of one guest, by arrival date and
      * number over index BIRSVX1, or of one arrival date, by number
      * over index BIRSVX2, twelve lines a page, each joined with its
      * guest. Pseudo-conversational: each task ends with RETURN
      * TRANSID and the context area BIDCCOMM; CA-INPUT keeps the
      * screen, so Clear and attention keys can rebuild it.
      * - Paging state: the selection and the edge keys of the page
      *   shown live in TS queue BIDQ plus EIBTRMID. F8 reads the
      *   rows after the last edge key with a forward cursor (>), F7
      *   the rows before the first edge key with a backward cursor
      *   (<), so every page shows current data.
      * - S beside a line passes control to BIDO02 with action I and
      *   CA-RETURN-FUNCTION F03; F12 there passes control back, and
      *   this program shows the same page again from the queue.
      * The list changes nothing. An unexpected RESP or SQLCODE
      * rolls back and passes control to the error handler BIDE00.
      *****************************************************************
       ENVIRONMENT DIVISION.
       DATA DIVISION.
       WORKING-STORAGE SECTION.
       01  WS-PROGRAM                  PIC X(8)  VALUE 'BIDO03'.
       01  WS-FUNCTION                 PIC X(3)  VALUE 'F03'.
       01  WS-SCREEN-ID                PIC X(5)  VALUE 'BI03A'.
       01  WS-RESP                     PIC S9(8) COMP.
       01  WS-RESP2                    PIC S9(8) COMP.
       01  WS-PAGE-SIZE                PIC 9(2)  VALUE 12.
      * TS queue of this terminal: BIDQ and the terminal identifier.
       01  WS-TS-QUEUE.
           05  WS-TS-PREFIX            PIC X(4)  VALUE 'BIDQ'.
           05  WS-TS-TERMID            PIC X(4).
       01  WS-TS-LENGTH                PIC S9(4) COMP.
       01  WS-TS-ITEM                  PIC S9(4) COMP VALUE 1.
      * The one queue item: the selection and the page shown.
       01  WS-TS-RECORD.
           05  TS-MODE                 PIC X.
               88  TS-BY-GUEST                 VALUE 'G'.
               88  TS-BY-DATE                  VALUE 'D'.
           05  TS-GUEST-NO             PIC 9(6).
           05  TS-ARRIVAL              PIC X(10).
           05  TS-STATUS               PIC X.
      *    The selection as typed, and the guest name shown.
           05  TS-TYPED-GUESTNO        PIC X(6).
           05  TS-TYPED-ARRIVAL        PIC X(10).
           05  TS-GNAME                PIC X(46).
           05  TS-PAGE-NO              PIC 9(3).
           05  TS-FIRST-ARRIVAL        PIC X(10).
           05  TS-FIRST-RESNO          PIC 9(7).
           05  TS-LAST-ARRIVAL         PIC X(10).
           05  TS-LAST-RESNO           PIC 9(7).
      * The screen, kept in CA-INPUT between tasks.
       01  WS-LIST-INPUT.
           05  LI-FIELDS.
               10  LI-GUESTNO          PIC X(6).
               10  LI-ARRIVAL          PIC X(10).
               10  LI-STATUS           PIC X.
               10  LI-SEL              PIC X     OCCURS 12 TIMES.
      *    The selection of the list shown, as typed.
           05  LI-LISTED.
               10  LI-LISTED-GUESTNO   PIC X(6).
               10  LI-LISTED-ARRIVAL   PIC X(10).
               10  LI-LISTED-STATUS    PIC X.
           05  LI-GNAME                PIC X(46).
           05  LI-LINES                PIC 9(2).
           05  LI-LINE                 OCCURS 12 TIMES.
               10  LI-RESNO            PIC X(7).
               10  LI-NAME             PIC X(22).
               10  LI-TYPE             PIC X(3).
               10  LI-ARR              PIC X(10).
               10  LI-DEP              PIC X(10).
               10  LI-GUESTS           PIC X.
               10  LI-ROOM             PIC X(3).
               10  LI-STAT             PIC X(11).
           05  LI-PAGE                 PIC X(8).
           05  LI-MORE                 PIC X(20).
      * Rows read by one cursor pass: a page and one row beyond it.
       01  WS-FETCHED.
           05  WS-FETCH-COUNT          PIC 9(2).
           05  WS-FETCH-ROW            OCCURS 13 TIMES.
               10  FR-LINE.
                   15  FR-RESNO        PIC X(7).
                   15  FR-NAME         PIC X(22).
                   15  FR-TYPE         PIC X(3).
                   15  FR-ARR          PIC X(10).
                   15  FR-DEP          PIC X(10).
                   15  FR-GUESTS       PIC X.
                   15  FR-ROOM         PIC X(3).
                   15  FR-STAT         PIC X(11).
               10  FR-KEY-ARRIVAL      PIC X(10).
               10  FR-KEY-RESNO        PIC 9(7).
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
           05  WS-IX                   PIC 9(2).
           05  WS-FROM                 PIC 9(2).
           05  WS-SEL-COUNT            PIC 9(2).
           05  WS-SEL-LINE             PIC 9(2).
           05  WS-BAD-LINE             PIC 9(2).
           05  WS-ERROR-LINE           PIC 9(2).
           05  WS-PAGE-EDIT            PIC ZZ9.
           05  WS-RESNO-EDIT           PIC 9(7).
           05  WS-ROOM-EDIT            PIC 9(3).
           05  WS-GUESTS-EDIT          PIC 9.
      *    Rows exist before or after the page shown.
           05  WS-MORE-BACK            PIC X.
               88  WS-HAS-PREVIOUS             VALUE 'Y'.
           05  WS-MORE-FORWARD         PIC X.
               88  WS-HAS-NEXT                 VALUE 'Y'.
      *    Cursor pass: GF guest forward, GB guest backward, DF date
      *    forward, DB date backward.
           05  WS-CURSOR-ID            PIC X(2).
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
               88  WS-ERROR-GUESTNO            VALUE 'G'.
               88  WS-ERROR-ARRIVAL            VALUE 'A'.
               88  WS-ERROR-STATUS             VALUE 'S'.
               88  WS-ERROR-SELECTION          VALUE 'L'.
           05  WS-QUEUE-STATE          PIC X.
               88  WS-QUEUE-FOUND              VALUE 'F'.
               88  WS-QUEUE-MISSING            VALUE 'M'.
       01  WS-DATE-TEXT                PIC X(10).
       01  WS-MESSAGE                  PIC X(79).
           EXEC SQL INCLUDE SQLCA END-EXEC.
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
      * Cursor inputs: the selection, the status range and the edge.
       01  WS-HOST.
           05  WS-H-GUEST              PIC S9(6) USAGE COMP-3.
           05  WS-H-ARRIVAL            PIC X(10).
      *    A status filter selects one code; blank selects A to Z.
           05  WS-H-STATUS-LOW         PIC X.
           05  WS-H-STATUS-HIGH        PIC X.
           05  WS-H-EDGE-ARRIVAL       PIC X(10).
           05  WS-H-EDGE-RESNO         PIC S9(7) USAGE COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
       COPY BIDCCTL.
       COPY BIDCRSV.
       COPY BIDCGST.
      * Guest list, forward: rows after the edge key in BIRSVX1 order.
           EXEC SQL DECLARE GUEST_FWD CURSOR FOR
               SELECT R.RSV_NUMBER, R.RSV_TYPE, R.RSV_ARRIVAL,
                      R.RSV_DEPART, R.RSV_GUESTS, R.RSV_ROOM,
                      R.RSV_STATUS, G.GST_LAST, G.GST_FIRST
                 FROM BIRSV R INNER JOIN BIGST G
                   ON G.GST_NUMBER = R.RSV_GUEST
                WHERE R.RSV_GUEST = :WS-H-GUEST
                  AND R.RSV_STATUS BETWEEN :WS-H-STATUS-LOW
                                       AND :WS-H-STATUS-HIGH
                  AND (R.RSV_ARRIVAL > DATE(:WS-H-EDGE-ARRIVAL)
                       OR (R.RSV_ARRIVAL = DATE(:WS-H-EDGE-ARRIVAL)
                           AND R.RSV_NUMBER > :WS-H-EDGE-RESNO))
                ORDER BY R.RSV_ARRIVAL, R.RSV_NUMBER
           END-EXEC.
      * Guest list, backward: rows before the edge key, nearest first.
           EXEC SQL DECLARE GUEST_BWD CURSOR FOR
               SELECT R.RSV_NUMBER, R.RSV_TYPE, R.RSV_ARRIVAL,
                      R.RSV_DEPART, R.RSV_GUESTS, R.RSV_ROOM,
                      R.RSV_STATUS, G.GST_LAST, G.GST_FIRST
                 FROM BIRSV R INNER JOIN BIGST G
                   ON G.GST_NUMBER = R.RSV_GUEST
                WHERE R.RSV_GUEST = :WS-H-GUEST
                  AND R.RSV_STATUS BETWEEN :WS-H-STATUS-LOW
                                       AND :WS-H-STATUS-HIGH
                  AND (R.RSV_ARRIVAL < DATE(:WS-H-EDGE-ARRIVAL)
                       OR (R.RSV_ARRIVAL = DATE(:WS-H-EDGE-ARRIVAL)
                           AND R.RSV_NUMBER < :WS-H-EDGE-RESNO))
                ORDER BY R.RSV_ARRIVAL DESC, R.RSV_NUMBER DESC
           END-EXEC.
      * Date list, forward: rows after the edge number, over BIRSVX2.
           EXEC SQL DECLARE DATE_FWD CURSOR FOR
               SELECT R.RSV_NUMBER, R.RSV_TYPE, R.RSV_ARRIVAL,
                      R.RSV_DEPART, R.RSV_GUESTS, R.RSV_ROOM,
                      R.RSV_STATUS, G.GST_LAST, G.GST_FIRST
                 FROM BIRSV R INNER JOIN BIGST G
                   ON G.GST_NUMBER = R.RSV_GUEST
                WHERE R.RSV_ARRIVAL = DATE(:WS-H-ARRIVAL)
                  AND R.RSV_STATUS BETWEEN :WS-H-STATUS-LOW
                                       AND :WS-H-STATUS-HIGH
                  AND R.RSV_NUMBER > :WS-H-EDGE-RESNO
                ORDER BY R.RSV_NUMBER
           END-EXEC.
      * Date list, backward: rows before the edge number.
           EXEC SQL DECLARE DATE_BWD CURSOR FOR
               SELECT R.RSV_NUMBER, R.RSV_TYPE, R.RSV_ARRIVAL,
                      R.RSV_DEPART, R.RSV_GUESTS, R.RSV_ROOM,
                      R.RSV_STATUS, G.GST_LAST, G.GST_FIRST
                 FROM BIRSV R INNER JOIN BIGST G
                   ON G.GST_NUMBER = R.RSV_GUEST
                WHERE R.RSV_ARRIVAL = DATE(:WS-H-ARRIVAL)
                  AND R.RSV_STATUS BETWEEN :WS-H-STATUS-LOW
                                       AND :WS-H-STATUS-HIGH
                  AND R.RSV_NUMBER < :WS-H-EDGE-RESNO
                ORDER BY R.RSV_NUMBER DESC
           END-EXEC.
       COPY BIDCCOMM.
       COPY BIDCATTR.
       COPY BIDCEDIT.
       COPY BIDCERR.
       COPY BIDM03.
      * The twelve list lines of BI03A as a table. The symbolic map
      * gives each named field a 2-byte length, an attribute byte, a
      * color and a highlight byte, then its data; 110 bytes of prefix
      * and header fields come before line 1 (BIDM03 keeps the fields
      * of one line together and in this order).
       01  BI03AR REDEFINES BI03AI.
           05  FILLER                  PIC X(110).
           05  MR-LINE                 OCCURS 12 TIMES.
               10  MR-SEL-L            PIC S9(4) COMP.
               10  MR-SEL-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-SEL              PIC X.
               10  MR-RES-L            PIC S9(4) COMP.
               10  MR-RES-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-RES              PIC X(7).
               10  MR-NAM-L            PIC S9(4) COMP.
               10  MR-NAM-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-NAM              PIC X(22).
               10  MR-TYP-L            PIC S9(4) COMP.
               10  MR-TYP-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-TYP              PIC X(3).
               10  MR-ARR-L            PIC S9(4) COMP.
               10  MR-ARR-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-ARR              PIC X(10).
               10  MR-DEP-L            PIC S9(4) COMP.
               10  MR-DEP-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-DEP              PIC X(10).
               10  MR-GST-L            PIC S9(4) COMP.
               10  MR-GST-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-GST              PIC X.
               10  MR-ROM-L            PIC S9(4) COMP.
               10  MR-ROM-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-ROM              PIC X(3).
               10  MR-STA-L            PIC S9(4) COMP.
               10  MR-STA-A            PIC X.
               10  FILLER              PIC X(2).
               10  MR-STA              PIC X(11).
           05  FILLER                  PIC X(122).
       COPY DFHAID.
       LINKAGE SECTION.
       01  DFHCOMMAREA                 PIC X(4096).
       PROCEDURE DIVISION.
       LIST-MAIN.
           EXEC CICS HANDLE ABEND PROGRAM('BIDE00') END-EXEC
           IF EIBCALEN = LENGTH OF BIDCCOMM
               MOVE DFHCOMMAREA (1:LENGTH OF BIDCCOMM) TO BIDCCOMM
           ELSE
               INITIALIZE BIDCCOMM
           END-IF
           MOVE EIBTRMID TO WS-TS-TERMID
           PERFORM READ-CONTROL
           SET WS-NO-ERROR TO TRUE
           MOVE SPACES TO WS-MESSAGE
           EVALUATE TRUE
               WHEN EIBCALEN = 0 OR NOT CA-VALID
                   PERFORM START-LIST
               WHEN CA-PROGRAM = 'BIDO02'
                AND CA-RETURN-FUNCTION = WS-FUNCTION
                   PERFORM RESUME-LIST
               WHEN CA-PROGRAM NOT = WS-PROGRAM
                   PERFORM START-LIST
               WHEN OTHER
                   MOVE CA-INPUT (1:LENGTH OF WS-LIST-INPUT)
                     TO WS-LIST-INPUT
                   PERFORM SET-CONTEXT
                   EVALUATE EIBAID
                       WHEN DFHENTER
                           PERFORM CHECK-ENTRIES
                       WHEN DFHPF3
                           PERFORM RETURN-TO-MENU
                       WHEN DFHPF7
                           PERFORM PAGE-BACK
                       WHEN DFHPF8
                           PERFORM PAGE-FORWARD
                       WHEN DFHPF12
                           PERFORM CLEAR-SCREEN
                       WHEN OTHER
                           PERFORM REJECT-KEY
                   END-EVALUATE
           END-EVALUATE
           EXEC CICS RETURN TRANSID('BD03')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'LIST-MAIN' TO ER-PARAGRAPH
           MOVE 'RETURN TRANSID BD03' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      *---------------------------------------------------------------*
      * Session handling: first entry, return from F02, keys, screen.
      *---------------------------------------------------------------*

      * An empty screen; a queue left by an earlier list goes away.
       START-LIST.
           IF EIBCALEN = 0 OR NOT CA-VALID
               INITIALIZE BIDCCOMM
               SET CA-VALID TO TRUE
           END-IF
           PERFORM SET-CONTEXT
           PERFORM CLEAR-SCREEN.

      * F12 in F02: the page shown before S, read again from its first
      * edge key, so the lines show current data.
       RESUME-LIST.
           PERFORM SET-CONTEXT
           MOVE SPACES TO CA-RETURN-FUNCTION CA-LINK-ACTION
           MOVE ZERO TO CA-RETURN-PAGE
           INITIALIZE WS-LIST-INPUT
           PERFORM READ-QUEUE
           IF WS-QUEUE-MISSING
               PERFORM CLEAR-SCREEN
           ELSE
               MOVE TS-TYPED-GUESTNO TO LI-GUESTNO LI-LISTED-GUESTNO
               MOVE TS-TYPED-ARRIVAL TO LI-ARRIVAL LI-LISTED-ARRIVAL
               MOVE TS-STATUS TO LI-STATUS LI-LISTED-STATUS
               MOVE TS-GNAME TO LI-GNAME
               PERFORM SET-CURSOR-INPUTS
               MOVE TS-FIRST-ARRIVAL TO WS-H-EDGE-ARRIVAL
               COMPUTE WS-H-EDGE-RESNO = TS-FIRST-RESNO - 1
               PERFORM FETCH-FORWARD
               IF WS-FETCH-COUNT = ZERO
                   PERFORM LIST-FIRST-PAGE
               ELSE
                   PERFORM SHOW-FORWARD-PAGE
                   PERFORM WRITE-QUEUE
               END-IF
               SET WS-SEND-ERASE TO TRUE
               PERFORM SEND-SCREEN
           END-IF.

       SET-CONTEXT.
           MOVE WS-PROGRAM TO CA-PROGRAM
           MOVE WS-FUNCTION TO CA-FUNCTION
           MOVE WS-SCREEN-ID TO CA-SCREEN
           MOVE CTL-AUDIT-STATE TO CA-AUDIT-STATE
           SET CA-STATE-ENTRY TO TRUE.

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
           MOVE ED-DATE TO CA-BUSINESS-DATE.

       RETURN-TO-MENU.
           PERFORM DELETE-QUEUE
           MOVE SPACES TO CA-INPUT CA-NEXT-MSG-ID
           MOVE ZERO TO CA-PAGE-NO
           EXEC CICS XCTL PROGRAM('BIDO00')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'RETURN-TO-MENU' TO ER-PARAGRAPH
           MOVE 'XCTL BIDO00' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      * F12: an empty screen and no list.
       CLEAR-SCREEN.
           PERFORM DELETE-QUEUE
           INITIALIZE WS-LIST-INPUT
           MOVE ZERO TO CA-PAGE-NO CA-RES-NO
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * Clear and attention keys send no data, so the screen comes
      * back from the context area.
       REJECT-KEY.
           MOVE 'BI002E' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE
           SET WS-SEND-ERASE TO TRUE
           PERFORM SEND-SCREEN.

      * Inputs fold to upper case; underscores and nulls are blanks.
       RECEIVE-SCREEN.
           EXEC CICS RECEIVE MAP('BI03A') MAPSET('BIDM03')
                INTO(BI03AI)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   MOVE GUESTNOI TO LI-GUESTNO
                   MOVE ARRIVALI TO LI-ARRIVAL
                   MOVE STATUSI TO LI-STATUS
                   PERFORM VARYING WS-IX FROM 1 BY 1
                           UNTIL WS-IX > WS-PAGE-SIZE
                       MOVE MR-SEL (WS-IX) TO LI-SEL (WS-IX)
                   END-PERFORM
               WHEN DFHRESP(MAPFAIL)
                   MOVE SPACES TO LI-FIELDS
               WHEN OTHER
                   MOVE 'RECEIVE-SCREEN' TO ER-PARAGRAPH
                   MOVE 'RECEIVE MAP BI03A' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE
           INSPECT LI-FIELDS REPLACING ALL '_' BY SPACE
                                       ALL LOW-VALUE BY SPACE
           MOVE FUNCTION UPPER-CASE (LI-FIELDS) TO LI-FIELDS.

      * Builds BI03A from WS-LIST-INPUT and keeps that copy in the
      * context area. Unused lines go dark and protected.
       SEND-SCREEN.
           MOVE LOW-VALUES TO BI03AO
           MOVE WS-DATE-TEXT TO HDDATEO
           MOVE LI-GUESTNO TO GUESTNOO
           MOVE LI-GNAME TO GNAMEO
           MOVE LI-ARRIVAL TO ARRIVALO
           MOVE LI-STATUS TO STATUSO
           MOVE AT-UNPROT-FSET TO GUESTNOA ARRIVALA STATUSA
           PERFORM VARYING WS-IX FROM 1 BY 1
                   UNTIL WS-IX > WS-PAGE-SIZE
               PERFORM SEND-LINE
           END-PERFORM
           MOVE LI-PAGE TO PAGENOO
           MOVE LI-MORE TO MOREO
           PERFORM SET-CURSOR
           MOVE WS-MESSAGE TO MSGLINEO
           MOVE WS-LIST-INPUT TO CA-INPUT (1:LENGTH OF WS-LIST-INPUT)
           IF WS-SEND-ERASE
               EXEC CICS SEND MAP('BI03A') MAPSET('BIDM03')
                    FROM(BI03AO)
                    ERASE
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           ELSE
               EXEC CICS SEND MAP('BI03A') MAPSET('BIDM03')
                    FROM(BI03AO)
                    DATAONLY
                    CURSOR
                    FREEKB
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'SEND-SCREEN' TO ER-PARAGRAPH
               MOVE 'SEND MAP BI03A' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * Every attribute is sent, so DATAONLY never leaves a line dark
      * or open from an earlier page.
       SEND-LINE.
           IF WS-IX > LI-LINES
               MOVE SPACES TO MR-SEL (WS-IX) MR-RES (WS-IX)
                              MR-NAM (WS-IX) MR-TYP (WS-IX)
                              MR-ARR (WS-IX) MR-DEP (WS-IX)
                              MR-GST (WS-IX) MR-ROM (WS-IX)
                              MR-STA (WS-IX)
               MOVE AT-ASKIP-DRK TO MR-SEL-A (WS-IX) MR-RES-A (WS-IX)
                                    MR-NAM-A (WS-IX) MR-TYP-A (WS-IX)
                                    MR-ARR-A (WS-IX) MR-DEP-A (WS-IX)
                                    MR-GST-A (WS-IX) MR-ROM-A (WS-IX)
                                    MR-STA-A (WS-IX)
           ELSE
               MOVE LI-SEL (WS-IX) TO MR-SEL (WS-IX)
               MOVE LI-RESNO (WS-IX) TO MR-RES (WS-IX)
               MOVE LI-NAME (WS-IX) TO MR-NAM (WS-IX)
               MOVE LI-TYPE (WS-IX) TO MR-TYP (WS-IX)
               MOVE LI-ARR (WS-IX) TO MR-ARR (WS-IX)
               MOVE LI-DEP (WS-IX) TO MR-DEP (WS-IX)
               MOVE LI-GUESTS (WS-IX) TO MR-GST (WS-IX)
               MOVE LI-ROOM (WS-IX) TO MR-ROM (WS-IX)
               MOVE LI-STAT (WS-IX) TO MR-STA (WS-IX)
               MOVE AT-UNPROT-FSET TO MR-SEL-A (WS-IX)
               MOVE AT-ASKIP TO MR-RES-A (WS-IX) MR-NAM-A (WS-IX)
                                MR-TYP-A (WS-IX) MR-ARR-A (WS-IX)
                                MR-DEP-A (WS-IX) MR-GST-A (WS-IX)
                                MR-ROM-A (WS-IX) MR-STA-A (WS-IX)
           END-IF.

      * The field in error turns bright and takes the cursor; without
      * an error the cursor rests on the guest number.
       SET-CURSOR.
           EVALUATE TRUE
               WHEN WS-ERROR-ARRIVAL
                   MOVE AT-UNPROT-BRT-FSET TO ARRIVALA
                   MOVE AT-CURSOR-LENGTH TO ARRIVALL
               WHEN WS-ERROR-STATUS
                   MOVE AT-UNPROT-BRT-FSET TO STATUSA
                   MOVE AT-CURSOR-LENGTH TO STATUSL
               WHEN WS-ERROR-SELECTION
                   MOVE AT-UNPROT-BRT-FSET TO MR-SEL-A (WS-ERROR-LINE)
                   MOVE AT-CURSOR-LENGTH TO MR-SEL-L (WS-ERROR-LINE)
               WHEN WS-ERROR-GUESTNO
                   MOVE AT-UNPROT-BRT-FSET TO GUESTNOA
                   MOVE AT-CURSOR-LENGTH TO GUESTNOL
               WHEN OTHER
                   MOVE AT-CURSOR-LENGTH TO GUESTNOL
           END-EVALUATE.

      *---------------------------------------------------------------*
      * Enter: a new list, or the line marked S.
      *---------------------------------------------------------------*

      * With a list shown and its selection unchanged, Enter acts on
      * the S column; otherwise it lists afresh.
       CHECK-ENTRIES.
           PERFORM RECEIVE-SCREEN
           MOVE ZERO TO WS-SEL-COUNT
           PERFORM VARYING WS-IX FROM 1 BY 1
                   UNTIL WS-IX > LI-LINES
               IF LI-SEL (WS-IX) NOT = SPACE
                   ADD 1 TO WS-SEL-COUNT
               END-IF
           END-PERFORM
           IF CA-PAGE-NO > ZERO
              AND WS-SEL-COUNT > ZERO
              AND LI-GUESTNO = LI-LISTED-GUESTNO
              AND LI-ARRIVAL = LI-LISTED-ARRIVAL
              AND LI-STATUS = LI-LISTED-STATUS
               PERFORM CHECK-SELECTION
           ELSE
               PERFORM CHECK-SELECTION-FIELDS
               IF WS-NO-ERROR
                   PERFORM START-NEW-LIST
               END-IF
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * Top to bottom: BI301E, BI025E, BI012E, BI006E, BI302E.
       CHECK-SELECTION-FIELDS.
           EVALUATE TRUE
               WHEN LI-GUESTNO = SPACES AND LI-ARRIVAL = SPACES
               WHEN LI-GUESTNO NOT = SPACES AND LI-ARRIVAL NOT = SPACES
                   MOVE 'BI301E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-GUESTNO TO TRUE
               WHEN LI-GUESTNO NOT = SPACES
                   PERFORM CHECK-GUEST
               WHEN OTHER
                   PERFORM CHECK-ARRIVAL
           END-EVALUATE
           IF WS-NO-ERROR
               IF LI-STATUS NOT = SPACE AND NOT = 'B' AND NOT = 'I'
                  AND NOT = 'O' AND NOT = 'C' AND NOT = 'N'
                   MOVE 'BI302E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-STATUS TO TRUE
               END-IF
           END-IF.

      * The guest must be on file; its name heads the list.
       CHECK-GUEST.
           MOVE LI-GUESTNO TO WS-NUM-TEXT
           PERFORM PARSE-NUMBER
           IF NOT WS-NUM-GOOD OR WS-NUM-VALUE > 999999
               MOVE 'BI025E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-GUESTNO TO TRUE
           ELSE
               MOVE WS-NUM-VALUE TO GST-NUMBER TS-GUEST-NO
               EXEC SQL
                   SELECT GST_LAST, GST_FIRST
                     INTO :GST-LAST, :GST-FIRST
                     FROM BIGST
                    WHERE GST_NUMBER = :GST-NUMBER
               END-EXEC
               EVALUATE SQLCODE
                   WHEN 0
                       SET TS-BY-GUEST TO TRUE
                       MOVE SPACES TO TS-ARRIVAL TS-GNAME
                       STRING FUNCTION TRIM (GST-LAST)
                                  DELIMITED BY SIZE
                              ', ' DELIMITED BY SIZE
                              FUNCTION TRIM (GST-FIRST)
                                  DELIMITED BY SIZE
                         INTO TS-GNAME
                       END-STRING
                   WHEN +100
                       MOVE 'BI012E' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                       SET WS-ERROR-GUESTNO TO TRUE
                   WHEN OTHER
                       MOVE 'CHECK-GUEST' TO ER-PARAGRAPH
                       MOVE 'SELECT BIGST' TO ER-COMMAND
                       PERFORM SQL-FAILURE
               END-EVALUATE
           END-IF.

      * BI006E: a valid calendar date as YYYY-MM-DD.
       CHECK-ARRIVAL.
           MOVE LI-ARRIVAL TO ED-DATE-TEXT
           SET ED-DATE-TO-NUMBER TO TRUE
           PERFORM CALL-EDIT-SERVICES
           IF ED-RC-OK
               SET TS-BY-DATE TO TRUE
               MOVE ZERO TO TS-GUEST-NO
               MOVE LI-ARRIVAL TO TS-ARRIVAL
               MOVE SPACES TO TS-GNAME
           ELSE
               MOVE 'BI006E' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
               SET WS-ERROR-ARRIVAL TO TRUE
           END-IF.

      * Page 1 of a valid selection, BI304I, or BI303W for no match.
       START-NEW-LIST.
           MOVE LI-STATUS TO TS-STATUS
           MOVE LI-GUESTNO TO TS-TYPED-GUESTNO LI-LISTED-GUESTNO
           MOVE LI-ARRIVAL TO TS-TYPED-ARRIVAL LI-LISTED-ARRIVAL
           MOVE LI-STATUS TO LI-LISTED-STATUS
           MOVE TS-GNAME TO LI-GNAME
           MOVE ZERO TO TS-PAGE-NO
           PERFORM SET-CURSOR-INPUTS
           PERFORM LIST-FIRST-PAGE.

      * Page 1 from the lowest key; the queue is written anew.
       LIST-FIRST-PAGE.
           PERFORM DELETE-QUEUE
           MOVE '0001-01-01' TO WS-H-EDGE-ARRIVAL
           MOVE ZERO TO WS-H-EDGE-RESNO TS-PAGE-NO
           PERFORM FETCH-FORWARD
           IF WS-FETCH-COUNT = ZERO
               PERFORM CLEAR-LINES
               MOVE ZERO TO CA-PAGE-NO
               MOVE 'BI303W' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               PERFORM SHOW-FORWARD-PAGE
               PERFORM WRITE-QUEUE
           END-IF.

      * BI306E for any mark but S, then BI305E for more than one S;
      * one S opens the reservation in F02 with action I.
       CHECK-SELECTION.
           MOVE ZERO TO WS-SEL-COUNT WS-SEL-LINE WS-BAD-LINE
           PERFORM VARYING WS-IX FROM 1 BY 1
                   UNTIL WS-IX > LI-LINES
               EVALUATE LI-SEL (WS-IX)
                   WHEN SPACE
                       CONTINUE
                   WHEN 'S'
                       ADD 1 TO WS-SEL-COUNT
                       IF WS-SEL-LINE = ZERO
                           MOVE WS-IX TO WS-SEL-LINE
                       END-IF
                   WHEN OTHER
                       IF WS-BAD-LINE = ZERO
                           MOVE WS-IX TO WS-BAD-LINE
                       END-IF
               END-EVALUATE
           END-PERFORM
           EVALUATE TRUE
               WHEN WS-BAD-LINE > ZERO
                   MOVE 'BI306E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-SELECTION TO TRUE
                   MOVE WS-BAD-LINE TO WS-ERROR-LINE
               WHEN WS-SEL-COUNT > 1
                   MOVE 'BI305E' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
                   SET WS-ERROR-SELECTION TO TRUE
                   MOVE WS-SEL-LINE TO WS-ERROR-LINE
               WHEN OTHER
                   PERFORM OPEN-RESERVATION
           END-EVALUATE.

      * The reservation opens with its current data in BI02A, even
      * when it no longer matches the selection.
       OPEN-RESERVATION.
           MOVE LI-RESNO (WS-SEL-LINE) TO WS-RESNO-EDIT
           MOVE WS-RESNO-EDIT TO CA-RES-NO
           MOVE 'I' TO CA-LINK-ACTION
           MOVE 'F03' TO CA-RETURN-FUNCTION
           MOVE CA-PAGE-NO TO CA-RETURN-PAGE
           MOVE LI-LISTED TO CA-RETURN-INPUT
           MOVE SPACES TO CA-INPUT CA-NEXT-MSG-ID
           EXEC CICS XCTL PROGRAM('BIDO02')
                COMMAREA(BIDCCOMM)
                LENGTH(LENGTH OF BIDCCOMM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           MOVE 'OPEN-RESERVATION' TO ER-PARAGRAPH
           MOVE 'XCTL BIDO02' TO ER-COMMAND
           PERFORM CICS-FAILURE.

      *---------------------------------------------------------------*
      * F7 and F8: one page back or forward from the edge keys.
      *---------------------------------------------------------------*

      * F8: the rows after the last edge key; none means BI015W.
       PAGE-FORWARD.
           PERFORM RECEIVE-SCREEN
           PERFORM READ-QUEUE
           IF CA-PAGE-NO = ZERO OR WS-QUEUE-MISSING
               MOVE 'BI015W' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               PERFORM RESTORE-LISTED
               MOVE TS-LAST-ARRIVAL TO WS-H-EDGE-ARRIVAL
               MOVE TS-LAST-RESNO TO WS-H-EDGE-RESNO
               PERFORM FETCH-FORWARD
               IF WS-FETCH-COUNT = ZERO
                   MOVE 'BI015W' TO ED-MSG-ID
                   PERFORM FORMAT-MESSAGE
               ELSE
                   ADD 1 TO TS-PAGE-NO
                   PERFORM SHOW-FORWARD-PAGE
                   PERFORM WRITE-QUEUE
               END-IF
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * F7: the rows before the first edge key; none means BI014W.
      * Fewer rows than a page means the list start moved, so page 1
      * shows afresh.
       PAGE-BACK.
           PERFORM RECEIVE-SCREEN
           PERFORM READ-QUEUE
           IF CA-PAGE-NO = ZERO OR WS-QUEUE-MISSING
               MOVE 'BI014W' TO ED-MSG-ID
               PERFORM FORMAT-MESSAGE
           ELSE
               PERFORM RESTORE-LISTED
               MOVE TS-FIRST-ARRIVAL TO WS-H-EDGE-ARRIVAL
               MOVE TS-FIRST-RESNO TO WS-H-EDGE-RESNO
               PERFORM FETCH-BACKWARD
               EVALUATE TRUE
                   WHEN WS-FETCH-COUNT = ZERO
                       MOVE 'BI014W' TO ED-MSG-ID
                       PERFORM FORMAT-MESSAGE
                   WHEN WS-FETCH-COUNT < WS-PAGE-SIZE
                       PERFORM LIST-FIRST-PAGE
                   WHEN OTHER
                       PERFORM SHOW-BACKWARD-PAGE
                       PERFORM WRITE-QUEUE
               END-EVALUATE
           END-IF
           SET WS-SEND-DATA TO TRUE
           PERFORM SEND-SCREEN.

      * The page keys act on the selection listed, not on new typing.
       RESTORE-LISTED.
           MOVE LI-LISTED-GUESTNO TO LI-GUESTNO
           MOVE LI-LISTED-ARRIVAL TO LI-ARRIVAL
           MOVE LI-LISTED-STATUS TO LI-STATUS
           PERFORM SET-CURSOR-INPUTS.

      * Rows 1 to 12 of a forward pass in order; a 13th means more.
       SHOW-FORWARD-PAGE.
           IF TS-PAGE-NO = ZERO
               MOVE 1 TO TS-PAGE-NO
           END-IF
           PERFORM CLEAR-LINES
           PERFORM VARYING WS-IX FROM 1 BY 1
                   UNTIL WS-IX > WS-FETCH-COUNT
                      OR WS-IX > WS-PAGE-SIZE
               MOVE FR-LINE (WS-IX) TO LI-LINE (WS-IX)
               MOVE WS-IX TO LI-LINES
           END-PERFORM
           MOVE FR-KEY-ARRIVAL (1) TO TS-FIRST-ARRIVAL
           MOVE FR-KEY-RESNO (1) TO TS-FIRST-RESNO
           MOVE FR-KEY-ARRIVAL (LI-LINES) TO TS-LAST-ARRIVAL
           MOVE FR-KEY-RESNO (LI-LINES) TO TS-LAST-RESNO
           MOVE 'N' TO WS-MORE-BACK WS-MORE-FORWARD
           IF TS-PAGE-NO > 1
               SET WS-HAS-PREVIOUS TO TRUE
           END-IF
           IF WS-FETCH-COUNT > WS-PAGE-SIZE
               SET WS-HAS-NEXT TO TRUE
           END-IF
           PERFORM SHOW-PAGE-STATE.

      * Rows 12 down to 1 of a backward pass; a 13th means more before.
       SHOW-BACKWARD-PAGE.
           PERFORM CLEAR-LINES
           MOVE WS-PAGE-SIZE TO WS-FROM
           PERFORM VARYING WS-IX FROM 1 BY 1
                   UNTIL WS-IX > WS-PAGE-SIZE
               MOVE FR-LINE (WS-FROM) TO LI-LINE (WS-IX)
               SUBTRACT 1 FROM WS-FROM
           END-PERFORM
           MOVE WS-PAGE-SIZE TO LI-LINES
           MOVE FR-KEY-ARRIVAL (WS-PAGE-SIZE) TO TS-FIRST-ARRIVAL
           MOVE FR-KEY-RESNO (WS-PAGE-SIZE) TO TS-FIRST-RESNO
           MOVE FR-KEY-ARRIVAL (1) TO TS-LAST-ARRIVAL
           MOVE FR-KEY-RESNO (1) TO TS-LAST-RESNO
           SET WS-HAS-NEXT TO TRUE
           MOVE 'N' TO WS-MORE-BACK
           IF WS-FETCH-COUNT > WS-PAGE-SIZE
               SET WS-HAS-PREVIOUS TO TRUE
               IF TS-PAGE-NO > 2
                   SUBTRACT 1 FROM TS-PAGE-NO
               ELSE
                   MOVE 2 TO TS-PAGE-NO
               END-IF
           ELSE
               MOVE 1 TO TS-PAGE-NO
           END-IF
           PERFORM SHOW-PAGE-STATE.

      * Page n, the paging keys that lead further and BI304I.
       SHOW-PAGE-STATE.
           MOVE TS-PAGE-NO TO CA-PAGE-NO WS-PAGE-EDIT
           MOVE SPACES TO LI-PAGE LI-MORE
           STRING 'Page ' DELIMITED BY SIZE
                  FUNCTION TRIM (WS-PAGE-EDIT) DELIMITED BY SIZE
             INTO LI-PAGE
           END-STRING
           EVALUATE TRUE
               WHEN WS-HAS-PREVIOUS AND WS-HAS-NEXT
                   MOVE 'More: F7 F8' TO LI-MORE
               WHEN WS-HAS-PREVIOUS
                   MOVE 'More: F7' TO LI-MORE
               WHEN WS-HAS-NEXT
                   MOVE 'More: F8' TO LI-MORE
           END-EVALUATE
           MOVE SPACES TO ED-VALUES
           MOVE FUNCTION TRIM (WS-PAGE-EDIT) TO ED-VALUE (1)
           MOVE 'BI304I' TO ED-MSG-ID
           PERFORM FORMAT-MESSAGE-VALUES.

       CLEAR-LINES.
           MOVE SPACES TO LI-PAGE LI-MORE
           PERFORM VARYING WS-IX FROM 1 BY 1
                   UNTIL WS-IX > WS-PAGE-SIZE
               MOVE SPACES TO LI-LINE (WS-IX) LI-SEL (WS-IX)
           END-PERFORM
           MOVE ZERO TO LI-LINES.

      * Cursor inputs from the selection kept in the queue record.
       SET-CURSOR-INPUTS.
           MOVE TS-GUEST-NO TO WS-H-GUEST
           MOVE TS-ARRIVAL TO WS-H-ARRIVAL
           IF TS-STATUS = SPACE
               MOVE 'A' TO WS-H-STATUS-LOW
               MOVE 'Z' TO WS-H-STATUS-HIGH
           ELSE
               MOVE TS-STATUS TO WS-H-STATUS-LOW WS-H-STATUS-HIGH
           END-IF.

      *---------------------------------------------------------------*
      * Cursor passes: up to 13 rows after or before the edge key.
      *---------------------------------------------------------------*

       FETCH-FORWARD.
           IF TS-BY-GUEST
               MOVE 'GF' TO WS-CURSOR-ID
           ELSE
               MOVE 'DF' TO WS-CURSOR-ID
           END-IF
           PERFORM FETCH-PAGE.

       FETCH-BACKWARD.
           IF TS-BY-GUEST
               MOVE 'GB' TO WS-CURSOR-ID
           ELSE
               MOVE 'DB' TO WS-CURSOR-ID
           END-IF
           PERFORM FETCH-PAGE.

       FETCH-PAGE.
           MOVE ZERO TO WS-FETCH-COUNT
           PERFORM OPEN-CURSOR
           PERFORM FETCH-ROW
           PERFORM UNTIL SQLCODE = +100
                      OR WS-FETCH-COUNT > WS-PAGE-SIZE
               ADD 1 TO WS-FETCH-COUNT
               PERFORM KEEP-ROW
               IF WS-FETCH-COUNT NOT > WS-PAGE-SIZE
                   PERFORM FETCH-ROW
               END-IF
           END-PERFORM
           PERFORM CLOSE-CURSOR.

       OPEN-CURSOR.
           EVALUATE WS-CURSOR-ID
               WHEN 'GF'
                   EXEC SQL OPEN GUEST_FWD END-EXEC
               WHEN 'GB'
                   EXEC SQL OPEN GUEST_BWD END-EXEC
               WHEN 'DF'
                   EXEC SQL OPEN DATE_FWD END-EXEC
               WHEN OTHER
                   EXEC SQL OPEN DATE_BWD END-EXEC
           END-EVALUATE
           IF SQLCODE NOT = 0
               MOVE 'OPEN-CURSOR' TO ER-PARAGRAPH
               STRING 'OPEN CURSOR ' WS-CURSOR-ID DELIMITED BY SIZE
                 INTO ER-COMMAND
               END-STRING
               PERFORM SQL-FAILURE
           END-IF.

       FETCH-ROW.
           EVALUATE WS-CURSOR-ID
               WHEN 'GF'
                   EXEC SQL
                       FETCH GUEST_FWD
                        INTO :RSV-NUMBER, :RSV-TYPE,
                             :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                             :RSV-DEPART :RSV-DEPART-NI, :RSV-GUESTS,
                             :RSV-ROOM, :RSV-STATUS,
                             :GST-LAST, :GST-FIRST
                   END-EXEC
               WHEN 'GB'
                   EXEC SQL
                       FETCH GUEST_BWD
                        INTO :RSV-NUMBER, :RSV-TYPE,
                             :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                             :RSV-DEPART :RSV-DEPART-NI, :RSV-GUESTS,
                             :RSV-ROOM, :RSV-STATUS,
                             :GST-LAST, :GST-FIRST
                   END-EXEC
               WHEN 'DF'
                   EXEC SQL
                       FETCH DATE_FWD
                        INTO :RSV-NUMBER, :RSV-TYPE,
                             :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                             :RSV-DEPART :RSV-DEPART-NI, :RSV-GUESTS,
                             :RSV-ROOM, :RSV-STATUS,
                             :GST-LAST, :GST-FIRST
                   END-EXEC
               WHEN OTHER
                   EXEC SQL
                       FETCH DATE_BWD
                        INTO :RSV-NUMBER, :RSV-TYPE,
                             :RSV-ARRIVAL :RSV-ARRIVAL-NI,
                             :RSV-DEPART :RSV-DEPART-NI, :RSV-GUESTS,
                             :RSV-ROOM, :RSV-STATUS,
                             :GST-LAST, :GST-FIRST
                   END-EXEC
           END-EVALUATE
           IF SQLCODE NOT = 0 AND SQLCODE NOT = +100
               MOVE 'FETCH-ROW' TO ER-PARAGRAPH
               STRING 'FETCH CURSOR ' WS-CURSOR-ID DELIMITED BY SIZE
                 INTO ER-COMMAND
               END-STRING
               PERFORM SQL-FAILURE
           END-IF.

       CLOSE-CURSOR.
           EVALUATE WS-CURSOR-ID
               WHEN 'GF'
                   EXEC SQL CLOSE GUEST_FWD END-EXEC
               WHEN 'GB'
                   EXEC SQL CLOSE GUEST_BWD END-EXEC
               WHEN 'DF'
                   EXEC SQL CLOSE DATE_FWD END-EXEC
               WHEN OTHER
                   EXEC SQL CLOSE DATE_BWD END-EXEC
           END-EVALUATE
           IF SQLCODE NOT = 0
               MOVE 'CLOSE-CURSOR' TO ER-PARAGRAPH
               STRING 'CLOSE CURSOR ' WS-CURSOR-ID DELIMITED BY SIZE
                 INTO ER-COMMAND
               END-STRING
               PERFORM SQL-FAILURE
           END-IF.

      * One fetched row in its screen format, with its edge key.
       KEEP-ROW.
           MOVE SPACES TO FR-LINE (WS-FETCH-COUNT)
           IF RSV-ARRIVAL-NI < 0
               MOVE SPACES TO RSV-ARRIVAL
           END-IF
           IF RSV-DEPART-NI < 0
               MOVE SPACES TO RSV-DEPART
           END-IF
           MOVE RSV-NUMBER TO WS-RESNO-EDIT
                              FR-KEY-RESNO (WS-FETCH-COUNT)
           MOVE WS-RESNO-EDIT TO FR-RESNO (WS-FETCH-COUNT)
           MOVE RSV-ARRIVAL TO FR-KEY-ARRIVAL (WS-FETCH-COUNT)
                               FR-ARR (WS-FETCH-COUNT)
           STRING FUNCTION TRIM (GST-LAST) DELIMITED BY SIZE
                  ', ' DELIMITED BY SIZE
                  FUNCTION TRIM (GST-FIRST) DELIMITED BY SIZE
             INTO FR-NAME (WS-FETCH-COUNT)
           END-STRING
           MOVE RSV-TYPE TO FR-TYPE (WS-FETCH-COUNT)
           MOVE RSV-DEPART TO FR-DEP (WS-FETCH-COUNT)
           MOVE RSV-GUESTS TO WS-GUESTS-EDIT
           MOVE WS-GUESTS-EDIT TO FR-GUESTS (WS-FETCH-COUNT)
           IF RSV-ROOM NOT = ZERO
               MOVE RSV-ROOM TO WS-ROOM-EDIT
               MOVE WS-ROOM-EDIT TO FR-ROOM (WS-FETCH-COUNT)
           END-IF
           SET WS-ST-IX TO 1
           SEARCH WS-STATUS-ENTRY
               AT END
                   MOVE RSV-STATUS TO FR-STAT (WS-FETCH-COUNT)
               WHEN WS-STATUS-CODE (WS-ST-IX) = RSV-STATUS
                   MOVE WS-STATUS-NAME (WS-ST-IX)
                     TO FR-STAT (WS-FETCH-COUNT)
           END-SEARCH.

      *---------------------------------------------------------------*
      * TS queue BIDQ plus EIBTRMID: one item with the page shown.
      *---------------------------------------------------------------*

       READ-QUEUE.
           MOVE LENGTH OF WS-TS-RECORD TO WS-TS-LENGTH
           EXEC CICS READQ TS QUEUE(WS-TS-QUEUE)
                INTO(WS-TS-RECORD)
                LENGTH(WS-TS-LENGTH)
                ITEM(WS-TS-ITEM)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           EVALUATE WS-RESP
               WHEN DFHRESP(NORMAL)
                   SET WS-QUEUE-FOUND TO TRUE
               WHEN DFHRESP(QIDERR)
               WHEN DFHRESP(ITEMERR)
                   SET WS-QUEUE-MISSING TO TRUE
                   MOVE ZERO TO CA-PAGE-NO
               WHEN OTHER
                   MOVE 'READ-QUEUE' TO ER-PARAGRAPH
                   MOVE 'READQ TS BIDQ' TO ER-COMMAND
                   PERFORM CICS-FAILURE
           END-EVALUATE.

      * Writes item 1, or rewrites it when the queue exists.
       WRITE-QUEUE.
           EXEC CICS WRITEQ TS QUEUE(WS-TS-QUEUE)
                FROM(WS-TS-RECORD)
                LENGTH(LENGTH OF WS-TS-RECORD)
                ITEM(WS-TS-ITEM)
                REWRITE
                MAIN
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP = DFHRESP(QIDERR) OR WS-RESP = DFHRESP(ITEMERR)
               EXEC CICS WRITEQ TS QUEUE(WS-TS-QUEUE)
                    FROM(WS-TS-RECORD)
                    LENGTH(LENGTH OF WS-TS-RECORD)
                    MAIN
                    RESP(WS-RESP)
                    RESP2(WS-RESP2)
               END-EXEC
           END-IF
           IF WS-RESP NOT = DFHRESP(NORMAL)
               MOVE 'WRITE-QUEUE' TO ER-PARAGRAPH
               MOVE 'WRITEQ TS BIDQ' TO ER-COMMAND
               PERFORM CICS-FAILURE
           END-IF.

      * A missing queue is fine: there was no list.
       DELETE-QUEUE.
           EXEC CICS DELETEQ TS QUEUE(WS-TS-QUEUE)
                RESP(WS-RESP)
                RESP2(WS-RESP2)
           END-EXEC
           IF WS-RESP NOT = DFHRESP(NORMAL)
              AND WS-RESP NOT = DFHRESP(QIDERR)
               MOVE 'DELETE-QUEUE' TO ER-PARAGRAPH
               MOVE 'DELETEQ TS BIDQ' TO ER-COMMAND
               PERFORM CICS-FAILURE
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
