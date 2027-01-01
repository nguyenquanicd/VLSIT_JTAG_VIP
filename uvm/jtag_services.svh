// SPDX-License-Identifier: Apache-2.0
// Commands execute in the active driver under its reset and timeout policy.
virtual class jtag_service_item extends jtag_item;
  function new(string name="jtag_service_item");
    super.new(name);
    extended_mode=1;
  endfunction
  pure virtual task execute(virtual jtag_if bus);
endclass

class jtag_service_seq #(type CMD=jtag_item) extends uvm_sequence #(jtag_item);
  typedef jtag_service_seq #(CMD) self_t;
  `uvm_object_param_utils(self_t)
  CMD command;
  function new(string name="jtag_service_seq");
    super.new(name);
    command=CMD::type_id::create("command");
  endfunction
  virtual task body();
    if(command==null) `uvm_fatal("SERVICE","Missing command")
    start_item(command);
    finish_item(command);
  endtask
endclass

class jtag_svf_plan_cmd extends jtag_service_item;
  string p_path;
  int unsigned p_max_tck=1_000_000;
  int unsigned p_executed,p_mismatches,p_first_mismatch_tck;
  int unsigned p_pio_vectors,p_first_mismatch_vector;
  longint unsigned p_pio_mismatches;
  int unsigned p_sck_pulses;
  `uvm_object_utils_begin(jtag_svf_plan_cmd)
    `uvm_field_string(p_path,UVM_DEFAULT)
    `uvm_field_int(p_max_tck,UVM_DEFAULT)
    `uvm_field_int(p_executed,UVM_DEFAULT)
    `uvm_field_int(p_mismatches,UVM_DEFAULT)
    `uvm_field_int(p_first_mismatch_tck,UVM_DEFAULT)
    `uvm_field_int(p_pio_vectors,UVM_DEFAULT)
    `uvm_field_int(p_pio_mismatches,UVM_DEFAULT)
    `uvm_field_int(p_first_mismatch_vector,UVM_DEFAULT)
    `uvm_field_int(p_sck_pulses,UVM_DEFAULT)
  `uvm_object_utils_end
  function new(string name="jtag_svf_plan_cmd"); super.new(name); endfunction
  virtual task execute(virtual jtag_if bus);
    bus.replay_svf_plan_full(p_path,p_max_tck,p_executed,p_mismatches,p_first_mismatch_tck,
                            p_pio_vectors,p_pio_mismatches,p_first_mismatch_vector,p_sck_pulses,status);
  endtask
endclass
typedef jtag_service_seq #(jtag_svf_plan_cmd) jtag_svf_plan_seq;

class jtag_discover_chain_cmd extends jtag_service_item;
  `uvm_object_utils(jtag_discover_chain_cmd)
  int unsigned p_max_devices; // input
  bit p_stream[$]; // output
  function new(string name="jtag_discover_chain_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    jtag_discover_chain_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_max_devices=src.p_max_devices;
    p_stream=src.p_stream;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_discover_chain_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_max_devices!==other.p_max_devices) return 0;
    if(p_stream!==other.p_stream) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual jtag_if bus);
    if(!p_max_devices || p_max_devices>65535) begin status=1; return; end
    bus.discover_chain(p_max_devices,
      p_stream);
  endtask
endclass
typedef jtag_service_seq #(jtag_discover_chain_cmd) jtag_discover_chain_seq;

class jtag_reset_pin_cmd extends jtag_service_item;
  `uvm_object_utils(jtag_reset_pin_cmd)
  int unsigned p_cycles=2; // input
  function new(string name="jtag_reset_pin_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    jtag_reset_pin_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_cycles=src.p_cycles;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_reset_pin_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_cycles!==other.p_cycles) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual jtag_if bus);
    if(!p_cycles) begin status=1; return; end
    bus.reset_pin(p_cycles);
  endtask
endclass
typedef jtag_service_seq #(jtag_reset_pin_cmd) jtag_reset_pin_seq;

// Keep a dependent series on one sequencer. Results are independent copies.
class jtag_chain_seq extends uvm_sequence #(jtag_item);
  `uvm_object_utils(jtag_chain_seq)
  jtag_item requests[$],results[$];
  bit stop_on_error=1;
  int first_error;
  function new(string name="jtag_chain_seq");
    super.new(name);
  endfunction
  virtual function void prepare_step(int unsigned index_in_chain,jtag_item q);
  endfunction
  virtual task body();
    jtag_item q;
    first_error=-1;
    results.delete();
    foreach(requests[i]) if(requests[i]==null) `uvm_fatal("CHAIN","Null request")
    if(!requests.size()) return;
    lock();
    foreach(requests[i]) begin
      if(!$cast(q,requests[i].clone()) || q==null)
        `uvm_fatal("CHAIN","Clone failed")
      prepare_step(i,q);
      start_item(q);
      finish_item(q);
      results.push_back(q);
      if(q.completion!=jtag_item::OK) begin
        if(first_error<0) first_error=i;
        if(stop_on_error || q.aborted) break;
      end
    end
    unlock();
  endtask
