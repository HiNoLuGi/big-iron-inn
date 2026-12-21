      * BIDCATTR: 3270 ATTRIBUTE AND COLOR CONSTANTS OF VARIANT D.
      * Online programs move these values into the A (attribute),
      * C (color) and H (highlight) bytes of their symbolic maps at
      * run time; the BMS sources set the initial values.
      * Attribute bytes are the 3270 characters that encode each bit
      * combination, so they need no hexadecimal literals.
      * - Input fields: unprotected, modified-data tag on (FSET).
      * - Error field: the same, bright.
      * - Protect-on-confirm: autoskip with the tag kept.
      * - Unused list rows: autoskip and dark.
       01  BIDCATTR.
           05  AT-INPUT.
               10  AT-UNPROT           PIC X     VALUE ' '.
               10  AT-UNPROT-FSET      PIC X     VALUE 'A'.
               10  AT-UNPROT-BRT       PIC X     VALUE 'H'.
               10  AT-UNPROT-BRT-FSET  PIC X     VALUE 'I'.
               10  AT-UNPROT-DRK       PIC X     VALUE '<'.
               10  AT-UNPROT-DRK-FSET  PIC X     VALUE '('.
               10  AT-NUM              PIC X     VALUE '&'.
               10  AT-NUM-FSET         PIC X     VALUE 'J'.
               10  AT-NUM-BRT          PIC X     VALUE 'Q'.
               10  AT-NUM-BRT-FSET     PIC X     VALUE 'R'.
           05  AT-OUTPUT.
               10  AT-PROT             PIC X     VALUE '-'.
               10  AT-PROT-FSET        PIC X     VALUE '/'.
               10  AT-PROT-BRT         PIC X     VALUE 'Y'.
               10  AT-PROT-BRT-FSET    PIC X     VALUE 'Z'.
               10  AT-PROT-DRK         PIC X     VALUE '%'.
               10  AT-ASKIP            PIC X     VALUE '0'.
               10  AT-ASKIP-FSET       PIC X     VALUE '1'.
               10  AT-ASKIP-BRT        PIC X     VALUE '8'.
               10  AT-ASKIP-BRT-FSET   PIC X     VALUE '9'.
               10  AT-ASKIP-DRK        PIC X     VALUE '@'.
      *    Extended color values; LOW-VALUE keeps the field default.
           05  AT-COLORS.
               10  AT-COLOR-DEFAULT    PIC X     VALUE LOW-VALUE.
               10  AT-COLOR-BLUE       PIC X     VALUE '1'.
               10  AT-COLOR-RED        PIC X     VALUE '2'.
               10  AT-COLOR-PINK       PIC X     VALUE '3'.
               10  AT-COLOR-GREEN      PIC X     VALUE '4'.
               10  AT-COLOR-TURQUOISE  PIC X     VALUE '5'.
               10  AT-COLOR-YELLOW     PIC X     VALUE '6'.
               10  AT-COLOR-NEUTRAL    PIC X     VALUE '7'.
      *    Extended highlight values.
           05  AT-HIGHLIGHTS.
               10  AT-HILIGHT-DEFAULT  PIC X     VALUE LOW-VALUE.
               10  AT-HILIGHT-BLINK    PIC X     VALUE '1'.
               10  AT-HILIGHT-REVERSE  PIC X     VALUE '2'.
               10  AT-HILIGHT-UNDERLINE
                                       PIC X     VALUE '4'.
      *    Cursor flag moved to a field length with symbolic cursor
      *    positioning; binary, like the BMS length fields.
           05  AT-CURSOR-LENGTH        PIC S9(4) COMP VALUE -1.
