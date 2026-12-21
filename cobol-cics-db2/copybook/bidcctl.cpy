      *----------------------------------------------------------------*
      * BIDCCTL: HOST STRUCTURE OF TABLE BID.BICTL, THE CONTROL RECORD.
      * DCLGEN STYLE: ONE FIELD PER COLUMN, IN COLUMN ORDER, NAMED
      * AFTER THE COLUMN WITH - FOR _. CHANGE_COUNT TAKES THE FILE
      * CODE AS PREFIX, SO NO PROGRAM NEEDS TO QUALIFY IT.
      * DATE COLUMNS HOLD YYYY-MM-DD. THEIR -NI INDICATORS ARE -1
      * FOR NULL, WHICH STANDS FOR THE ZERO DATE CCYYMMDD 00000000.
      *----------------------------------------------------------------*
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  DCLBICTL.
           10  CTL-KEY                  PIC S9(1) USAGE COMP-3.
           10  CTL-BUS-DATE             PIC X(10).
           10  CTL-NEXT-RESNO           PIC S9(7) USAGE COMP-3.
           10  CTL-NEXT-GUESTNO         PIC S9(6) USAGE COMP-3.
           10  CTL-AUDIT-STATE          PIC X(1).
           10  CTL-AUDIT-PHASE          PIC S9(1) USAGE COMP-3.
           10  CTL-AUDIT-LASTKEY        PIC S9(7) USAGE COMP-3.
           10  CTL-CHANGE-COUNT         PIC S9(7) USAGE COMP-3.
       01  BICTL-IND.
           10  CTL-BUS-DATE-NI          PIC S9(4) USAGE COMP-5.
           EXEC SQL END DECLARE SECTION END-EXEC.
