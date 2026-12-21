      * BIDCCOMM: CONTEXT AREA AND AUDIT RECORD OF VARIANT D.
      * BIDCCOMM is the COMMAREA every online program passes on
      * RETURN TRANSID and XCTL. Programs copy this member into
      * WORKING-STORAGE, declare DFHCOMMAREA in the LINKAGE SECTION
      * and move it in when EIBCALEN equals LENGTH OF BIDCCOMM.
      * EIBCALEN zero means the first entry of a session.
      * - CA-HEADER: owner, screen, state and business date.
      * - CA-KEYS: the record keys the current screen works on.
      * - CA-COUNTERS: CHANGE-COUNT of each record read at Enter,
      *   compared again at F10 (BR-28).
      * - CA-LINK: values one function hands to another, such as the
      *   F01 selection opening F02, and the way back for F12.
      * - CA-PAGING: the page shown; the page edge keys themselves
      *   stay in TS queue BIDQ plus EIBTRMID.
      * - CA-INPUT: the last input of the screen, laid out by the
      *   owning program, so Clear and attention keys can rebuild it.
      * BIDCAUD is the 80-byte audit record that every committed
      * online update writes to TD queue BDAU; BIDS00 copies it to
      * the extrapartition log BDAL.
       01  BIDCCOMM.
           05  CA-HEADER.
               10  CA-EYECATCHER       PIC X(4).
                   88  CA-VALID                VALUE 'BIDC'.
      *        Program and function that returned with this area.
               10  CA-PROGRAM          PIC X(8).
               10  CA-FUNCTION         PIC X(3).
               10  CA-SCREEN           PIC X(5).
               10  CA-STATE            PIC X.
                   88  CA-STATE-ENTRY          VALUE 'E'.
                   88  CA-STATE-CONFIRM        VALUE 'C'.
                   88  CA-STATE-DELETE         VALUE 'D'.
                   88  CA-STATE-LOOP           VALUE 'L'.
      *        Action letter typed on the screen, kept from Enter.
               10  CA-ACTION           PIC X.
                   88  CA-ACTION-NEW           VALUE 'N'.
                   88  CA-ACTION-ADD           VALUE 'A'.
                   88  CA-ACTION-CHANGE        VALUE 'C'.
                   88  CA-ACTION-DELETE        VALUE 'D'.
                   88  CA-ACTION-CANCEL        VALUE 'X'.
                   88  CA-ACTION-INQUIRE       VALUE 'I'.
               10  CA-BUSINESS-DATE    PIC 9(8).
               10  CA-AUDIT-STATE      PIC X.
                   88  CA-AUDIT-RUNNING        VALUE 'R'.
      *        Message to show on the next screen, spaces for none.
               10  CA-NEXT-MSG-ID      PIC X(6).
           05  CA-KEYS.
               10  CA-RES-NO           PIC 9(7).
                   88  CA-NO-RESERVATION       VALUE ZERO.
               10  CA-GUEST-NO         PIC 9(7).
                   88  CA-NO-GUEST             VALUE ZERO.
               10  CA-ROOM-NO          PIC 9(3).
                   88  CA-NO-ROOM              VALUE ZERO.
               10  CA-ROOM-TYPE        PIC X(3).
                   88  CA-NO-ROOM-TYPE         VALUE SPACES.
               10  CA-FOLIO-SEQ        PIC 9(3).
               10  CA-FLOOR            PIC 9.
           05  CA-COUNTERS.
               10  CA-COUNTER-USED     PIC 9.
               10  CA-COUNTER          OCCURS 4 TIMES.
                   15  CA-CNT-FILE     PIC X(3).
                   15  CA-CNT-KEY      PIC X(10).
                   15  CA-CNT-VALUE    PIC 9(7) USAGE PACKED-DECIMAL.
           05  CA-LINK.
      *        Function to resume on F12, with its page and screen.
               10  CA-RETURN-FUNCTION  PIC X(3).
                   88  CA-NO-RETURN            VALUE SPACES.
               10  CA-RETURN-PAGE      PIC 9(3).
               10  CA-RETURN-INPUT     PIC X(80).
      *        Stay handed from F01 to F02, or from F03 to F02.
               10  CA-LINK-TYPE        PIC X(3).
               10  CA-LINK-ARRIVAL     PIC 9(8).
               10  CA-LINK-DEPARTURE   PIC 9(8).
               10  CA-LINK-GUESTS      PIC 9.
               10  CA-LINK-ACTION      PIC X.
               10  CA-LINK-MSG-ID      PIC X(6).
           05  CA-PAGING.
               10  CA-PAGE-NO          PIC 9(3).
               10  CA-PAGE-EDGE        PIC X.
                   88  CA-PAGE-FIRST           VALUE 'F'.
                   88  CA-PAGE-LAST            VALUE 'L'.
                   88  CA-PAGE-ONLY            VALUE 'O'.
                   88  CA-PAGE-MIDDLE          VALUE 'M'.
      *        Running totals of the F08 sweep.
               10  CA-SWEEP-COUNTS.
                   15  CA-SWEEP-SKIPPED
                                       PIC 9(3) USAGE PACKED-DECIMAL.
                   15  CA-SWEEP-SERVICE
                                       PIC 9(3) USAGE PACKED-DECIMAL.
                   15  CA-SWEEP-CLEANED
                                       PIC 9(3) USAGE PACKED-DECIMAL.
      *    Last screen input; each program redefines it in its own
      *    working storage by moving it to and from its layout.
           05  CA-INPUT                PIC X(1200).
       01  BIDCAUD.
           05  AU-BUSINESS-DATE        PIC 9(8).
           05  AU-TRANSID              PIC X(4).
           05  AU-FUNCTION             PIC X(3).
      *    The screen action letter in F02, F06 and F07; K check-in
      *    (F04), P posting and O check-out (F05), S sweep (F08).
           05  AU-ACTION               PIC X.
      *    Logical file code and primary key of the main record, in
      *    the digits or letters of its canonical form.
           05  AU-FILE                 PIC X(3).
           05  AU-KEY                  PIC X(10).
           05  AU-TERMID               PIC X(4).
           05  FILLER                  PIC X(47).
