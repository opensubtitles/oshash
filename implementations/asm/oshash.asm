; OpenSubtitles Hash (OSHash) v2.0.0 - x86-64 Linux NASM implementation.
; Algorithm: file_size + sum_uint64_le(first_64KB) + sum_uint64_le(last_64KB)
; Build: nasm -f elf64 oshash.asm && ld -o oshash oshash.o
; Usage: ./oshash <file>

section .data
    hex_chars: db "0123456789abcdef"
    newline:   db 10
    err_usage: db "Usage: oshash <file>", 10
    err_ulen   equ $ - err_usage
    err_open:  db "Error opening file", 10
    err_olen   equ $ - err_open
    err_empty: db "Placeholder file: has a size but no contents", 10
    err_elen   equ $ - err_empty
    err_small: db "File too small: minimum is 131072 bytes", 10
    err_slen   equ $ - err_small
    err_short: db "Short read: could not read a full 64 KB chunk", 10
    err_rlen   equ $ - err_short
    err_patt:  db "Placeholder file: first or last 64 KB is one repeated pattern", 10
    err_plen   equ $ - err_patt

section .bss
    buf:       resb 65536          ; 64KB read buffer
    hash_str:  resb 16             ; hex output string
    stat_buf:  resb 144            ; stat struct

section .text
    global _start

_start:
    ; Check argc >= 2
    mov rdi, [rsp]                 ; argc
    cmp rdi, 2
    jl .usage_error

    ; Open file (argv[1])
    mov rdi, [rsp + 16]            ; argv[1]
    mov rsi, 0                     ; O_RDONLY
    xor rdx, rdx
    mov rax, 2                     ; sys_open
    syscall
    test rax, rax
    js .open_error
    mov r12, rax                   ; r12 = fd

    ; fstat to get file size
    mov rdi, r12
    lea rsi, [stat_buf]
    mov rax, 5                     ; sys_fstat
    syscall
    mov r13, [stat_buf + 48]       ; r13 = file size (st_size at offset 48)

    cmp r13, 131072                ; needs two full 64KB chunks
    jb .small_error

    ; hash = file_size
    mov r14, r13                   ; r14 = hash

    ; Add first 64KB
    call add_chunk

    ; Seek to (filesize - 64KB)
    mov rdi, r12                   ; fd
    mov rsi, r13
    sub rsi, 65536                 ; offset = fsize - 64K
    mov rdx, 0                     ; SEEK_SET
    mov rax, 8                     ; sys_lseek
    syscall

    ; Add last 64KB
    call add_chunk

    ; Close file
    mov rdi, r12
    mov rax, 3                     ; sys_close
    syscall

    ; Both chunks summed to zero: the file has a size but no contents
    cmp r14, r13
    je .empty_error

    ; Convert r14 (hash) to hex string
    mov rax, r14
    lea rdi, [hash_str + 15]       ; start from end
    mov rcx, 16
.hex_loop:
    mov rdx, rax
    and rdx, 0xF
    lea rsi, [hex_chars]
    mov dl, [rsi + rdx]
    mov [rdi], dl
    shr rax, 4
    dec rdi
    dec rcx
    jnz .hex_loop

    ; Write hex string + newline
    mov rdi, 1                     ; stdout
    lea rsi, [hash_str]
    mov rdx, 16
    mov rax, 1                     ; sys_write
    syscall
    mov rdi, 1
    lea rsi, [newline]
    mov rdx, 1
    mov rax, 1
    syscall

    ; Exit 0
    xor rdi, rdi
    mov rax, 60                    ; sys_exit
    syscall

.usage_error:
    mov rdi, 2
    lea rsi, [err_usage]
    mov rdx, err_ulen
    mov rax, 1
    syscall
    mov rdi, 1
    mov rax, 60
    syscall

.empty_error:
    mov rdi, 2
    lea rsi, [err_empty]
    mov rdx, err_elen
    mov rax, 1
    syscall
    mov rdi, 1
    mov rax, 60
    syscall

.small_error:
    mov rdi, 2
    lea rsi, [err_small]
    mov rdx, err_slen
    mov rax, 1
    syscall
    mov rdi, 1
    mov rax, 60
    syscall

.short_error:
    mov rdi, 2
    lea rsi, [err_short]
    mov rdx, err_rlen
    mov rax, 1
    syscall
    mov rdi, 1
    mov rax, 60
    syscall

.patt_error:
    mov rdi, 2
    lea rsi, [err_patt]
    mov rdx, err_plen
    mov rax, 1
    syscall
    mov rdi, 1
    mov rax, 60
    syscall

.open_error:
    mov rdi, 2
    lea rsi, [err_open]
    mov rdx, err_olen
    mov rax, 1
    syscall
    mov rdi, 1
    mov rax, 60
    syscall

; Read 64KB from fd r12, check it, and add it to r14 as uint64 LE words.
add_chunk:
    xor rbx, rbx                   ; bytes read so far
.read:
    mov rdi, r12
    lea rsi, [buf + rbx]
    mov rdx, 65536
    sub rdx, rbx
    mov rax, 0                     ; sys_read
    syscall
    test rax, rax
    jle _start.short_error         ; EOF or error before 64KB
    add rbx, rax
    cmp rbx, 65536
    jb .read

    ; Refuse a chunk whose 8-byte words are all identical
    lea rsi, [buf]
    lea rdi, [buf + 8]
    mov rcx, 8191
    cld
    repe cmpsq
    je _start.patt_error

    lea rsi, [buf]
    mov rcx, 8192                  ; 65536 / 8
.sum:
    add r14, [rsi]
    add rsi, 8
    dec rcx
    jnz .sum
    ret
