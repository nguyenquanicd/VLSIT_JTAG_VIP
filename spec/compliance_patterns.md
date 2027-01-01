# BSDL compliance pins

The BSDL readers decode `COMPLIANCE_PATTERNS` into an ordered port list and one or more acceptable bit patterns. Matching any pattern enables the TAP. X is a don't-care in the BSDL pattern. A required 0 or 1 rejects an observed X or Z. The leftmost bit corresponds to the first listed pin. Set compliance pins before driving a scan.

## TAP responder

Run the literal or GHDL-backed BSDL reader with `--tap-map`. Use the comments in the generated text to bind the compliance signals in the listed order. Set the `COMPLIANCE_PINS` interface parameter to the number of listed pins and insert the emitted `configure_compliance` call before `serve()`. For a two-pin list `(MODE, TEST_EN)`, connect the signals with `assign tap.compliance_sample = {mode, test_en};`.

While the pins are noncompliant, the responder ignores TCK, releases TDO through `tdo_oe` and gives the pads back to functional control. Losing compliance cancels a scan in progress. The responder re-enters Test-Logic-Reset before accepting subsequent clocks. Use the `compliance_active` signal to observe qualification. Configurations without patterns retain normal TAP behavior.

## Generated pad bank

The `--sv` emitter adds the `compliance_sample` input only for a BSDL with that attribute. Bind the packed inputs in the emitted order on the pad bank or its resolved board wrapper. While the pattern is invalid, the bank holds its scan logic in reset, releases TDO and disables boundary pad drive. Board pull and functional pad drivers remain active.

[IEEE 1149.1 compliance-enable syntax and bit order](https://www.pedestrian.com.cn/_downloads/9973f0efc154b6d1ae2c0f00a3e87377/JTAG.pdf#page=159)
