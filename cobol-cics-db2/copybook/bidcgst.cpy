      *----------------------------------------------------------------*
      * BIDCGST: HOST STRUCTURE OF TABLE BID.BIGST, THE GUESTS.
      * DCLGEN STYLE: ONE FIELD PER COLUMN, IN COLUMN ORDER, NAMED
      * AFTER THE COLUMN WITH - FOR _. CHANGE_COUNT TAKES THE FILE
      * CODE AS PREFIX, SO NO PROGRAM NEEDS TO QUALIFY IT.
      *----------------------------------------------------------------*
           EXEC SQL BEGIN DECLARE SECTION END-EXEC.
       01  DCLBIGST.
           10  GST-NUMBER               PIC S9(6) USAGE COMP-3.
           10  GST-LAST                 PIC X(25).
           10  GST-FIRST                PIC X(20).
           10  GST-ADDR1                PIC X(30).
           10  GST-ADDR2                PIC X(30).
           10  GST-CITY                 PIC X(20).
           10  GST-POSTAL               PIC X(10).
           10  GST-COUNTRY              PIC X(2).
           10  GST-PHONE                PIC X(16).
           10  GST-EMAIL                PIC X(40).
           10  GST-LOYALTY              PIC X(1).
           10  GST-CHANGE-COUNT         PIC S9(7) USAGE COMP-3.
           EXEC SQL END DECLARE SECTION END-EXEC.
