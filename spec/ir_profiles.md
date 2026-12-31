# Resolving a mixed chain with device profiles

The resolve_ir_profiles task consumes existing devices and ir_capture queues in TDO-first order. It emits no TAP clocks. The UVM sequence still passes through driver reset and watchdog handling. Use a complete [inventory](inventory.md). An ambiguous measurement has p_status 7 and completion ERROR. The example accepts that pair and rejects aborted commands.

## Catalog

Provide all candidate profiles including BYPASS-only parts. A row can match multiple TAPs. A unique result depends on the completeness of this list.

* id_value and id_mask contain one 32-bit entry per row. A set mask bit requires equality. Always compare bit zero. Use value zero for reset BYPASS. To ignore the IDCODE version nibble use 0FFFFFFF hex as the mask.
* lengths gives each IR width. Concatenate patterns in row order, lowest bit first. Begin every pattern with 1 then 0. X ignores a position, Z is invalid in the catalog. Reverse MSB-first BSDL strings before supplying them.
* Leave hints empty or specify one width per device. Zero leaves a position open. Carry over known inventory hints.

The resolver records transitions from reachable boundaries. A backward pass keeps only transitions on complete paths ending at the measured IR length. The candidate_taps and candidate_rows queues contain paired zero-based indices in reverse TAP order. Each pair occurs on at least one complete path. Mixing candidates across paths can produce an invalid layout. Supply another hint and run the resolver again without repeating the scan.

| Status | Meaning |
|---|---|
| 0 | Unique width vector with a definite match at every TAP. Equivalent profile aliases are allowed |
| 1 | Invalid input geometry, ID or catalog |
| 2 | Unknown device ID or insufficient known capture bits to establish the unique layout |
| 6 | No complete layout fits |
| 7 | Multiple possible width vectors, including alternatives sustained by X or Z samples |

Only status zero publishes widths. A known mismatch eliminates the row. Unknown capture bits in required positions keep it possible. Constrain large catalogs using ID masks and known widths.

## Example

The example supplies two candidate widths for the same masked ID and a five-bit reset BYPASS device. Replace these illustrative values and bounds with the board inventory. The initial scan resets the TAPs and changes their instructions.

~~~systemverilog
  import jtag_vip_pkg::*;
  task automatic identify(jtag_agent agent);
    jtag_inventory_chain_seq scan=new();
    jtag_resolve_ir_profiles_seq s=new();
    scan.command.p_max_devices=8;
    scan.command.p_max_ir_bits=128;
    scan.start(agent.sequencer);
    if(scan.command.aborted) return;
    if(!(scan.command.completion==jtag_item::OK && scan.command.p_status==0) &&
       !(scan.command.completion==jtag_item::ERROR && scan.command.p_status==7)) return;
    s.command.p_devices=scan.command.p_devices;
    s.command.p_ir_capture=scan.command.p_ir_capture;
    s.command.p_id_value='{32'h01234001,32'h01234001,0};
    s.command.p_id_mask='{32'h0fffffff,32'h0fffffff,32'hffffffff};
    s.command.p_lengths='{4,6,5};
    s.command.p_patterns='{1,0,1,0, 1,0,0,0,1'bx,1'bx, 1,0,1'bx,1'bx,1'bx};
    s.start(agent.sequencer);
    if(s.command.completion==jtag_item::OK && s.command.p_status==0)
      foreach(s.command.p_widths[i]) $display("TAP %0d width %0d",i,s.command.p_widths[i]);
  endtask
~~~

## Responder

Set ir_bits and call set_ir_signature with the exact TDO-first four-state sample vector while idle. Check the returned bit. Invalid vectors leave the prior value intact. An empty queue restores the default upper zeros. The two mandatory low bits remain 1 then 0. X and Z in a responder signature are actual samples. The signature persists across TAP reset. When custom_capture is enabled the queued reply takes precedence. This lets discovery use a constant IR signature without consuming DR replies.

Functional qualification remains pending.
