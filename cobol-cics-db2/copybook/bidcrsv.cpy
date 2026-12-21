      *----------------------------------------------------------------*
      * BIDCRSV: HOST STRUCTURE OF TABLE BID.BIRSV, THE RESERVATIONS.
      * DCLGEN STYLE: ONE FIELD PER COLUMN, IN COLUMN ORDER, NAMED
      * AFTER THE COLUMN WITH - FOR _. CHANGE_COUNT TAKES THE FILE
      * CODE AS PREFIX, SO NO PROGRAM NEEDS TO QUALIFY IT.
      * DATE COLUMNS HOLD YYYY-MM-DD. THEIR -NI INDICATORS ARE -1
      * FOR NULL, WHICH STANDS FOR THE ZERO DATE CCYYMMDD 00000000.
      *----------------------------------------------------------------*
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  DCLBIRSV.
           10  RSV-NUMBER               PIC S9(7) USAGE COMP-3.
           10  RSV-GUEST                PIC S9(6) USAGE COMP-3.
           10  RSV-TYPE                 PIC X(3).
           10  RSV-ARRIVAL              PIC X(10).
           10  RSV-DEPART               PIC X(10).
           10  RSV-GUESTS               PIC S9(1) USAGE COMP-3.
           10  RSV-STATUS               PIC X(1).
               88  RSV-ST-BOOKED        VALUE 'B'.
               88  RSV-ST-CHECKED-IN    VALUE 'I'.
               88  RSV-ST-CHECKED-OUT   VALUE 'O'.
               88  RSV-ST-CANCELED      VALUE 'C'.
               88  RSV-ST-NO-SHOW       VALUE 'N'.
               88  RSV-ST-OPEN          VALUE 'B' 'I'.
           10  RSV-ROOM                 PIC S9(3) USAGE COMP-3.
           10  RSV-RATE                 PIC S9(5)V9(2) USAGE COMP-3.
           10  RSV-DISC                 PIC S9(2) USAGE COMP-3.
           10  RSV-DEPOSIT              PIC S9(7)V9(2) USAGE COMP-3.
           10  RSV-POSTED-THRU          PIC X(10).
           10  RSV-BOOKED-ON            PIC X(10).
           10  RSV-NEXT-SEQ             PIC S9(3) USAGE COMP-3.
           10  RSV-INVOICED             PIC X(1).
               88  RSV-INV-YES          VALUE 'Y'.
               88  RSV-INV-NO           VALUE 'N'.
           10  RSV-CHANGE-COUNT         PIC S9(7) USAGE COMP-3.
       01  BIRSV-IND.
           10  RSV-ARRIVAL-NI           PIC S9(4) USAGE COMP-5.
           10  RSV-DEPART-NI            PIC S9(4) USAGE COMP-5.
           10  RSV-POSTED-THRU-NI       PIC S9(4) USAGE COMP-5.
           10  RSV-BOOKED-ON-NI         PIC S9(4) USAGE COMP-5.
           EXEC SQL END DECLARE SECTION END-EXEC.
