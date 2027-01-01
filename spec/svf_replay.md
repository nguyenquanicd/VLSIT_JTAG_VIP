# JTAG SVF replay in simulation

`tools/svf_compile.py` translates SVF into a bounded clock and optional reset-pin plan. `jtag_if.replay_svf_plan` or `jtag_svf_plan_seq` runs that plan against the simulated TAP chain. The compiler validates the entire source before writing the plan. The BFM validates the records before driving the pins. Each compiled plan opens with five TMS-high clocks to synchronize the TAPs.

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
| RUNTEST | Dwell for a TCK count, a minimum time, or both, with optional maximum time and stable TAP states. |
| FREQUENCY | Validate a maximum frequency against the configured reference. |
| TRST | Assert, deassert or release the optional reset pin, or declare it absent before TAP commands. |
| PIOMAP, PIO | Bind parallel vector columns to fixture nets and apply drive and comparison operations alongside scans. |

TDI, MASK and SMASK are remembered separately for each of the six scan, header and trailer commands. A new scan length requires a fresh TDI value and defaults omitted masks to all-care. SMASK positions marked don't-care drive zero. TDO expectations apply to the command that specifies them. Headers and trailers keep their configured TDO expectations until redefined. Commands may span multiple lines, end in semicolons and contain `!` or `//` line comments. The RUNTEST SCK form produces a compile error with the statement index.

## Timed RUNTEST

```svf
RUNTEST IDLE 10 TCK 15.1E-6 SEC MAXIMUM 20E-6 SEC ENDSTATE DRPAUSE;
RUNTEST DRPAUSE 2E-6 SEC ENDSTATE IDLE;
```

With `--tck-hz 1000000`, the first command holds IDLE for 16 TCK periods and then moves to DRPAUSE. The second holds DRPAUSE for two periods before returning to IDLE. Timed commands require the fixture rate. Minimum time rounds up to a whole period and always produces at least one pulse. Maximum time rounds down and can shorten the requested count at the fixture rate. An active `FREQUENCY` ceiling that cannot accommodate the requested count within the maximum causes a compile error. A time window with no eligible whole-period dwell also causes a compile error.

The maximum applies to the clock records emitted for the command's dwell. When the TAP is already in the requested run state, the compiler reports that bench timing may include time spent there before the command. Use the configured clock rate throughout the replay to preserve the compiled dwell times.

[Serial Vector Format Specification, Revision E, RUNTEST command](https://roos.com/roos/documentation.nsf/0c32be87a150d6a988256915007beaf9/92102f712ce51df48825783800832332/%24FILE/SerialVectorFormat_SVF_Spec_RevE.pdf#page=15)

## Optional TAP reset

`TRST ON` drives `trst_n` low and resets the compiler's TAP state. `TRST OFF` drives high. `TRST Z` disables the VIP pin drive. Attach a pull-up to the resolved `trst_n` net on fixtures that continue clocking the TAP after `Z`, so the TAP and passive monitor both see a known deasserted level. Use `TRST ABSENT` before the first TAP operation for a fixture without the pin. An absent declaration forbids subsequent TRST commands.

Every physical TRST operation waits one reference clock cycle without pulsing TCK. With TRST asserted, TCK records may only hold the TAP in Reset. A successful replay leaves the pin in the last commanded mode. Initialize the pins with `idle()` before beginning a new independent plan when the previous one ended with reset asserted or left the pin floating.

[Serial Vector Format Specification, Revision E, TRST command](https://roos.com/roos/documentation.nsf/0c32be87a150d6a988256915007beaf9/92102f712ce51df48825783800832332/%24FILE/SerialVectorFormat_SVF_Spec_RevE.pdf#page=24)

## Parallel I/O

Bind each name used by `PIOMAP` to one of the 32 resolved `jtag_if.svf_pins` slots. For example, run `python tools/svf_compile.py fixture.svf fixture.plan --pio-pin MODE=0 --pio-pin READY=1 --pio-pin AUX=2` for this fixture.

~~~svf
PIOMAP (IN MODE OUT READY INOUT AUX);
PIO (HUZ);
SIR 4 TDI (2);
PIO (LDU);
~~~

The direction is relative to the target. The first vector drives MODE high, expects READY high and releases AUX. The second drives MODE low and checks READY low and AUX high. Connect the target input to `svf_pins[0]`, drive `svf_pins[1]` from the target's READY output and connect its bidirectional AUX pad to `svf_pins[2]`. Numeric PIOMAP columns may be listed in any order and must cover every position from 1 through the vector width. Numeric mappings admit all vector symbols.

`H` and `L` drive 1 and 0. `Z` releases drive without a comparison. `U`, `D` and `X` release drive and compare the resolved net to 1, 0 and X respectively. The VIP applies the vector on a reference falling edge and samples on the next rising edge without pulsing TCK. Drive levels persist between vectors and after successful replay until another vector or `idle()` changes them.

Use `replay_svf_plan_with_pio` or `jtag_svf_plan_seq` to obtain the number of executed PIO vectors, the total number of mismatched pin comparisons and the one-based index of the first failing PIO vector. These counters are independent of the TCK and TDO counters.

[Serial Vector Format Specification, Revision E, PIO and PIOMAP](https://paperzz.com/doc/7221298/svf---serial-vector-format-specification-jtag)

## Replay interface

~~~systemverilog
jtag_svf_plan_seq seq=new();
seq.command.p_path="fixture.plan";
seq.start(agent.sequencer);
$display("SVF status=%0d TCK=%0d TDO errors=%0d first=%0d",
         seq.command.status,seq.command.p_executed,seq.command.p_mismatches,
         seq.command.p_first_mismatch_tck);
~~~

Set the driver watchdog to more than twice the plan's TCK count plus one reference cycle per physical TRST operation and PIO vector, with startup margin. A direct caller should initialize the driver pins with `idle()` and own them throughout replay. Status 0 indicates all comparisons matched, 1 indicates an invalid plan or bound, 2 indicates at least one TDO mismatch, 3 indicates PIO mismatches only, and 4 indicates reset or driver timeout. A TDO comparison to 0 or 1 treats X and Z as mismatches. The first TDO mismatch is a one-based TCK index including the initial reset clocks. The BFM continues through mismatches. After a reset or driver timeout, use the inherited UVM completion status before consuming partial outputs.

Clock-only plans, including those with `TRST ABSENT`, use signature `JTAG_CLOCK_PLAN_1`. Plans with physical TRST operations use `JTAG_CLOCK_PLAN_2` and plans with PIO use `JTAG_CLOCK_PLAN_3`. All three versions encode clock records as a positive repeat count, TMS bit, TDI bit and TDO expectation. Expectation 2 skips comparison. Versions 2 and 3 accept records `0 mode 0 0`, where mode 0 asserts TRST, mode 1 deasserts it and mode 2 releases the drive. Version 3 accepts PIO records with first field 4294967295, followed by the drive-enable mask, the high-level mask and a combined detection field. The low 32 bits of the detection field enable comparisons and the high 32 bits select X comparisons. Fields are unsigned decimal integers. The TCK limit independently bounds the numbers of TRST and PIO records. Runtime qualification remains NOT_RUN.

[Serial Vector Format Specification, Revision E](https://fiona.dmcs.pl/~rkielbik/nid/Serial_Vector_Format_%28SVF%29_Specification_Revision_E.pdf)
