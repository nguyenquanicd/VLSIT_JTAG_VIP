# JTAG SVF replay in simulation

`tools/svf_compile.py` translates SVF into a bounded TMS/TDI/TDO clock plan. `jtag_if.replay_svf_plan` or `jtag_svf_plan_seq` runs that plan against the simulated TAP chain. The compiler validates the entire source before writing the plan. The BFM validates the clock records and clock budget before generating TCK. Each plan opens with five TMS-high clocks to synchronize the TAPs.

~~~
python tools/svf_compile.py fixture.svf fixture.plan --tck-hz 1000000
~~~

The active BFM's TCK is half the frequency of its reference clock. Use a 2 MHz reference for the 1 MHz example. `--tck-hz` tells the compiler the TCK frequency of the fixture and must satisfy every explicit `FREQUENCY ... HZ` ceiling in the source. `FREQUENCY;` clears the file's ceiling. The compiler does not change the fixture clock. `--max-tck` bounds the plan, including synchronization and state transitions, and defaults to one million.

| SVF command | Supported behavior |
| --- | --- |
| SIR, SDR | Instruction and data scans, LSB first, with optional masked TDO comparison. |
| HIR, HDR, TIR, TDR | Prepend and append physical chain bits, including optional TDO checks. Length zero clears the respective field. |
| ENDIR, ENDDR | Select IDLE or the corresponding Pause state after a scan. |
| STATE | Stable-state transitions with default paths or an explicit legal TAP path. |
| RUNTEST | Dwell for a positive number of TCK cycles, with optional run state and ENDSTATE. |
| FREQUENCY | Validate a maximum frequency against the configured reference. |

TDI, MASK and SMASK are remembered separately for each of the six scan, header and trailer commands. A new scan length requires a fresh TDI value and defaults omitted masks to all-care. SMASK positions marked don't-care drive zero. TDO expectations apply to the command that specifies them. Headers and trailers keep their configured TDO expectations until redefined. Commands may span multiple lines, end in semicolons and contain `!` or `//` line comments. Parallel I/O commands, direct TRST commands and RUNTEST time or SCK forms produce a compile error with the statement index.

~~~systemverilog
jtag_svf_plan_seq seq=new();
seq.command.p_path="fixture.plan";
seq.start(agent.sequencer);
$display("SVF status=%0d TCK=%0d TDO errors=%0d first=%0d",
         seq.command.status,seq.command.p_executed,seq.command.p_mismatches,
         seq.command.p_first_mismatch_tck);
~~~

Set the driver watchdog to more than twice the plan's TCK count, plus startup margin. A direct caller should initialize the driver pins with `idle()` and own them throughout replay. Status 0 is completion with all selected TDO samples matching, 1 is an invalid plan or bound, 2 means one or more TDO mismatches, and 4 means reset or driver timeout. Checked X and Z values count as mismatches. The first mismatch is a one-based TCK index including the initial reset clocks. The BFM continues through mismatches so the final TAP state remains as scripted. After a reset or driver timeout, use the inherited UVM completion status before consuming partial outputs.

The generated plan is a text file with signature `JTAG_CLOCK_PLAN_1` on the first line. Each record contains a repeat count, TMS bit, TDI bit and TDO expectation. Expectation 2 skips comparison. Runtime qualification remains NOT_RUN.

[Serial Vector Format Specification, Revision E](https://fiona.dmcs.pl/~rkielbik/nid/Serial_Vector_Format_%28SVF%29_Specification_Revision_E.pdf)
