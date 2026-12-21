      *----------------------------------------------------------------*
      * BIDCROM: HOST STRUCTURE OF TABLE BID.BIROM, THE ROOMS.
      * DCLGEN STYLE: ONE FIELD PER COLUMN, IN COLUMN ORDER, NAMED
      * AFTER THE COLUMN WITH - FOR _. CHANGE_COUNT TAKES THE FILE
      * CODE AS PREFIX, SO NO PROGRAM NEEDS TO QUALIFY IT.
      *----------------------------------------------------------------*
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  DCLBIROM.
           10  ROM-NUMBER               PIC S9(3) USAGE COMP-3.
           10  ROM-TYPE                 PIC X(3).
           10  ROM-FLOOR                PIC S9(1) USAGE COMP-3.
           10  ROM-STATUS               PIC X(1).
           10  ROM-HKEEP                PIC X(1).
           10  ROM-OCCUPIED-BY          PIC S9(7) USAGE COMP-3.
           10  ROM-CHANGE-COUNT         PIC S9(7) USAGE COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
