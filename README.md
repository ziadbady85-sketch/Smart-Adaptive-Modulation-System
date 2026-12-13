# Smart Adaptive Modulation System

A synthesizable Verilog implementation of an adaptive baseband link. The transmitter selects its modulation and multiplexing scheme from the reported channel conditions, and the receiver demultiplexes, demodulates and measures the bit error rate (BER) in hardware. Transmitter and receiver run on independent, asynchronous clocks.

| Item | Value |
|---|---|
| Language | Verilog HDL |
| Modulation | 8-FSK, BPSK, QPSK, 16-QAM |
| Multiplexing | FDM, TDM, CDM (Walsh codes), up to 8 users |
| Clock domains | 2 (asynchronous FIFO and request/acknowledge handshake) |
| Target device | AMD Xilinx Artix-7 `xc7a35tfgg484-1` |
| Implementation | 2132 LUTs, 825 flip-flops, 66 DSP48E1 |
| Simulation | ModelSim / Questa |

## Contents

- [Architecture](#architecture)
- [Adaptation Policy](#adaptation-policy)
- [Signal Processing](#signal-processing)
- [Clock Domain Crossing and Reset](#clock-domain-crossing-and-reset)
- [Top-Level Interface](#top-level-interface)
- [Microarchitecture](#microarchitecture)
- [Verification](#verification)
- [FPGA Implementation](#fpga-implementation)
- [Getting Started](#getting-started)
- [Repository Structure](#repository-structure)
- [Limitations and Future Work](#limitations-and-future-work)

## Architecture

![System architecture](<img width="3800" height="2100" alt="01_system_architecture" src="https://github.com/user-attachments/assets/8509a3f7-dafa-4439-ae25-cd875d90dc03" />
)

The design is split into two clock domains:

- **Transmit domain (`clk_a`)**: the decision engine, a pseudo-random data source (16-bit LFSR), the modulator and the multiplexer.
- **Receive domain (`clk_b`)**: the demultiplexer, the demodulator and the BER counters.

The channel is external to the design. The transmitted chips leave on `tx_chip_i/q` and return on `rx_chip_i/q`; in simulation the testbench adds interfering users and white Gaussian noise between them. The received chips cross into `clk_b` through an asynchronous FIFO, together with the symbol position, the selected schemes and the reference data.

| Module | Domain | Function |
|---|---|---|
| `adaptive_system_top` | both | Top-level integration |
| `decision_engine` | combinational | Selects modulation and multiplexing |
| `adaptive_tx` | `clk_a` | LFSR data source, symbol counter, transmit datapath |
| `modulator` | `clk_a` | Maps data bits to I/Q samples |
| `mux_tx` | `clk_a` | Spreads each sample over 8 chips |
| `async_fifo` | crossing | 8 x 42-bit dual-clock FIFO with Gray-coded pointers |
| `adaptive_rx` | `clk_b` | Receive datapath wrapper |
| `demux_rx` | `clk_b` | Recovers the samples of the desired user |
| `demodulator` | `clk_b` | Correlator bank and symbol decision |
| `ber_counter` | `clk_b` | Counts received bits and bit errors |
| `snapshot_cdc` | crossing | Transfers the BER counters back to `clk_a` |
| `reset_sync`, `pulse_sync`, `sync_2ff` | both | Synchronization primitives |

## Adaptation Policy

The decision engine is purely combinational. It first derives an effective SNR, applying a 3 dB margin to fast-moving users:

```
snr_eff = (speed_kmh >= 60) ? snr_db - 3 : snr_db
```

| Effective SNR | Modulation | Bits per symbol | `mod_sel` |
|---|---|---|---|
| below 5 dB | 8-FSK | 3 | 0 |
| 5 to 11 dB | BPSK | 1 | 1 |
| 12 to 19 dB | QPSK | 2 | 2 |
| 20 dB and above | 16-QAM | 4 | 3 |

| Condition (evaluated in order) | Multiplexing | `mux_sel` |
|---|---|---|
| Effective SNR below 5 dB | CDM | 2 |
| 1 or 2 users | FDM | 0 |
| 3 or 4 users | TDM | 1 |
| 5 or more users | CDM | 2 |

![Decision map](<img width="3200" height="1360" alt="03_decision_map" src="https://github.com/user-attachments/assets/0f38659f-4e1d-405a-8e73-c27842093966" />
)

A new selection takes effect only at a symbol boundary, so the scheme never changes in the middle of a symbol.

## Signal Processing

### Symbol Timing

One symbol is 8 samples of 8 chips each, or 64 clock cycles. A single 6-bit counter addresses both: `cnt[5:3]` is the sample index and `cnt[2:0]` is the chip index.

![Symbol timing](<img width="3800" height="1960" alt="02_symbol_timing" src="https://github.com/user-attachments/assets/9d838f62-ec45-4d3f-beba-d3d301ade50e" />
)

### Modulation

All arithmetic is fixed-point, with an amplitude of 64 representing 1.0. Carrier values come from an 8-point sine/cosine table (`phase_table.vh`). QPSK and 16-QAM use Gray mapping.

![Constellations](<img width="3800" height="1120" alt="15_constellations" src="https://github.com/user-attachments/assets/b603c3d2-055e-4f20-bc3c-1db9c308c586" />
)

8-FSK uses 8 orthogonal tones and is detected non-coherently by selecting the correlator with the highest energy.

### Multiplexing

![Multiplexing techniques](<img width="3800" height="1200" alt="16_multiplexing_techniques" src="https://github.com/user-attachments/assets/d7cdb469-ba32-4ff1-90e0-e9937979ca12" />
)

- **FDM**: each user is shifted to its own carrier (complex multiplication).
- **TDM**: each user transmits in one of the 8 chip slots, with an amplitude gain of 3 to keep the average power close to that of the other schemes.
- **CDM**: each user is spread by its own 8-chip Walsh code.

The desired link is user 1. Up to seven other users share the channel.

## Clock Domain Crossing and Reset

| Crossing | Mechanism |
|---|---|
| Chips and sideband, `clk_a` to `clk_b` | Asynchronous FIFO, Gray-coded pointers, two-flip-flop synchronizers |
| BER counters, `clk_b` to `clk_a` | Request/acknowledge handshake with a frozen holding register |
| External reset to each domain | Asynchronous assertion, synchronous release |

**Flow control.** The transmitter is enabled by `tx_en = ~fifo_full`. If the receive clock is too slow to keep up, the transmitter stalls instead of dropping chips.

**Counter readout.** A pulse on `snap_req` captures both 32-bit counters at the same instant in `clk_b`. When `stat_valid` is asserted, `stat_bits` and `stat_errors` hold a consistent pair in `clk_a`, and BER is `stat_errors / stat_bits`.

## Top-Level Interface

Module: `adaptive_system_top`

| Port | Direction | Width | Description |
|---|---|---|---|
| `clk_a` | in | 1 | Transmitter clock |
| `clk_b` | in | 1 | Receiver clock, asynchronous to `clk_a` |
| `rst` | in | 1 | Asynchronous reset, active high |
| `snr_db` | in | 5 | Channel SNR, 0 to 31 dB |
| `speed_kmh` | in | 8 | User speed |
| `n_users` | in | 4 | Number of active users, 1 to 8 |
| `force_en` | in | 1 | Overrides the modulation chosen by the decision engine |
| `force_mod` | in | 2 | Modulation used when `force_en` is high |
| `tx_chip_i`, `tx_chip_q` | out | 10, signed | Transmitted chips |
| `rx_chip_i`, `rx_chip_q` | in | 14, signed | Received chips, sampled on `clk_a` |
| `tx_en` | out | 1 | Transmitter is advancing |
| `tx_cnt` | out | 6 | Chip position within the symbol |
| `tx_mod_sel`, `tx_mux_sel` | out | 2 | Schemes of the current symbol |
| `snap_req` | in | 1 | Counter snapshot request pulse (`clk_a`) |
| `stat_bits`, `stat_errors` | out | 32 | Snapshot of the counters (`clk_a`) |
| `stat_valid` | out | 1 | Snapshot is ready |
| `rx_total_bits`, `rx_total_errors` | out | 32 | Live counters (`clk_b`) |

## Microarchitecture

Expand a block to view its diagram.

<details>
<summary><b>Decision engine</b></summary>

![Decision engine](<img width="3800" height="1920" alt="04_decision_engine_microarchitecture" src="https://github.com/user-attachments/assets/7044eb2d-3bf6-4e52-9ede-3da6758cef0f" />
)
</details>

<details>
<summary><b>Transmitter</b></summary>

![Adaptive transmitter](<img width="3400" height="2000" alt="07_adaptive_tx_microarchitecture" src="https://github.com/user-attachments/assets/6af860d4-cf23-46f3-af96-2e048b18653f" />
)
![Modulator](<img width="3300" height="1920" alt="05_modulator_microarchitecture" src="https://github.com/user-attachments/assets/b9a3acd5-12b6-48ad-be76-078289c645a4" />
)
![Multiplexer](<img width="3800" height="2080" alt="06_mux_tx_microarchitecture" src="https://github.com/user-attachments/assets/9f4a95d2-f88a-41fc-91fc-372d25afd252" />
)
</details>

<details>
<summary><b>Receiver</b></summary>

![Demultiplexer](<img width="3800" height="2080" alt="08_demux_rx_microarchitecture" src="https://github.com/user-attachments/assets/63edf7ac-3399-42d1-9737-da28b1e41dd0" />
)
![Demodulator](<img width="3800" height="2400" alt="09_demodulator_microarchitecture" src="https://github.com/user-attachments/assets/9ab954c8-335b-457e-83d5-c6eb76ffff56" />
)
![BER counter](<img width="3600" height="2000" alt="10_ber_counter_microarchitecture" src="https://github.com/user-attachments/assets/a9209a64-b98c-46db-98da-955ff3794517" />
)
</details>

<details>
<summary><b>Clock domain crossing</b></summary>

![Asynchronous FIFO](<img width="3900" height="2120" alt="11_async_fifo_microarchitecture" src="https://github.com/user-attachments/assets/1e39bbb5-3be8-47da-8a66-d5140c69f7f2" />
)
![Synchronization primitives](<img width="3800" height="2760" alt="12_cdc_primitives" src="https://github.com/user-attachments/assets/494222a4-d849-407b-95c4-ee54e41ced94" />
)
![Snapshot handshake](<img width="4000" height="1960" alt="13_snapshot_handshake" src="https://github.com/user-attachments/assets/78fe96c0-b6d8-42a9-8965-2849dc69cfd2" />
)
</details>

## Verification

| Testbench | Scope |
|---|---|
| `tb_decision_engine` | Prints the selected schemes across SNR, user count and the high-speed case |
| `tb_adaptive_system` | End-to-end link with two asynchronous clocks (100 MHz and about 143 MHz), interfering users and Gaussian noise |

### Channel Model

The noise is generated with the Box-Muller method. Its standard deviation is `sigma = 362.04 * 10^(-SNR/20)`, so the SNR setting corresponds to the symbol-energy ratio Es/N0.

![Channel model](<img width="3600" height="2160" alt="14_channel_model" src="https://github.com/user-attachments/assets/a64d3ffd-2847-4449-bdd2-6a761d079e0e" />
)

### Part A: Adaptive Operation

The decision engine is active. SNR is swept from 0 to 30 dB in 5 dB steps with 1, 3, 5 and 8 users, at 30 km/h.

| SNR | Selected modulation | Measured BER |
|---|---|---|
| 0 dB | 8-FSK | 3.6e-1 to 3.8e-1 |
| 5 dB | BPSK | 3.0e-3 to 7.0e-3 |
| 10 dB | BPSK | no errors observed |
| 15 dB | QPSK | no errors observed |
| 20 to 30 dB | 16-QAM | no errors observed |

"No errors observed" refers to runs of 2000 to 8004 bits per point and does not imply a BER of zero.

![Adaptive scenario simulation log](<img width="1848" height="607" alt="Screenshot 2026-12-14 005450" src="https://github.com/user-attachments/assets/3493e18a-146d-4d8c-a26b-ca23ca1d01ee" />
)

### Part B: Each Modulation Against Theory

The modulation is forced and a single user transmits. Measured values agree closely with ideal AWGN theory; the larger relative differences occur at points with very few errors.

| Modulation | SNR (dB) | Bits | Errors | Measured BER | Theoretical BER |
|---|---|---|---|---|---|
| 8-FSK | 0 | 12003 | 4663 | 3.88e-1 | 3.80e-1 |
| 8-FSK | 3 | 12000 | 3355 | 2.80e-1 | 2.77e-1 |
| 8-FSK | 6 | 12000 | 1638 | 1.37e-1 | 1.35e-1 |
| 8-FSK | 9 | 12000 | 332 | 2.77e-2 | 2.57e-2 |
| BPSK | 0 | 4001 | 295 | 7.37e-2 | 7.86e-2 |
| BPSK | 3 | 4000 | 104 | 2.60e-2 | 2.29e-2 |
| BPSK | 6 | 4000 | 10 | 2.50e-3 | 2.39e-3 |
| BPSK | 9 | 4000 | 0 | no errors | 3.36e-5 |
| QPSK | 0 | 8002 | 1254 | 1.57e-1 | 1.60e-1 |
| QPSK | 3 | 8000 | 625 | 7.81e-2 | 8.01e-2 |
| QPSK | 6 | 8000 | 183 | 2.29e-2 | 2.36e-2 |
| QPSK | 9 | 8000 | 13 | 1.63e-3 | 2.54e-3 |
| 16-QAM | 6 | 16004 | 2291 | 1.43e-1 | 1.44e-1 |
| 16-QAM | 10 | 16000 | 905 | 5.66e-2 | 6.09e-2 |
| 16-QAM | 14 | 16000 | 161 | 1.01e-2 | 1.00e-2 |
| 16-QAM | 18 | 16000 | 5 | 3.13e-4 | 1.68e-4 |


![Forced modulation simulation log](<img width="1848" height="607" alt="Screenshot 2026-12-14 005450" src="https://github.com/user-attachments/assets/4c8b2c37-4fc9-4191-a4f4-25bce8eea543" />
)

## FPGA Implementation

Post-implementation results from Vivado for `xc7a35tfgg484-1`.

### Resource Utilization

| Instance | Slice LUTs | Slice registers | DSP48E1 |
|---|---|---|---|
| **Total** | **2132 (10%)** | **825 (2%)** | **66 (73%)** |
| `u_rx` | 1667 | 499 | 66 |
| `u_tx` | 387 | 38 | 0 |
| `u_fifo` | 43 | 32 | 0 |
| `u_dec` | 18 | 0 | 0 |
| `u_ber` | 12 | 70 | 0 |
| `u_snap` | 5 | 139 | 0 |
| Reset synchronizers and top-level logic | 0 | 47 | 0 |

The receiver dominates the area: its correlator bank and energy computation use all of the DSP blocks. The design also uses 210 of 250 bonded I/Os, because chips and counters are exposed at the top level for observation.

![Vivado utilization report](<img width="1608" height="497" alt="Screenshot 2026-12-10 002530" src="https://github.com/user-attachments/assets/515d6f10-e7be-4a8c-bc29-520269be8ed6" />
)

### Power Estimate

| Component | Power |
|---|---|
| Total on-chip | 0.256 W |
| Dynamic | 0.185 W |
| Device static | 0.070 W |

This is a vectorless estimate that Vivado reports with **low** confidence. It should be treated as indicative only.

![Vivado power report](<img width="1178" height="552" alt="Screenshot 2026-12-10 002620" src="https://github.com/user-attachments/assets/5580ced4-9c5e-4e78-88f3-6bf7a67953fb" />
)

### Schematic and Device View

![Elaborated schematic](<img width="1550" height="534" alt="Screenshot 2026-12-10 000007" src="https://github.com/user-attachments/assets/45833bbe-be2a-42f1-99dc-e4193562c372" />
)

<p align="center"><img src="docs/images/vivado_device.png" alt="Implemented device view" width="420"></p>

## Getting Started

### Simulation (ModelSim / Questa)

Run from the repository root:

```sh
vlib work
vlog +incdir+rtl rtl/*.v tb/*.v

# Decision engine
vsim -c tb_decision_engine -do "run -all; quit -f"

# Full system
vsim -c tb_adaptive_system -do "run -all; quit -f"
```

Options for `tb_adaptive_system`, appended to the `vsim` command:

| Option | Effect |
|---|---|
| `+quick` | Shorter run with fewer symbols per point |
| `+half_b=<ns>` | Sets the half period of `clk_b` (default 3.5 ns) |
| `+dump` | Writes waveforms to `adaptive.vcd` |

The system testbench also writes `results_segments.csv` (one row per test point) and `results_frames.csv` (one row per symbol in Part A).

### Synthesis (Vivado)

1. Create a project for part `xc7a35tfgg484-1`.
2. Add all files in `rtl/` as design sources.
3. Set `adaptive_system_top` as the top module.
4. Run synthesis and implementation.

## Repository Structure

```
.
├── rtl/                         Synthesizable sources
│   ├── adaptive_system_top.v
│   ├── decision_engine.v
│   ├── adaptive_tx.v
│   ├── modulator.v
│   ├── mux_tx.v
│   ├── adaptive_rx.v
│   ├── demux_rx.v
│   ├── demodulator.v
│   ├── ber_counter.v
│   ├── async_fifo.v
│   ├── snapshot_cdc.v
│   ├── pulse_sync.v
│   ├── sync_2ff.v
│   ├── reset_sync.v
│   └── phase_table.vh
├── tb/                          Simulation only
│   ├── tb_adaptive_system.v
│   ├── tb_decision_engine.v
│   └── other_users.v
├── docs/images/                 Diagrams, reports and simulation logs
└── README.md
```

## Limitations and Future Work

**Modelling assumptions**

- The channel model is AWGN with multi-user interference. Fading, frequency offset and timing errors are not modelled.
- The receiver has ideal synchronization: symbol position and selected schemes are passed to it as sideband signals.
- SNR, speed and user count are inputs; the design does not estimate them.

**Adaptation policy**

- The thresholds are fixed design choices and are not optimized against a target BER.
- At equal Es/N0, BPSK has a much lower BER than non-coherent 8-FSK (see Part B), so selecting 8-FSK below 5 dB favors bits per symbol over error rate.
- The schemes are orthogonal and use the same number of chips, so CDM gives no noise advantage over FDM in an AWGN channel.

**Verification**

- The testbenches report results but do not check them automatically against expected values. Self-checking tests and functional coverage would be a natural extension.
- The high-speed SNR margin is exercised only in the decision engine testbench.
