<!--no-pdf-->
# CMSC 131 Lab 3 Starter

[![lab3-checks](https://github.com/WhiteLicorice/cmsc-131-lab3-starter/actions/workflows/test.yml/badge.svg)](https://github.com/WhiteLicorice/cmsc-131-lab3-starter/actions/workflows/test.yml)

A grep clone whose correctness is agreement with `grep` itself, byte for byte. The manual is the assignment. This file is the repository's own notes.

## Layout

```text
Makefile            platform preamble and build rules
driver.c            provided: file reading, the line loop, and output
cdecl.h             provided: the cdecl macros for the C boundary
args.asm            yours
match.asm           yours
lines.asm           yours
fmt.asm             yours
run_tests.sh        provided: the correctness gate
contract_test.c     provided: the second pass, in C
contract_regs.asm   provided: register checks for contract_test
LICENSE             provided: the repository licence
tests/              provided: the test corpus
```

## What to Run

On Windows, run these commands in Git Bash, the shell from Block 1. In that
shell, `make` is your alias for `mingw32-make`. On Linux, use
your terminal.

```bash
make
make check
```

`make` builds `rengrep` and `contract_test`. `make check` builds both, then
runs `./run_tests.sh`, which reports each test and exits nonzero when any
of them differ.

The first `make check` takes the longest, often more than a minute on
Windows. It saves the output of your installed `grep` in `.grep-cache`, and
later runs read that saved output. A change to your `grep`, `run_tests.sh`,
or a test file makes the next run save the output again.

The gate has two passes. The first runs your tool and `grep` with the same
arguments and compares the two outputs byte for byte. It does that across
all 32 flag subsets, 7 patterns, and 6 files: 1344 comparisons. The second
is `contract_test`. It calls the four routines directly. It checks the
capacity argument, the boundary rules, the formatter, the parser, and the
register discipline. Both passes run every time, because each one catches
what the other cannot.

## Reading a First Run

The assembly files ship as stubs that assemble and link as-is, so the build
works before you write any code. Right now the parser stub exits 2 for
every command. The gate requires exit 0 for a valid invocation, so all
1345 checks fail. That red run is the correct starting state for a starter.
Expect the first passing cells once `args.asm` and `lines.asm` are in
place, and the badge turns green when the matching and formatting routines
are done.

The provided files are fixtures. The grader compares your fork against the
starter. An edit to `driver.c`, `Makefile`, `run_tests.sh`, or a `tests/`
file appears as a diff in the open.

## Documentation

The three sections at the end of this file are yours. Complete Design Notes
and Subsystem Ownership before the Week 1 progress report. Complete Quirks
and Issues before the Week 3 progress report. Each section says what it
needs. Leave the rest of this file as it is.

---

## Design Notes

Complete this section before the Week 1 progress report. The syllabus asks
for problem analysis, a solution architecture, and an estimated timeline.
Keep each part short. Update it when the plan changes.

### Problem analysis

The five flags and what each one does. What the oracle is, and what
agreement with it means for a line that matches inside a longer word.

#### The Five Flags
- `-n` -> Print the line number and a `:` before each selected line
- `-c` -> Print only the count of selected lines
- `-v` -> Select the lines that do not match
- `-i` -> Ignore case when comparing
- `-w` -> Match only whole words (the bytes around the match are not A-Z, a-z, 0-9, or `_`)

#### The Oracle
The Oracle is utilizing the existing implementation of `grep`, which is a tool for searching matching regular
expression in a text. While return value of grep and rengrep does not coincide, the build script checks for this difference and makes
the appropriate comparison. When the line matches the longer word, then both tools agree and the test would pass. For rengrep,
it means that the pattern was found / not found and the appropriate return code is signaled back. 

### Solution architecture

How the four routines split the work. How the line index is built from
one buffer, how the flag table dispatches, and which registers each
routine uses.


#### Match
- `[ebp - 4]` -> The return value is placed here to survive popa
- `[ebp - 8]` -> The start value (increments per each character checked when pattern match fails)
- `[ebp - 12]` -> The search bound for checking the condition of the for loop
- `esi` -> The address of the current line
- `edi` -> The address of the pattern
- other registers are used according to the needs at the time of execution

#### Args
- `flag_table` -> `"ncviw"` in bit order, so a flag's index in the table is its bit (`-n` = 1 ... `-w` = 16)
- `ebx` -> The address of `out`, the struct being filled
- `edx` -> The index of the current token in `argv`
- `esi` -> The current byte of the token
- `edi`, `ecx` -> The table pointer and count for `repne scasb`; on a hit the index is 4 - `ecx`
- `eax` -> The flag byte, then the bit `1 << index` that is ORed into `out->flags`
- `[esp + 28]` -> The return value is placed in the saved `eax` slot to survive popa

#### Fmt
- `eax` -> The number, then each quotient after `div`
- `ebx` -> The divisor, 10
- `ecx` -> The digit count; each remainder is pushed so the stack reverses the digits
- `edi` -> The output buffer that `stosb` writes the popped digits into
- `esi` -> A copy of the digit count, since `loop` uses up `ecx`
- `[esp + 28]` -> The digit count is placed in the saved `eax` slot to survive popa

#### Lines
`index_lines` splits the file buffer into lines without copying any text. Each entry in `out` holds only the line's offset and length. After `cld`, `repne scasb` jumps to the next newline. which  runs from where the scan started up to that newline, which is not counted in its length, and the next line begins just after it. If a scan reaches the end with no newline, the leftover bytes become the last line. The loop stops when no bytes are left, so an empty file has 0 lines and a trailing newline adds no blank line. It also stops when `out` reaches `max` entries.

### Timeline

One line per week. Name the subsystem each week finishes and the member
who owns it.

| Week | Goal | Owner |
|---|---|---|
| 1 | Buffering and lines| EJ Tolentino|
| 2 | Matching | Julian Hanns T. Medalla |
| 3 | Formatting and flags (`fmt.asm`, `args.asm`, the tests you add) | John Benedict Aparicio |
| 4 | Defense | |

## Subsystem Ownership

Complete this section before the Week 1 progress report. The manual lists
the three subsystems. Each member owns one. In a group of four, two members
share one. The commit history must agree with this table.

| Subsystem | Owner |
|---|---|
| Buffering and lines (`lines.asm`) | EJ Tolentino |
| Matching (`match.asm`) | Julian Hanns T. Medalla |
| Formatting and flags (`fmt.asm`, `args.asm`, the tests you add) | John Benedict Aparicio |

## Quirks and Issues

Complete this section before the Week 3 progress report. The syllabus asks
for documentation of quirks and issues with the complete implementation.
One entry per item. State what happens, what causes it, and what the group
did about it.

### Known issues

- 

### Quirks

- 
