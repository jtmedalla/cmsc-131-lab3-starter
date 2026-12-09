;
; args.asm - parse_args, the command line to a flag set, a pattern, and a
; file name. Callable from C.
;
; The contract, from driver.c:
;
;       struct args *out            [ebp+16]
;       char **argv                 [ebp+12]
;       int argc                    [ebp+8]
;
;       int parse_args(int argc, char **argv, struct args *out)
;
;       struct args { int flags; char *pattern; char *path; };
;                     +0         +4             +8
;
;       FLAG_N = 1, FLAG_C = 2, FLAG_V = 4, FLAG_I = 8, FLAG_W = 16
;
; Fill out and return 0. Return -1 when the pattern or the file is missing,
; or when a third positional token appears. Return the offending character,
; as a positive number, on an unknown flag. The driver prints it.
;
; Requirements from the manual:
;
;   * A token whose first byte is '-' and whose second byte is not NUL is a
;     flag group, wherever it appears. -nvi is -n -v -i. "-" alone is not a
;     flag group.
;   * Every other token is positional. The first is the pattern, the second
;     is the file.
;   * Keep the flag characters in a table, in bit order, and find each one
;     with scasb. The bit is 1 shifted left by the table index. A chain of
;     cmp/je is the structure the rubric marks down.
;   * Set cld explicitly. scasb honours the direction flag.
;   * Preserve ebx, esi, edi, and ebp. Return in eax.
;   * No calls into the C standard library.
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _parse_args parse_args
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .data
; Flag characters in bit order: index i is bit 1 << i (FLAG_N .. FLAG_W).
flag_table      db      "ncviw"
FLAG_COUNT      equ     $ - flag_table

segment .text
        global  _parse_args

_parse_args:
        enter   0,0
        pusha
        cld

        mov     ebx, [ebp+16]           ; ebx = out
        xor     eax, eax
        mov     [ebx], eax              ; out->flags = 0
        mov     [ebx+4], eax            ; out->pattern = NULL
        mov     [ebx+8], eax            ; out->path = NULL
        mov     edx, 1                  ; edx = token index, skipping argv[0]

next_token:
        cmp     edx, [ebp+8]            ; full 32-bit argc
        jge     tokens_done
        mov     esi, [ebp+12]
        mov     esi, [esi+edx*4]        ; esi = argv[edx]
        inc     edx
        cmp     byte [esi], '-'
        jne     positional
        cmp     byte [esi+1], 0
        je      positional              ; "-" alone is positional
        inc     esi                     ; step past the dash

next_flag:
        movzx   eax, byte [esi]         ; zero-extended, so bytes above 127 return positive
        test    eax, eax
        jz      next_token
        mov     edi, flag_table
        mov     ecx, FLAG_COUNT
        repne   scasb
        jne     return                  ; not in the table: eax holds the byte
        ; ecx counted the hit too, so the index is FLAG_COUNT - 1 - ecx.
        mov     eax, FLAG_COUNT - 1
        sub     eax, ecx
        mov     ecx, eax
        mov     eax, 1
        shl     eax, cl
        or      [ebx], eax
        inc     esi
        jmp     next_flag

positional:
        cmp     dword [ebx+4], 0
        jne     .second
        mov     [ebx+4], esi            ; first positional: the pattern
        jmp     next_token
.second:
        cmp     dword [ebx+8], 0
        jne     .third
        mov     [ebx+8], esi            ; second positional: the file
        jmp     next_token
.third:
        mov     eax, -1                 ; a third positional
        jmp     return

tokens_done:
        mov     eax, -1
        cmp     dword [ebx+4], 0
        je      return
        cmp     dword [ebx+8], 0
        je      return
        xor     eax, eax

return:
        mov     [esp+28], eax           ; the saved eax, so popa hands it back
        popa
        leave
        ret