endclass

class jtag_scan_chain_cmd extends jtag_service_item;
  `uvm_object_utils(jtag_scan_chain_cmd)
  int unsigned p_ir_widths[$]; // input
  int unsigned p_dr_widths[$]; // input
  bit p_instructions[$]; // input
  bit p_payload[$]; // input
  int unsigned p_pause_cycles; // input
  int unsigned p_idle_cycles; // input
  bit p_force_reset; // input
  logic p_ir_capture[$]; // output
  logic p_dr_capture[$]; // output
  int unsigned p_status; // output
  function new(string name="jtag_scan_chain_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    jtag_scan_chain_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_ir_widths=src.p_ir_widths;
    p_dr_widths=src.p_dr_widths;
    p_instructions=src.p_instructions;
    p_payload=src.p_payload;
    p_pause_cycles=src.p_pause_cycles;
    p_idle_cycles=src.p_idle_cycles;
    p_force_reset=src.p_force_reset;
    p_ir_capture=src.p_ir_capture;
    p_dr_capture=src.p_dr_capture;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_scan_chain_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_ir_widths!==other.p_ir_widths) return 0;
    if(p_dr_widths!==other.p_dr_widths) return 0;
    if(p_instructions!==other.p_instructions) return 0;
    if(p_payload!==other.p_payload) return 0;
    if(p_pause_cycles!==other.p_pause_cycles) return 0;
    if(p_idle_cycles!==other.p_idle_cycles) return 0;
    if(p_force_reset!==other.p_force_reset) return 0;
    if(p_ir_capture!==other.p_ir_capture) return 0;
    if(p_dr_capture!==other.p_dr_capture) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual jtag_if bus);
    bus.scan_chain(p_ir_widths,
      p_dr_widths,
      p_instructions,
      p_payload,
      p_pause_cycles,
      p_idle_cycles,
      p_force_reset,
      p_ir_capture,
      p_dr_capture,
      p_status);
    status=p_status;
  endtask
endclass
typedef jtag_service_seq #(jtag_scan_chain_cmd) jtag_scan_chain_seq;

class jtag_chain_program_cmd extends jtag_service_item;
  `uvm_object_utils(jtag_chain_program_cmd)
  int unsigned p_ir_widths[$]; // input
  int unsigned p_dr_widths[$]; // input
  bit p_instructions[$]; // input
  bit p_payload[$]; // input
  int unsigned p_scans; // input
  bit p_keep_ir; // input
  int unsigned p_ir_stops[$]; // input
  int unsigned p_ir_holds[$]; // input
  int unsigned p_dr_stops[$]; // input
  int unsigned p_dr_holds[$]; // input
  int unsigned p_final_pause; // input
  int unsigned p_idle_cycles; // input
  int unsigned p_scan_idle_cycles[$]; // optional per-DR dwell
  bit p_force_reset; // input
  logic p_ir_capture[$]; // output
  logic p_dr_capture[$]; // output
  int unsigned p_status; // output
  function new(string name="jtag_chain_program_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    jtag_chain_program_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_ir_widths=src.p_ir_widths;
    p_dr_widths=src.p_dr_widths;
    p_instructions=src.p_instructions;
    p_payload=src.p_payload;
    p_scans=src.p_scans;
    p_keep_ir=src.p_keep_ir;
    p_ir_stops=src.p_ir_stops;
    p_ir_holds=src.p_ir_holds;
    p_dr_stops=src.p_dr_stops;
    p_dr_holds=src.p_dr_holds;
    p_final_pause=src.p_final_pause;
    p_idle_cycles=src.p_idle_cycles;
    p_scan_idle_cycles=src.p_scan_idle_cycles;
    p_force_reset=src.p_force_reset;
    p_ir_capture=src.p_ir_capture;
    p_dr_capture=src.p_dr_capture;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_chain_program_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_ir_widths!==other.p_ir_widths) return 0;
    if(p_dr_widths!==other.p_dr_widths) return 0;
    if(p_instructions!==other.p_instructions) return 0;
    if(p_payload!==other.p_payload) return 0;
    if(p_scans!==other.p_scans) return 0;
    if(p_keep_ir!==other.p_keep_ir) return 0;
    if(p_ir_stops!==other.p_ir_stops) return 0;
    if(p_ir_holds!==other.p_ir_holds) return 0;
    if(p_dr_stops!==other.p_dr_stops) return 0;
    if(p_dr_holds!==other.p_dr_holds) return 0;
    if(p_final_pause!==other.p_final_pause) return 0;
    if(p_idle_cycles!==other.p_idle_cycles || p_scan_idle_cycles!==other.p_scan_idle_cycles) return 0;
    if(p_force_reset!==other.p_force_reset) return 0;
    if(p_ir_capture!==other.p_ir_capture) return 0;
    if(p_dr_capture!==other.p_dr_capture) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual jtag_if bus);
    bus.chain_program(p_ir_widths,
      p_dr_widths,
      p_instructions,
      p_payload,
      p_scans,
      p_keep_ir,
      p_ir_stops,
      p_ir_holds,
      p_dr_stops,
      p_dr_holds,
      p_final_pause,
      p_idle_cycles,
      p_force_reset,
      p_ir_capture,
      p_dr_capture,
      p_status,
      p_scan_idle_cycles);
    status=p_status;
  endtask
