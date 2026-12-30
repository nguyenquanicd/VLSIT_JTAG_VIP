# JTAG legacy single-request contract

TAP reset, Run-Test/Idle and 1–32 bit IR or DR scan LSB first. Single-request API excludes Chain discovery and boundary register semantics.

Drive pins (name and optional width) — tck tms tdi. Sense pins — tdo.
Request fields — data:32 ir len_m1:5. Default example — `len_m1=7; data=85;`.

Supply clk and active-low rst_n. The active driver begins on falling edges. One tick is one clk period. Configure serial timing through clk and the fields above. Use one clock period per CAN or USB bit and two per SPI or I2S bit. Connect split output enables to external pad logic. A low-drive request on an open-drain bus pulls the line low, otherwise release it. Bind passive observations to the corresponding interface pins externally.

The sequence retains the request object. Inspect its aborted flag and 32-bit result after completion. The result holds read samples for implemented read paths. Unsupported responses are outside this draft. The monitor publishes one sample per rising edge outside reset. Coverage samples the low bit of tck and tdo. The assertion in requirements.csv is a proposed check only.

No approved baseline. Specification intake, protocol and independent DUT research, trace planning, architecture review and qualification remain pending.

See [block transfers](block_api.md) for extended behavior.
