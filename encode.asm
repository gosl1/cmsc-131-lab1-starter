; encode.asm - encode an ipv4_fields structure as a 20-byte IPv4 header.
;
; cdecl: encode_header(in, hdr)
;   [ebp+8]  = pointer to ipv4_fields
;   [ebp+12] = pointer to the 20-byte output header
;
; Multi-byte fields are written in network byte order. The checksum field
; is zeroed before ip_checksum is called, then the returned checksum is stored.
; Callee-saved registers are preserved; eax returns zero.
;
; ipv4_fields offsets:
;   0 version   4 ihl       8 dscp       12 ecn
;   16 total_length          20 identification
;   24 flags    28 fragment_offset
;   32 ttl      36 protocol  40 checksum (not copied)
;   44 src[0..3]             48 dst[0..3]

%ifdef ELF_TYPE
  %define _ip_checksum ip_checksum
  %define _encode_header encode_header
  section .note.GNU-stack noalloc noexec nowrite progbits
%endif

extern _ip_checksum

%define IPV4_VERSION_MASK          0x0F
%define IPV4_VERSION_SHIFT         4
%define IPV4_IHL_MASK              0x0F
%define IPV4_DSCP_MASK             0x3F
%define IPV4_DSCP_SHIFT            2
%define IPV4_ECN_MASK              0x03
%define IPV4_FLAGS_MASK            0x07
%define IPV4_FLAGS_SHIFT           13
%define IPV4_FRAGMENT_OFFSET_MASK  0x1FFF
%define IPV4_BYTE_SHIFT            8

segment .text
global _encode_header

_encode_header:
    enter   0,0
    pusha

    ; Arguments:
    ; [EBP+8]  = in
    ; [EBP+12] = hdr

    mov     esi, [ebp+8]
    mov     edi, [ebp+12]

    ; ------------------------------------------------
    ; Byte 0: Version (4 bits) | IHL (4 bits)
    ; ------------------------------------------------

    mov     eax, [esi]
    and     eax, IPV4_VERSION_MASK
    shl     eax, IPV4_VERSION_SHIFT

    mov     ebx, [esi+4]
    and     ebx, IPV4_IHL_MASK

    or      eax, ebx
    mov     [edi], al

    ; ------------------------------------------------
    ; Byte 1: DSCP (6 bits) | ECN (2 bits)
    ; ------------------------------------------------

    mov     eax, [esi+8]
    and     eax, IPV4_DSCP_MASK
    shl     eax, IPV4_DSCP_SHIFT

    mov     ebx, [esi+12]
    and     ebx, IPV4_ECN_MASK

    or      eax, ebx
    mov     [edi+1], al

    ; ------------------------------------------------
    ; Bytes 2-3: Total Length (16-bit big-endian)
    ; ------------------------------------------------

    mov     eax, [esi+16]
    mov     ebx, eax

    shr     eax, IPV4_BYTE_SHIFT
    mov     [edi+2], al

    mov     [edi+3], bl

    ; ------------------------------------------------
    ; Bytes 4-5: Identification (16-bit big-endian)
    ; ------------------------------------------------

    mov     eax, [esi+20]
    mov     ebx, eax

    shr     eax, IPV4_BYTE_SHIFT
    mov     [edi+4], al

    mov     [edi+5], bl

    ; ------------------------------------------------
    ; Bytes 6-7: Flags (3 bits) | Fragment Offset (13 bits)
    ; ------------------------------------------------

    mov     eax, [esi+24]
    and     eax, IPV4_FLAGS_MASK
    shl     eax, IPV4_FLAGS_SHIFT

    mov     ebx, [esi+28]
    and     ebx, IPV4_FRAGMENT_OFFSET_MASK

    or      eax, ebx

    ; Write the resulting 16-bit word in big-endian order.
    mov     ebx, eax

    shr     eax, IPV4_BYTE_SHIFT
    mov     [edi+6], al

    mov     [edi+7], bl

    ; ------------------------------------------------
    ; Bytes 8-9: TTL and Protocol
    ; ------------------------------------------------

    mov     eax, [esi+32]
    mov     [edi+8], al

    mov     eax, [esi+36]
    mov     [edi+9], al

    ; ------------------------------------------------
    ; Bytes 10-11: Checksum (initially zero)
    ; ------------------------------------------------

    mov     word [edi+10], 0

    ; ------------------------------------------------
    ; Bytes 12-15: Source Address
    ; ------------------------------------------------

    mov     al, [esi+44]
    mov     [edi+12], al

    mov     al, [esi+45]
    mov     [edi+13], al

    mov     al, [esi+46]
    mov     [edi+14], al

    mov     al, [esi+47]
    mov     [edi+15], al

    ; ------------------------------------------------
    ; Bytes 16-19: Destination Address
    ; ------------------------------------------------

    mov     al, [esi+48]
    mov     [edi+16], al

    mov     al, [esi+49]
    mov     [edi+17], al

    mov     al, [esi+50]
    mov     [edi+18], al

    mov     al, [esi+51]
    mov     [edi+19], al

    ; ------------------------------------------------
    ; Calculate checksum over all 20 bytes.
    ; ip_checksum(hdr, 20)
    ; ------------------------------------------------

    push    dword 20
    push    dword edi
    call    _ip_checksum
    add     esp, 8

    ; AX contains the checksum in host byte order.
    ; Store high byte first, then low byte.

    mov     [edi+10], ah
    mov     [edi+11], al

    ; ------------------------------------------------
    ; Return 0 and restore registers.
    ; ------------------------------------------------

    popa
    mov     eax, 0

    leave
    ret