endclass
typedef jtag_service_seq #(jtag_chain_program_cmd) jtag_chain_program_seq;


class jtag_inventory_chain_cmd extends jtag_service_item;
  `uvm_object_utils(jtag_inventory_chain_cmd)
  int unsigned p_max_devices; // input
  int unsigned p_max_ir_bits; // input
  int unsigned p_expected_widths[$]; // input
  logic p_reset_capture[$]; // output
  logic p_ir_capture[$]; // output
  logic p_bypass_capture[$]; // output
  logic [31:0] p_devices[$]; // output
  int unsigned p_widths[$]; // output
  int unsigned p_reset_length; // output
  int unsigned p_ir_length; // output
  int unsigned p_bypass_length; // output
  int unsigned p_status; // output
  function new(string name="jtag_inventory_chain_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    jtag_inventory_chain_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_max_devices=src.p_max_devices;
    p_max_ir_bits=src.p_max_ir_bits;
    p_expected_widths=src.p_expected_widths;
    p_reset_capture=src.p_reset_capture;
    p_ir_capture=src.p_ir_capture;
    p_bypass_capture=src.p_bypass_capture;
    p_devices=src.p_devices;
    p_widths=src.p_widths;
    p_reset_length=src.p_reset_length;
    p_ir_length=src.p_ir_length;
    p_bypass_length=src.p_bypass_length;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_inventory_chain_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_max_devices!==other.p_max_devices) return 0;
    if(p_max_ir_bits!==other.p_max_ir_bits) return 0;
    if(p_expected_widths!==other.p_expected_widths) return 0;
    if(p_reset_capture!==other.p_reset_capture) return 0;
    if(p_ir_capture!==other.p_ir_capture) return 0;
    if(p_bypass_capture!==other.p_bypass_capture) return 0;
    if(p_devices!==other.p_devices) return 0;
    if(p_widths!==other.p_widths) return 0;
    if(p_reset_length!==other.p_reset_length) return 0;
    if(p_ir_length!==other.p_ir_length) return 0;
    if(p_bypass_length!==other.p_bypass_length) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual jtag_if bus);
    bus.inventory_chain(p_max_devices,
      p_max_ir_bits,
      p_expected_widths,
      p_reset_capture,
      p_ir_capture,
      p_bypass_capture,
      p_devices,
      p_widths,
      p_reset_length,
      p_ir_length,
      p_bypass_length,
      p_status);
    status=p_status;
  endtask
endclass
typedef jtag_service_seq #(jtag_inventory_chain_cmd) jtag_inventory_chain_seq;


class jtag_resolve_ir_profiles_cmd extends jtag_service_item;
  `uvm_object_utils(jtag_resolve_ir_profiles_cmd)
  logic [31:0] p_devices[$]; // input
  logic p_ir_capture[$]; // input
  int unsigned p_hints[$]; // input
  logic [31:0] p_id_value[$]; // input
  logic [31:0] p_id_mask[$]; // input
  int unsigned p_lengths[$]; // input
  logic p_patterns[$]; // input
  int unsigned p_widths[$]; // output
  int unsigned p_candidate_taps[$]; // output
  int unsigned p_candidate_rows[$]; // output
  int unsigned p_status; // output
  function new(string name="jtag_resolve_ir_profiles_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    jtag_resolve_ir_profiles_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_devices=src.p_devices;
    p_ir_capture=src.p_ir_capture;
    p_hints=src.p_hints;
    p_id_value=src.p_id_value;
    p_id_mask=src.p_id_mask;
    p_lengths=src.p_lengths;
    p_patterns=src.p_patterns;
    p_widths=src.p_widths;
    p_candidate_taps=src.p_candidate_taps;
    p_candidate_rows=src.p_candidate_rows;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_resolve_ir_profiles_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_devices!==other.p_devices) return 0;
    if(p_ir_capture!==other.p_ir_capture) return 0;
    if(p_hints!==other.p_hints) return 0;
    if(p_id_value!==other.p_id_value) return 0;
    if(p_id_mask!==other.p_id_mask) return 0;
    if(p_lengths!==other.p_lengths) return 0;
    if(p_patterns!==other.p_patterns) return 0;
    if(p_widths!==other.p_widths) return 0;
    if(p_candidate_taps!==other.p_candidate_taps) return 0;
    if(p_candidate_rows!==other.p_candidate_rows) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual jtag_if bus);
    bus.resolve_ir_profiles(p_devices,
      p_ir_capture,
      p_hints,
      p_id_value,
      p_id_mask,
      p_lengths,
      p_patterns,
      p_widths,
      p_candidate_taps,
      p_candidate_rows,
      p_status);
    status=p_status;
  endtask
