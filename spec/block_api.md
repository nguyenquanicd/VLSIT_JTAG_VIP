# JTAG block API

Arbitrary length IR/DR scans, raw TMS/TDI paths, capture, Pause and Run-Test/Idle dwell. Reference profile — IEEE 1149.1 TAP.

Create a jtag_seq and assign transaction = jtag_item::type_id::create("request") on that sequence. Set transaction.extended_mode to 1. Fill transaction.words and optional masks using push_back before starting on the active sequencer. Each entry is a 32-bit four-state value. Set the scalar options explicitly as needed. These options are independent of the original single-request fields.

Pack scans LSB first across 32-bit words. Raw mode consumes the masks queue as TMS. Responses pack TDO. Raw paths invalidate the remembered TAP position. A later managed scan resets the TAP.

| Transaction field | Initial value |
|---|---|
| opt_ir | 0 |
| opt_bit_count | 32 |
| opt_raw_path | 0 |
| opt_pause_cycles | 0 |
| opt_idle_cycles | 0 |
| opt_force_reset | 0 |

Status 0 indicates task completion, 1 rejects an invalid option or length, 2 reports a bus or frame error, 3 reports busy or arbitration loss, and 4 reports reset or watchdog expiry. Inspect responses and words after the sequence finishes. A partial result following reset is invalid. Increase cfg.max_cycles for long transfers.

Deferred scope — No BSDL parser, TRST pin or chain discovery. This is an unqualified source extension. Pin samples are available through monitor.samples. They do not constitute a protocol decoder or compliance evidence.
