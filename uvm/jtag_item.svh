class jtag_item extends uvm_sequence_item;
  `uvm_object_utils(jtag_item)
  rand bit [31:0] data;
  rand bit ir;
  rand bit [4:0] len_m1;
  logic [31:0] result;
  typedef enum {NO_FAULT,UNKNOWN_TMS} injection_e;
   injection_e inj=NO_FAULT;
   string exp_chk_id;
   bit aborted;
  bit extended_mode;
  logic [31:0] words[$], masks[$], responses[$];
  int unsigned status;
  int unsigned opt_ir = 0;
  int unsigned opt_bit_count = 32;
  int unsigned opt_raw_path = 0;
  int unsigned opt_pause_cycles = 0;
  int unsigned opt_idle_cycles = 0;
  int unsigned opt_force_reset = 0;
  typedef enum {OK,ERROR,ABORTED_BY_RESET,TIMEOUT} completion_e;
  completion_e completion;
  time started,finished;
  virtual function void do_copy(uvm_object rhs);
    jtag_item source;
    if(!$cast(source,rhs) || source==null) begin
      `uvm_fatal("COPY","Unexpected transaction type")
      return;
    end
    super.do_copy(rhs);
    inj=source.inj; exp_chk_id=source.exp_chk_id;
    data=source.data;
    ir=source.ir;
    len_m1=source.len_m1;
    result=source.result;
    aborted=source.aborted;
    extended_mode=source.extended_mode;
    words=source.words;
    masks=source.masks;
    responses=source.responses;
    status=source.status;
    opt_ir=source.opt_ir;
    opt_bit_count=source.opt_bit_count;
    opt_raw_path=source.opt_raw_path;
    opt_pause_cycles=source.opt_pause_cycles;
    opt_idle_cycles=source.opt_idle_cycles;
    opt_force_reset=source.opt_force_reset;
    completion=source.completion;
    started=source.started;
    finished=source.finished;
  endfunction
  virtual function bit do_compare(uvm_object rhs,uvm_comparer comparer);
    jtag_item other;
    if(!$cast(other,rhs) || other==null) return 0;
    if(extended_mode!=other.extended_mode) return 0;
    if(extended_mode) begin
      if(words!==other.words) return 0;
      if(masks!==other.masks) return 0;
      if(responses!==other.responses) return 0;
      if(opt_ir!==other.opt_ir) return 0;
      if(opt_bit_count!==other.opt_bit_count) return 0;
      if(opt_raw_path!==other.opt_raw_path) return 0;
      if(opt_pause_cycles!==other.opt_pause_cycles) return 0;
      if(opt_idle_cycles!==other.opt_idle_cycles) return 0;
      if(opt_force_reset!==other.opt_force_reset) return 0;
    end else begin
      if(data!==other.data) return 0;
      if(ir!==other.ir) return 0;
      if(len_m1!==other.len_m1) return 0;
      if(result!==other.result) return 0;
    end
    return 1;
  endfunction
  virtual function string convert2string();
    string text; text="jtag_item";
    text={text,$sformatf(" data=%0h",data)};
    text={text,$sformatf(" ir=%0h",ir)};
    text={text,$sformatf(" len_m1=%0h",len_m1)};
    text={text,$sformatf(" result=%0h",result)};
    text={text,$sformatf(" aborted=%0h",aborted)};
    text={text,$sformatf(" extended_mode=%0h",extended_mode)};
    foreach(words[i]) text={text,$sformatf(" words[%0d]=%0h",i,words[i])};
    foreach(masks[i]) text={text,$sformatf(" masks[%0d]=%0h",i,masks[i])};
    foreach(responses[i]) text={text,$sformatf(" responses[%0d]=%0h",i,responses[i])};
    text={text,$sformatf(" status=%0h",status)};
    text={text,$sformatf(" opt_ir=%0h",opt_ir)};
    text={text,$sformatf(" opt_bit_count=%0h",opt_bit_count)};
    text={text,$sformatf(" opt_raw_path=%0h",opt_raw_path)};
    text={text,$sformatf(" opt_pause_cycles=%0h",opt_pause_cycles)};
    text={text,$sformatf(" opt_idle_cycles=%0h",opt_idle_cycles)};
    text={text,$sformatf(" opt_force_reset=%0h",opt_force_reset)};
    text={text,$sformatf(" completion=%0h",completion)};
    text={text,$sformatf(" started=%0h",started)};
    text={text,$sformatf(" finished=%0h",finished)};
    return text;
  endfunction
  virtual function void do_record(uvm_recorder recorder);
    super.do_record(recorder);
    recorder.record_field("data",data,$bits(data),UVM_HEX);
    recorder.record_field("ir",ir,$bits(ir),UVM_HEX);
    recorder.record_field("len_m1",len_m1,$bits(len_m1),UVM_HEX);
    recorder.record_field("result",result,$bits(result),UVM_HEX);
    recorder.record_field("aborted",aborted,$bits(aborted),UVM_HEX);
    recorder.record_field("extended_mode",extended_mode,$bits(extended_mode),UVM_HEX);
    foreach(words[i]) recorder.record_field($sformatf("words[%0d]",i),words[i],$bits(words[i]),UVM_HEX);
    foreach(masks[i]) recorder.record_field($sformatf("masks[%0d]",i),masks[i],$bits(masks[i]),UVM_HEX);
    foreach(responses[i]) recorder.record_field($sformatf("responses[%0d]",i),responses[i],$bits(responses[i]),UVM_HEX);
    recorder.record_field("status",status,$bits(status),UVM_HEX);
    recorder.record_field("opt_ir",opt_ir,$bits(opt_ir),UVM_HEX);
    recorder.record_field("opt_bit_count",opt_bit_count,$bits(opt_bit_count),UVM_HEX);
    recorder.record_field("opt_raw_path",opt_raw_path,$bits(opt_raw_path),UVM_HEX);
    recorder.record_field("opt_pause_cycles",opt_pause_cycles,$bits(opt_pause_cycles),UVM_HEX);
    recorder.record_field("opt_idle_cycles",opt_idle_cycles,$bits(opt_idle_cycles),UVM_HEX);
    recorder.record_field("opt_force_reset",opt_force_reset,$bits(opt_force_reset),UVM_HEX);
    recorder.record_field("completion",completion,$bits(completion),UVM_HEX);
    recorder.record_field("started",started,$bits(started),UVM_HEX);
    recorder.record_field("finished",finished,$bits(finished),UVM_HEX);
  endfunction
  function new(string name="jtag_item");
    super.new(name);
    len_m1=7; data=85;
  endfunction
endclass

class jtag_sample extends uvm_sequence_item;
  `uvm_object_utils(jtag_sample)
  logic tck;
  logic tms;
  logic tdi;
  logic tdo;
  logic trst_n;
  time stamp;
  function new(string name="jtag_sample"); super.new(name); endfunction
endclass
