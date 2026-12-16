% OpenSubtitles Hash (OSHash) v2.0.0 - Prolog implementation (GNU Prolog).
% hash = file_size + sum_uint64_le(first 64KB) + sum_uint64_le(last 64KB).
% GNU Prolog's integers are tag-limited (< 2^61), too small for a raw uint64, so
% the hash is kept as four 16-bit words with explicit carry (like the AWK/PHP
% ports). seek/4 truncates offsets to 32 bits, so the size and the last 64 KB
% come from stat/tail (the shell-out the Bash/AWK ports use).

:- initialization(main).

% Any error or failure must end with exit status 1, not in the interactive prompt.
main :-
    ( argument_list([Path|_]) ->
        ( catch(oshash(Path, Hex), _, fail) -> format("~s~n", [Hex]), halt
        ; fail_with('Cannot read the file') )
    ; format(user_error, "Usage: oshash <file>~n", []), halt(1) ).

oshash(Path, Codes) :-
    file_size(Path, Size),
    ( Size < 131072 -> fail_with('File too small: minimum is 131072 bytes') ; true ),
    open_command('head -c 65536 -- ', Path, S1),
    read_chunk(S1, [0,0,0,0], H1),
    close(S1),
    open_command('tail -c 65536 -- ', Path, S2),
    read_chunk(S2, H1, H2),
    close(S2),
    % Both chunks summed to zero: the file has a size but no contents
    ( H2 = [0,0,0,0] ->
        fail_with('Placeholder file: has a size but no contents')
    ; true ),
    size_words(Size, SW),
    add4(H2, SW, H3),
    hash_hex(H3, Codes).

file_size(Path, Size) :-
    shell_quote(Path, Quoted),
    atom_concat('stat -L -c%s -- ', Quoted, Cmd),
    popen(Cmd, read, S),
    read_int_codes(S, Cs),
    ( Cs = [] -> fail_with('Cannot read the file size') ; true ),
    close(S),
    number_codes(Size, Cs).

% Read the output of a command through a pipe, so there are no temporary files.
open_command(Command, Path, S) :-
    shell_quote(Path, Quoted),
    atom_concat(Command, Quoted, Cmd),
    popen(Cmd, read, S),
    set_stream_type(S, binary).

% Quote an atom for the shell, so that no file name can be run as a command.
shell_quote(Atom, Quoted) :-
    atom_codes(Atom, Codes),
    quote_codes(Codes, Rest),
    atom_codes(Quoted, [39|Rest]).

quote_codes([], [39]).
quote_codes([39|T], [39,92,39,39|R]) :- !, quote_codes(T, R).   % ' -> '\''
quote_codes([C|T], [C|R]) :- quote_codes(T, R).

read_int_codes(S, Out) :-
    get_code(S, C),
    ( (C =:= -1 ; C =:= 0'\n) -> Out = []
    ; Out = [C|R], read_int_codes(S, R) ).

% Add a 64 KB chunk (8192 words), refusing one whose words are all the same.
read_chunk(S, Acc, Out) :-
    read_word(S, First),
    add4(Acc, First, Acc1),
    read_words(S, 8191, First, constant, Acc1, Out).

read_words(_, 0, _, constant, _, _) :- !,
    fail_with('Placeholder file: first or last 64 KB is one repeated pattern').
read_words(_, 0, _, varied, Acc, Acc) :- !.
read_words(S, N, First, State, Acc, Out) :-
    read_word(S, W),
    ( W = First -> State1 = State ; State1 = varied ),
    add4(Acc, W, Acc1),
    N1 is N - 1,
    read_words(S, N1, First, State1, Acc1, Out).

read_word(S, [V0,V1,V2,V3]) :-
    next_byte(S, B0), next_byte(S, B1), next_byte(S, B2), next_byte(S, B3),
    next_byte(S, B4), next_byte(S, B5), next_byte(S, B6), next_byte(S, B7),
    V0 is B0 + B1 * 256, V1 is B2 + B3 * 256,
    V2 is B4 + B5 * 256, V3 is B6 + B7 * 256.

next_byte(S, B) :-
    get_byte(S, B),
    ( B =:= -1 -> fail_with('Short read: could not read a full 64 KB chunk') ; true ).

fail_with(Message) :- format(user_error, "~a~n", [Message]), halt(1).

add4([A0,A1,A2,A3], [B0,B1,B2,B3], [R0,R1,R2,R3]) :-
    S0 is A0 + B0, R0 is S0 /\ 0xFFFF, C0 is S0 >> 16,
    S1 is A1 + B1 + C0, R1 is S1 /\ 0xFFFF, C1 is S1 >> 16,
    S2 is A2 + B2 + C1, R2 is S2 /\ 0xFFFF, C2 is S2 >> 16,
    S3 is A3 + B3 + C2, R3 is S3 /\ 0xFFFF.

size_words(Size, [W0,W1,W2,W3]) :-
    W0 is Size /\ 0xFFFF, W1 is (Size >> 16) /\ 0xFFFF,
    W2 is (Size >> 32) /\ 0xFFFF, W3 is (Size >> 48) /\ 0xFFFF.

hash_hex([W0,W1,W2,W3], Codes) :-
    hex4(W3, A), hex4(W2, B), hex4(W1, C), hex4(W0, D),
    append(A, B, AB), append(AB, C, ABC), append(ABC, D, Codes).

hex4(W, [C3,C2,C1,C0]) :-
    N3 is (W >> 12) /\ 15, N2 is (W >> 8) /\ 15,
    N1 is (W >> 4) /\ 15,  N0 is W /\ 15,
    nib(N3, C3), nib(N2, C2), nib(N1, C1), nib(N0, C0).

nib(N, C) :- ( N < 10 -> C is N + 0'0 ; C is N - 10 + 0'a ).
