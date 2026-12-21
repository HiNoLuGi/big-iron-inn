      *----------------------------------------------------------------*
      * BIDCCHG: HOST STRUCTURE OF TABLE BID.BICHG, THE CHARGE CODES.
      * DCLGEN STYLE: ONE FIELD PER COLUMN, IN COLUMN ORDER, NAMED
      * AFTER THE COLUMN WITH - FOR _. CHANGE_COUNT TAKES THE FILE
      * CODE AS PREFIX, SO NO PROGRAM NEEDS TO QUALIFY IT.
      *----------------------------------------------------------------*
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  DCLBICHG.
           10  CHG-CODE                 PIC X(4).
           10  CHG-DESC                 PIC X(30).
           10  CHG-KIND                 PIC X(1).
           10  CHG-TAXRATE              PIC S9(2)V9(2) USAGE COMP-3.
           10  CHG-CHANGE-COUNT         PIC S9(7) USAGE COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
