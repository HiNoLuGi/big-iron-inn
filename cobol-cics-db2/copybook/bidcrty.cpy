      *----------------------------------------------------------------*
      * BIDCRTY: HOST STRUCTURE OF TABLE BID.BIRTY, THE ROOM TYPES.
      * DCLGEN STYLE: ONE FIELD PER COLUMN, IN COLUMN ORDER, NAMED
      * AFTER THE COLUMN WITH - FOR _. CHANGE_COUNT TAKES THE FILE
      * CODE AS PREFIX, SO NO PROGRAM NEEDS TO QUALIFY IT.
      *----------------------------------------------------------------*
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  DCLBIRTY.
           10  RTY-CODE                 PIC X(3).
           10  RTY-DESC                 PIC X(30).
           10  RTY-BEDS                 PIC S9(1) USAGE COMP-3.
           10  RTY-MAXOCC               PIC S9(1) USAGE COMP-3.
           10  RTY-RATE                 PIC S9(5)V9(2) USAGE COMP-3.
           10  RTY-CHANGE-COUNT         PIC S9(7) USAGE COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
