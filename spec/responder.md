# JTAG responder

16-state TAP responder, TRST, BYPASS, IDCODE, IR/DR shifting and IDCODE chain parsing.

## Connection

Compile sim/jtag_vip.f with UVM. Use jtag_responder_if on the peer side and connect external pins by name. clk is the reference clock and rst_n is asynchronous active low. The jtag_responder component in jtag_vip_pkg is a separate active component. Do not attach another active driver to its outputs. For non-default interface parameters, call serve directly from the testbench instead of using the default-width component.

~~~systemverilog
// In the build phase of an environment that owns a virtual interface named bus
uvm_config_db #(virtual jtag_responder_if)::set(this,"peer","vif",bus);
peer = jtag_vip_pkg::jtag_responder::type_id::create("peer",this);
~~~

Declare peer as jtag_vip_pkg::jtag_responder. The enclosing test owns phase objections. In UVM, subscribe to peer.observed. In direct mode, fork bus.serve() once and consume bus.requests directly. Do not use both consumers concurrently.

## Response policy

Use jtag_responder_pkg::packet for exchanges. The fields data, mask and side are 32-bit queues. Transfer ownership after posting. The default next_reply policy consumes a preloaded bus.replies entry or returns an empty zero-delay packet. Set blocking_reply only when a policy is ready to supply packets before their deadline. Missing data reads as zero. A reset cancels the in-flight task. Legacy queue contents persist by default. Set flush_on_reset to discard stale policy entries.

IR and selected DR widths are 1–64. Request meta distinguishes IR from DR updates. parse_chain consumes a reset DR scan in wire order. Zero identifies a bypass cell.

## Limits

Use trusted matching VHDL packages for elaboration. Digital strength resolution does not model continuous voltages. See [extension API](extensions.md) for details. No qualification results.

## Companion API

Call reset_pin or discover_chain, then parse_chain on the responder. Run python tools/bsdl.py device.bsdl for common entity attributes, opcode patterns and boundary-register fields.

Use standalone interface tasks only with the corresponding driver quiescent, reset released and an external timeout. Do not run a second service loop on the same pins.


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


## Instruction-specific capture

Key by the active opcode for a custom DR capture. BYPASS and IDCODE keep their built-in behavior. Custom IR capture continues to consume the ordinary queue.

Call peer.post_key(key,response) or bus.post_key(key,response) before the selection point. Each key has its own FIFO. The call stores a packet copy. One matching selection consumes one entry. A keyed response does not create a reactive handshake. Configure blocking_reply only if the normal fallback packet can be provided in time.

### Reset and ownership

Each observation is a packet snapshot with a monotonically increasing ticket and the current reset epoch. The UVM post method copies its argument. Configure flush_on_reset before service to discard pending requests and queued responses at an asserted reset during service. This includes any keyed policies, AXI read replies, UART mirror or USB endpoint queues present in this interface. Configuration tables and mapped storage remain separate. The default retains queued traffic. Direct users can call discard_queued while service is quiescent. Runtime qualification remains deferred.


## Mixed TAP chains

See [full-width instructions, BSDL input and per-TAP capture](tap_chain.md).

## Paused and repeated scans

See [segmented scans and retained DR values](segmented.md).

## Mixed TAP profiles

See [IR profiles](ir_profiles.md) for masked IDCODE matching, ambiguous chain layouts and persistent Capture-IR signatures.

## Integrated boundary register

See [TAP pad control](tap_boundary.md) for SAMPLE/PRELOAD, EXTEST, HIGHZ and CLAMP with a shared update latch.