endclass
typedef jtag_service_seq #(jtag_resolve_ir_profiles_cmd) jtag_resolve_ir_profiles_seq;


class jtag_boundary_vectors_cmd extends jtag_service_item;
  `uvm_object_utils(jtag_boundary_vectors_cmd)
  int unsigned p_ir_widths[$]; // input
  int unsigned p_pad_counts[$]; // input
  bit p_parked[$]; // input
  bit p_sample_ir[$]; // input
  bit p_active_ir[$]; // input
  bit p_drive[$]; // input
  bit p_enables[$]; // input
  int unsigned p_settle[$]; // input
  int unsigned p_final_pause; // input
  bit p_force_reset; // input
  bit p_release_chain=1; // input
  logic p_functional_pads[$]; // output
  logic p_functional_oe[$]; // output
  logic p_sensed[$]; // output
  logic p_observed_oe[$]; // output
  int unsigned p_completed; // output
  int unsigned p_status; // output
  int unsigned p_cell_widths[$],p_value_cells[$],p_enable_cells[$];
  bit p_fill_cells[$];
  int unsigned p_ir_stops[$],p_ir_holds[$],p_preload_stops[$],p_preload_holds[$];
  int unsigned p_active_stops[$],p_active_holds[$],p_vector_pause_counts[$];
  int unsigned p_observe_cells[$];
  bit p_enable_active_low[$];
  int unsigned p_aux_widths[$];
  bit p_aux_ir[$],p_aux_drive[$];
  logic p_aux_captured[$];
  function new(string name="jtag_boundary_vectors_cmd");
    super.new(name);
  endfunction
  virtual function void do_copy(uvm_object rhs);
    jtag_boundary_vectors_cmd src;
    if(!$cast(src,rhs) || src==null) `uvm_fatal("COPY","Unexpected service item")
    super.do_copy(rhs);
    p_ir_widths=src.p_ir_widths;
    p_aux_widths=src.p_aux_widths; p_aux_ir=src.p_aux_ir;
    p_aux_drive=src.p_aux_drive; p_aux_captured=src.p_aux_captured;
    p_cell_widths=src.p_cell_widths; p_value_cells=src.p_value_cells;
    p_enable_cells=src.p_enable_cells; p_fill_cells=src.p_fill_cells;
    p_ir_stops=src.p_ir_stops; p_ir_holds=src.p_ir_holds;
    p_preload_stops=src.p_preload_stops; p_preload_holds=src.p_preload_holds;
    p_active_stops=src.p_active_stops; p_active_holds=src.p_active_holds;
    p_vector_pause_counts=src.p_vector_pause_counts;
    p_observe_cells=src.p_observe_cells; p_enable_active_low=src.p_enable_active_low;
    p_pad_counts=src.p_pad_counts;
    p_parked=src.p_parked;
    p_sample_ir=src.p_sample_ir;
    p_active_ir=src.p_active_ir;
    p_drive=src.p_drive;
    p_enables=src.p_enables;
    p_settle=src.p_settle;
    p_final_pause=src.p_final_pause;
    p_force_reset=src.p_force_reset;
    p_release_chain=src.p_release_chain;
    p_functional_pads=src.p_functional_pads;
    p_functional_oe=src.p_functional_oe;
    p_sensed=src.p_sensed;
    p_observed_oe=src.p_observed_oe;
    p_completed=src.p_completed;
    p_status=src.p_status;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_boundary_vectors_cmd other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(p_cell_widths!==other.p_cell_widths || p_value_cells!==other.p_value_cells ||
       p_enable_cells!==other.p_enable_cells || p_fill_cells!==other.p_fill_cells) return 0;
    if(p_ir_stops!==other.p_ir_stops || p_ir_holds!==other.p_ir_holds ||
       p_preload_stops!==other.p_preload_stops || p_preload_holds!==other.p_preload_holds ||
       p_active_stops!==other.p_active_stops || p_active_holds!==other.p_active_holds ||
       p_vector_pause_counts!==other.p_vector_pause_counts ||
       p_observe_cells!==other.p_observe_cells ||
       p_enable_active_low!==other.p_enable_active_low) return 0;
    if(p_ir_widths!==other.p_ir_widths || p_aux_widths!==other.p_aux_widths ||
       p_aux_ir!==other.p_aux_ir || p_aux_drive!==other.p_aux_drive ||
       p_aux_captured!==other.p_aux_captured) return 0;
    if(p_pad_counts!==other.p_pad_counts) return 0;
    if(p_parked!==other.p_parked) return 0;
    if(p_sample_ir!==other.p_sample_ir) return 0;
    if(p_active_ir!==other.p_active_ir) return 0;
    if(p_drive!==other.p_drive) return 0;
    if(p_enables!==other.p_enables) return 0;
    if(p_settle!==other.p_settle) return 0;
    if(p_final_pause!==other.p_final_pause) return 0;
    if(p_force_reset!==other.p_force_reset) return 0;
    if(p_release_chain!==other.p_release_chain) return 0;
    if(p_functional_pads!==other.p_functional_pads) return 0;
    if(p_functional_oe!==other.p_functional_oe) return 0;
    if(p_sensed!==other.p_sensed) return 0;
    if(p_observed_oe!==other.p_observed_oe) return 0;
    if(p_completed!==other.p_completed) return 0;
    if(p_status!==other.p_status) return 0;
    return super.do_compare(rhs,comparer);
  endfunction
  virtual task execute(virtual jtag_if bus);
    bus.boundary_vectors_aux(p_ir_widths,
      p_pad_counts,
      p_parked,
      p_sample_ir,
      p_active_ir,
      p_drive,
      p_enables,
      p_settle,
      p_final_pause,
      p_force_reset,
      p_release_chain,
      p_functional_pads,
      p_functional_oe,
      p_sensed,
      p_observed_oe,
      p_completed,
      p_status,p_cell_widths,p_value_cells,p_enable_cells,p_fill_cells,
      p_ir_stops,p_ir_holds,p_preload_stops,p_preload_holds,p_active_stops,p_active_holds,
      p_vector_pause_counts,p_observe_cells,p_enable_active_low,p_aux_widths,p_aux_ir,p_aux_drive,p_aux_captured);
    status=p_status;
  endtask
endclass
typedef jtag_service_seq #(jtag_boundary_vectors_cmd) jtag_boundary_vectors_seq;
