# INTEST and RUNBIST

The TAP responder provides two optional instructions for exercising core-side test stimulus. Define the instruction encodings and, for INTEST, configure the [boundary-cell layout](bsdl_tap_map.md) before starting the responder. Select codes that leave BYPASS, IDCODE, boundary instructions and custom DRs distinct.

## INTEST

Call `configure_intest(opcode, input_cells, step_ticks, hold_outputs, capture_cells)`. The input-cell queue has one entry per logical pad. A nonnegative index selects the boundary update cell that drives `core_input_value` for the corresponding core input. Use -1 for pad entries without a core input. Unmapped core input bits are held at zero in INTEST. Connect the core to `core_input_value` and use `intest_active` to select a test clock or clock-enable in the testbench.

Preload the boundary register before selecting INTEST. The instruction selects the same boundary width used by SAMPLE/PRELOAD and EXTEST. Each instruction selection or Update-DR arms a single `intest_step` pulse. The responder emits it on the configured rising TCK edge that stays in Run-Test/Idle. Extra idle edges do not step the same vector again. The next Capture-DR reads the corresponding functional core outputs. By default, pad-sourced cells capture their own update latch during INTEST. Supply a full `capture_cells` image if a combined input/output cell needs a different core-side capture source.

Pads are released in INTEST by default. With `hold_outputs` selected, the boundary latch drives the pins while core stimulus is applied and may change their values on each Update-DR.

## RUNBIST

Call `configure_runbist(opcode, duration, result_bits, pending, complete, hold_outputs, boundary_result, fixed_inputs)`. Specify a positive duration in Run-Test/Idle TCK edges and a result width. Provide determinate pending and completed result words, least significant word first. With `boundary_result` selected, the serial result image must match the boundary register width. The parallel output latch keeps its preloaded contents. The default output policy releases the pads. The optional hold policy drives those preloaded contents. The responder presents `fixed_inputs` at the core-side input while RUNBIST is selected.

The responder raises `bist_start` on the first execution edge and pulses `bist_step` once per qualifying idle clock. Stepping pauses outside Run-Test/Idle. Scans before completion return the pending image. On the falling edge of the final execution clock the responder latches the result and raises `bist_done`. Further idle cycles and DR scans preserve that result. Re-selecting the instruction starts a new run. For a connected self-test model, call `submit_bist_result()` before the falling edge of the final execution clock. Use `bist_step` and the configured fixed inputs to drive the model.

## Controller and passive monitor

Use `chain_program` or `jtag_chain_program_seq` with the full BSR width for INTEST or the configured result width for RUNBIST. Perform a PRELOAD scan before INTEST and before RUNBIST when using boundary-driven external outputs. Set `idle_cycles` to the appropriate initial dwell after IR selection. Optional `scan_idle_cycles` (`p_scan_idle_cycles` in UVM) selects the dwell after each DR update. A DR scan captures the result of the current vector and loads the next vector. Use `keep_ir` for additional scans under an already selected instruction. In mixed chains, use zero width for bypassed devices and allow the longest participating device dwell.

The passive decoder's `idle_clocks` counts rising TCK edges that stayed in Run-Test/Idle since the last Update-IR or Update-DR. `instruction_idle_clocks` accumulates those edges since the selected instruction was updated. Both counts refer to the instant of Capture-DR and are valid when `idle_clocks_known` is set. Use the passive chain configuration to associate data and instruction scans with the device widths and opcodes.

Runtime qualification is deferred.

[IEEE 1149.1-2001, INTEST and RUNBIST](https://eecs.wsu.edu/~ee434/dhkim/Tutorial/JTAG_STD1149_1.pdf#page=57)
