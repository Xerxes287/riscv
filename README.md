# RISC-V 5-Stage Pipelined CPU with UART Bootloader

A fully pipelined RV32I processor implemented in Verilog, targeting the Nexys A7-100T FPGA. Includes a UART bootloader for loading binary programs at runtime without re-flashing the bitstream.

---

## Features

- Full RV32I ISA — all base integer instructions
- 5-stage pipeline: IF → ID → EX → MEM → WB
- Hazard control: forwarding, load-use stalls, branch flush
- FPGA BRAM for instruction and data memory
- UART TX/RX peripheral, memory-mapped
- FSM-based UART bootloader — load `.bin` files over serial at runtime
- Timing closure at 75 MHz on Nexys A7-100T

---

## Project Structure

```
rtl/
  core/
    cpu_top.v          — top-level pipeline integration
    if_stage.v         — instruction fetch
    id_stage.v         — decode, register file
    ex_stage.v         — ALU, branch resolution
    mem_stage.v        — memory access
    wb_stage.v         — writeback
    hazard_unit.v      — forwarding and stall logic
    reg_file.v         — 32x32 register file
  peripheral/
    uart_tx.v          — UART transmitter
    uart_rx.v          — UART receiver
  memory/
    instr_mem.v        — BRAM instruction memory
    data_mem.v         — BRAM data memory
  bootloader/
    bootloader.v       — UART bootloader FSM
top.v                  — top-level, wires core + peripherals
constraints/
  nexys_a7.xdc         — pin constraints
sw/
  send.py              — host-side program loader script
```

---

## Pipeline Architecture

```
  ┌────┐   ┌────┐   ┌────┐   ┌─────┐   ┌────┐
  │ IF │──▶│ ID │──▶│ EX │──▶│ MEM │──▶│ WB │
  └────┘   └────┘   └────┘   └─────┘   └────┘
              │         │         │
              └─────────┴─────────┘
                   Forwarding paths
```

**Hazard handling:**
- **Data hazards** — resolved by forwarding from EX/MEM and MEM/WB stage registers back to EX inputs. Load-use hazards (where the result is not available until after MEM) insert a one-cycle stall via the hazard unit.
- **Control hazards** — branches are resolved in EX. On a taken branch, the two instructions already fetched (IF and ID) are flushed by zeroing their pipeline registers.

---

## Memory Map

| Region           | Base Address | Size  |
|------------------|-------------|-------|
| Instruction BRAM | 0x00000000  | 16 KB |
| Data BRAM        | 0x00010000  | 16 KB |
| UART TX          | 0x00020000  | 4 B   |
| UART RX          | 0x00020004  | 4 B   |

---

## UART Bootloader

The bootloader is a separate FSM that runs **outside the CPU pipeline**. On reset, it holds the CPU in reset and listens on the UART RX line for a program upload. Once the upload is complete, it releases the CPU reset and execution begins from address `0x00000000`.

### Upload Protocol

```
Host sends:
  [0xAA]          — magic byte, signals start of upload
  [LO] [HI]       — 2-byte little-endian word count (number of 32-bit instructions)
  [word0 bytes]   — raw 32-bit instruction words, little-endian, back to back
  [word1 bytes]
  ...
```

**Magic byte (0xAA):**
The bootloader idles in a listen state after reset, discarding any incoming bytes until it sees `0xAA`. This prevents stray UART noise or a partially connected cable from accidentally triggering a load. Only after `0xAA` is received does the FSM advance to read the word count and then the instruction stream. If the connection is interrupted mid-transfer, a board reset restarts the process.

**Word count:**
Two bytes, little-endian. Tells the bootloader exactly how many 32-bit words to expect. It writes each word into instruction BRAM sequentially starting at address 0, then releases CPU reset.

### Host Script

```bash
python3 sw/send.py --port /dev/ttyUSB1 --baud 115200 --bin program.bin
```

Compile your RV32I program to a flat binary and pass it to `send.py`. The script packetizes it per the protocol above and sends it over serial.

---

## Building

### Prerequisites
- Xilinx Vivado 2022.2 or later
- Python 3.x with `pyserial` (`pip install pyserial`)
- RISC-V toolchain (`riscv32-unknown-elf-gcc`)

### Synthesize and Program

1. Open Vivado, create a project targeting `xc7a100tcsg324-1`
2. Add all sources under `rtl/` and `constraints/nexys_a7.xdc`
3. Run synthesis, implementation, and generate bitstream
4. Program the FPGA over JTAG
5. Upload a program:
```bash
python3 sw/send.py --port /dev/ttyUSB1 --baud 115200 --bin program.bin
```

### Compiling a Program

```bash
riscv32-unknown-elf-gcc -march=rv32i -mabi=ilp32 -nostdlib \
  -T linker.ld program.c -o program.elf
riscv32-unknown-elf-objcopy -O binary program.elf program.bin
```

---

## Performance

| Parameter        | Value              |
|------------------|--------------------|
| ISA              | RV32I              |
| Pipeline stages  | 5                  |
| Clock frequency  | 75 MHz             |
| BRAM             | Instruction + Data |
| UART baud rate   | 115200             |
| Target FPGA      | Nexys A7-100T      |

---

## Known Limitations

- No interrupt or exception support
- No cache — BRAM latency is 1 cycle (registered read)
- Branch prediction: always not-taken (flush on taken branch)
- UART TX stalls the pipeline for the duration of transmission
