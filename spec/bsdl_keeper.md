# BSDL KEEPER disable behavior

The BSDL emitters recognize the `KEEPER` disable result for a controlled output, including OUTPUT2 and BIDIR_OUT cells with a control descriptor. The `--tap-map` command emits `DISABLE_KEEPER` for `jtag_responder_if.configure_boundary_map()`. The `--sv` command includes the keeper driver in the generated resolved `bsdl_board` wrapper. Both options also work through the VHDL elaboration front end.

The keeper observes the most recent resolved 0 or 1 on its pad. It applies that value at weak strength while the boundary output is disabled under test drive. Stronger external drives can change the resolved value and establish a new held value. X and Z samples do not replace the remembered value. Before a known sample, the keeper drives Z. A tie between opposed weak drivers can resolve to X according to the simulator's digital strength rules.

With the TAP responder, connect `pad_sample` to the resolved net and connect `pad_weak` using the weak assignment shown in [the BSDL map integration](bsdl_tap_map.md). The keeper applies during EXTEST, CLAMP and other test modes that explicitly use boundary output drive. HIGHZ releases it. In the generated board wrapper, `extest` selects boundary output drive. An asserted TRST clears the remembered value and releases the keeper until a known sample is available again. The TAP responder also clears it on its bench reset.

[IEEE 1149.1 BSDL boundary-register definition](https://fiona.dmcs.pl/~cmaj/JTAG/JTAG_IEEE-Std-1149.1-2001.pdf#page=174)
