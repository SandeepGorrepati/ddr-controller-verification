# Educational DRAM command model

`tb/dram_model.sv` models a banked array at the command level. The existing controller accepts memory requests and has no command pins. The standalone model is driven by `tb/tb_dram_model.sv` and provides a starting point for a command-emitting controller.

| Command | Preconditions | State or output |
|---|---|---|
| ACT | Bank closed, tRP and tRC elapsed | Select row and set earliest column/precharge/next ACT cycles |
| PRE | Bank open, tRAS and tWR elapsed | Close the row and start tRP |
| RD | Bank open, tRCD elapsed | Return the word at the open row and specified column |
| WR | Bank open, tRCD elapsed | Update that word and restart tWR |
| REF | All banks closed and through tRP | Start an all-bank tRFC busy period and restart tREFI |
| NOP | Any bank state | Advance time |

The model accepts one command on each rising edge. An operation at the exact earliest cycle is legal. `violation` reports a specific error for that edge. A late REF that satisfies the bank and busy checks reports the missed deadline and refreshes the model so it can resume. Reset closes all rows and resets timing state. Stored data persists through refresh and reset, and read data is defined for previously written words.

```bash
mkdir -p build
iverilog -g2012 -s tb_dram_model -o build/dram tb/dram_model.sv tb/tb_dram_model.sv
vvp build/dram
verilator --lint-only -Wall --top-module dram_model tb/dram_model.sv
```

The directed test checks 70 commands and idle cycles, including timing violations and exact boundaries, independent bank state, row-specific data, refresh recovery, and reset. Removing the tRCD delay changes a rejected write into an accepted write, which the checker detects. The existing request-level regression remains the evidence for the controller RTL.

The model uses one rank, all-bank refresh, a small word array, cycle-count timing, and one-edge logical reads. It omits burst and bus turnaround timing, rank and bank-group rules, initialization, PHY behavior, and data decay. Use runs short enough that the 32-bit cycle counter and timing deadlines do not wrap.


Local validation on code commit `b545f81` used Icarus 11.0 and Verilator 5.055. The existing 2,200-cycle request oracle also passed.
