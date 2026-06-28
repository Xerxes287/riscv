import serial, struct, time

def load_program(port, baud, bin_path):
    # --- CONFIGURATION ---
    # Set this to the exact depth of your Instruction BRAM on the FPGA
    # e.g., 1024 words * 4 bytes = 4096 bytes (4KB)
    MAX_BRAM_SIZE_BYTES = 4096 
    RISCV_NOP = b'\x13\x00\x00\x00' # 0x00000013 in Little Endian format
    # ---------------------

    with open(bin_path, 'rb') as f:
        data = bytearray(f.read()) # Convert to bytearray for easier mutation

    # 1. Pad to standard 4-byte word boundary first
    while len(data) % 4 != 0:
        data += b'\x00'

    words_count = len(data) // 4
    s = serial.Serial(port, baud, timeout=5)
    time.sleep(0.1)

    print(f"Sending {words_count} words ({len(data)} bytes)...")

    # 1. Magic byte
    s.write(bytes([0xAA]))
    time.sleep(0.01)

    # 2. Word count (Matches your Verilog header_idx logic)
    s.write(struct.pack('<H', words_count))
    time.sleep(0.01)

    # 3. Process data payload explicitly
    payload = b""
    for i in range(0, len(data), 4):
        word_chunk = data[i:i+4]
        val = struct.unpack('<I', word_chunk)[0]
        payload += word_chunk

    s.write(payload)

    # 4. Wait for ACK
    ack = s.read(1)
    if ack == bytes([0xFF]):
        print("ACK received - BRAM completely sanitized and CPU executing!")
    else:
        print(f"No ACK received, got: {ack.hex()}")

    s.close()

# Adjust the MAX_BRAM_SIZE_BYTES config above to match your design before running
load_program('/dev/ttyUSB1', 115200, 'program.bin')
