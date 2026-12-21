      * BIDCERR: ERROR BLOCK PASSED TO THE ERROR HANDLER BIDE00.
      * A program that meets an unexpected RESP or SQLCODE fills this
      * block, rolls the unit of work back with SYNCPOINT ROLLBACK,
      * sets ER-ROLLED-BACK and transfers with
      *   EXEC CICS XCTL PROGRAM('BIDE00') COMMAREA(BIDCERR)
      *        LENGTH(LENGTH OF BIDCERR) END-EXEC.
      * BIDE00 fills the block itself when it runs as the abend exit
      * named by HANDLE ABEND PROGRAM; CICS passes the failing level's
      * COMMAREA (if any), so EIBCALEN may be zero or non-zero.
       01  BIDCERR.
           05  ER-EYECATCHER           PIC X(4)  VALUE 'BIEB'.
               88  ER-VALID                    VALUE 'BIEB'.
           05  ER-KIND                 PIC X     VALUE SPACE.
               88  ER-KIND-CICS                VALUE 'C'.
               88  ER-KIND-SQL                 VALUE 'S'.
               88  ER-KIND-ABEND               VALUE 'A'.
           05  ER-PROGRAM              PIC X(8)  VALUE SPACES.
           05  ER-PARAGRAPH            PIC X(30) VALUE SPACES.
      *    The failing command and its object, such as READQ TS BIDQ
      *    or UPDATE BIRSV.
           05  ER-COMMAND              PIC X(30) VALUE SPACES.
           05  ER-RESP                 PIC S9(8) VALUE ZERO.
           05  ER-RESP2                PIC S9(8) VALUE ZERO.
           05  ER-SQLCODE              PIC S9(9) VALUE ZERO.
           05  ER-SQLSTATE             PIC X(5)  VALUE SPACES.
           05  ER-ABCODE               PIC X(4)  VALUE SPACES.
           05  ER-TRANSID              PIC X(4)  VALUE SPACES.
           05  ER-TERMID               PIC X(4)  VALUE SPACES.
           05  ER-FUNCTION             PIC X(3)  VALUE SPACES.
           05  ER-ROLLBACK             PIC X     VALUE 'N'.
               88  ER-ROLLED-BACK              VALUE 'Y'.
               88  ER-NOT-ROLLED-BACK          VALUE 'N'.
      *    Free text, such as the start of SQLERRMC.
           05  ER-DETAIL               PIC X(70) VALUE SPACES.
