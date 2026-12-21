      *----------------------------------------------------------------*
      * BIDCFOL: HOST STRUCTURE OF TABLE BID.BIFOL, THE FOLIO LINES.
      * DCLGEN STYLE: ONE FIELD PER COLUMN, IN COLUMN ORDER, NAMED
      * AFTER THE COLUMN WITH - FOR _. CHANGE_COUNT TAKES THE FILE
      * CODE AS PREFIX, SO NO PROGRAM NEEDS TO QUALIFY IT.
      * DATE COLUMNS HOLD YYYY-MM-DD. THEIR -NI INDICATORS ARE -1
      * FOR NULL, WHICH STANDS FOR THE ZERO DATE CCYYMMDD 00000000.
      *----------------------------------------------------------------*
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  DCLBIFOL.
           10  FOL-RESNO                PIC S9(7) USAGE COMP-3.
           10  FOL-SEQ                  PIC S9(3) USAGE COMP-3.
           10  FOL-DATE                 PIC X(10).
           10  FOL-CODE                 PIC X(4).
           10  FOL-DESC                 PIC X(30).
           10  FOL-AMOUNT               PIC S9(7)V9(2) USAGE COMP-3.
           10  FOL-TAX                  PIC S9(7)V9(2) USAGE COMP-3.
           10  FOL-CHANGE-COUNT         PIC S9(7) USAGE COMP-3.
       01  BIFOL-IND.
           10  FOL-DATE-NI              PIC S9(4) USAGE COMP-5.
           EXEC SQL END DECLARE SECTION END-EXEC.
