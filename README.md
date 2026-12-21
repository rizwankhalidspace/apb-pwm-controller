# Parameterized AMBA APB Multi-Channel PWM Controller

A synthesizable, lint-clean SystemVerilog **AMBA APB3/APB4 Multi-Channel PWM Controller** featuring period-boundary shadow registers, programmable rising-edge dead-time insertion for complementary gate drive, and a synchronized asynchronous hardware fault shutdown with Write-1-to-Clear (W1C) recovery.

---

## Architecture Overview

The peripheral is parameterized by `NUM_CHANNELS` (default `4`) and cleanly separates bus control, carrier generation, and gate-drive safety into three modules:

1. **`apb_pwm_top.sv` (Bus Interface & Channel Array):**
   * Implements a zero-wait-state AMBA APB slave (`PSEL`, `PENABLE`, `PREADY`, `PSLVERR`) with memory-mapped control, status, period, dead-time, and per-channel duty registers.
   * Synchronizes the external `fault_in` signal through a 2-flip-flop synchronizer into `PCLK` and latches a sticky W1C fault status flag.
   * Instantiates `NUM_CHANNELS` phase-locked PWM cores and dead-time stages via a SystemVerilog `generate` loop.
2. **`pwm_core.sv` (Carrier Counter & Shadow Registers):**
   * 16-bit free-running up-counter (`0` to `PERIOD`) with shadow registers (`period_shd`, `duty_shd`) updated strictly at period boundaries (`cnt >= period_shd`) to prevent mid-cycle output glitches.
   * Handles boundary conditions deterministically: `DUTY == 0` produces `0%` output with zero runt pulses, and `DUTY > PERIOD` produces `100%` continuous output.
   * Supports active-high (`POL = 0`) and active-low (`POL = 1`) output polarity.
3. **`deadtime_gen.sv` (Complementary Gate Drive & Fault Clamp):**
   * Generates non-overlapping complementary outputs (`pwm_h`, `pwm_l`) with a programmable rising-edge dead-time delay (`0–255` `PCLK` cycles) to prevent half-bridge shoot-through.
   * Forces both `pwm_h` and `pwm_l` low immediately upon a synchronized or active fault condition.

```text
                   +---------------------------------------------+
  AMBA APB Bus --->|                apb_pwm_top                  |
 (PCLK, PADDR,     |  - CSR Register File & Address Decoder      |
  PWDATA, PRDATA)  |  - 2-FF Fault Synchronizer + W1C Latch      |
                   +------+-------------------------------+------+

                          | Shared Period / Dead-Time     | Fault Kill
                          v                               v
                   +--------------+               +--------------+

                   |   pwm_core   |--- pwm_raw -->| deadtime_gen |---> pwm_h[N-1:0]
                   | (x NUM_CH)   |               |   (x NUM_CH) |---> pwm_l[N-1:0]
                   +--------------+               +--------------+
```

---

## Memory-Mapped Register Table (`NUM_CHANNELS = 4`)

| Offset | Name | Access | Reset | Bit Fields & Description |
| :--- | :--- | :--- | :--- | :--- |
| **`0x00`** | **`CTRL`** | R/W | `0x00` | `[3:0] CH_EN`: Per-channel enable (`1` = active)<br>` POL`: Polarity (`0` = Active-High, `1` = Active-Low)<br>` COMP_EN`: Complementary + dead-time mode enable |
| **`0x04`** | **`PERIOD`** | R/W | `0x0000` | `[15:0] PERIOD`: Shared PWM period in `PCLK` cycles (`0` to `65535`) |
| **`0x08`** | **`DEADTIME`** | R/W | `0x00` | `[7:0] DT_CYCLES`: Shared rising-edge dead-time delay in `PCLK` cycles |
| **`0x0C`** | **`STATUS`** | R / W1C | `0x00` | `[3:0] CH_RUNNING`: Read-only channel active flags<br>` FAULT_FLAG`: Sticky fault latch (Write `1` to clear once `fault_in` drops) |
| **`0x10`** | **`DUTY_0`** | R/W | `0x0000` | `[15:0] DUTY`: Channel 0 compare threshold (`0x10 + 4*ch` for `ch = 0..3`) |
| **`0x14`** | **`DUTY_1`** | R/W | `0x0000` | `[15:0] DUTY`: Channel 1 compare threshold |
| **`0x18`** | **`DUTY_2`** | R/W | `0x0000` | `[15:0] DUTY`: Channel 2 compare threshold |
| **`0x1C`** | **`DUTY_3`** | R/W | `0x0000` | `[15:0] DUTY`: Channel 3 compare threshold |

---

## Repository Structure

```text
apb_pwm_controller/
├── rtl/
│   ├── apb_pwm_top.sv      # Parameterized APB slave top-level & generate array
│   ├── pwm_core.sv         # 16-bit counter, shadow registers, comparator
│   └── deadtime_gen.sv     # Complementary outputs, dead-time & fault override
├── tb/
│   └── tb_apb_pwm.sv       # Self-checking SystemVerilog testbench (5 test suites)
├── sw/
│   └── apb_pwm.h           # Bare-metal C memory-mapped driver header
├── sim/
│   ├── sim.bat             # Verilator -Wall lint + Icarus Verilog simulation script
│   ├── synth.bat           # Yosys Xilinx FPGA synthesis & zero-latch check
│   └── Makefile            # Linux/WSL Verilator + GTKWave build targets
└── README.md
```

---

## Verification & Synthesis

* **Static Linting (`Verilator 5.055 --lint-only -Wall`):** Passes with **0 errors and 0 warnings**.
* **Self-Checking Simulation (`tb_apb_pwm.sv`):**
  1. **4-Channel Complementary PWM + Dead-Time:** Verifies staggered duty cycles (`20%`, `40%`, `60%`, `80%`), register readback, and continuous zero-overlap shoot-through assertions (`!(pwm_h & pwm_l)`).
  2. **Hardware Fault Trip & W1C Recovery:** Verifies immediate gate shutdown on `fault_in`, sticky flag persistence after fault release, and clean recovery on W1C clear.
  3. **0% & 100% Duty Edge Cases:** Verifies zero runt pulses at `DUTY = 0` and continuous high output at `DUTY > PERIOD`.
  4. **Glitch-Free Shadow Update:** Confirms mid-cycle duty writes defer until the next period boundary.
  5. **Polarity Inversion:** Verifies active-low output inversion (`CTRL.POL = 1`).
* **FPGA Synthesis (`Yosys synth_xilinx`):** Synthesizes cleanly to Xilinx FPGA primitives (LUTs, FDCE/FDRE flip-flops, CARRY4 chains) with `check -assert` passing and **zero inferred latches**.

![Multi-Channel PWM Waveform](docs/waveform.png)

### Running Locally (Windows OSS CAD Suite)
```cmd
cd sim
sim.bat
synth.bat
```
