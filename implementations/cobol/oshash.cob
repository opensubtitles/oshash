      ******************************************************************
      * OpenSubtitles Hash (OSHash) v2.0.0 - COBOL implementation (GnuCOBOL).
      * hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last
      * 64KB). COMP-5 fields use the host's native (little-endian) byte
      * order and the full 8-byte binary range, so an 8-byte record read
      * straight into one IS the little-endian uint64; addition into an
      * 8-byte COMP-5 wraps modulo 2^64. The 64 KB chunks are extracted
      * with dd/tail (like the Bash and AWK ports) so we never stream a
      * multi-GB file.
      ******************************************************************
       IDENTIFICATION DIVISION.
       PROGRAM-ID. OSHASH.
       ENVIRONMENT DIVISION.
       INPUT-OUTPUT SECTION.
       FILE-CONTROL.
           SELECT FIRST-FILE ASSIGN TO WS-FIRST-NAME
               ORGANIZATION IS RECORD SEQUENTIAL
               FILE STATUS IS WS-FS.
           SELECT LAST-FILE ASSIGN TO WS-LAST-NAME
               ORGANIZATION IS RECORD SEQUENTIAL
               FILE STATUS IS WS-FS.
           SELECT SIZE-FILE ASSIGN TO WS-SIZE-NAME
               ORGANIZATION IS LINE SEQUENTIAL
               FILE STATUS IS WS-FS.
       DATA DIVISION.
       FILE SECTION.
       FD FIRST-FILE.
       01 FIRST-REC      PIC X(8).
       FD LAST-FILE.
       01 LAST-REC       PIC X(8).
       FD SIZE-FILE.
       01 SIZE-REC       PIC X(32).
       WORKING-STORAGE SECTION.
       01 WS-PATH        PIC X(4096).
      *    private directory for this run, created by mkdtemp
       01 WS-TMP-Z.
          05 WS-TMP      PIC X(18) VALUE "/tmp/oshash.XXXXXX".
          05 FILLER      PIC X VALUE X"00".
       01 WS-TMP-PTR     USAGE POINTER.
       01 WS-FIRST-NAME  PIC X(32).
       01 WS-LAST-NAME   PIC X(32).
       01 WS-SIZE-NAME   PIC X(32).
       01 WS-ERROR       PIC X(72).
       01 WS-CMD         PIC X(16500).
       01 WS-QUOTED      PIC X(16400).
       01 WS-QPTR        PIC 9(5) VALUE 1.
       01 WS-PATH-LEN    PIC 9(5).
       01 K              PIC 9(5).
       01 WS-FS          PIC XX.
       01 WS-EOF         PIC X VALUE "N".
       01 WS-HASH        PIC 9(18) COMP-5 VALUE 0.
       01 WS-HASH-R REDEFINES WS-HASH.
          05 WS-HASH-BYTE PIC X OCCURS 8.
       01 WS-WORD        PIC 9(18) COMP-5.
       01 WS-WORD-R REDEFINES WS-WORD PIC X(8).
       01 WS-SIZE        PIC 9(18) COMP-5.
       01 WS-PATTERN     PIC X(8).
       01 WS-COUNT       PIC 9(5) VALUE 0.
       01 WS-CONSTANT    PIC X VALUE "Y".
       01 WS-HEXDIGITS   PIC X(16) VALUE "0123456789abcdef".
       01 WS-HEX         PIC X(16).
       01 I              PIC 99.
       01 J              PIC 99.
       01 WS-BYTEVAL     PIC 999.
       01 WS-HI          PIC 99.
       01 WS-LO          PIC 99.
       PROCEDURE DIVISION.
       MAIN-PARA.
           ACCEPT WS-PATH FROM COMMAND-LINE
           IF FUNCTION TRIM(WS-PATH) = SPACES
               DISPLAY "Usage: oshash <file>" UPON SYSERR
               MOVE 1 TO RETURN-CODE
               STOP RUN
           END-IF

      *    quote the path for the shell, so that no file name can be run
      *    as a command: wrap it in '...' and turn each ' into '\''
           COMPUTE WS-PATH-LEN =
               FUNCTION LENGTH(FUNCTION TRIM(WS-PATH TRAILING))
           STRING "'" DELIMITED BY SIZE
               INTO WS-QUOTED WITH POINTER WS-QPTR
           PERFORM VARYING K FROM 1 BY 1 UNTIL K > WS-PATH-LEN
               IF WS-PATH(K:1) = "'"
                   STRING "'\''" DELIMITED BY SIZE
                       INTO WS-QUOTED WITH POINTER WS-QPTR
               ELSE
                   STRING WS-PATH(K:1) DELIMITED BY SIZE
                       INTO WS-QUOTED WITH POINTER WS-QPTR
               END-IF
           END-PERFORM
           STRING "'" DELIMITED BY SIZE
               INTO WS-QUOTED WITH POINTER WS-QPTR

           CALL "mkdtemp" USING WS-TMP-Z RETURNING WS-TMP-PTR
           IF WS-TMP-PTR = NULL
               DISPLAY "Cannot create a temporary directory"
                   UPON SYSERR
               MOVE 1 TO RETURN-CODE
               STOP RUN
           END-IF
           STRING WS-TMP "/first" DELIMITED BY SIZE INTO WS-FIRST-NAME
           STRING WS-TMP "/last" DELIMITED BY SIZE INTO WS-LAST-NAME
           STRING WS-TMP "/size" DELIMITED BY SIZE INTO WS-SIZE-NAME

      *    NB: clear WS-CMD before each STRING — STRING leaves trailing bytes,
      *    and a shorter command would otherwise inherit the previous one's tail.
           MOVE SPACES TO WS-CMD
           STRING "stat -L -c%s -- " DELIMITED BY SIZE
                  WS-QUOTED(1:WS-QPTR - 1) DELIMITED BY SIZE
                  " > " WS-SIZE-NAME DELIMITED BY SIZE
                  INTO WS-CMD
           CALL "SYSTEM" USING WS-CMD
           MOVE SPACES TO WS-CMD
           STRING "dd if=" DELIMITED BY SIZE
                  WS-QUOTED(1:WS-QPTR - 1) DELIMITED BY SIZE
                  " bs=65536 count=1 2>/dev/null > " WS-FIRST-NAME
                  DELIMITED BY SIZE
                  INTO WS-CMD
           CALL "SYSTEM" USING WS-CMD
           MOVE SPACES TO WS-CMD
           STRING "tail -c 65536 -- " DELIMITED BY SIZE
                  WS-QUOTED(1:WS-QPTR - 1) DELIMITED BY SIZE
                  " > " WS-LAST-NAME DELIMITED BY SIZE
                  INTO WS-CMD
           CALL "SYSTEM" USING WS-CMD

      *    file size
           OPEN INPUT SIZE-FILE
           READ SIZE-FILE
           CLOSE SIZE-FILE
           COMPUTE WS-SIZE = FUNCTION NUMVAL(SIZE-REC)
           IF WS-SIZE < 131072
               MOVE "File too small: minimum is 131072 bytes"
                   TO WS-ERROR
               PERFORM FAIL
           END-IF
           ADD WS-SIZE TO WS-HASH

      *    first 64 KB (guard against a failed OPEN so we never spin forever)
           OPEN INPUT FIRST-FILE
           IF WS-FS = "00"
               MOVE "N" TO WS-EOF
               PERFORM UNTIL WS-EOF = "Y"
                   READ FIRST-FILE
                       AT END MOVE "Y" TO WS-EOF
                       NOT AT END
                           MOVE FIRST-REC TO WS-WORD-R
                           PERFORM CHECK-WORD
                           ADD WS-WORD TO WS-HASH
                   END-READ
               END-PERFORM
               CLOSE FIRST-FILE
           END-IF
           PERFORM CHECK-CHUNK

      *    last 64 KB
           OPEN INPUT LAST-FILE
           IF WS-FS = "00"
               MOVE "N" TO WS-EOF
               PERFORM UNTIL WS-EOF = "Y"
                   READ LAST-FILE
                       AT END MOVE "Y" TO WS-EOF
                       NOT AT END
                           MOVE LAST-REC TO WS-WORD-R
                           PERFORM CHECK-WORD
                           ADD WS-WORD TO WS-HASH
                   END-READ
               END-PERFORM
               CLOSE LAST-FILE
           END-IF
           PERFORM CHECK-CHUNK

      *    both chunks summed to zero: a size but no contents
           IF WS-HASH = WS-SIZE
               MOVE "Placeholder file: has a size but no contents"
                   TO WS-ERROR
               PERFORM FAIL
           END-IF

      *    format 16 hex digits, most-significant byte first
           MOVE SPACES TO WS-HEX
           PERFORM VARYING I FROM 8 BY -1 UNTIL I < 1
               COMPUTE WS-BYTEVAL =
                   FUNCTION ORD(WS-HASH-BYTE(I)) - 1
               DIVIDE WS-BYTEVAL BY 16 GIVING WS-HI REMAINDER WS-LO
               COMPUTE J = (8 - I) * 2 + 1
               MOVE WS-HEXDIGITS(WS-HI + 1:1) TO WS-HEX(J:1)
               MOVE WS-HEXDIGITS(WS-LO + 1:1) TO WS-HEX(J + 1:1)
           END-PERFORM
           PERFORM CLEAN-UP
           DISPLAY WS-HEX
           MOVE 0 TO RETURN-CODE
           STOP RUN.

       CLEAN-UP.
           MOVE SPACES TO WS-CMD
           STRING "rm -rf " WS-TMP DELIMITED BY SIZE INTO WS-CMD
           CALL "SYSTEM" USING WS-CMD.

       FAIL.
           PERFORM CLEAN-UP
           DISPLAY FUNCTION TRIM(WS-ERROR) UPON SYSERR
           MOVE 1 TO RETURN-CODE
           STOP RUN.

      *    note whether every 8-byte word of the chunk is the same
       CHECK-WORD.
           ADD 1 TO WS-COUNT
           IF WS-COUNT = 1
               MOVE WS-WORD-R TO WS-PATTERN
           ELSE
               IF WS-WORD-R NOT = WS-PATTERN
                   MOVE "N" TO WS-CONSTANT
               END-IF
           END-IF.

      *    refuse an incomplete chunk, or one that is a repeated pattern
       CHECK-CHUNK.
           IF WS-COUNT NOT = 8192
               MOVE "Short read: could not read a full 64 KB chunk"
                   TO WS-ERROR
               PERFORM FAIL
           END-IF
           IF WS-CONSTANT = "Y"
               STRING "Placeholder file: first or last 64 KB "
                   "is one repeated pattern" DELIMITED BY SIZE
                   INTO WS-ERROR
               PERFORM FAIL
           END-IF
           MOVE 0 TO WS-COUNT
           MOVE "Y" TO WS-CONSTANT.
