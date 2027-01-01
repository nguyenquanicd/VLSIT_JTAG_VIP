# JTAG block API

Arbitrary length IR/DR scans, raw TMS/TDI paths, capture, Pause and Run-Test/Idle dwell. Reference profile — IEEE 1149.1 TAP.

Create a jtag_seq and assign transaction = jtag_item::type_id::create("request") on that sequence. Set transaction.extended_mode to 1. Fill transaction.words and optional masks using push_back before starting on the active sequencer. Each entry is a 32-bit four-state value. Set the scalar options explicitly as needed. These options are independent of the original single-request fields.

Pack scans LSB first across 32-bit words. Raw mode consumes the masks queue as TMS. Responses pack TDO. Raw paths invalidate the remembered TAP position. A later managed scan resets the TAP.

Use [SVF replay](svf_replay.md) for a file-driven sequence of scans, TAP transitions, TCK dwell and masked TDO comparisons.

| Transaction field | Initial value |
|---|---|
| opt_ir | 0 |
| opt_bit_count | 32 |
| opt_raw_path | 0 |
| opt_pause_cycles | 0 |
| opt_idle_cycles | 0 |
| opt_force_reset | 0 |

Status 0 indicates task completion, 1 rejects an invalid option or length, 2 reports a bus or frame error, 3 reports busy or arbitration loss, and 4 reports reset or watchdog expiry. Inspect responses and words after the sequence finishes. A partial result following reset is invalid. Increase cfg.max_cycles for long transfers.

The initial single-role scope is extended below. This is an unqualified source extension. Pin samples are available through monitor.samples. They do not constitute a protocol decoder or compliance evidence.


## Updated scope

TAP peer, TRST, chain discovery and BSDL attribute extraction. Call reset_pin or discover_chain, then parse_chain on the responder. Run python tools/bsdl.py device.bsdl for common entity attributes, opcode patterns and boundary-register fields.

Use trusted matching VHDL packages for elaboration. Digital strength resolution does not model continuous voltages. See [responder usage](responder.md).


## Extended profile

[VHDL-backed attribute evaluation and boundary cell pad bank](extensions.md). The extended profile documents optional modes beyond the baseline above. Verification is deferred.


## BSDL-driven SystemVerilog boundary pad generation

See the [profile API and configuration](profiles.md). Runtime qualification is deferred.


## Elaborated BSDL to boundary logic with reset and disable policy

See the [advanced mode API and configuration](modes.md). Runtime qualification is deferred.


## BSDL pad generation with resolved board pulls

See the [combined mode API](combinations.md). Runtime qualification is deferred.


## Variable-length boundary and custom data registers

See the [peer and monitor API](peer_modes.md). Runtime qualification is deferred.


## Mixed TAP chains

See [full-width instructions, BSDL input and per-TAP capture](tap_chain.md).

## Paused and repeated scans

See [segmented scans and retained DR values](segmented.md).
