<!--no-pdf-->
# CMSC 131 Lab 1 Starter

[![lab1-checks](https://github.com/WhiteLicorice/cmsc-131-lab1-starter/actions/workflows/test.yml/badge.svg)](https://github.com/WhiteLicorice/cmsc-131-lab1-starter/actions/workflows/test.yml)

Decode, encode, and checksum 20-byte IPv4 packet headers under a C driver.
The manual is the assignment. This file is the repository's own notes.

## Layout

```text
Makefile            platform preamble and build rules
driver.c            provided: argument parsing and file I/O
cdecl.h             provided: the calling-convention macros
decode.asm          yours
encode.asm          yours
checksum.asm        yours
run_tests.sh        provided: the correctness gate
contract_test.c     provided: the second pass, in C
contract_regs.asm   provided: register discipline checks for contract_test
tests/              provided: the header fixtures, their expected output,
                    and manifest.txt, the list both passes read
LICENSE             CC BY-NC-SA 4.0, inherited from the pcasm material
```

## What to Run

On Windows, run these commands in Git Bash, the shell from Block 1. In that
shell, `make` is your alias for `mingw32-make`. On Linux, use your terminal.

```bash
make
make check
```

`make` builds `renpkt` and `contract_test`. `make check` builds both, then
runs `./run_tests.sh`, which reports each test and exits nonzero when any
of them differ.

The gate has two passes. The first decodes every header listed in
`tests/manifest.txt` and compares the output with `tests/expected/`. The
second is `contract_test`. It decodes and re-encodes every header the
manifest marks valid. It checks a checksum vector that needs the carry
folded twice. It checks that all three routines keep `ebx`, `esi`, `edi`,
and `ebp`, and return with `esp` where the call left it. A program can pass
the first pass and fail the second. That failure is the usual encoder bug.

## Reading a First Run

The assembly files ship as stubs that assemble and link as-is, so the build
works before you write any code. Right now they do nothing useful, which
makes every check fail: `7 of 7 checks differ`. That red run is the correct
starting state for a starter. The badge stays red until you implement the
routines.

## Adding a Header

Put the header in `tests/NAME.bin`. Write the output `renpkt --decode`
must print for it in `tests/expected/NAME.out`. Then add one line to
`tests/manifest.txt`:

```text
NAME valid
```

Use `invalid` for a header with a wrong checksum. A valid header joins the
round trip in `contract_test` as well as the decode pass. The gate fails
and names the file when a `.bin` is not in the manifest, and when a listed
header has no expected file.

## The Driver's Argument Checks

`renpkt --encode` refuses a value its field cannot hold, and two values the
standard forbids. `--len` takes 20 through 65535, because the total length
counts the header. It defaults to 20. `--flags` takes 0 through 3, because
the top bit of the field is reserved and must be zero. `--df` sets 2 and
`--mf` sets 1. A refused option exits with status 2 and writes no file.

## Documentation

The three sections at the end of this file are yours. Complete Design Notes
and Subsystem Ownership before the Week 1 progress report. Complete Quirks
and Issues before the Week 3 progress report. Each section says what it
needs. Leave the rest of this file as it is.

## Fixtures

The provided files are fixtures. The grader compares your fork against the
starter. An edit to `driver.c`, `Makefile`, `run_tests.sh`,
`contract_test.c`, `contract_regs.asm`, or a provided `tests/` file appears
as a diff in the open. Your own headers and manifest lines are additions,
not edits.

---

## Design Notes

Complete this section before the Week 1 progress report. The syllabus asks
for problem analysis, a solution architecture, and an estimated timeline.
Keep each part short. Update it when the plan changes.

### Problem analysis

**Decode subsystem (`decode.asm`)**
The decoder reads the fixed 20-byte IPv4 base header and fills the driver's `ipv4_fields` structure. IPv4 stores multi-byte values in network byte order (big-endian), so the decoder combines the high byte before the low byte. Version and IHL share byte 0; DSCP and ECN share byte 1; and the three flag bits share bytes 6–7 with the 13-bit fragment offset. Those fields must be separated with shifts and masks without losing boundary bits. Addresses are copied as individual octets. Checksum validity is calculated separately over the complete header, including the checksum field: a valid header's one's-complement sum returns zero. The decoder only handles the base header; IPv4 options are outside this lab's scope.

**Encode subsystem (`encode.asm`)**
The encode routine builds a 20-byte IPv4 base header from the ipv4_fields structure. Multi-byte values are written in network byte order, and fields that share bytes must be packed together. The checksum is computed from the completed header rather than copied from the structure.

Version and IHL share byte 0, DSCP and ECN share byte 1, and Flags and Fragment Offset share bytes 6-7.

### Solution architecture

**Decode subsystem (`decode.asm`)**
The decode routine is implemented in decode.asm and follows the 32-bit cdecl calling convention. It receives two arguments: a pointer to the 20-byte header and a pointer to the output structure.

It extracts each field using byte access, bitwise operations, and shifts. Multi-byte fields are reconstructed in big-endian order by combining their bytes. Fields occupying only part of a byte are isolated using shifts and masks.

The extracted values are stored at their corresponding offsets in the output structure:

Offsets 0–12: Version, IHL, DSCP, and ECN.

Offsets 16–28: Total Length, Identification, Flags, and Fragment Offset.

Offsets 32–40: TTL, Protocol, and Header Checksum.

Offsets 44–47: Source Address.

Offsets 48–51: Destination Address.

The routine uses pusha and popa to preserve general-purpose registers, follows the stack frame established with enter and leave, and returns with the stack balanced.

The decoder is tested with a mixed DSCP/ECN fixture, MF-only and DF+MF flag fixtures, valid sample headers, and a header with a bad checksum. The valid headers are also included in the decode/encode round-trip contract test.

**Encode subsystem (`encode.asm`)**
The encode routine is implemented in encode.asm and follows the 32-bit cdecl calling convention. It receives two arguments: a pointer to the input structure and a pointer to the 20-byte output header.

The routine packs fields that share bytes and writes multi-byte values in big-endian order. The header bytes contain:

Bytes 0-1: Version, IHL, DSCP, and ECN.

Bytes 2-5: Total Length and Identification.

Bytes 6-7: Flags and Fragment Offset.

Bytes 8-9: TTL and Protocol.

Bytes 10-11: Header Checksum.

Bytes 12-15: Source Address.

Bytes 16-19: Destination Address.

The checksum bytes are set to zero before the routine calls ip_checksum over the completed 20-byte header. The returned checksum is stored in network byte order. The routine uses pusha and popa to preserve general-purpose registers, follows the stack frame established with enter and leave, and returns 0.

**Checksum and tests subsystem (`checksum.asm`, `tests/`)**
ip_checksum(hdr, len) reads the header two bytes at a time. The first byte is shifted left 8 and the second fills the low byte, so each word is read in network order without a 16-bit load. The words go into a 32-bit accumulator in edx, so carries out of bit 15 are kept. After the loop, the high half is added back into the low half until the high half is 0. The routine then returns NOT of the low 16 bits in ax. It uses esi, so it pushes esi after enter and pops it before leave. eax, ecx, and edx are caller-saved and need no save.

The same routine serves both paths. Encode calls it with bytes 10-11 zeroed and stores the result. Decode calls it over the header as it stands, and a valid header returns 0.

`ck_fold_twice.bin` is a legal header (version 4, IHL 5, reserved bit 0) whose checksum needs two folds. Ten words can carry at most 9 into the high half, and a legal header keeps the high half near 7. To force a second fold, the first fold must reach 0x10000, so the low half must be at least 0x10000 minus the high half. With the checksum field zeroed, the words are:

```
45FF FFFF FFFF 7FFF FFFF 0000 FFFF FFFF FFFF 3A02
```

Their sum is 0x6FFFA. The high half is 6 and the low half is 0xFFFA = 0x10000 - 6.

```
fold 1: 0xFFFA + 0x6 = 0x10000   (still over 16 bits)
fold 2: 0x0000 + 0x1 = 0x0001
NOT 0x0001 = 0xFFFE             (stored in bytes 10-11)
```

A routine that folds once returns NOT 0x0000 = 0xFFFF and fails the round trip. `ck_bad_ttl.bin` and `ck_bad_src.bin` are sample01 with one byte changed. Each changed byte is in a different 16-bit word, and neither is in word 9, which `bad01.bin` already covers. ck_bad_ttl changes byte 8 (TTL 64 to 63, word 4). ck_bad_src changes byte 13 (source 192.168 to 192.169, word 6). Both must decode as INVALID.

### Timeline

One line per week. Name the subsystem each week finishes and the member
who owns it.

| Week | Goal | Owner |
|---|---|---|
| 1 | Checksum routine, double-fold fixture | Lunele Iven Moscoso |
| 2 | Decode path, all 13 fields, decode fixtures | Marc Raven Sian |
| 3 | Encode path, encode fixtures, all checks green | Ethan Sean Gapulan |
| 4 | Defense | All members |

## Subsystem Ownership

Complete this section before the Week 1 progress report. The manual lists
the three subsystems. Each member owns one. In a group of four, two members
share one. The commit history must agree with this table.

| Subsystem | Owner |
|---|---|
| Decode path (`decode.asm`) | Marc Raven Sian |
| Encode path (`encode.asm`) | Ethan Sean Gapulan |
| Checksum and tests (`checksum.asm`, `tests/`) | Lunele Iven Moscoso |

## Quirks and Issues

Complete this section before the Week 3 progress report. The syllabus asks
for documentation of quirks and issues with the complete implementation.
One entry per item. State what happens, what causes it, and what the group
did about it.

### Known issues

- **`edge_dscp_ecn.bin` failed the decode pass.** `make check` reported 1 differing check although renpkt printed the right fields. Cause: `tests/expected/edge_dscp_ecn.bin.out` had no newline after its last line. `--strip-trailing-cr` ignores a carriage return but not a missing newline. Fix: end the file with a newline.
- **`edge_dscp_ecn.bin.bin` has a doubled suffix.** The manifest names it `edge_dscp_ecn.bin` because run_tests.sh appends `.bin`. It works, but the name is misleading.

### Quirks

- **Two folds on encode, one on decode.** `ck_fold_twice.bin` needs two folds when its checksum is computed with bytes 10-11 zeroed (sum 0x6FFFA). Decode sums the stored checksum 0xFFFE as well, so the sum is 0x7FFF8 and one fold gives 0xFFFF. Both paths call the same routine, which loops the fold until the high half is 0, so both cases are handled.
- **Decode reads the reserved flag bit as the file holds it.** decode_header masks the top 3 bits of bytes 6-7 with 0x07 and does not check bit 7. A header with the reserved bit set prints flags 4 to 7. The driver rejects those values only on `--encode`, before encode_header runs.
- **Encode ignores the struct's checksum member.** encode_header zeroes bytes 10-11, then calls ip_checksum over all 20 bytes. A stale value in the checksum member never reaches the output, so a decoded header always re-encodes with a correct checksum.
