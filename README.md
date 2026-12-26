# Request/response memory-controller verification

![Memory regression](https://github.com/SandeepGorrepati/ddr-controller-verification/actions/workflows/regression.yml/badge.svg)
![RTL lint](https://github.com/SandeepGorrepati/ddr-controller-verification/actions/workflows/lint.yml/badge.svg)

A self-checking SystemVerilog environment for a 256x32 request/response memory. The repository keeps its historical name, but the implemented DUT is not a DDR4 controller or PHY. It has no DRAM banks, ACT/PRE commands, refresh, bursts, or DDR timing parameters. The modular environment is UVM-inspired, not an implementation of the UVM class library.

## DRAM command-level verification

The standalone [DRAM model](docs/DRAM_MODEL.md) exercises ACT, PRE, RD, WR, and refresh with bank state and cycle timing checks. The Icarus test passed 70 checks and rejected a tRCD checker mutant. The existing request-level controller uses the interface below.

## Scheduled DRAM and RISC-V simulation

[Scheduler](rtl/dram_scheduler.sv) · [Integration test](tb/tb_subsystem.sv) · [Passing run](https://github.com/SandeepGorrepati/ddr-controller-verification/actions/runs/51950097610)

The additional scheduler uses two open-page banks. Word address bits [4], [3:2]
and [1:0] select bank, row and column. The source holds a request until
RD or WR. Row hits reuse the open bank, conflicts precharge before activation.
The fixed timing matches the default model. A global wait counter conservatively
spaces commands, including four cycles from ACT to a column command.
At age 22 the scheduler drains banks and refreshes ahead of the 32-cycle limit.
This trades throughput for a simple refresh margin.

The simulation uses a pinned five-stage RV32I-subset core. The testbench pauses
the CPU between clock pulses, translates its memory accesses to serialized
full-word transfers and overrides the local read wire in simulation. It poisons
the two local RAM locations to expose unintended local reads. The adapter
accepts AW and W together and supports aligned words in a 128-byte window.
It does not implement a complete AXI interconnect or a synthesizable CPU bridge.

The [workflow](.github/workflows/regression.yml) contains the exact CPU revision,
program, Icarus commands and expected-failure gate. From the repository root
with that CPU checkout in cpu/ and build/ and proof/ present, run the
Scheduled DRAM and CPU simulation shell block. The test checks 192 transfers
against a separate word array, then two CPU stores and two loads across banks.
The program computes 42 + 43 = 85 in x10. The recorded run observed 166 ACT,
166 PRE and 90 REF commands. EARLY_COLUMN must cause model violation 3 (tRCD).
These are simulation results for this workload only.

## Contract

- Requests are accepted every cycle (`req_ready=1`). Addresses select words 0..255.
- Accepted writes update memory; they do not produce responses.
- Accepted reads produce a response one clock later and may arrive on consecutive cycles.
- A response observes memory before a write on that same completion edge (read-before-write semantics).
- Asynchronous active-high reset clears memory and cancels outstanding reads.
- There is no response backpressure, reordering, or multiple response IDs.

## Reproduce for free

Install Python 3 and Icarus Verilog, then run from the root:

```bash
python3 scripts/run_regression.py
python3 scripts/gen_stress.py
iverilog -g2012 -s tb_stress -o build/stress rtl/ddr_controller.sv tb/ddr_assertions.sv tb/tb_stress.sv
vvp build/stress
```

CI runs both flows and saves logs as artifacts. Compilation, simulator failures, checker errors, missing summaries, and timeouts fail the job.

## Verification evidence

| Environment | Result |
|---|---|
| Modular directed scoreboard | 15 passes, zero failures |
| Updated directed protocol checker | Eight reads/eight responses; 80 checked cycles, zero failures |
| Python cycle oracle | 2,200 traffic cycles; 1,329 read responses compared |

The stress flow covers pipelined reads, mixed reads/writes, repeated/boundary addresses, idle cycles, and reset during traffic. The independent Python model generates the response-valid/data expectation for every cycle; the SV test compares the real DUT against those vectors.

The protocol checker was corrected to support consecutive reads rather than flagging every new read while an earlier one remained pending. It now checks the exact registered latency, unknown request/data values, and missing/spurious responses. These are procedural assertions executed by Icarus; they are not concurrent SVA property declarations. Protocol counters reset with the DUT, so the final checker summary covers the last reset epoch; the stress test's response total spans the complete vector file.

The earlier committed log's 23 protocol checks are historical. They were never 23 scoreboard transactions. New protocol-check counts have a different definition and should not be compared as a coverage gain.

## Limits

The legacy modular generator/monitor/scoreboard demonstrates serialized directed verification. The separate oracle-based streaming test provides consecutive-read coverage; the legacy monitor is not claimed to be a general outstanding-transaction scoreboard. Manual coverage bins are scoped to their definitions. The scheduled model is separate from the legacy request-level DUT.

See [upgrade validation](proof/UPGRADE_VALIDATION.md).
