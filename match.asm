;
; match.asm - line_matches, substring search with case folding and word
; boundaries. Callable from C.
;
; This is your starting point: it assembles and links as-is, so the build
; works before you write any code. Right now it always returns 0 (no
; match), which makes rengrep print nothing. Your job is to replace that
; with the search described below.
;
; The contract, from driver.c:
;
;       int line_matches(char *line, int linelen,
;                        char *pat, int patlen,
;                        int fold, int whole)
;
; so on the stack after a cdecl call:
;       [ebp+8]  = line
;       [ebp+12] = linelen
;       [ebp+16] = pat
;       [ebp+20] = patlen
;       [ebp+24] = fold
;       [ebp+28] = whole
;
; Return 1 in eax if pat occurs in line, 0 otherwise.
;
; Requirements from the manual:
;
;   * Use the x86 string instructions for the inner comparison. repe cmpsb
;     at minimum. A mov/cmp loop does not satisfy the activity.
;   * fold: compare case-insensitively WITHOUT modifying the buffer. Fold
;     in a register at comparison time. This path cannot use repe cmpsb
;     (it compares raw bytes), so a folding loop for that path is expected.
;   * whole: a match counts only when the byte before the match and the
;     byte after it are both non-word characters or absent. A failed
;     word-boundary check does NOT end the search. Keep scanning.
;   * The search bound is linelen - patlen, not linelen. Compare it with a
;     signed jump. When patlen is larger than linelen the difference is
;     negative. An unsigned jump reads it as enormous, and the scan runs
;     off the line into memory the process does not own and faults. This
;     is the Block 5 lesson.
;   * An empty pattern matches at every position, as it does in grep. A
;     rep prefix with ecx = 0 executes nothing and leaves the flags as they
;     were, so set ZF yourself before repe cmpsb. A bottom-tested folding
;     loop needs its own guard.
;   * Set cld explicitly. The direction flag persists across calls and
;     assuming it is clear is how a routine that works alone breaks when
;     called after something else.
;   * Preserve ebx, esi, edi, and ebp. Return in eax.
;   * No calls into the C standard library.
;
; Word characters are A-Z, a-z, 0-9, and _.
;

; Windows C puts a leading underscore on every exported name. Linux C does
; not. The Makefile passes -d ELF_TYPE on Linux. This block then respells
; the names below to match. asm_io.inc does the same for _asm_main in the
; bootcamp blocks. Leave this block alone.
%ifdef ELF_TYPE
  %define _line_matches line_matches
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

segment .text
        global  _line_matches

_line_matches:
        enter   12,0
        pusha

        cld

        mov     esi, [ebp + 8]          ; the line
        mov     edi, [ebp + 16]         ; the pattern

        mov     eax, [ebp + 12]         ; the linelen
        mov     ecx, [ebp + 20]         ; the patlen
        sub     eax, ecx                ; linelen - patlen
        jl      .invalid        

        mov     [ebp - 12], eax         ; store the search bound
        mov     dword [ebp - 8], -1     ; set the start value to -1

.for_pattern:
        inc     dword [ebp - 8]         ; increment start

        ; check if start < linelen - patlen
        mov     eax, [ebp - 8]          ; load start
        cmp     eax, [ebp - 12]         ; compare start with linelen
        jg      .invalid                ; if start > linelen - patlen, return invalid

        ; check patlen. empty means the pattern matches for every line (unless whole flag is set))
        cmp     dword [ebp + 20], 0
        je      .check_whole

        ; check the fold flag
        cmp     dword [ebp + 24], 0
        jnz     .fold_setup   

        ; compare patlen bytes at esi against edi 
        mov     edi, [ebp + 16]
        mov     esi, [ebp + 8]                     
        mov     ecx, [ebp + 20]
        add     esi, [ebp - 8]  ; line + start
        repe   cmpsb
        je      .check_whole      
        jmp     .for_pattern

.fold_setup:
        mov     esi, [ebp + 8]
        add     esi, [ebp - 8]
        mov     edi, [ebp + 16]
        mov     ecx, [ebp + 20]

.non_zero_fold:
        ; run when the value of fold != 0
        mov     al, [esi]
        cmp     al, 'A'
        jb      .line_folded
        cmp     al, 'Z'
        ja      .line_folded
        add     al, 32

.line_folded:
        ; check if character of line is already folded
        mov     dl, [edi]
        cmp     dl, 'A'
        jb      .pattern_folded
        cmp     dl, 'Z'
        ja      .pattern_folded
        add     dl, 32

.pattern_folded:
        ; if characters are equal, check the next character alongside
        ; next character of pattern
        ;
        ; if characters are not equal, check next character
        cmp     al, dl
        jne     .for_pattern
        inc     esi
        inc     edi
        dec     ecx
        jnz     .non_zero_fold

.check_whole:
        ; check if the whole flag is set
        cmp     dword [ebp + 28], 0
        je      .valid

        ; check the byte before the candidate, if present.
        mov     eax, [ebp - 8]
        test    eax, eax
        jz      .check_after
        dec     eax
        mov     esi, [ebp + 8]
        mov     al, [esi + eax]

        ; check if the character before is lowercase
        cmp     al, 'A'
        jb      .before_lower
        cmp     al, 'Z'
        jbe     .for_pattern

.before_lower:
        ; check if the character before is lowercase
        cmp     al, 'a'
        jb      .before_digit
        cmp     al, 'z'
        jbe     .for_pattern
        
.before_digit:
        ; check if the  character before is a digit
        cmp     al, '0'
        jb      .before_underscore
        cmp     al, '9'
        jbe     .for_pattern

.before_underscore:
        ; check if character before is an underscore
        cmp     al, '_'
        je      .for_pattern

.check_after:
        ; check the byte after the candidate
        mov     eax, [ebp - 8]
        add     eax, [ebp + 20]
        cmp     eax, [ebp + 12]
        jae     .valid
        mov     esi, [ebp + 8]
        mov     al, [esi + eax]

        ; check if character after is uppercase
        cmp     al, 'A'
        jb      .after_lower
        cmp     al, 'Z'
        jbe     .for_pattern

.after_lower:
        ; check if character after is lowercase
        cmp     al, 'a'
        jb      .after_digit
        cmp     al, 'z'
        jbe     .for_pattern

.after_digit:
        ; check if character after is a digit
        cmp     al, '0'
        jb      .after_underscore
        cmp     al, '9'
        jbe     .for_pattern

.after_underscore:
        ; check if character after is an underscore
        cmp     al, '_'
        je      .for_pattern
        jmp     .valid


; store return code in [ebp - 4] for both valid and invalid
.valid:
        mov     dword [ebp - 4], 1
        jmp     .return

.invalid:
        mov     dword [ebp - 4], 0

.return
        popa
        mov     eax, [ebp - 4]
        leave
        ret
