class jtag_cfg extends uvm_object;
  `uvm_object_utils(jtag_cfg)
  virtual jtag_if vif;
  uvm_active_passive_enum mode=UVM_PASSIVE;
  int unsigned max_cycles=200000;
  int unsigned drain_time_ns=0,decode_limit=200000;
  bit trace_en=0,en_monitor_ap=1,en_cov=1;
  // TDO-nearest first. Keys retain the complete opcode, including wide IRs.
  typedef struct {
    int unsigned ir_width,reset_width,fallback;
    string reset_key;
    int unsigned lengths[string];
  } tap_profile_t;
  tap_profile_t chain[$];
  function automatic string opcode_key(input int unsigned width,input logic [31:0] words[$]);
    string key;
    if(width<2 || width>32'h7fffffff || words.size()!=(width-1)/32+1) return "";
    if(width%32 && (words[$]>>(width%32))!==0) return "";
    key="";
    foreach(words[i]) begin
      if($isunknown(words[i])) return "";
      key={key,$sformatf("%08h",words[i])};
    end
    return key;
  endfunction
  function bit add_tap(input int unsigned width,input logic [31:0] reset_ir[$],
                       input int unsigned reset_dr=1,fallback=0);
    tap_profile_t profile;
    string bypass;
    logic [31:0] ones[$];
    longint unsigned total;
    total=width;
    foreach(chain[i]) total+=chain[i].ir_width;
    if(width<2 || total>32'h7fffffff || !reset_dr || reset_dr>32'h7fffffff ||
       fallback>32'h7fffffff) return 0;
    repeat((width-1)/32+1) ones.push_back('1);
    if(width%32) ones[$]>>=32-width%32;
    bypass=opcode_key(width,ones);
    profile.ir_width=width; profile.fallback=fallback;
    profile.reset_key=reset_ir.size()?opcode_key(width,reset_ir):bypass;
    if(!profile.reset_key.len() || (profile.reset_key==bypass && reset_dr!=1)) return 0;
    profile.reset_width=reset_dr;
    profile.lengths[bypass]=1; profile.lengths[profile.reset_key]=reset_dr;
    chain.push_back(profile);
    return 1;
  endfunction
  function bit map_dr(input int unsigned index,input logic [31:0] opcode[$],
                      input int unsigned width);
    string key;
    if(index>=chain.size() || !width || width>32'h7fffffff) return 0;
    key=opcode_key(chain[index].ir_width,opcode);
    if(!key.len() || chain[index].lengths.exists(key)) return 0;
    chain[index].lengths[key]=width;
    return 1;
  endfunction
  virtual function void validate();
    if(vif==null || !max_cycles || !(mode inside {UVM_ACTIVE,UVM_PASSIVE}))
      `uvm_fatal("JTAG_VIP_CFG","Invalid interface, mode, watchdog or decoder format")
  endfunction
  function new(string name="jtag_cfg"); super.new(name); endfunction
endclass
